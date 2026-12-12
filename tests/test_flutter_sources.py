"""Check maintained source contracts without using ignored build products."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts.check_plan import make_plan, validate_inventory
from scripts.flutter_sources import ANDROID_SCRIPTS, FLUTTER_SCRIPTS, JAVA_DIR, SHARED_JAVA, validate_sources

ROOT = Path(__file__).resolve().parents[1]
PLAYER = 'mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayback.java'


class FlutterSourcesTest(unittest.TestCase):
    def test_clean_checkout_and_missing_entries(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for folder in ('assets', JAVA_DIR):
                (root / folder).mkdir(parents=True)
                for path in (ROOT / folder).glob('*'):
                    if path.is_file():
                        (root / folder / path.name).touch()
            for relative in ['mobile/pubspec.yaml', PLAYER, 'mobile/lib/config/runtime_config.dart',
                             'mobile/lib/config/network_policy.dart']:
                target = root / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes((ROOT / relative).read_bytes())
            validate_sources(root)
            for relative, entry, label in [
                ('mobile/pubspec.yaml', 'assets/recording-api.cjs', 'flutter.assets'),
                ('mobile/lib/config/runtime_config.dart', 'assets/classroom.js', 'Dart script config'),
                ('mobile/lib/config/network_policy.dart', 'assets/teaching-portal.js', 'Dart script config'),
                (PLAYER, 'classroom-player.js', 'Android player assets'),
            ]:
                with self.subTest(relative=relative):
                    path = root / relative
                    original = path.read_bytes()
                    path.write_bytes(original.replace(entry.encode(), b''))
                    with self.assertRaisesRegex(ValueError, label):
                        validate_sources(root)
                    path.write_bytes(original)
            (root / 'assets/unassigned.js').touch()
            with self.assertRaisesRegex(ValueError, 'unassigned.js'):
                validate_sources(root)
            (root / 'assets/unassigned.js').unlink()
            (root / JAVA_DIR / 'AcademicTerm.java').unlink()
            with self.assertRaisesRegex(ValueError, 'AcademicTerm'):
                validate_sources(root)

    def test_setting_the_wrong_check_module_is_rejected(self):
        with patch.dict(FLUTTER_SCRIPTS, {'recording-api.cjs': 'adapter'}):
            with self.assertRaisesRegex(ValueError, 'No Node test'):
                validate_inventory(ROOT)
        with patch.dict(SHARED_JAVA, {'ClassroomMediaTransport': 'adapter'}):
            with self.assertRaisesRegex(ValueError, 'shared Java registry'):
                validate_inventory(ROOT)

    def test_source_changes_select_their_registered_checks(self):
        paths = {f'assets/{name}': module for name, module in (FLUTTER_SCRIPTS | ANDROID_SCRIPTS).items()}
        paths.update({f'{JAVA_DIR}/{name}.java': module for name, module in SHARED_JAVA.items()})
        for path, module in paths.items():
            with self.subTest(path=path):
                plan = make_plan(ROOT, changed=[path])
                self.assertEqual(plan.modules, [module])
                self.assertTrue(plan.node)
                if path.endswith('.java'):
                    self.assertTrue(plan.java and plan.required_manual)
