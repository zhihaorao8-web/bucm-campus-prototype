"""Pure check selection: no SDK, downloads, devices or subprocess execution."""
from dataclasses import dataclass, field
from graphlib import CycleError, TopologicalSorter
from pathlib import Path
import posixpath
import re

from scripts.flutter_sources import ANDROID_SCRIPTS, FLUTTER_SCRIPTS, JAVA_DIR, SHARED_JAVA, validate_sources

MODULES = ('docs', 'schedule', 'storage', 'classroom', 'player', 'ui', 'adapter', 'tooling', 'update')
FLUTTER_TESTS = {
    'update': ('update_manifest', 'app_update_controller', 'update_download', 'update_install'),
    'adapter': ('schedule', 'classroom_policy', 'library_seat_navigation', 'library_seat_queries',
                'library_seat_reuse',
                'campus_login_contract', 'campus_login_native', 'campus_login_save_queue',
                'teaching_exam_session', 'teaching_grade_session',
                'teaching_fitness_session', 'restricted_webview'),
    'schedule': ('schedule', 'schedule_import', 'schedule_difference', 'schedule_freshness', 'schedule_search',
                 'today_focus', 'week_grid', 'week_stack', 'weekday_tabs', 'course_colors'),
    'storage': ('atomic_file', 'schedule_recovery', 'classroom_library',
                'classroom_playback_progress', 'appearance',
                'pinned_dock_preference'),
    'classroom': ('classroom_model', 'classroom_matching', 'classroom_name_merge',
                  'classroom_import_collection', 'classroom_import_progress', 'classroom_coordinator',
                  'classroom_api_reader', 'classroom_direct_import', 'classroom_page',
                  'classroom_connection', 'classroom_recovery_page', 'classroom_read_progress',
                  'classroom_access', 'classroom_policy', 'classroom_session_cache',
                  'classroom_timeline', 'classroom_recording_skeleton',
                  'classroom_live', 'classroom_live_panel', 'classroom_live_entry',
                  'recording_badge',
                  'test_diagnostics'),
    'player': ('classroom_preparation', 'classroom_player', 'classroom_player_route', 'classroom_controls',
               'classroom_fullscreen', 'classroom_seek_surface', 'classroom_slider_preview',
               'classroom_small_window', 'classroom_playback_progress', 'classroom_live_player'),
    'ui': ('ui', 'settings', 'app_update_ui', 'appearance', 'quiet_design', 'adaptive_top_bar',
           'app_common_components', 'app_header_layout', 'app_semantic_colors',
           'liquid_glass', 'atmosphere', 'artistic_title',
           'app_icons', 'navigation_motion', 'schedule_motion', 'course_interaction',
           'classroom_ui_polish', 'quote_service', 'library_seat_queries', 'campus_login_forms',
           'campus_login_native', 'school_loading_view', 'teaching_exam_page', 'teaching_grade_page',
           'teaching_fitness_page', 'teaching_consent_settings', 'teaching_recovery'),
}
DIRECT_TESTS = ('test/classroom_api_reader_test.dart', 'test/classroom_direct_import_test.dart')
DEBUG_FLOWS = {
    'schedule-import': {
        'host': ('adapter',), 'tests': ('schedule', 'schedule_import', 'schedule_difference', 'schedule_freshness', 'schedule_recovery'),
        'direct': False,
    },
    'classroom-import': {
        'host': ('classroom',), 'tests': ('classroom_model', 'classroom_matching', 'classroom_name_merge',
            'classroom_import_collection', 'classroom_import_progress', 'classroom_api_reader',
            'classroom_direct_import', 'classroom_coordinator'), 'direct': True,
    },
    'auth-recovery': {
        'node': ('campus-sms-test',),
        'host': ('classroom',), 'tests': ('classroom_access', 'classroom_read_progress',
            'classroom_connection', 'classroom_recovery_page', 'classroom_coordinator', 'classroom_api_reader',
            'classroom_name_merge', 'classroom_preparation', 'campus_login_contract', 'campus_login_native',
            'campus_login_save_queue', 'school_loading_view', 'teaching_consent_settings', 'teaching_recovery'),
        'direct': True,
    },
    'playback-resume': {
        'host': ('player',), 'tests': ('classroom_preparation', 'classroom_player_route',
            'classroom_playback_progress', 'classroom_controls'), 'direct': False,
    },
    'storage-recovery': {'host': ('storage',), 'tests': FLUTTER_TESTS['storage'], 'direct': False},
}
JAVA_TESTS = {
    'schedule': ('ParserTest', 'CourseTimeTest', 'TeacherTest'),
    'adapter': ('ParserTest', 'ExportTest', 'CourseTimeTest', 'TeacherTest'),
    'player': ('ClassroomMediaTest',),
}
JAVA_SOURCES = {
    'ParserTest': ('ScheduleParser',),
    'TeacherTest': ('ScheduleParser',),
    'CourseTimeTest': ('ScheduleParser', 'CourseTimes', 'CourseImportPlan', 'AcademicTerm'),
    'ExportTest': ('ScheduleParser', 'SchoolExport', 'ExportWorkbook', 'AcademicTerm'),
    'ClassroomMediaTest': ('ClassroomMediaTransport',),
}
NODE_TESTS = {
    'adapter': ('campus-sms-test', 'extract-test', 'school-viewport-test', 'export-nav-test', 'coverage-check-test', 'teaching-exam-test',
                'teaching-grade-test', 'teaching-fitness-test', 'library-seat-read-test', 'library-seat-write-test'),
    'classroom': ('classroom-test', 'recording-api-test', 'recording-api-bridge-test', 'classroom-entry-test',
                  'classroom-live-test'),
    'player': ('classroom-player-test',),
}
# These changes also require explicit Android verification; host checks cannot satisfy it.
L3_CHANNEL = 'L3: Android school method channel (integration_test/school_adapter_test.dart).'
L3_XLS = 'L3: isolated release XLS validation (connectedReleaseAndroidTest -PcampusReleaseParserTest=true).'
L3_MEDIA = 'L3: isolated synthetic media validation (scripts/check_native_media.py).'
L3_UPDATE = 'L3: verify Android update signature bridge on device before enabling checks.'
L4_APK = 'L4: review normal-package APK/build/signing requirements; this runner never builds or installs APKs.'
DEVICE_NOTES = {
    'adapter': (L3_CHANNEL, L3_XLS),
    'player': (L3_MEDIA,),
}
_ANDROID_APP_JAVA = 'mobile/android/app/src/main/java/cn/bucm/campus_schedule/'
_ANDROID_CHANNEL_FILES = {
    _ANDROID_APP_JAVA + name for name in (
        'AppChannel.java', 'CampusCredentialStore.java', 'CampusLoginActions.java',
        'CredentialChannel.java', 'CredentialRecovery.java', 'LoginActionsChannel.java',
        'MainActivity.java', 'SchoolChannel.java', 'TeachingConsent.java',
        'WebViewPreparation.java',
    )
} | {
    'mobile/android/app/src/test/java/cn/bucm/campus_schedule/CredentialRecoveryTest.java',
    'mobile/integration_test/school_adapter_test.dart',
}
_ANDROID_MEDIA_FILES = {
    _ANDROID_APP_JAVA + name for name in (
        'ClassroomDataSource.java', 'ClassroomLiveUpdates.java',
        'ClassroomPlayback.java', 'ClassroomPlayerGroup.java',
    )
}


def is_doc_asset(path):
    """Documentation Markdown and showcase visuals that never enter Android builds."""
    return path.endswith('.md') or (
        path.startswith('docs/showcase/') and path.endswith(('.svg', '.png'))
    )


def _android_manual_notes(path):
    if path in _ANDROID_CHANNEL_FILES:
        return (L3_CHANNEL,)
    if path in _ANDROID_MEDIA_FILES or path.startswith('mobile/android/app/src/mediaTest/'):
        return (L3_MEDIA,)
    if path.startswith('mobile/android/app/src/androidTest/'):
        return (L3_XLS,)
    if path.startswith(_ANDROID_APP_JAVA + 'update/') or path == _ANDROID_APP_JAVA + 'UpdateInstaller.java':
        return (L3_UPDATE,)
    if (path.startswith(('mobile/android/', 'mobile/integration_test/'))
            or path in ('dependencies.lock.json', 'AndroidManifest.xml', 'mobile/pubspec.yaml', 'mobile/pubspec.lock')):
        return (L3_CHANNEL, L3_XLS, L3_MEDIA, L4_APK)
    return ()


def flutter_files(modules):
    return sorted({f'test/{name}_test.dart' for module in modules
                   for name in FLUTTER_TESTS.get(module, ())})


def validate_inventory(root):
    """Fail loudly when new/removed suites have not been assigned to a module."""
    assigned = set(flutter_files(MODULES)) | {'test/preview_capture_test.dart'}
    actual = {p.relative_to(root / 'mobile').as_posix()
              for p in (root / 'mobile/test').rglob('*_test.dart')}
    if assigned != actual:
        raise ValueError(f'Update Flutter module registry: unassigned={sorted(actual-assigned)}, missing={sorted(assigned-actual)}')
    for suffix, expected, helper in (
        ('.cjs', {n + '.cjs' for v in NODE_TESTS.values() for n in v}, set()),
        ('.java', {n + '.java' for n in JAVA_SOURCES}, {'ReleaseFixture.java'}),
    ):
        actual = {p.name for p in (root / 'tests').glob('*' + suffix)}
        if actual != expected | helper:
            raise ValueError(f'Update host module registry for {suffix}: {sorted(actual ^ (expected | helper))}')
    validate_sources(root)
    for module in set(SHARED_JAVA.values()):
        tested = {name for suite in JAVA_TESTS.get(module, ()) for name in JAVA_SOURCES[suite]}
        assigned = {name for name, owner in SHARED_JAVA.items() if owner == module}
        if tested != assigned:
            raise ValueError(f'Update shared Java registry for {module}: {sorted(tested ^ assigned)}')
    for name, module in (FLUTTER_SCRIPTS | ANDROID_SCRIPTS).items():
        suite = 'teaching-exam-test' if name == 'teaching-portal.js' else Path(name).stem + '-test'
        if suite not in NODE_TESTS.get(module, ()):
            raise ValueError(f'No Node test for {name} in {module}: {suite}')


# Exact direct edges at AO-3A (16635e7). Remove an exception when its
# dependency is retired. Never infer permissions from the tree being checked.
_TEST_IMPORTS = {
    'artistic_title': 'ui week_grid',
    'atmosphere': 'ui week_grid',
    'classroom_connection': 'classroom_name_merge classroom_recovery_page',
    'classroom_controls': 'classroom_player',
    'classroom_coordinator': 'classroom_name_merge',
    'classroom_direct_import': 'classroom_name_merge classroom_recovery_page',
    'classroom_fullscreen': 'classroom_controls',
    'classroom_import_collection': 'classroom_name_merge',
    'classroom_live': 'classroom_player',
    'classroom_live_entry': 'classroom_live classroom_live_player',
    'classroom_name_merge': 'classroom_recovery_page',
    'classroom_playback_progress': 'classroom_name_merge classroom_player classroom_recovery_page',
    'classroom_player_route': 'classroom_player',
    'classroom_preparation': 'classroom_player',
    'classroom_seek_surface': 'classroom_controls',
    'classroom_slider_preview': 'classroom_controls',
    'classroom_small_window': 'classroom_controls',
    'course_interaction': 'week_grid',
    'library_seat_queries': 'ui',
    'navigation_motion': 'ui week_grid',
    'preview_capture': 'week_grid',
    'quiet_design': 'ui week_grid',
    'quote_service': 'week_grid',
    'schedule_motion': 'ui week_grid',
    'schedule_recovery': 'ui',
    'schedule_search': 'ui',
    'settings': 'ui',
    'week_grid': 'ui',
    'week_stack': 'ui week_grid',
    'weekday_tabs': 'ui week_grid',
}
_UI_IMPORTS = {
    'classroom/classroom_course_page': 'auth/campus_login_page',
    'library/library_seat_query_page': 'auth/campus_login_page shell/dock_pin_button',
    'schedule/import_page': 'auth/campus_login_page',
    'schedule/schedule_search_page': 'shell/school_clock',
    'settings/appearance_page': 'shell/glass_navigation',
    'shell/app_shell': ('auth/campus_login_page classroom/classroom_import_page library/library_seat_query_page '
                        'schedule/course_widgets schedule/import_page schedule/schedule_search_page '
                        'settings/app_settings_page teaching/teaching_exam_page teaching/teaching_fitness_page '
                        'teaching/teaching_grade_page teaching/teaching_query_view'),
    'shell/course_routes': 'classroom/classroom_course_page schedule/course_widgets',
    'shell/more_tab_page': 'schedule/schedule_sync_card',
    'shell/schedule_tab_page': 'schedule/course_widgets schedule/week_grid schedule/week_navigation schedule/weekday_tabs',
    'shell/today_tab_page': 'schedule/today_focus schedule/today_quote_banner',
    'teaching/teaching_query_view': 'auth/campus_login_page settings/settings_scaffold shell/dock_pin_button',
}

# Consume comments and literals whole, so a code sample inside a test string
# cannot create an import. Only URIs at the start or after an if (...) count.
_COMMENT = r'//[^\n]*|/\*.*?\*/'
_DART_TOKEN = re.compile(
    _COMMENT + r'''|(?P<quote>"""|'{3}|["'])(?:\\.|(?!(?P=quote))[^\\])*(?P=quote)'''
    # A directive starts with a URI, unlike "part of", part.split() or log.export().
    + rf'''|(?P<word>\b(?:import|export|part)\b)(?=(?:\s|{_COMMENT})*r?["'])'''
    + r'|(?P<declaration>\b(?:class|enum|mixin|extension|typedef|void)\s+\w+)|[;)]', re.S)


def _directives(source):
    kind = None
    expect_uri = False
    for token in _DART_TOKEN.finditer(source):
        if token['declaration'] and not kind:
            # Directives precede declarations. Avoid scanning large test bodies.
            return
        if token['word']:
            kind = token['word']
            expect_uri = True
        elif token[0] == ';':
            kind = None
        elif token[0] == ')':
            expect_uri = True
        elif kind and expect_uri and token['quote']:
            width = len(token['quote'])
            yield kind, token[0][width:-width]
            expect_uri = False


def _dart_target(name, uri):
    if uri.startswith('package:campus_schedule/'):
        return posixpath.normpath('mobile/lib/' + uri.split('/', 1)[1])
    if ':' in uri:
        return uri
    return posixpath.normpath(posixpath.join(posixpath.dirname(name), uri))


def _check_dart_libraries(graph):
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as error:
        raise ValueError('Dart import cycle: ' + ' -> '.join(reversed(error.args[1]))) from error

    # Domain code may use pure configuration. Follow re-exports as well.
    pure = ('mobile/lib/domain/', 'mobile/lib/config/')
    pending = [name for name in graph if name.startswith(pure[0])]
    seen = set()
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        seen.add(name)
        for target in sorted(graph.get(name, ())):
            if target.startswith(pure):
                pending.append(target)
            elif (target.startswith(('mobile/', 'package:flutter/', 'package:flutter_'))
                  or target == 'dart:ui'):
                raise ValueError(f'Domain reverse dependency: {name} -> {target}')

    for name, deps in graph.items():
        for target in sorted(deps):
            if target.startswith('mobile/test/') and target.endswith('_test.dart'):
                key = name.removeprefix('mobile/test/').removesuffix('_test.dart')
                entry = target.removeprefix('mobile/test/').removesuffix('_test.dart')
                if entry not in _TEST_IMPORTS.get(key, '').split():
                    raise ValueError(f'New test entry import: {name} -> {target}. Use test/support/.')
            if (target.startswith('mobile/lib/ui/previews/')
                    and not name.startswith(('mobile/lib/ui/previews/', 'mobile/test/'))):
                raise ValueError(f'Production code must not import widget previews: {name} -> {target}')
            if name.startswith('mobile/lib/ui/') and target.startswith('mobile/lib/ui/'):
                src = name.removeprefix('mobile/lib/ui/').removesuffix('.dart')
                dst = target.removeprefix('mobile/lib/ui/').removesuffix('.dart')
                if (src.split('/')[0] != 'previews'
                        and dst.split('/')[0] not in ('common', src.split('/')[0])
                        and dst not in _UI_IMPORTS.get(src, '').split()):
                    raise ValueError(f'New cross-feature UI import: {name} -> {target}')


def dart_dependencies(root):
    """Check Dart libraries and keep part files selectable as change inputs."""
    imports, owners = {}, {}
    for folder in ('mobile/lib', 'mobile/test'):
        for path in sorted((root / folder).rglob('*.dart')):
            name = path.relative_to(root).as_posix()
            imports[name] = set()
            for kind, uri in _directives(path.read_text(encoding='utf-8')):
                target = _dart_target(name, uri)
                if kind == 'part':
                    if target in owners and owners[target] != name:
                        raise ValueError(f'Conflicting Dart part owners: {target} in {owners[target]} and {name}')
                    owners[target] = name
                else:
                    imports[name].add(target)

    # Resolve nested parts to their root library before checking import cycles.
    for member in owners:
        seen = {member}
        owner = owners[member]
        while owner in owners:
            if owner in seen:
                raise ValueError(f'Dart part cycle: {member} -> {owner}')
            seen.add(owner)
            owner = owners[owner]
        owners[member] = owner
    graph = {name: set() for name in imports if name not in owners}
    for name, deps in imports.items():
        graph[owners.get(name, name)].update(owners.get(dep, dep) for dep in deps)
    _check_dart_libraries(graph)
    # SDK and third-party URIs only participate in boundary checks.
    for deps in graph.values():
        deps.difference_update({dep for dep in deps if ':' in dep})
    # Selection walks reverse edges: changing a part affects the whole library.
    for member, owner in owners.items():
        graph[owner].add(member)
        if member in imports:
            graph[member] = set()
    return graph


def affected_tests(graph, changed):
    affected = set(changed)
    while True:
        extra = {name for name, deps in graph.items() if deps & affected}
        if extra <= affected:
            break
        affected |= extra
    return {p.removeprefix('mobile/') for p in affected
            if p.startswith('mobile/test/') and p.endswith('_test.dart')
            and not p.endswith('/preview_capture_test.dart') and p in graph}


@dataclass
class Plan:
    modules: list[str] = field(default_factory=list)
    java: list[str] = field(default_factory=list)
    node: list[str] = field(default_factory=list)
    flutter: list[str] = field(default_factory=list)
    direct: list[str] = field(default_factory=list)
    docs: bool = False
    icons: bool = False
    examples: bool = False
    tooling: bool = False
    analyze: bool = False
    reasons: list[str] = field(default_factory=list)
    required_manual: list[str] = field(default_factory=list)


def make_plan(root, modules=(), changed=None, legacy=False, direct=False, all_checks=False, version_only=()):
    validate_inventory(root)
    graph = dart_dependencies(root)
    selected = set(modules)
    reasons, manual = [], set()
    impacted = set()
    version_only = set(version_only)
    if legacy:
        selected |= {'schedule', 'adapter', 'classroom', 'player'}
    if all_checks:
        selected.update(MODULES)
    if changed is not None:
        impacted = affected_tests(graph, changed)
        for path in changed:
            if is_doc_asset(path):
                selected.add('docs')
            elif path in ('AndroidManifest.xml', 'mobile/pubspec.yaml') and path in version_only:
                selected.add('tooling')
                reasons.append(f'Version-only bump: {path}; L3 device checks follow code changes since previous release')
                manual.add(L4_APK)
            elif path in ('scripts/generate_update_manifest.py', 'scripts/SignUpdate.java',
                          'scripts/update_key.ps1',
                          'scripts/check_update_mirror.py', 'scripts/VerifyUpdate.java',
                          'tests/test_update_mirror.py',
                          'tests/test_update_manifest.py', 'tests/update/SignatureProbe.java',
                          'mobile/android/app/src/main/java/cn/bucm/campus_schedule/update/UpdateManifestVerifier.java'):
                selected.add('update')
                if path.startswith('mobile/android/'):
                    manual.add(L3_UPDATE)
            elif path.startswith(('mobile/lib/', 'mobile/test/')) and path.endswith('.dart'):
                if path in graph and (path in impacted or affected_tests(graph, {path})):
                    # Dart imports determine the tests; broad module presets are unnecessary here.
                    if path.startswith('mobile/lib/'):
                        reasons.append(f'Dart import dependents: {path}')
                    continue
                selected.update(MODULES)
                reasons.append(f'Unmapped/deleted Dart file: {path}; select all host checks')
            elif (Path(path).parent.as_posix() == JAVA_DIR and path.endswith('.java')
                  and Path(path).stem in SHARED_JAVA):
                module = SHARED_JAVA[Path(path).stem]
                selected.add(module)
                manual.update(DEVICE_NOTES[module])
            elif path.startswith('assets/') and path.endswith(('.js', '.cjs')):
                name = path.removeprefix('assets/')
                module = FLUTTER_SCRIPTS.get(name) or ANDROID_SCRIPTS.get(name)
                if module:
                    selected.add(module)
                else:
                    selected.update(MODULES)
                    reasons.append(f'Unknown JavaScript asset: {path}; select all host checks')
            else:
                selected.update(MODULES)
                reasons.append(f'Unknown/shared configuration: {path}; select all host checks')
                manual.update(_android_manual_notes(path))
        # Host adapters are outside the Dart import graph; include their consumers.
        if 'adapter' in selected:
            impacted |= affected_tests(graph, {'mobile/lib/platform/school_adapter.dart'})
        if 'classroom' in selected:
            impacted |= affected_tests(graph, {'mobile/lib/platform/classroom_api_reader.dart'})
        if 'player' in selected:
            impacted |= affected_tests(graph, {'mobile/lib/platform/classroom_player.dart'})
    flutter = set(flutter_files(selected)) | impacted
    if legacy:
        flutter.clear()
    plan = Plan(
        modules=sorted(selected),
        java=sorted({test for m in selected for test in JAVA_TESTS.get(m, ())}),
        node=sorted({test + '.cjs' for m in selected for test in NODE_TESTS.get(m, ())}),
        flutter=sorted(flutter),
        docs='docs' in selected,
        icons=legacy or bool(selected & {'ui', 'tooling'}),
        examples=legacy or bool(selected & {'schedule', 'adapter', 'tooling'}),
        tooling=bool(selected & {'tooling', 'update'}),
        analyze=not legacy and bool(flutter),
        reasons=reasons,
        required_manual=sorted(manual),
    )
    # Changed direct-related files always get the enabled configuration. Explicit
    # presets keep it opt-in, except --all, which includes both configurations.
    if not legacy and (direct or all_checks or (changed is not None and
            (set(DIRECT_TESTS) & flutter or 'classroom' in selected or 'adapter' in selected))):
        plan.direct = list(DIRECT_TESTS)
    return plan


def make_flow_plan(root, flow, direct=False):
    """Named synthetic debugging chains; same runner, no device/login actions."""
    spec = DEBUG_FLOWS[flow]
    plan = make_plan(root, modules=spec['host'], direct=direct or spec['direct'])
    plan.node = sorted(set(plan.node) | {f'{name}.cjs' for name in spec.get('node', ())})
    plan.flutter = sorted({f'test/{name}_test.dart' for name in spec['tests']})
    if not set(plan.flutter) <= set(flutter_files(MODULES)):
        raise ValueError('Update debug flow: missing/unregistered test file.')
    plan.analyze = bool(plan.flutter or plan.direct)
    plan.reasons = [f'Synthetic debug flow: {flow}; explicit scope, not a replacement for changed/release checks.']
    return plan
