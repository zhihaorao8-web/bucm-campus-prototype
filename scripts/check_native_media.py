"""Generate synthetic local HLS and optionally check the isolated Android player.

No school URLs, accounts, network server or changes to the user's app data.
FFmpeg is a development tool, never packaged in the application.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'mobile/build/app/generated/synthetic-media'


def render_rendition(ffmpeg, staging, size, rate_options, segment_prefix, filename):
    subprocess.run([
        ffmpeg, '-hide_banner', '-loglevel', 'error', '-y',
        '-f', 'lavfi', '-i', f'testsrc2=size={size}:rate=10',
        '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=22050',
        '-t', '60', '-map_metadata', '-1', '-c:v', 'libx264',
        '-profile:v', 'baseline', '-pix_fmt', 'yuv420p', '-preset', 'ultrafast',
        *rate_options, '-g', '20', '-keyint_min', '20', '-sc_threshold', '0',
        '-c:a', 'aac', '-ac', '1', '-b:a', '16k', '-af', 'volume=0.03',
        '-f', 'hls', '-hls_time', '2', '-hls_playlist_type', 'vod',
        '-hls_segment_filename', str(staging / f'{segment_prefix}-%03d.ts'),
        str(staging / filename),
    ], check=True)
    playlist = (staging / filename).read_text(encoding='utf-8')
    parts = [line for line in playlist.splitlines() if line and not line.startswith('#')]
    if ('#EXT-X-ENDLIST' not in playlist or not parts or
            any(not re.fullmatch(rf'{segment_prefix}-\d{{3}}\.ts', part) for part in parts)):
        raise SystemExit('Fixture must be a finite VOD with relative synthetic segment paths.')
    return playlist, parts


def generate(ffmpeg):
    (ROOT / 'build').mkdir(parents=True, exist_ok=True)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    if not OUTPUT.resolve().is_relative_to((ROOT / 'mobile/build').resolve()):
        raise SystemExit('Synthetic output escaped the build directory.')
    with tempfile.TemporaryDirectory(prefix='synthetic-hls-', dir=ROOT / 'build') as staging:
        staging = Path(staging)
        playlist, parts = render_rendition(ffmpeg, staging, '160x96', ['-crf', '35'], 'segment', 'index.m3u8')
        # A shorter PPT track reproduces real recordings with unequal stream lengths.
        lines = playlist.splitlines()
        end = lines.index(parts[-6]) - 1
        (staging / 'short.m3u8').write_text('\n'.join(lines[:end]) + '\n#EXT-X-ENDLIST\n', encoding='utf-8')
        live = [line for line in lines if line not in ('#EXT-X-PLAYLIST-TYPE:VOD', '#EXT-X-ENDLIST')]
        (staging / 'live-start.m3u8').write_text('\n'.join(live) + '\n', encoding='utf-8')
        (staging / 'live-end.m3u8').write_text('\n'.join(live) + '\n#EXT-X-ENDLIST\n', encoding='utf-8')
        # Only the drift tests need a common Media3 live-offset clock.
        live.insert(live.index('#EXT-X-MEDIA-SEQUENCE:0') + 1,
                    '#EXT-X-PROGRAM-DATE-TIME:2020-01-01T00:00:00.000Z')
        (staging / 'live-sync.m3u8').write_text('\n'.join(live) + '\n', encoding='utf-8')
        _, hd_parts = render_rendition(ffmpeg, staging, '960x540',
                                      ['-b:v', '1400k', '-maxrate', '1500k', '-bufsize', '2000k'],
                                      'hd-segment', 'hd.m3u8')
        if len(hd_parts) != len(parts):
            raise SystemExit('HD fixture must be a matching finite synthetic VOD.')
        (staging / 'adaptive.m3u8').write_text(
            '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=180000,RESOLUTION=160x96\nindex.m3u8\n'
            '#EXT-X-STREAM-INF:BANDWIDTH=1600000,RESOLUTION=960x540\nhd.m3u8\n',
            encoding='utf-8',
        )
        files = []
        for name in ['index.m3u8', 'short.m3u8', 'hd.m3u8', 'adaptive.m3u8',
                     'live-start.m3u8', 'live-end.m3u8', 'live-sync.m3u8', *parts, *hd_parts]:
            content = (staging / name).read_bytes()
            (OUTPUT / name).write_bytes(content)
            files.append({'file': name, 'sha256': hashlib.sha256(content).hexdigest()})
        (OUTPUT / 'fixture.json').write_text(json.dumps({
            'schema': 1, 'synthetic': True, 'seconds': 60, 'files': files,
            'recipe': 'lavfi testsrc2 160x96 and 960x540 at 10fps, 440Hz sine, H264 baseline/AAC HLS VOD',
        }, indent=2) + '\n', encoding='utf-8')
    print(f'Generated and hashed {len(files)} synthetic HLS assets; no school content.', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ffmpeg', default=shutil.which('ffmpeg'))
    parser.add_argument('--device', help='Run isolated instrumentation on the only attached emulator.')
    parser.add_argument('--offline', action='store_true', help='Resolve Gradle dependencies from the local cache.')
    args = parser.parse_args()
    if not args.ffmpeg or not Path(args.ffmpeg).is_file():
        parser.error('Provide --ffmpeg with a local FFmpeg executable (or add it to PATH).')
    generate(str(Path(args.ffmpeg).resolve()))
    if not args.device:
        return
    if not re.fullmatch(r'emulator-\d+', args.device):
        parser.error('This local check accepts an emulator, not a physical device.')
    sdk = os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME')
    adb = Path(sdk) / 'platform-tools' / ('adb.exe' if os.name == 'nt' else 'adb') if sdk else None
    if adb is None or not adb.is_file():
        parser.error('Set ANDROID_SDK_ROOT to the existing Android SDK.')
    inventory = subprocess.check_output([str(adb), 'devices'], text=True)
    devices = [line.split()[0] for line in inventory.splitlines() if re.search(r'\sdevice$', line)]
    if devices != [args.device]:
        parser.error('Only the explicitly selected emulator may be online for this check.')
    qemu = subprocess.check_output([str(adb), '-s', args.device, 'shell', 'getprop', 'ro.kernel.qemu'], text=True).strip()
    if qemu != '1':
        parser.error('Selected target did not identify itself as an emulator.')
    env = os.environ.copy()
    env['ANDROID_SERIAL'] = args.device
    gradle = ROOT / 'mobile/android' / ('gradlew.bat' if os.name == 'nt' else 'gradlew')
    sources = [ROOT / 'mobile/android/app/src/main/java/cn/bucm/campus_schedule' / name
               for name in ['ClassroomPlayback.java', 'ClassroomPlayerGroup.java', 'ClassroomLiveUpdates.java',
                            'ClassroomDataSource.java']]
    sources += [ROOT / 'mobile/android/app/src/mediaTest/java/cn/bucm/campus_schedule/MediaPlaybackTest.java',
                ROOT / 'mobile/android/app/src/mediaTest/java/cn/bucm/campus_schedule/AudioListeningProbe.java',
                ROOT / 'mobile/android/app/src/mediaTest/java/cn/bucm/campus_schedule/MediaListeningProbe.java',
                ROOT / 'src/cn/bucm/campusprobe/ClassroomMediaTransport.java',
                ROOT / 'mobile/android/app/build.gradle.kts']
    fingerprints = {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources}
    summary = ROOT / 'build/native-media-summary.json'
    summary.unlink(missing_ok=True)
    started = time.time()
    # A qualified task avoids running unrelated plugins' own instrumentation.
    gradle_args = [str(gradle), ':app:connectedDebugAndroidTest', '-PcampusMediaTest=true', '--info']
    if args.offline:
        gradle_args.append('--offline')
    subprocess.run(gradle_args,
                   cwd=ROOT / 'mobile/android', env=env, check=True)
    reports = ROOT / 'mobile/build/app/outputs/androidTest-results/connected/debug'
    cases = []
    for report in reports.rglob('*.xml'):
        if report.stat().st_mtime < started - 2:
            continue
        tree = ET.parse(report)
        for case in tree.iter('testcase'):
            if case.get('classname') == 'cn.bucm.campus_schedule.MediaPlaybackTest':
                if case.find('failure') is not None or case.find('error') is not None or case.find('skipped') is not None:
                    raise SystemExit('Native media case did not pass; inspect the fresh JUnit report.')
                cases.append(case.get('name'))
    expected = {'decodePauseUnifiedSeekSpeedAndAudio', 'layoutKeepsPositionAndReleasesDroppedDecoders',
                'unequalStreamDurationSurvivesLayoutAndReopen', 'missingLocalAssetReportsErrorAndStops',
                'onlyClockDecodesAudioAndFallbackRestoresIt', 'transientFocusStopsBothViewsAndExplicitPausePreventsResume',
                'decodedVideoTracksFollowMainAndSmallRoles', 'liveStartsNearDefaultPositionAndEndsWhenPlaylistCloses',
                'livePromotesSmallOnMainFailureAndRejectsStaleLayout', 'liveContinuesWhenOnlySmallEnds',
                'liveRetriesOnlyFailedFeedOncePerRole', 'livePermissionFailureStopsBothFeeds',
                'liveSlowTeacherDoesNotBlockMainAndReclaimsAudio',
                'liveWaitIgnoresMovingPositionAndReleasesOnClose',
                'liveSyncGuardsWindowAndBacksOffUntilReset',
                'liveSyncCorrectsOnlyFollowerAfterLayoutChange'}
    if set(cases) != expected or len(cases) != len(expected):
        raise SystemExit(f'Fresh JUnit reports did not include all {len(expected)} native media checks.')
    if fingerprints != {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources}:
        raise SystemExit('Native sources changed during the check; rerun against a stable tree.')
    summary.write_text(json.dumps({
        'passed': sorted(cases), 'target': 'cn.bucm.campus_schedule.mediatest',
        'seconds': round(time.time() - started, 2), 'nativeSources': fingerprints,
        'fixtureSHA256': hashlib.sha256((OUTPUT / 'fixture.json').read_bytes()).hexdigest(),
    }, indent=2) + '\n', encoding='utf-8')
    print(f'Verified all {len(expected)} fresh native synthetic media checks; summary saved under build/.', flush=True)


if __name__ == '__main__':
    main()
