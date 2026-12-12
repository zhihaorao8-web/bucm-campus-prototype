"""Read-only release mirror check. No credentials, no redirects on feeds, no writes to CNB."""
import argparse
import base64
import hashlib
from http.client import HTTPException
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
from urllib.error import HTTPError
from urllib.request import build_opener, HTTPRedirectHandler, Request

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.generate_update_manifest import compact, make_payload
from scripts.java_tools import java_tools, EXE

BASE = 'https://cnb.cool/xiaoxinger/releases/-/'
FEEDS = {'release': 'latest.json', 'debug': 'debug.json'}
LIMIT = 65536


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def request(url, headers):
    # No session, cookies, automatic redirect or decompression.
    req = Request(url, headers={'Accept-Encoding': 'identity', **headers})
    try:
        return build_opener(NoRedirect).open(req, timeout=30 if headers else 12)
    except HTTPError as error:
        if error.code == 302:
            return error
        error.close()
        raise


def read_feed(name):
    with request(BASE + 'git/raw/main/android/' + name, {}) as response:
        if response.code != 200 or response.headers.get('Content-Encoding', 'identity') != 'identity':
            raise ValueError('Expected unredirected manifest')
        data = response.read(LIMIT + 1)
        if not 0 < len(data) <= LIMIT:
            raise ValueError('Invalid manifest size')
        return data


def read_range(url, start, end, size, digest):
    headers = {'Range': f'bytes={start}-{end}'}
    with request(url, headers) as response:
        if response.code != 302:
            return consume(response, start, end, size, digest)
        location = response.headers.get('Location', '')
        if not re.fullmatch(r'https://asset\.cnb\.cool(?::443)?/assets/t/[a-zA-Z0-9_-]{27}', location):
            raise ValueError('Unexpected redirect')
    with request(location, headers) as response:
        consume(response, start, end, size, digest)


def consume(response, start, end, size, digest):
    length = end - start + 1
    if (response.code != 206 or response.headers.get('Content-Range') != f'bytes {start}-{end}/{size}'
            or response.headers.get('Content-Encoding', 'identity') != 'identity'
            or response.headers.get('Content-Length', str(length)) != str(length)):
        raise ValueError('Incorrect range response')
    while length:
        chunk = response.read(min(1024 * 1024, length))
        if not chunk:
            raise ValueError('Truncated APK')
        digest.update(chunk)
        length -= len(chunk)
    if response.read(1):
        raise ValueError('Oversize APK')


def check_apk(body):
    apk = body['apk']
    url = BASE + 'releases/download/v' + body['versionName'] + '/' + apk['fileName']
    size = apk['size']
    split = min(1024 * 1024, size // 2)
    if split < 1:
        raise ValueError('Invalid APK length')
    digest = hashlib.sha256()
    read_range(url, 0, split - 1, size, digest)
    read_range(url, split, size - 1, size, digest)
    if digest.hexdigest() != apk['sha256']:
        raise ValueError('APK digest mismatch')


def decode(value):
    raw = base64.b64decode(value, validate=True)
    if base64.b64encode(raw).decode('ascii') != value:
        raise ValueError('Noncanonical base64')
    return raw


def validate(data, config, mode, report, artifacts, verify, min_sdk):
    if not 0 < len(data) <= LIMIT:
        raise ValueError('Invalid envelope size')
    env = json.loads(data.decode('utf-8'))
    key_id = config['CAMPUS_UPDATE_KEY_ID']
    if (config['CAMPUS_UPDATE_ENV'] != 'production' or env['keyId'] != key_id
            or set(env) != {'keyId', 'payload', 'signature', 'schemaVersion'}
            or type(env['schemaVersion']) is not int or env['schemaVersion'] != 1
            or compact(env) != data):
        raise ValueError('Invalid envelope or pin')
    public = config['CAMPUS_UPDATE_SPKI']
    decode(public)
    payload = decode(env['payload'])
    decode(env['signature'])
    verify(public, env['payload'], env['signature'])
    body = json.loads(payload.decode('utf-8'))
    expected = make_payload(report, artifacts / f"campus-schedule-{report['version']}-android-{mode}.apk",
                            environment='production', build=mode, signer=config['CAMPUS_UPDATE_SIGNER'],
                            key_id=key_id, sequence=body['sequence'], min_sdk=min_sdk,
                            notes=body['changelog'], published_at=body['publishedAt'])
    if expected != payload:
        raise ValueError('Signed payload differs from original release')
    return body


def run(args):
    folder = args.artifacts
    report = json.loads((folder / 'build-metadata.json').read_text(encoding='utf-8-sig'))
    config = json.loads((args.bundle / 'public.json').read_text(encoding='utf-8'))
    java = java_tools()
    verifier = ROOT / 'mobile/android/app/src/main/java/cn/bucm/campus_schedule/update/UpdateManifestVerifier.java'
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([java / ('javac' + EXE), '--release', '17', '-d', tmp,
                        verifier, ROOT / 'scripts/VerifyUpdate.java'], check=True, timeout=45)

        def verify(*lines):
            subprocess.run([java / ('java' + EXE), '-cp', tmp, 'VerifyUpdate'], check=True,
                           input='\n'.join(lines).encode('ascii'), timeout=15, capture_output=True)

        bodies = {}
        for mode, name in FEEDS.items():
            print(mode, 'checking approved envelope and APK', flush=True)
            local = (args.bundle / 'android' / name).read_bytes()
            data = local if args.phase == 'assets' else read_feed(name)
            if data != local:
                raise ValueError('Remote envelope differs from approved bytes')
            bodies[mode] = validate(data, config, mode, report, folder, verify, args.min_sdk)
            print(mode, args.phase, 'verified sequence', bodies[mode]['sequence'],
                  'envelope SHA-256', hashlib.sha256(data).hexdigest(), flush=True)
        for field in ('publishedAt', 'changelog', 'sourceSha', 'versionCode'):
            if bodies['debug'][field] != bodies['release'][field]:
                raise ValueError('Mixed dual release')
        if args.phase != 'feeds':
            for mode, body in bodies.items():
                print(mode, 'checking anonymous range requests', flush=True)
                start = time.monotonic()
                check_apk(body)
                print(mode, '206+206', body['apk']['size'], body['apk']['sha256'],
                      round(time.monotonic() - start, 2), 'seconds', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--artifacts', type=Path, required=True, help='Original verified release directory')
    parser.add_argument('--bundle', type=Path, required=True, help='Approved public.json and android/ feeds')
    parser.add_argument('--min-sdk', type=int, required=True, help='Minimum SDK confirmed from both APKs')
    parser.add_argument('--phase', choices=('assets', 'feeds', 'online'), required=True)
    try:
        run(parser.parse_args())
    except (ValueError, TypeError, KeyError, RecursionError, OSError, HTTPException, subprocess.SubprocessError) as exc:
        # Never log an opaque redirect URL or raw response.
        reason = f'HTTP {exc.code}' if isinstance(exc, HTTPError) else type(exc).__name__
        sys.exit(f'Mirror verification failed ({reason}). Check pins, release, feeds and network.')
