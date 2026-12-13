"""U5 host tests never use CNB, actual APKs, credentials or publisher keys."""
import base64
import hashlib
from io import BytesIO
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts import check_update_mirror as mirror
from scripts.generate_update_manifest import compact, envelope_bytes, make_payload
from test_update_manifest import sample


class Response(BytesIO):
    def __init__(self, code, data=b'', **headers):
        super().__init__(data)
        self.code = code
        self.headers = headers


class MirrorTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = Path(directory.name)
        self.inputs = sample(self.folder)
        self.inputs['environment'] = 'production'
        self.public = base64.b64encode(bytes(91)).decode()
        self.config = dict(CAMPUS_UPDATE_KEY_ID='ephemeral', CAMPUS_UPDATE_ENV='production',
                           CAMPUS_UPDATE_SIGNER=self.inputs['signer'], CAMPUS_UPDATE_SPKI=self.public)
        self.payload = make_payload(**self.inputs)
        self.body = json.loads(self.payload)
        self.data = envelope_bytes('ephemeral', base64.b64encode(self.payload), 'AA==')

    def validate(self, data, mode='release', verify=lambda *args: None):
        return mirror.validate(data, self.config, mode, self.inputs['report'], self.folder, verify, 26)

    def test_signature_before_payload_and_binding_to_release(self):
        calls = []
        self.assertEqual(self.validate(self.data, verify=lambda *args: calls.append(args)), self.body)
        self.assertEqual(calls, [(self.public, base64.b64encode(self.payload).decode(), 'AA==')])
        def reject(*args):
            raise ValueError('Rejected signature')
        with self.assertRaisesRegex(ValueError, 'Rejected signature'):
            self.validate(envelope_bytes('ephemeral', b'eA==', 'AA=='), verify=reject)
        with self.assertRaises(ValueError):
            self.validate(self.data, mode='debug')
        for change in (dict(minSdk=30), dict(environment='test'), dict(versionCode=100), dict(url='other')):
            with self.subTest(change=change), self.assertRaises(ValueError):
                data = compact(self.body | change)
                self.validate(envelope_bytes('ephemeral', base64.b64encode(data), 'AA=='))

    def test_envelope_and_approved_config(self):
        for data in (self.data + b'\n', b' ' * 65537, b'{"keyId":"bad",' + self.data[1:],
                     compact(json.loads(self.data) | dict(schemaVersion=True))):
            with self.assertRaises(ValueError):
                self.validate(data)
        self.config['CAMPUS_UPDATE_ENV'] = 'test'
        with self.assertRaises(ValueError):
            self.validate(self.data)

    def test_manifest_cannot_redirect_or_exceed_limit(self):
        for response in (Response(302), Response(200, b''), Response(200, bytes(65537)),
                         Response(200, self.data, **{'Content-Encoding': 'gzip'})):
            with patch.object(mirror, 'request', return_value=response), self.assertRaises(ValueError):
                mirror.read_feed('latest.json')
            self.assertTrue(response.closed)

    def test_range_restarts_from_fixed_url_and_checks_hash(self):
        data = self.inputs['apk'].read_bytes()
        mid = len(data) // 2
        location = 'https://asset.cnb.cool/assets/t/' + 'X' * 27
        for tail in (data[mid:], bytes(len(data) - mid)):
            responses = []
            for start, chunk in ((0, data[:mid]), (mid, tail)):
                span = f'bytes {start}-{start+len(chunk)-1}/{len(data)}'
                responses.extend([Response(302, Location=location),
                                  Response(206, chunk, **{'Content-Range': span})])
            with patch.object(mirror, 'request', side_effect=responses) as get:
                if tail == data[mid:]:
                    mirror.check_apk(self.body)
                else:
                    with self.assertRaisesRegex(ValueError, 'digest mismatch'):
                        mirror.check_apk(self.body)
                calls = get.call_args_list
                self.assertEqual(calls[0].args[0], calls[2].args[0])
                self.assertTrue(calls[0].args[0].startswith(mirror.BASE + 'releases/download/v1.10/'))
                self.assertEqual(calls[3].args, (location, {'Range': f'bytes={mid}-{len(data)-1}'}))

    def test_reject_bad_range_size_and_location(self):
        for response in (Response(200, b'a'), Response(206, b'a', **{'Content-Range': 'bytes 1-1/2'}),
                         Response(206, **{'Content-Range': 'bytes 0-0/2'}),
                         Response(206, b'ab', **{'Content-Range': 'bytes 0-0/2'}),
                         Response(302, Location='https://asset.cnb.cool.evil.invalid/assets/t/' + 'a' * 27)):
            with patch.object(mirror, 'request', return_value=response) as get, self.assertRaises(ValueError):
                mirror.read_range('url', 0, 0, 2, hashlib.sha256())
            self.assertEqual(get.call_count, 1)
