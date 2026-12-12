"""Generate one offline signed CNB update envelope from a verified dual release."""
import argparse
import base64
from datetime import datetime, timezone
import getpass
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import verify_apks
from scripts.java_tools import EXE, java_tools


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')


def integer(value, low=1, high=2147483647):
    if type(value) is not int or not low <= value <= high:
        raise ValueError('Invalid numeric field')
    return value


def make_payload(report, apk, *, environment, build, signer, key_id, sequence, notes, published_at, min_sdk):
    """Only sign facts from an already verified build, never an arbitrary URL."""
    if environment not in ('test', 'production') or build not in ('debug', 'release'):
        raise ValueError('Unknown target')
    if not re.fullmatch('[a-z0-9-]{1,40}', key_id):
        raise ValueError('Invalid key ID')
    source = verify_apks.exact(report['sourceSha'], 40)
    version = report['version']
    code = integer(report['code'])
    if (integer(report['schema']) != 1 or report['scope'] != 'dual-apk-verification'
            or report['kind'] != 'release' or report['ci']['sourceSha'] != source
            or report['ci']['conclusion'] != 'success'
            or not re.fullmatch(r'[0-9]{1,9}\.[0-9]{1,9}(?:\.[0-9]{1,9})?', version)):
        raise ValueError('Requires a verified release with matching CI')
    artifacts = report['artifacts']
    verify_apks.verify_pair(artifacts, source, version, code, signer, 'release')
    info = artifacts[build]
    name = f'campus-schedule-{version}-android-{build}.apk'
    if (not isinstance(signer, str) or info['file'] != name or apk.name != name
            or apk.stat().st_size != integer(info['bytes'], 1, 1 << 30)
            or verify_apks.file_digest(apk) != info['sha256']):
        raise ValueError('APK identity, size or digest mismatch')
    if not isinstance(notes, dict) or set(notes) != {'features', 'improvements', 'fixes'}:
        raise ValueError('Expected features, improvements and fixes')
    for lines in notes.values():
        if (not isinstance(lines, list) or len(lines) > 32 or
                any(not isinstance(s, str) or not s.strip() or len(s.encode('utf-16-le')) > 1024
                    or re.search(r'[\x00-\x1f\x7f]', s) for s in lines)):
            raise ValueError('Invalid changelog')
    if datetime.strptime(published_at, '%Y-%m-%dT%H:%M:%SZ').isoformat() + 'Z' != published_at:
        raise ValueError('Expected UTC timestamp')
    return compact({
        'schemaVersion': 1, 'keyId': key_id, 'environment': environment,
        'sequence': integer(sequence), 'packageName': info['package'],
        'versionName': version, 'versionCode': code, 'buildType': build,
        'minSdk': integer(min_sdk, 26, 1000), 'publishedAt': published_at,
        'sourceSha': source, 'changelog': notes,
        'apk': {'fileName': name, 'size': info['bytes'], 'sha256': info['sha256'],
                'signerSha256': info['signerSha256']},
    })


def sign(payload, store, password):
    if not password or '\n' in password or '\r' in password:
        raise ValueError('Single-line non-empty password required')
    encoded = base64.b64encode(payload)
    if len(encoded) > 65536:
        raise ValueError('Payload too large')
    key_id = json.loads(payload)['keyId']
    # Use the installed JDK. The keystore is separate from the Android signer.
    result = subprocess.run([java_tools() / ('java' + EXE), ROOT / 'scripts/SignUpdate.java', store, key_id],
                            input=password.encode() + b'\n' + encoded + b'\n',
                            capture_output=True, timeout=30, check=True)
    public, signature = result.stdout.decode('ascii').splitlines()
    return envelope_bytes(key_id, encoded, signature), public


def envelope_bytes(key_id, encoded, signature):
    envelope = compact({'schemaVersion': 1, 'keyId': key_id, 'payload': encoded.decode('ascii'),
                        'signature': signature})
    if len(envelope) > 65536:
        raise ValueError('Envelope too large')
    return envelope


def sign_windows(payload, spki):
    body = json.loads(payload)
    encoded = base64.b64encode(payload)
    if len(encoded) > 65536 or len(base64.b64decode(spki, validate=True)) != 91:
        raise ValueError('Invalid payload length or P-256 public key')
    result = subprocess.run(
        ['pwsh', '-NoProfile', '-NonInteractive', '-File', ROOT / 'scripts/update_key.ps1',
         '-Action', 'sign', '-Channel', body['environment'], '-KeyId', body['keyId'],
         '-ExpectedSpki', spki], input=encoded + b'\n', capture_output=True, timeout=30, check=True)
    signature = result.stdout.decode('ascii').strip()
    if not 8 <= len(base64.b64decode(signature, validate=True)) <= 72:
        raise ValueError('Invalid signature')
    return envelope_bytes(body['keyId'], encoded, signature), spki


def check_release(report, apk, build, tools):
    """Recheck the selected binary before requesting any signing secret."""
    source = verify_apks.exact(report['sourceSha'], 40)
    version, code, _ = verify_apks.source_assets(source)
    if (version, code) != (report['version'], report['code']):
        raise ValueError('Source manifest mismatch')
    inspected = verify_apks.inspect(apk, tools)
    if any(report['artifacts'][build][k] != v for k, v in inspected.items()):
        raise ValueError('APK no longer matches its verification report')
    badging = verify_apks.command(tools / 'aapt2.exe', 'dump', 'badging', apk)
    sdk = re.findall(r"^(?:minSdkVersion|sdkVersion):'([0-9]+)'\s*$", badging, re.M)
    if len(sdk) != 1:
        raise ValueError('Expected one minimum SDK in APK')
    return integer(int(sdk[0]), 26, 1000)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('metadata', 'apk', 'notes', 'output', 'build-tools'):
        parser.add_argument('--' + arg, type=Path, required=True)
    key = parser.add_mutually_exclusive_group(required=True)
    key.add_argument('--keystore', type=Path)
    key.add_argument('--windows-spki', help='Pinned public key of the local Windows CurrentUser key')
    parser.add_argument('--environment', choices=('test', 'production'), required=True)
    parser.add_argument('--build', choices=('debug', 'release'), required=True)
    parser.add_argument('--sequence', required=True, type=int)
    parser.add_argument('--signer-sha256', required=True)
    parser.add_argument('--key-id', required=True)
    parser.add_argument('--published-at', default=datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'))
    args = parser.parse_args()
    if args.keystore and args.keystore.resolve().is_relative_to(ROOT):
        raise ValueError('Keep the update keystore outside the checkout')
    report = json.loads(args.metadata.read_text(encoding='utf-8'))
    sdk = check_release(report, args.apk, args.build, args.build_tools)
    payload = make_payload(report, args.apk, environment=args.environment, build=args.build,
                           signer=args.signer_sha256, key_id=args.key_id, sequence=args.sequence,
                           notes=json.loads(args.notes.read_text(encoding='utf-8')),
                           published_at=args.published_at, min_sdk=sdk)
    if args.windows_spki:
        data, spki = sign_windows(payload, args.windows_spki)
    else:
        if not sys.stdin.isatty():
            raise ValueError('Signing requires a trusted interactive terminal')
        data, spki = sign(payload, args.keystore, getpass.getpass('Update keystore password: '))
    with args.output.open('xb') as output:
        output.write(data)
    print('Public SPKI for independent pin review:', spki)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, TypeError, KeyError, OSError, subprocess.SubprocessError) as error:
        sys.exit(f'Update generation failed ({type(error).__name__}). Check release inputs and signing key.')
