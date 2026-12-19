"""Run the Android consent primitive against the host JDK without device data."""
from pathlib import Path
import subprocess
import tempfile
import unittest

from scripts.java_tools import EXE, java_tools


class TeachingConsentTests(unittest.TestCase):
    def test_binding_and_scope(self):
        root = Path(__file__).resolve().parents[1]
        package = 'cn/bucm/campus_schedule'
        tools = java_tools()
        with tempfile.TemporaryDirectory() as classes:
            subprocess.run([
                tools / ('javac' + EXE), '-encoding', 'UTF-8', '-d', classes,
                root / 'mobile/android/app/src/main/java' / package / 'TeachingConsent.java',
                root / 'tests/auth/TeachingConsentTest.java',
            ], check=True)
            subprocess.run([
                tools / ('java' + EXE), '-cp', classes,
                'cn.bucm.campus_schedule.TeachingConsentTest',
            ], check=True)
