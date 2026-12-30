"""Synthetic regression tests for selection, Git scope and failure propagation."""
from contextlib import redirect_stdout, redirect_stderr
from io import StringIO
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from scripts import check
from scripts.check_plan import (MODULES, DIRECT_TESTS, NODE_TESTS, L3_CHANNEL, L3_MEDIA, L3_XLS, L4_APK,
                                affected_tests, dart_dependencies, flutter_files, make_plan, validate_inventory)

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'build/checks/tooling'


def synthetic_directory():
    WORK.mkdir(parents=True, exist_ok=True)
    temporary = tempfile.TemporaryDirectory(prefix='synthetic-', dir=WORK)
    if not Path(temporary.name).resolve().is_relative_to(WORK.resolve()):
        raise ValueError('Synthetic test directory escaped build/checks/tooling')
    return temporary


class DartBoundaryTest(unittest.TestCase):
    def setUp(self):
        folder = synthetic_directory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)

    def write(self, path, source):
        file = self.root / 'mobile' / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(source, encoding='utf-8')

    def test_part_belongs_to_library_and_changes_select_importers(self):
        self.write('lib/model.dart', "library model; part 'first.dart'; part 'second.dart';")
        self.write('lib/first.dart', "part of 'model.dart';")
        self.write('lib/second.dart', "part of model;")
        self.write('test/support/data.dart', "export 'package:campus_schedule/model.dart';")
        self.write('test/model_test.dart', "import 'support/data.dart';")
        self.write('test/other_test.dart', '')
        graph = dart_dependencies(self.root)
        for file in ('model', 'first', 'second'):
            self.assertEqual(affected_tests(graph, [f'mobile/lib/{file}.dart']),
                             {'test/model_test.dart'})

    def test_nested_parts_have_one_unambiguous_owner(self):
        self.write('lib/root.dart', "part 'nested.dart';")
        self.write('lib/nested.dart', "part of 'root.dart'; part 'leaf.dart';")
        self.write('lib/leaf.dart', "part of 'nested.dart';")
        self.write('test/root_test.dart', "import '../lib/root.dart';")
        graph = dart_dependencies(self.root)
        self.assertEqual(affected_tests(graph, ['mobile/lib/leaf.dart']), {'test/root_test.dart'})
        self.write('lib/other.dart', "part 'leaf.dart';")
        with self.assertRaisesRegex(ValueError, 'Conflicting Dart part owners'):
            dart_dependencies(self.root)
        self.write('lib/other.dart', "part 'other.dart';")
        with self.assertRaisesRegex(ValueError, 'Dart part cycle'):
            dart_dependencies(self.root)

    def test_ignores_comments_literals_and_method_names_but_keeps_conditional_uris(self):
        self.write('lib/domain/model.dart', """
            // import 'package:flutter/material.dart';
            /* export 'package:campus_schedule/ui/page.dart'; */
            import /* local */ 'base.dart'
                if (dart.library.io) 'io.dart'
                if (dart.library.html == 'true') 'web.dart';
            const example = '''
              import 'fake.dart';
            ''';
            void f() { log.export(); for (final part in text.split(',')) { part.split('-'); } }
        """)
        graph = dart_dependencies(self.root)
        self.assertEqual(graph['mobile/lib/domain/model.dart'],
                         {f'mobile/lib/domain/{name}.dart' for name in ('base', 'io', 'web')})

    def test_domain_accepts_pure_configuration_but_rejects_reverse_dependencies(self):
        self.write('lib/domain/model.dart', "import 'dart:math'; import '../config/limits.dart';")
        self.write('lib/config/limits.dart', "import 'dart:convert';")
        dart_dependencies(self.root)
        for uri in ('package:flutter/material.dart', 'dart:ui', 'package:flutter_riverpod/flutter_riverpod.dart',
                    '../ui/shell/page.dart', '../application/logic.dart', '../platform/native.dart',
                    'package:campus_schedule/data/store.dart'):
            with self.subTest(uri=uri):
                self.write('lib/config/limits.dart', f"export 'pure.dart' if (dart.library.io) '{uri}';")
                with self.assertRaisesRegex(ValueError, 'Domain reverse dependency'):
                    dart_dependencies(self.root)
        self.write('lib/config/limits.dart', '')
        self.write('lib/domain/model.dart', "import '../data/store.dart';")
        with self.assertRaisesRegex(ValueError, 'Domain reverse dependency.*model.dart.*store.dart'):
            dart_dependencies(self.root)

    def test_cycle_reports_the_import_path_and_blocks_planning(self):
        self.write('lib/a.dart', "import 'b.dart';")
        self.write('lib/b.dart', "export 'c.dart';")
        self.write('lib/c.dart', "import 'package:campus_schedule/a.dart';")
        with patch('scripts.check_plan.validate_inventory'):
            for options in ({'changed': ['mobile/lib/a.dart']}, {'modules': ['tooling']}, {'all_checks': True}):
                with self.subTest(options=options), self.assertRaisesRegex(ValueError, 'Dart import cycle') as error:
                    make_plan(self.root, **options)
                for file in ('a.dart', 'b.dart', 'c.dart'):
                    self.assertIn(file, str(error.exception))

    def test_only_recorded_test_entry_pairs_are_allowed(self):
        self.write('test/settings_test.dart', "import 'ui_test.dart';")
        self.write('test/ui_test.dart', "import 'support/sample_course.dart';")
        dart_dependencies(self.root)
        self.write('test/settings_test.dart', '')
        dart_dependencies(self.root)  # Removing an existing edge is fine.
        for source in ('settings_test.dart', 'support/helper.dart', 'preview_capture_test.dart'):
            with self.subTest(source=source):
                uri = '../schedule_test.dart' if source.startswith('support/') else 'schedule_test.dart'
                self.write('test/' + source, f"export '{uri}';")
                with self.assertRaisesRegex(ValueError, 'New test entry import.*schedule_test.dart'):
                    dart_dependencies(self.root)
                self.write('test/' + source, '')

    def test_ui_baseline_is_file_specific_and_common_components_are_shared(self):
        source = 'lib/ui/schedule/import_page.dart'
        self.write(source, "import '../auth/campus_login_page.dart'; import '../common/card.dart'; "
                           "export 'week_grid.dart';")
        dart_dependencies(self.root)
        self.write(source, "import '../auth/new_page.dart';")
        with self.assertRaisesRegex(ValueError, 'New cross-feature UI import.*new_page.dart'):
            dart_dependencies(self.root)

    def test_course_routes_and_shared_controls_do_not_restore_feature_edges(self):
        for source, target in (
            ('schedule/course_widgets', 'classroom/classroom_course_page'),
            ('classroom/classroom_course_page', 'schedule/course_information_sheet'),
            ('library/library_seat_query_page', 'classroom/classroom_section_switch'),
        ):
            with self.subTest(source=source):
                path = f'lib/ui/{source}.dart'
                self.write(path, f"import '../{target}.dart';")
                with self.assertRaisesRegex(ValueError, 'New cross-feature UI import'):
                    dart_dependencies(self.root)
                self.write(path, '')


class SelectionTest(unittest.TestCase):
    def test_registry_covers_every_current_test(self):
        validate_inventory(ROOT)

    def test_legacy_keeps_all_offline_suites_without_flutter(self):
        plan = make_plan(ROOT, legacy=True)
        self.assertEqual(len(plan.java), 5)
        self.assertEqual(set(plan.node), {
            name + '.cjs' for suites in NODE_TESTS.values() for name in suites
        })
        self.assertTrue(plan.icons and plan.examples)
        self.assertFalse(plan.flutter or plan.direct or plan.analyze)

    def test_player_is_independent_of_xls_and_directory(self):
        plan = make_plan(ROOT, ['player'])
        self.assertEqual(plan.java, ['ClassroomMediaTest'])
        self.assertEqual(plan.node, ['classroom-player-test.cjs'])
        self.assertNotIn('test/classroom_api_reader_test.dart', plan.flutter)
        self.assertEqual(plan.flutter, flutter_files(['player']))
        self.assertIn('test/classroom_preparation_test.dart', plan.flutter)

    def test_combined_modules_deduplicate_shared_tests(self):
        plan = make_plan(ROOT, ['player', 'storage'])
        self.assertEqual(plan.flutter.count('test/classroom_playback_progress_test.dart'), 1)

    def test_direct_configuration_is_explicit_and_all_includes_it(self):
        self.assertFalse(make_plan(ROOT, ['classroom']).direct)
        self.assertEqual(make_plan(ROOT, ['classroom'], direct=True).direct, list(DIRECT_TESTS))
        all_plan = make_plan(ROOT, all_checks=True)
        self.assertEqual(set(all_plan.flutter), set(flutter_files(MODULES)))
        self.assertEqual(all_plan.direct, list(DIRECT_TESTS))
        self.assertNotIn('test/preview_capture_test.dart', all_plan.flutter)

    def test_document_only_changes_do_not_require_sdk(self):
        plan = make_plan(ROOT, changed=['README.md', 'docs/TESTING.md',
                                        'docs/showcase/readme-hero-dark.svg',
                                        'docs/showcase/today-light.png'])
        self.assertTrue(plan.docs)
        self.assertFalse(plan.java or plan.node or plan.flutter or plan.analyze)
        fallback = make_plan(ROOT, changed=['docs/showcase/unexpected.txt'])
        self.assertEqual(set(fallback.modules), set(MODULES))

    def test_version_only_bump_selects_tooling_and_l4_without_l3(self):
        plan = make_plan(ROOT, changed=['AndroidManifest.xml', 'mobile/pubspec.yaml', 'CHANGELOG.md'],
                         version_only={'AndroidManifest.xml', 'mobile/pubspec.yaml'})
        self.assertEqual(plan.modules, ['docs', 'tooling'])
        self.assertFalse(plan.java or plan.node or plan.flutter or plan.analyze)
        self.assertEqual(plan.required_manual, [L4_APK])
        unverified = make_plan(ROOT, changed=['AndroidManifest.xml', 'mobile/pubspec.yaml'])
        self.assertEqual(set(unverified.modules), set(MODULES))
        self.assertEqual(set(unverified.required_manual), {L3_CHANNEL, L3_XLS, L3_MEDIA, L4_APK})

    def test_android_l3_manual_notes_are_scoped_and_fail_closed(self):
        channel = make_plan(ROOT, changed=['mobile/android/app/src/main/java/cn/bucm/campus_schedule/CampusCredentialStore.java'])
        self.assertEqual(channel.required_manual, [L3_CHANNEL])
        media = make_plan(ROOT, changed=['mobile/android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayerGroup.java'])
        self.assertEqual(media.required_manual, [L3_MEDIA])
        xls = make_plan(ROOT, changed=['mobile/android/app/src/androidTest/java/cn/bucm/campus_schedule/ReleaseParserTest.java'])
        self.assertEqual(xls.required_manual, [L3_XLS])
        shared = make_plan(ROOT, changed=['mobile/android/app/proguard-rules.pro'])
        self.assertEqual(set(shared.required_manual), {L3_CHANNEL, L3_XLS, L3_MEDIA, L4_APK})

    def test_version_only_diff_checkers_fail_closed(self):
        old_m = '<manifest xmlns:android="http://schemas.android.com/apk/res/android" android:versionCode="27" android:versionName="0.67" />'
        new_m = '<manifest xmlns:android="http://schemas.android.com/apk/res/android" android:versionCode="28" android:versionName="0.68" />'
        self.assertTrue(check._is_version_only_manifest(old_m, new_m))
        self.assertFalse(check._is_version_only_manifest(old_m, new_m.replace('/>', 'package="x" />')))
        self.assertFalse(check._is_version_only_manifest(old_m, new_m.replace('0.68', '0.68-beta')))
        old_p = 'name: campus_schedule\nversion: 0.67.0+27\ndependencies:\n  flutter:\n    sdk: flutter\n'
        new_p = 'name: campus_schedule\nversion: 0.68.0+28\ndependencies:\n  flutter:\n    sdk: flutter\n'
        self.assertTrue(check._is_version_only_pubspec(old_p, new_p))
        self.assertFalse(check._is_version_only_pubspec(old_p, new_p + '  http: ^1.0.0\n'))
        self.assertFalse(check._is_version_only_pubspec(old_p, old_p))

    def test_empty_diff_and_tooling_do_not_invoke_flutter(self):
        plan = make_plan(ROOT, changed=[])
        self.assertFalse(plan.flutter or plan.direct or plan.analyze or plan.java or plan.node)
        plan = make_plan(ROOT, ['tooling'])
        self.assertTrue(plan.tooling)
        self.assertFalse(plan.flutter or plan.analyze)

    def test_transitive_imports_cycles_and_test_helpers(self):
        graph = {'mobile/lib/model.dart': set(),
                 'mobile/lib/service.dart': {'mobile/lib/model.dart', 'mobile/lib/loop.dart'},
                 'mobile/lib/loop.dart': {'mobile/lib/service.dart'},
                 'mobile/test/helper.dart': {'mobile/lib/service.dart'},
                 'mobile/test/model_test.dart': {'mobile/test/helper.dart'},
                 'mobile/test/other_test.dart': set()}
        self.assertEqual(affected_tests(graph, ['mobile/lib/model.dart']), {'test/model_test.dart'})

    def test_changed_source_selects_consumer_and_enabled_direct_tests(self):
        for path in ['mobile/lib/platform/classroom_api_reader.dart',
                     'assets/recording-api.cjs']:
            with self.subTest(path=path):
                plan = make_plan(ROOT, changed=[path])
                self.assertEqual(plan.modules, ['classroom'] if path.startswith('assets/') else [])
                self.assertIn('test/classroom_api_reader_test.dart', plan.flutter)
                self.assertIn('test/classroom_direct_import_test.dart', plan.flutter)
                self.assertEqual(plan.direct, list(DIRECT_TESTS))

    def test_native_and_deleted_sources_have_safe_fallback(self):
        for name in ['new/unmapped.xyz', 'mobile/lib/deleted.dart',
                     'src/cn/bucm/campusprobe/NewMediaHelper.java',
                     'mobile/android/app/build.gradle.kts']:
            with self.subTest(path=name):
                plan = make_plan(ROOT, changed=[name])
                self.assertEqual(set(plan.modules), set(MODULES))
                self.assertTrue(plan.reasons)
        plan = make_plan(ROOT, changed=['mobile/android/app/build.gradle.kts'])
        self.assertTrue(plan.required_manual)

    def test_unknown_test_cannot_silently_disappear(self):
        with patch('scripts.check_plan.Path.rglob', return_value=[]):
            with self.assertRaisesRegex(ValueError, 'Update Flutter module registry'):
                validate_inventory(ROOT)

    def test_dry_run_never_executes_or_writes_reports(self):
        with patch.object(check, 'execute') as execute, patch.object(Path, 'write_text') as write:
            with redirect_stdout(StringIO()):
                self.assertEqual(check.main(['--module', 'docs', '--dry-run']), 0)
            execute.assert_not_called()
            write.assert_not_called()

    def test_failure_exit_code_and_report_prevent_false_pass(self):
        calls = []
        def fail(plan, runner, flutter):
            runner.command('synthetic-failure', ['synthetic-command'])
            calls.append('should-not-continue')
        with patch.object(check, 'execute', side_effect=fail):
            with patch.object(check.subprocess, 'run', side_effect=subprocess.CalledProcessError(7, ['synthetic-command'])):
                with patch.object(Path, 'write_text') as write:
                    with redirect_stdout(StringIO()), redirect_stderr(StringIO()):
                        self.assertEqual(check.main(['--module', 'docs']), 7)
                    import json
                    report = json.loads(write.call_args.args[0])
                    self.assertEqual(report['status'], 'failed')
                    self.assertEqual(report['steps'][0]['exitCode'], 7)
        self.assertFalse(calls)

    def test_document_checker_detects_missing_file(self):
        with synthetic_directory() as folder:
            root = Path(folder)
            (root / 'README.md').write_text('[valid](other.md) [missing](lost.md)', encoding='utf-8')
            (root / 'other.md').write_text('synthetic', encoding='utf-8')
            with patch.object(check.subprocess, 'check_output', side_effect=[b'README.md\0', b'']):
                with self.assertRaisesRegex(ValueError, 'lost.md'):
                    check.check_docs(root)

    def test_document_checker_resolves_local_and_cross_file_headings(self):
        with synthetic_directory() as folder:
            root = Path(folder)
            (root / 'README.md').write_text(
                '# CI 与构建\n[本页](#ci-与构建) [重复](docs/new.md#%E8%AF%BE-1)\n'
                '[外链](https://example.org/#unknown)\n```md\n[示例](missing.md)\n```\n',
                encoding='utf-8')
            (root / 'docs').mkdir()
            (root / 'docs/new.md').write_text(
                '## 课！\n## 课！ ##\n[返回](../README.md#ci-与构建)', encoding='utf-8')
            with patch.object(check.subprocess, 'check_output', side_effect=[b'README.md\0', b'docs/new.md\0']):
                with redirect_stdout(StringIO()) as output:
                    check.check_docs(root)
                self.assertIn('3 heading links', output.getvalue())

    def test_document_checker_reports_stale_headings_including_fenced_examples(self):
        with synthetic_directory() as folder:
            root = Path(folder)
            (root / 'README.md').write_text(
                '~~~md\n## Sample\n~~~\n[broken](#sample)\n[old](new.md#old)', encoding='utf-8')
            (root / 'new.md').write_text('## New', encoding='utf-8')
            with patch.object(check.subprocess, 'check_output', side_effect=[b'README.md\0new.md\0', b'']):
                with self.assertRaises(ValueError) as error:
                    check.check_docs(root)
                self.assertIn('README.md:4: #sample', str(error.exception))
                self.assertIn('README.md:5: new.md#old', str(error.exception))


class GitScopeTest(unittest.TestCase):
    def test_merge_base_rename_deletion_local_and_untracked(self):
        # A disposable synthetic repository; never change the real working tree.
        with synthetic_directory() as folder:
            root = Path(folder)
            def git(*args):
                return subprocess.check_output(['git', '-c', 'user.name=Synthetic',
                    '-c', 'user.email=synthetic@example.invalid', *args], cwd=root, stderr=subprocess.STDOUT)
            git('init', '-q')
            (root / 'removed.dart').write_text('synthetic', encoding='utf-8')
            (root / 'local.dart').write_text('before', encoding='utf-8')
            (root / '.gitignore').write_text('ignored.txt\n', encoding='utf-8')
            git('add', '.')
            git('commit', '-qm', 'synthetic baseline')
            base = git('rev-parse', 'HEAD').decode().strip()
            (root / 'removed.dart').rename(root / 'renamed.dart')
            git('add', '-A')
            git('commit', '-qm', 'synthetic rename')
            head = git('rev-parse', 'HEAD').decode().strip()
            original = git('branch', '--show-current').decode().strip()
            git('checkout', '-qb', 'comparison', base)
            (root / 'base-only.txt').write_text('synthetic', encoding='utf-8')
            git('add', '.')
            git('commit', '-qm', 'synthetic divergent base')
            git('checkout', '-q', original)
            self.assertEqual(git('rev-parse', 'HEAD').decode().strip(), head)
            (root / 'local.dart').write_text('after', encoding='utf-8')
            (root / 'staged.dart').write_text('synthetic', encoding='utf-8')
            git('add', 'staged.dart')
            (root / 'untracked.dart').write_text('synthetic', encoding='utf-8')
            (root / 'ignored.txt').write_text('synthetic', encoding='utf-8')
            paths, ancestor = check.changed_files(root, 'comparison')
            self.assertEqual(set(paths), {'removed.dart', 'renamed.dart', 'local.dart', 'staged.dart', 'untracked.dart'})
            self.assertEqual(ancestor, base)
            with self.assertRaises(subprocess.CalledProcessError):
                check.changed_files(root, '--not-a-real-ref')

    def test_version_only_files_checks_git_diff_against_base(self):
        with synthetic_directory() as folder:
            root = Path(folder)
            def git(*args):
                return subprocess.check_output(['git', '-c', 'user.name=Synthetic',
                    '-c', 'user.email=synthetic@example.invalid', *args], cwd=root, stderr=subprocess.STDOUT)
            git('init', '-q')
            (root / 'AndroidManifest.xml').write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android" android:versionCode="27" android:versionName="0.67" />\n',
                encoding='utf-8')
            (root / 'mobile').mkdir()
            (root / 'mobile/pubspec.yaml').write_text('name: campus_schedule\nversion: 0.67.0+27\n', encoding='utf-8')
            git('add', '.')
            git('commit', '-qm', 'base')
            base = git('rev-parse', 'HEAD').decode().strip()
            (root / 'AndroidManifest.xml').write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android" android:versionCode="28" android:versionName="0.68" />\n',
                encoding='utf-8')
            (root / 'mobile/pubspec.yaml').write_text('name: campus_schedule\nversion: 0.68.0+28\n', encoding='utf-8')
            self.assertEqual(check.version_only_files(root, base, ['AndroidManifest.xml', 'mobile/pubspec.yaml']),
                             {'AndroidManifest.xml', 'mobile/pubspec.yaml'})
            (root / 'mobile/pubspec.yaml').write_text('name: campus_schedule\nversion: 0.68.0+28\nextra: 1\n', encoding='utf-8')
            self.assertEqual(check.version_only_files(root, base, ['AndroidManifest.xml', 'mobile/pubspec.yaml']),
                             {'AndroidManifest.xml'})


if __name__ == '__main__':
    unittest.main()
