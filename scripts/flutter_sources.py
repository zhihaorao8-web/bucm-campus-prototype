"""Maintained inputs for Flutter preparation and host check selection."""
import re


FLUTTER_SCRIPTS = {
    'extract.js': 'adapter',
    'school-viewport.js': 'adapter',
    'export-nav.js': 'adapter',
    'coverage-check.js': 'adapter',
    'teaching-exam.js': 'adapter',
    'teaching-portal.js': 'adapter',
    'teaching-grade.js': 'adapter',
    'teaching-fitness.js': 'adapter',
    'library-seat-read.js': 'adapter',
    'library-seat-write.js': 'adapter',
    'classroom.js': 'classroom',
    'classroom-entry.js': 'classroom',
    'classroom-live.js': 'classroom',
    'recording-api-bridge.js': 'classroom',
    'recording-api.cjs': 'classroom',
}
ANDROID_SCRIPTS = {'classroom-player.js': 'player'}
SHARED_JAVA = {
    'ScheduleParser': 'adapter',
    'CourseTimes': 'adapter',
    'CourseImportPlan': 'adapter',
    'AcademicTerm': 'adapter',
    'ExportWorkbook': 'adapter',
    'SchoolExport': 'adapter',
    'ClassroomMediaTransport': 'player',
}
JAVA_DIR = 'src/cn/bucm/campusprobe'


def _compare(label, expected, actual):
    if expected != actual:
        raise ValueError(f'{label}: missing={sorted(expected - actual)}, unexpected={sorted(actual - expected)}')


def _pubspec_scripts(text):
    # The project lists each script under flutter.assets on its own line.
    in_flutter = in_assets = False
    for line in text.splitlines():
        line = line.partition('#')[0].rstrip()
        if not line:
            continue
        if not line.startswith(' '):
            in_flutter = line == 'flutter:'
            in_assets = False
        elif in_flutter and not line.startswith('   '):
            in_assets = line == '  assets:'
        elif in_assets:
            entry = re.fullmatch(r"""\s*-\s*['"]?assets/([^'"]+\.c?js)['"]?""", line)
            if entry:
                yield entry[1]


def validate_sources(root):
    """Read only maintained files, including on a clean checkout before prepare."""
    mobile = root / 'mobile'
    scripts = {p.name for p in (root / 'assets').iterdir() if p.suffix in {'.js', '.cjs'} and p.is_file()}
    if FLUTTER_SCRIPTS.keys() & ANDROID_SCRIPTS.keys():
        raise ValueError('Flutter and Android script destinations overlap')
    _compare('assets', set(FLUTTER_SCRIPTS) | set(ANDROID_SCRIPTS), scripts)
    _compare('shared Java', set(SHARED_JAVA), {p.stem for p in (root / JAVA_DIR).glob('*.java')})
    pubspec = (mobile / 'pubspec.yaml').read_text(encoding='utf-8')
    _compare('flutter.assets', set(FLUTTER_SCRIPTS), set(_pubspec_scripts(pubspec)))
    config = {name for path in (mobile / 'lib/config').glob('*.dart')
              for name in re.findall(r"""^\s*static const \w+\s*=\s*['"]assets/([^'"]+\.c?js)['"]""",
                                     path.read_text(encoding='utf-8'), re.M)}
    _compare('Dart script config', set(FLUTTER_SCRIPTS), config)
    player = mobile / 'android/app/src/main/java/cn/bucm/campus_schedule/ClassroomPlayback.java'
    native = set(re.findall(r'getAssets\(\)\.open\("([^"]+\.c?js)"\)', player.read_text(encoding='utf-8')))
    _compare('Android player assets', set(ANDROID_SCRIPTS), native)
