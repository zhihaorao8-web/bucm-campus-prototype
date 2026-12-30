"""CI event/SHA/selection checks without SDKs or external services."""
from dataclasses import asdict
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch
from scripts import ci_plan
from scripts.check_plan import Plan
from test_check import ROOT, synthetic_directory

A, B = 'a' * 40, 'b' * 40


class CiPlanTest(unittest.TestCase):
    def test_branch_roles_and_new_push_do_not_depend_on_before(self):
        for branch, before, mode, preview, base in [
            ('main', '0' * 40, 'full', False, None),
            ('main', B, 'main', False, B),
            ('codex/release/0.4', '0' * 40, 'full', True, None),
            ('codex/fix-import', '0' * 40, 'changed', False, 'origin/main'),
        ]:
            with self.subTest(branch=branch, before=before):
                selected = ci_plan.policy('push', {'ref': 'refs/heads/' + branch, 'before': before}, A)
                self.assertEqual((selected['mode'], selected['preview'], selected['base']), (mode, preview, base))

    def test_main_push_docs_and_showcase_only_skips_full_and_preview(self):
        selected = {'sourceSha': A, 'base': B, 'mode': 'main', 'preview': False}
        with (patch.object(ci_plan, 'head', return_value=A),
              patch.object(ci_plan, '_is_ancestor', return_value=True),
              patch.object(ci_plan, '_diff_paths', return_value=['README.md', 'docs/STATUS.md', 'docs/showcase/readme-hero-dark.svg'])):
            plan = ci_plan.materialize(ROOT, selected)
        self.assertEqual((plan['mode'], plan['preview'], plan['base']), ('changed', False, B))
        self.assertTrue(plan['checks']['docs'])
        self.assertFalse(plan['needsFlutter'] or plan['needsJava'] or plan['needsNode'])

    def test_main_push_with_code_or_non_ancestor_before_falls_back_to_full_without_preview(self):
        selected = {'sourceSha': A, 'base': B, 'mode': 'main', 'preview': False}
        for is_ancestor, paths in [(True, ['README.md', 'mobile/lib/main.dart']), (False, ['README.md']), (True, [])]:
            with (self.subTest(is_ancestor=is_ancestor, paths=paths),
                  patch.object(ci_plan, 'head', return_value=A),
                  patch.object(ci_plan, '_is_ancestor', return_value=is_ancestor),
                  patch.object(ci_plan, '_diff_paths', return_value=paths)):
                plan = ci_plan.materialize(ROOT, selected)
            self.assertEqual((plan['mode'], plan['preview'], plan['base']), ('full', False, None))
            self.assertTrue(plan['needsFlutter'])

    def test_pr_pins_head_and_base_not_merge_commit_and_never_builds(self):
        selected = ci_plan.policy('pull_request', {'pull_request': {'head': {'sha': A}, 'base': {'sha': B}}}, 'c' * 40)
        self.assertEqual(selected, {'sourceSha': A, 'base': B, 'mode': 'changed', 'preview': False})

    def test_dispatch_profiles_and_invalid_events_fail_closed(self):
        for profile in ['changed', 'full', 'preview']:
            selected = ci_plan.policy('workflow_dispatch', {'ref': 'refs/heads/codex/test', 'inputs': {'profile': profile}}, A)
            self.assertEqual(selected['preview'], profile == 'preview')
        for event, body in [('push', {'ref': 'refs/tags/v0.3'}), ('schedule', {}),
                            ('workflow_dispatch', {'ref': 'refs/heads/main', 'inputs': {'profile': 'publish'}})]:
            with self.assertRaises(ValueError):
                ci_plan.policy(event, body, A)
        with self.assertRaises(ValueError):
            ci_plan.policy('push', {'ref': 'refs/heads/main'}, '--bad')

    def test_docs_only_plan_needs_no_sdk_or_build_and_pins_base(self):
        selected = {'sourceSha': A, 'base': 'origin/main', 'mode': 'changed', 'preview': False}
        with (patch.object(ci_plan, 'head', return_value=A),
              patch.object(ci_plan.subprocess, 'check_output', return_value=B),
              patch.object(ci_plan.check, 'changed_files', return_value=(['docs/TESTING.md', 'docs/showcase/readme-hero-light.svg'], B)),
              patch.object(ci_plan.check, 'version_only_files', return_value=set())):
            plan = ci_plan.materialize(ROOT, selected)
        self.assertEqual(plan['base'], B)
        self.assertTrue(plan['checks']['docs'])
        self.assertFalse(plan['needsFlutter'] or plan['needsJava'] or plan['needsNode'])

    def test_version_only_pr_does_not_require_flutter_sdk(self):
        selected = {'sourceSha': A, 'base': B, 'mode': 'changed', 'preview': False}
        with (patch.object(ci_plan, 'head', return_value=A),
              patch.object(ci_plan.subprocess, 'check_output', return_value=B),
              patch.object(ci_plan.check, 'changed_files', return_value=(['AndroidManifest.xml', 'mobile/pubspec.yaml', 'CHANGELOG.md'], B)),
              patch.object(ci_plan.check, 'version_only_files', return_value={'AndroidManifest.xml', 'mobile/pubspec.yaml'})):
            plan = ci_plan.materialize(ROOT, selected)
        self.assertEqual(plan['checks']['modules'], ['docs', 'tooling'])
        self.assertFalse(plan['needsFlutter'] or plan['needsJava'] or plan['needsNode'])

    def test_checkout_mismatch_cannot_run_checks(self):
        with patch.object(ci_plan, 'head', return_value=B):
            with self.assertRaises(ValueError):
                ci_plan.materialize(ROOT, {'sourceSha': A})
            with self.assertRaises(ValueError):
                ci_plan.run(ROOT, {'schema': 1, 'scope': 'ci-host-selection', 'sourceSha': A})

    def test_runner_failure_keeps_exit_code_and_failed_evidence(self):
        with synthetic_directory() as folder:
            def fail(plan, runner, flutter):
                runner.command('synthetic', ['synthetic-command'])
            with patch.object(ci_plan, 'head', return_value=A), patch.object(ci_plan.check, 'execute', side_effect=fail), \
                    patch.object(ci_plan.check.subprocess, 'run', side_effect=subprocess.CalledProcessError(7, ['synthetic-command'])):
                self.assertEqual(ci_plan.run(Path(folder), {'schema': 1, 'scope': 'ci-host-selection',
                    'sourceSha': A, 'base': B, 'checks': asdict(Plan())}), 7)
            report = json.loads((Path(folder) / 'build/checks/ci-report.json').read_text())
            self.assertEqual(report['status'], 'failed')
            self.assertEqual(report['steps'][0]['exitCode'], 7)

    def test_run_uses_pinned_selection_even_after_ci_lock_normalization(self):
        with synthetic_directory() as folder:
            with patch.object(ci_plan, 'head', return_value=A), patch.object(ci_plan.check, 'execute') as execute, \
                    patch.object(ci_plan.check, 'changed_files') as rescan:
                result = ci_plan.run(Path(folder), {'schema': 1, 'scope': 'ci-host-selection',
                    'sourceSha': A, 'base': B, 'checks': asdict(Plan(docs=True))})
            self.assertEqual(result, 0)
            self.assertTrue(execute.call_args.args[0].docs)
            self.assertFalse(execute.call_args.args[0].flutter)
            rescan.assert_not_called()
            report = json.loads((Path(folder) / 'build/checks/ci-report.json').read_text())
            self.assertEqual(report['status'], 'passed')
