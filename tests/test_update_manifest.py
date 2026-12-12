"""Offline metadata tests and an ephemeral JDK round trip for the Flutter suite."""
import base64
import hashlib
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.generate_update_manifest import check_release, make_payload, sign, sign_windows
from scripts.java_tools import EXE, java_tools

SOURCE = 'a' * 40
CERT = 'b' * 64


def sample(folder, build='release'):
    artifacts = {}
    for mode in ('debug', 'release'):
        name = f'campus-schedule-1.10-android-{mode}.apk'
        data = f'synthetic {mode}'.encode()
        (folder / name).write_bytes(data)
        artifacts[mode] = dict(package='cn.bucm.campus_schedule', code=11, version='1.10',
                               debuggable=mode == 'debug', sourceIdentity=SOURCE, signerSha256=CERT,
                               file=name, bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
    return dict(report=dict(schema=1, scope='dual-apk-verification', sourceSha=SOURCE,
                            version='1.10', code=11, kind='release', artifacts=artifacts,
                            ci=dict(sourceSha=SOURCE, conclusion='success')),
                apk=folder / artifacts[build]['file'], environment='test', build=build,
                signer=CERT, key_id='ephemeral', sequence=20, min_sdk=26,
                notes=dict(features=['合成更新'], improvements=[], fixes=[]),
                published_at='2026-01-01T00:00:00Z')


class UpdateGenerationTest(unittest.TestCase):
    def test_windows_signer_uses_pinned_public_key_and_only_public_input(self):
        public = base64.b64encode(bytes(91)).decode()
        with tempfile.TemporaryDirectory() as tmp, patch('subprocess.run') as run:
            data = make_payload(**sample(Path(tmp)))
            run.return_value.stdout = base64.b64encode(bytes(70)) + b'\n'
            envelope, key = sign_windows(data, public)
            self.assertEqual(key, public)
            self.assertEqual(base64.b64decode(json.loads(envelope)['payload']), data)
            self.assertEqual(run.call_args.kwargs['input'], base64.b64encode(data) + b'\n')
            self.assertEqual(run.call_args.args[0][-6:],
                             ['-Channel', 'test', '-KeyId', 'ephemeral', '-ExpectedSpki', public])
            run.return_value.stdout = b''
            with self.assertRaises(ValueError):
                sign_windows(data, public)
            with self.assertRaises(ValueError):
                sign_windows(data, 'AA==')
            self.assertEqual(run.call_count, 2)

    def test_binary_inspection_before_signing(self):
        with tempfile.TemporaryDirectory() as tmp:
            inputs = sample(Path(tmp))
            report = inputs['report']
            args = report, inputs['apk'], 'release', Path(tmp)
            with (patch('scripts.verify_apks.source_assets', return_value=('1.10', 11, {})),
                  patch('scripts.verify_apks.inspect', return_value=dict(report['artifacts']['release'])),
                  patch('scripts.verify_apks.command') as command):
                for tag in ('sdkVersion', 'minSdkVersion'):
                    command.return_value = f"{tag}:'28'\ntargetSdkVersion:'36'\n"
                    self.assertEqual(check_release(*args), 28)
                for bad in ('', "sdkVersion:'25'", "sdkVersion:'26'\nminSdkVersion:'28'"):
                    command.return_value = bad
                    with self.assertRaises(ValueError):
                        check_release(*args)
                command.return_value = "sdkVersion:'26'"
                report['artifacts']['release']['signerSha256'] = 'f' * 64
                with self.assertRaisesRegex(ValueError, 'APK no longer matches'):
                    check_release(*args)

    def test_both_build_types(self):
        with tempfile.TemporaryDirectory() as tmp:
            for mode in ('debug', 'release'):
                inputs = sample(Path(tmp), mode)
                data = json.loads(make_payload(**inputs))
                self.assertEqual(data['buildType'], mode)
                self.assertEqual(data['apk']['fileName'], inputs['apk'].name)
                self.assertEqual(data['apk']['signerSha256'], CERT)
                self.assertNotIn('url', data['apk'])

    def test_reject_invalid_inputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            for change in (dict(sequence=True), dict(sequence=0), dict(build='debug'),
                           dict(environment='local'), dict(signer='f' * 64), dict(key_id='../x'),
                           dict(min_sdk=25), dict(notes={}), dict(published_at='2026-02-30T00:00:00Z')):
                with self.subTest(change=change), self.assertRaises(ValueError):
                    make_payload(**(sample(Path(tmp)) | change))

    def test_reject_unverified_metadata_and_modified_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            for change in (dict(kind='preview'), dict(ci=dict(sourceSha='f' * 40, conclusion='success')),
                           dict(version='2.0'), dict(code=12)):
                inputs = sample(Path(tmp))
                inputs['report'].update(change)
                with self.assertRaises(ValueError):
                    make_payload(**inputs)
            inputs = sample(Path(tmp))
            inputs['apk'].write_bytes(b'x' * inputs['apk'].stat().st_size)
            with self.assertRaises(ValueError):
                make_payload(**inputs)


def signed_fixture(device_signer=None, apk_folder=None):
    # Temporary PKCS12 only. Never load a developer key or persist a fixture.
    java = java_tools()
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        store = folder / 'synthetic.p12'
        password = secrets.token_hex(20)
        subprocess.run([java / ('keytool' + EXE), '-genkeypair', '-keystore', store, '-alias', 'ephemeral',
                        '-storetype', 'PKCS12', '-storepass:env', 'TEST_STORE_PASSWORD', '-dname', 'CN=Test',
                        '-keyalg', 'EC', '-groupname', 'secp256r1', '-validity', '1', '-noprompt'],
                       env={**os.environ, 'TEST_STORE_PASSWORD': password}, check=True, capture_output=True)
        inputs = sample(folder, 'debug' if device_signer else 'release')
        if apk_folder:
            report = json.loads((apk_folder / 'build-metadata.json').read_text(encoding='utf-8-sig'))
            apk = apk_folder / 'campus-schedule-0.64-android-release.apk'
            inputs.update(build='release', report=report, apk=apk, signer=device_signer)
        elif device_signer:
            inputs['signer'] = device_signer
            for artifact in inputs['report']['artifacts'].values():
                artifact['signerSha256'] = device_signer
        envelope, public = sign(make_payload(**inputs), store, password)
        fields = json.loads(envelope)
        verifier = ROOT / 'mobile/android/app/src/main/java/cn/bucm/campus_schedule/update/UpdateManifestVerifier.java'
        probe = ROOT / 'tests/update/SignatureProbe.java'
        subprocess.run([java / ('javac' + EXE), '--release', '17', '-d', folder, verifier, probe], check=True)
        subprocess.run([java / ('java' + EXE), '-cp', folder, 'SignatureProbe'], check=True,
                       input='\n'.join([public, fields['payload'], fields['signature']]).encode())
        if device_signer:
            print(json.dumps(dict(CAMPUS_UPDATE_ENV='test', CAMPUS_UPDATE_SIGNER=device_signer,
                                  CAMPUS_UPDATE_KEY_ID='ephemeral', CAMPUS_UPDATE_SPKI=public,
                                  U2_SAMPLE=base64.b64encode(envelope).decode())))
        else:
            sys.stdout.buffer.write(envelope)


if __name__ == '__main__':
    if sys.argv[1:] == ['--fixture']:
        signed_fixture()
    elif len(sys.argv) == 3 and sys.argv[1] == '--device-fixture':
        signed_fixture(sys.argv[2])
    elif len(sys.argv) == 4 and sys.argv[1] == '--apk-fixture':
        signed_fixture(sys.argv[2], Path(sys.argv[3]))
    else:
        unittest.main()
