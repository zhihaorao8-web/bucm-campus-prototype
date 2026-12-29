"""Orchestrate P4.1 cross-process and reboot synthetic persistence checks.

Runs independent Android lifecycle stages against ONE single debug install of
cn.bucm.campus_schedule built from:
  mobile/integration_test/credential_webview_persistence_test.dart
with:
  --dart-define=P4_1_ISOLATED_EMULATOR=true

Safety and evidence rules:
- Dry-run by default: does NOT run adb, install, save, clear, or reboot unless
  --run, --allow-isolated-emulator, --device emulator-XXXX, and --expected-avd
  are ALL explicitly supplied.
- Rejects physical devices (serial must match emulator-\\d+ and ro.kernel.qemu=1).
- Requires exact match against --expected-avd and blocks Pixel_8_API_36.
- Distinguishes natural normal_close (SystemNavigator.pop() without am kill;
  allows same cached process and records natural state), explicit
  am_kill_reclaim (artificial cached-process reclaim via am kill), swipe
  (records task removal vs process survival separately without substituting
  force-stop), force_stop, and device reboot (kernel boot_id change).
- Never calls pm clear and never reinstalls between stages; verifies
  firstInstallTime and lastUpdateTime remain unchanged across every stage.
- Sanitized report records only booleans/counts (process changed, boot changed,
  same install, assertions, WebView contrast); never writes boot_id prefixes,
  AVD names, device serials, raw PIDs, credentials, cookies, or tokens.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = 'cn.bucm.campus_schedule'
ACTIVITY = f'{PACKAGE}/.MainActivity'
HARNESS_DIR = 'files/p4_1_harness'
REQUEST_FILE = f'{HARNESS_DIR}/stage_request.json'
RESULT_FILE = f'{HARNESS_DIR}/stage_result.json'
DEFAULT_FORBIDDEN_AVDS = ('Pixel_8_API_36',)
BUILD_COMMAND_HINT = (
    'flutter build apk --debug --no-pub '
    '--target=integration_test/credential_webview_persistence_test.dart '
    '--dart-define=P4_1_ISOLATED_EMULATOR=true'
)


@dataclass(frozen=True)
class StageSpec:
    stage: str
    cycle_tag: str
    # normal_close | am_kill_reclaim | swipe | force_stop | reboot
    exit_mode: str
    auto_pop: bool
    cred_version: int = 1
    take_target: str = 'library'
    description: str = ''


def build_stage_plan(only_cycle: str = 'all') -> list[StageSpec]:
    """Return the ordered same-install lifecycle stage plan."""
    preflight = [
        StageSpec(
            stage='preflight',
            cycle_tag='pre',
            exit_mode='normal_close',
            auto_pop=True,
            description='Verify empty install (hasSaved=false, no schedule file, 0 p4_1 cookies) before mutating.',
        ),
    ]
    cycles: dict[str, list[StageSpec]] = {
        'normal_close': [
            StageSpec(
                stage='cycle_write',
                cycle_tag='nc',
                exit_mode='normal_close',
                auto_pop=True,
                cred_version=1,
                description='Save READY v1 + normal/early WebView markers, then natural normal close (no am kill).',
            ),
            StageSpec(
                stage='cycle_verify_ready_and_take',
                cycle_tag='nc',
                exit_mode='normal_close',
                auto_pop=True,
                cred_version=1,
                take_target='library',
                description='Reopen after natural normal close (same PID allowed); verify READY v1 & WebView; take(library) -> PAUSED.',
            ),
            StageSpec(
                stage='cycle_verify_paused',
                cycle_tag='nc',
                exit_mode='normal_close',
                auto_pop=True,
                description='Reopen after natural normal close; verify PAUSED & cross-service lockout & stale confirm rejection.',
            ),
        ],
        'am_kill_reclaim': [
            StageSpec(
                stage='cycle_write',
                cycle_tag='ak',
                exit_mode='am_kill_reclaim',
                auto_pop=True,
                cred_version=2,
                description='Save READY v2 + normal/early WebView markers, normal close then explicit am kill reclaim.',
            ),
            StageSpec(
                stage='cycle_verify_ready_and_take',
                cycle_tag='ak',
                exit_mode='am_kill_reclaim',
                auto_pop=True,
                cred_version=2,
                take_target='classroom',
                description='Cold reopen after explicit am kill reclaim; verify READY v2 & WebView; take(classroom) -> PAUSED.',
            ),
            StageSpec(
                stage='cycle_verify_paused',
                cycle_tag='ak',
                exit_mode='am_kill_reclaim',
                auto_pop=True,
                description='Cold reopen after explicit am kill reclaim; verify PAUSED & cross-service lockout & stale confirm rejection.',
            ),
        ],
        'swipe': [
            StageSpec(
                stage='cycle_write',
                cycle_tag='sw',
                exit_mode='swipe',
                auto_pop=False,
                cred_version=3,
                description='Save READY v3 + normal/early WebView markers, then swipe away from Recents (records task vs PID state).',
            ),
            StageSpec(
                stage='cycle_verify_ready_and_take',
                cycle_tag='sw',
                exit_mode='swipe',
                auto_pop=False,
                cred_version=3,
                take_target='library',
                description='Reopen after swipe; verify READY v3 & WebView contrast; take(library) -> PAUSED, then swipe away.',
            ),
            StageSpec(
                stage='cycle_verify_paused',
                cycle_tag='sw',
                exit_mode='force_stop',
                auto_pop=False,
                description='Reopen after swipe; verify PAUSED & cross-service lockout & stale confirm rejection.',
            ),
        ],
        'force_stop': [
            StageSpec(
                stage='cycle_write',
                cycle_tag='fs',
                exit_mode='force_stop',
                auto_pop=False,
                cred_version=4,
                description='Save READY v4 + normal/early WebView markers, then am force-stop.',
            ),
            StageSpec(
                stage='cycle_verify_ready_and_take',
                cycle_tag='fs',
                exit_mode='force_stop',
                auto_pop=False,
                cred_version=4,
                take_target='classroom',
                description='Cold reopen after force-stop; verify READY v4 & WebView contrast; take(classroom) -> PAUSED.',
            ),
            StageSpec(
                stage='cycle_verify_paused',
                cycle_tag='fs',
                exit_mode='force_stop',
                auto_pop=False,
                description='Cold reopen after force-stop; verify PAUSED & cross-service lockout & stale confirm rejection.',
            ),
        ],
        'reboot': [
            StageSpec(
                stage='cycle_write',
                cycle_tag='rb',
                exit_mode='reboot',
                auto_pop=False,
                cred_version=5,
                description='Save READY v5 + normal/early WebView markers, then adb reboot (kernel boot_id change).',
            ),
            StageSpec(
                stage='cycle_verify_ready_and_take',
                cycle_tag='rb',
                exit_mode='reboot',
                auto_pop=False,
                cred_version=5,
                take_target='library',
                description='Cold reopen after reboot; verify READY v5 & WebView contrast; take(library) -> PAUSED, then adb reboot.',
            ),
            StageSpec(
                stage='cycle_verify_paused',
                cycle_tag='rb',
                exit_mode='force_stop',
                auto_pop=False,
                description='Cold reopen after reboot; verify PAUSED & cross-service lockout & stale confirm rejection.',
            ),
        ],
        'separation': [
            StageSpec(
                stage='credential_clear_separation',
                cycle_tag='sep',
                exit_mode='force_stop',
                auto_pop=False,
                cred_version=6,
                description='Verify replacement invalidates old reservation; credential-only clear preserves WebView marker.',
            ),
            StageSpec(
                stage='verify_cred_clear_and_logout',
                cycle_tag='sep',
                exit_mode='force_stop',
                auto_pop=False,
                cred_version=8,
                description='Verify credential-only clear persisted & WebView survived; save synthetic schedule + v8 then clearSession logout.',
            ),
            StageSpec(
                stage='verify_after_logout',
                cycle_tag='sep',
                exit_mode='normal_close',
                auto_pop=True,
                description='Cold reopen after logout; verify Keystore & WebView cleared and FileScheduleRepository.load reloads usable schedule.',
            ),
        ],
    }
    if only_cycle == 'all':
        ordered: list[StageSpec] = list(preflight)
        for key in ('normal_close', 'am_kill_reclaim', 'swipe', 'force_stop', 'reboot', 'separation'):
            ordered.extend(cycles[key])
        return ordered
    if only_cycle not in cycles:
        raise ValueError(f'Unknown cycle: {only_cycle}')
    return [*preflight, *cycles[only_cycle]]


def validate_emulator_serial(device: str) -> None:
    if not re.fullmatch(r'emulator-\d+', device):
        raise ValueError(
            'Refusing non-emulator target. Only emulator-XXXX is allowed.'
        )


def validate_expected_avd(
    actual_avd: str,
    expected_avd: str,
    forbidden: tuple[str, ...] = DEFAULT_FORBIDDEN_AVDS,
) -> None:
    expected = expected_avd.strip()
    actual = actual_avd.strip()
    if not expected:
        raise ValueError('--expected-avd must be explicitly provided and non-empty.')
    if not actual:
        raise ValueError('Could not determine emulator AVD name; refusing to proceed.')
    for blocked in forbidden:
        if expected.lower() == blocked.lower() or actual.lower() == blocked.lower():
            raise ValueError('Refusing forbidden AVD reserved for observation.')
    if actual != expected:
        raise ValueError('Connected emulator AVD does not strictly match --expected-avd.')


def parse_dumpsys_package(text: str) -> dict[str, object]:
    """Extract install timestamps, version and debuggable flag from dumpsys package."""
    def match_one(pattern: str) -> str | None:
        m = re.search(pattern, text)
        return m.group(1).strip() if m else None

    first_install = match_one(r'firstInstallTime=([^\r\n]+)')
    last_update = match_one(r'lastUpdateTime=([^\r\n]+)')
    version_code = match_one(r'versionCode=(\d+)')
    version_name = match_one(r'versionName=([^\s\r\n]+)')
    flags_match = re.search(r'pkgFlags=\[\s*([^\]]+)\]', text) or re.search(
        r'flags=\[\s*([^\]]+)\]', text
    )
    debuggable = bool(flags_match and 'DEBUGGABLE' in flags_match.group(1))
    return {
        'firstInstallTime': first_install,
        'lastUpdateTime': last_update,
        'versionCode': int(version_code) if version_code else None,
        'versionName': version_name,
        'debuggable': debuggable,
    }


def parse_wm_size(text: str) -> tuple[int, int]:
    """Parse width x height from `wm size`, preferring Override size over Physical."""
    override = re.search(r'Override size:\s*(\d+)x(\d+)', text)
    if override:
        return int(override.group(1)), int(override.group(2))
    physical = re.search(r'Physical size:\s*(\d+)x(\d+)', text)
    if physical:
        return int(physical.group(1)), int(physical.group(2))
    raise ValueError('Unable to parse display size from wm size output.')


def parse_recents_tasks(text: str) -> list[dict[str, object]]:
    """Parse validated `dumpsys activity recents` output into structured recent tasks.

    Raises ValueError on empty or unrecognized output so command failure can
    never be misread as task removal.
    """
    if not text or 'ACTIVITY MANAGER RECENT TASKS' not in text.upper():
        raise ValueError('Invalid or empty dumpsys activity recents output.')

    header_re = re.compile(r'^\s*\*?\s*Recent\s+#(\d+):\s*Task\{([^}]*)\}')
    tasks: list[dict[str, object]] = []
    current: dict[str, object] | None = None
    body_lines: list[str] = []

    def flush() -> None:
        if current is None:
            return
        block = '\n'.join(body_lines)
        pkg = current.get('package')
        if not pkg:
            for pattern in (
                r'realActivity=([A-Za-z0-9._]+)/',
                r'cmp=([A-Za-z0-9._]+)/',
                r'affinity=\d+:([A-Za-z0-9._]+)',
            ):
                m = re.search(pattern, block)
                if m:
                    pkg = m.group(1)
                    break
        has_task_match = re.search(r'\bhasTask=(true|false)\b', block)
        activities_empty = 'Activities=[]' in block
        current['package'] = pkg or ''
        current['hasTask'] = (
            None if not has_task_match else (has_task_match.group(1) == 'true')
        )
        current['emptyShell'] = (
            current['hasTask'] is False and activities_empty
        )
        tasks.append(current)

    for line in text.splitlines():
        m = header_re.match(line)
        if m:
            flush()
            summary = m.group(2)
            task_id_match = re.search(r'#(\d+)', summary)
            type_match = re.search(r'\btype=(\w+)', summary)
            aff_match = re.search(r'\bA=\d+:([A-Za-z0-9._]+)', summary)
            current = {
                'recentIndex': int(m.group(1)),
                'taskId': int(task_id_match.group(1)) if task_id_match else None,
                'taskType': type_match.group(1) if type_match else '',
                'package': aff_match.group(1) if aff_match else '',
            }
            body_lines = []
        elif current is not None:
            body_lines.append(line)
    flush()
    return tasks


def target_recents_summary(
    tasks: list[dict[str, object]],
    package: str = PACKAGE,
) -> dict[str, object]:
    """Summarize active target tasks and whether target is the top non-home recent."""
    non_home = [t for t in tasks if t.get('taskType') != 'home' and not t.get('emptyShell')]
    target_tasks = [t for t in tasks if t.get('package') == package and not t.get('emptyShell')]
    target_ids = {t['taskId'] for t in target_tasks if isinstance(t.get('taskId'), int)}
    top_non_home_is_target = bool(non_home and non_home[0].get('package') == package)
    return {
        'present': bool(target_tasks),
        'taskIds': target_ids,
        'topNonHomeIsTarget': top_non_home_is_target,
    }


def compare_recents_task_removal(
    before_tasks: list[dict[str, object]],
    after_tasks: list[dict[str, object]],
    package: str = PACKAGE,
) -> bool:
    """Confirm target task existed before swipe and is absent afterward."""
    before = target_recents_summary(before_tasks, package=package)
    after = target_recents_summary(after_tasks, package=package)
    if not before['present']:
        return False
    if after['present']:
        return False
    if before['taskIds'] and (before['taskIds'] & after['taskIds']):
        return False
    return True


def parse_resumed_component(activities_text: str) -> str | None:
    """Extract top/resumed Activity component `<pkg>/<cls>` from dumpsys activity activities."""
    for pattern in (
        r'topResumedActivity=ActivityRecord\{[^}]*\s([A-Za-z0-9._]+/[^\s}]+)',
        r'mResumedActivity:\s*ActivityRecord\{[^}]*\s([A-Za-z0-9._]+/[^\s}]+)',
        r'ResumedActivity:\s*ActivityRecord\{[^}]*\s([A-Za-z0-9._]+/[^\s}]+)',
    ):
        m = re.search(pattern, activities_text)
        if m:
            return m.group(1)
    return None


def is_target_foreground(activities_text: str, package: str = PACKAGE) -> bool:
    comp = parse_resumed_component(activities_text)
    return bool(comp and comp.startswith(f'{package}/'))


def is_launcher_or_recents_resumed(activities_text: str, package: str = PACKAGE) -> bool:
    comp = parse_resumed_component(activities_text)
    if not comp or comp.startswith(f'{package}/'):
        return False
    lower = comp.lower()
    return any(token in lower for token in ('launcher', 'recents', 'quickstep', 'systemui'))


def parse_overview_state(
    activities_text: str,
    top_text: str,
    package: str = PACKAGE,
) -> dict[str, object]:
    """Verify Overview/Recents UI is genuinely visible (distinct from Launcher Home)."""
    launcher_resumed = is_launcher_or_recents_resumed(activities_text, package=package)
    comp = parse_resumed_component(activities_text) or ''
    dedicated_recents_activity = 'recents' in comp.lower() or 'overview' in comp.lower()
    visible_recents_view = bool(
        re.search(
            r'(?:RecentsView|FallbackRecentsView|LauncherRecentsView)\{[^}]*\sV[A-Z.]{5,}',
            top_text,
        )
    )
    visible_task_view = bool(
        re.search(
            r'(?:GroupedTaskView|TaskView|TaskThumbnailView)\{[^}]*\sV[A-Z.]{5,}',
            top_text,
        )
    )
    overview_state_marker = bool(
        re.search(r'\b(?:m?State|currentState)\s*=\s*Overview\b', top_text, re.IGNORECASE)
    )
    overview_ready = launcher_resumed and (
        dedicated_recents_activity
        or visible_recents_view
        or visible_task_view
        or overview_state_marker
    )
    target_hint_seen = overview_ready and (
        package in top_text or '小杏er' in top_text
    )
    return {
        'launcherOrRecentsResumed': launcher_resumed,
        'visibleRecentsView': visible_recents_view,
        'visibleTaskView': visible_task_view,
        'overviewReady': overview_ready,
        'targetHintSeen': target_hint_seen,
    }


def process_boundary_scope(pid_changed: bool | None) -> str:
    if pid_changed is None:
        return 'initial'
    return 'cross_process' if pid_changed else 'same_process'


def normalize_stage_assertions(
    assertions: object,
    pid_changed: bool | None,
) -> dict[str, object]:
    """Prevent same-process reopen stages from being labeled as cross-process."""
    if not isinstance(assertions, dict):
        return {}
    normalized: dict[str, object] = {}
    for key, value in assertions.items():
        name = str(key)
        if pid_changed is False and 'CrossProcess' in name:
            name = name.replace('CrossProcess', 'SameProcessReopen')
        normalized[name] = value
    return normalized


def build_run_as_shell_command(inner_cmd: str) -> str:
    """Build a single shell-safe remote command string for `adb shell`."""
    return shlex.join(['run-as', PACKAGE, 'sh', '-c', inner_cmd])


def sanitize_error_message(
    error: BaseException | str,
    *,
    device: str | None = None,
    expected_avd: str | None = None,
    actual_avd: str | None = None,
) -> str:
    """Strip target serials, AVD names, local paths, and raw payloads from errors."""
    if isinstance(error, json.JSONDecodeError):
        return 'JSONDecodeError: malformed JSON response'
    if isinstance(error, subprocess.CalledProcessError):
        return f'AdbCommandError: command failed (exit={error.returncode})'
    if isinstance(error, subprocess.TimeoutExpired):
        return 'AdbCommandError: command timed out'
    if isinstance(error, BaseException):
        text = f'{type(error).__name__}: {error}'
    else:
        text = str(error)
    text = text.splitlines()[0] if text else 'Unknown error'
    for secret in (device, expected_avd, actual_avd):
        if secret and secret.strip():
            text = re.sub(re.escape(secret.strip()), '<redacted>', text, flags=re.IGNORECASE)
    text = re.sub(r'\bemulator-\d+\b', '<emulator>', text, flags=re.IGNORECASE)
    text = re.sub(r'[A-Za-z]:\\[^\s\'"]+', '<path>', text)
    text = re.sub(r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b', '<uuid>', text, flags=re.IGNORECASE)
    if len(text) > 240:
        text = text[:237] + '...'
    return text


def validate_exit_evidence(
    spec: StageSpec,
    index: int,
    exit_evidence: dict[str, object],
) -> str | None:
    """Return a sanitized error reason if the stage's exit check failed, else None."""
    if spec.exit_mode in ('am_kill_reclaim', 'force_stop', 'reboot') and not exit_evidence.get('pidGoneAfterExit'):
        return (
            f'Exit mode "{spec.exit_mode}" after stage {index} ({spec.stage}) '
            'did not terminate process.'
        )
    if spec.exit_mode == 'swipe' and not (
        exit_evidence.get('recentsBeforeReadValid')
        and exit_evidence.get('recentsAfterReadValid')
        and exit_evidence.get('taskRemovedFromRecents')
    ):
        return (
            f'Swipe exit after stage {index} ({spec.stage}) did not remove task from Recents.'
        )
    if spec.exit_mode == 'reboot' and not exit_evidence.get('bootIdChanged'):
        return (
            f'Reboot exit after stage {index} ({spec.stage}) did not change kernel boot_id.'
        )
    return None


def requires_pid_change_after_exit(previous_exit_mode: str | None) -> bool:
    """Only hard-kill / explicit-reclaim / reboot exits require a new OS PID."""
    return previous_exit_mode in ('am_kill_reclaim', 'force_stop', 'reboot')


def summarize_webview_contrast(stage_records: list[dict[str, object]]) -> dict[str, dict[str, object]]:
    """Aggregate normal vs early-exit WebView persistence observations by cycle tag."""
    summary: dict[str, dict[str, object]] = {}
    for rec in stage_records:
        tag = str(rec.get('cycleTag') or '')
        contrast = rec.get('webViewContrast')
        if not tag or not isinstance(contrast, dict) or not contrast:
            continue
        bucket = summary.setdefault(tag, {})
        bucket.update(contrast)
        if rec.get('stage') == 'cycle_verify_ready_and_take':
            bucket['processBoundaryScope'] = rec.get('processBoundaryScope')
            bucket['pidChangedFromPrevious'] = rec.get('pidChangedFromPrevious')
            bucket['bootChangedSincePrevious'] = rec.get('bootChangedSincePrevious')
    return summary


def find_adb(explicit_adb: str | None) -> Path:
    if explicit_adb:
        path = Path(explicit_adb)
        if not path.is_file():
            raise SystemExit(f'adb executable not found: {path}')
        return path
    sdk = os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME')
    if sdk:
        candidate = Path(sdk) / 'platform-tools' / ('adb.exe' if os.name == 'nt' else 'adb')
        if candidate.is_file():
            return candidate
    raise SystemExit('Set ANDROID_SDK_ROOT or pass --adb PATH to local Android platform-tools.')


class TargetVerificationError(RuntimeError):
    """Raised when targeted emulator AVD/qemu/offline/install checks fail."""


class AdbCommandError(RuntimeError):
    """Sanitized adb execution error that never exposes serials, paths, or raw output."""


class AdbClient:
    def __init__(self, adb: Path, device: str) -> None:
        self.adb = str(adb)
        self.device = device

    def run(
        self,
        *args: str,
        input_bytes: bytes | None = None,
        check: bool = True,
        timeout: int = 30,
    ) -> subprocess.CompletedProcess[bytes]:
        cmd = [self.adb, '-s', self.device, *args]
        verb = args[0] if args else 'unknown'
        try:
            return subprocess.run(
                cmd,
                input=input_bytes,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=check,
                timeout=timeout,
            )
        except subprocess.CalledProcessError as error:
            raise AdbCommandError(f'adb {verb} failed (exit={error.returncode})') from None
        except subprocess.TimeoutExpired:
            raise AdbCommandError(f'adb {verb} timed out ({timeout}s)') from None
        except OSError as error:
            raise AdbCommandError(f'adb {verb} transport error ({type(error).__name__})') from None

    def shell(
        self,
        *args: str,
        input_bytes: bytes | None = None,
        check: bool = True,
        timeout: int = 30,
    ) -> str:
        # Quote as a single remote command so adb's space-join cannot split args.
        remote_cmd = shlex.join(args)
        proc = self.run('shell', remote_cmd, input_bytes=input_bytes, check=check, timeout=timeout)
        return proc.stdout.decode('utf-8', errors='replace').strip()

    def get_state(self, timeout: int = 15) -> str:
        proc = self.run('get-state', check=False, timeout=timeout)
        if proc.returncode != 0:
            return ''
        return proc.stdout.decode('utf-8', errors='replace').strip()

    def verify_target_identity(
        self,
        expected_avd: str,
        forbidden: tuple[str, ...] = DEFAULT_FORBIDDEN_AVDS,
    ) -> None:
        """Verify targeted emulator in strict order: get-state -> emu avd name -> qemu."""
        if self.get_state(timeout=15) != 'device':
            raise TargetVerificationError('Specified emulator is not in online device state.')
        try:
            actual_avd = self.avd_name()
            validate_expected_avd(actual_avd, expected_avd, forbidden=forbidden)
        except Exception as error:
            raise TargetVerificationError(str(error)) from error
        if self.shell('getprop', 'ro.kernel.qemu') != '1':
            raise TargetVerificationError('Target did not report ro.kernel.qemu=1.')

    def pids(self) -> list[int]:
        out = self.shell('pidof', PACKAGE, check=False)
        return [int(tok) for tok in out.split() if tok.isdigit()]

    def boot_id(self) -> str:
        return self.shell('cat', '/proc/sys/kernel/random/boot_id')

    def uptime_seconds(self) -> float | None:
        out = self.shell('cat', '/proc/uptime', check=False)
        parts = out.split()
        try:
            return float(parts[0]) if parts else None
        except ValueError:
            return None

    def package_fingerprint(self) -> dict[str, object]:
        out = self.shell('dumpsys', 'package', PACKAGE)
        info = parse_dumpsys_package(out)
        if not info['firstInstallTime'] or not info['lastUpdateTime']:
            raise RuntimeError(f'Package {PACKAGE} is not installed on target emulator.')
        return info

    def avd_name(self) -> str:
        proc = self.run('emu', 'avd', 'name', check=True, timeout=15)
        lines = [line.strip() for line in proc.stdout.decode('utf-8', errors='replace').splitlines() if line.strip()]
        return lines[0] if lines else ''

    def ensure_awake_and_unlocked(self) -> None:
        self.shell('input', 'keyevent', 'KEYCODE_WAKEUP', check=False)
        self.shell('wm', 'dismiss-keyguard', check=False)

    def is_offline(self) -> bool:
        return self.shell('settings', 'get', 'global', 'airplane_mode_on', check=False) == '1'

    def enable_airplane_mode(self) -> None:
        self.shell('cmd', 'connectivity', 'airplane-mode', 'enable', check=False)
        self.shell('svc', 'wifi', 'disable', check=False)
        self.shell('svc', 'data', 'disable', check=False)
        time.sleep(1.0)
        if not self.is_offline():
            raise RuntimeError('Failed to confirm airplane_mode_on=1 on emulator.')

    def write_stage_request(self, payload: dict[str, object]) -> None:
        encoded = (json.dumps(payload, separators=(',', ':')) + '\n').encode('utf-8')
        inner_cmd = f'mkdir -p {HARNESS_DIR} && rm -f {RESULT_FILE} && cat > {REQUEST_FILE}'
        self.run('shell', build_run_as_shell_command(inner_cmd), input_bytes=encoded, check=True)

    def read_stage_result(self) -> dict[str, object] | None:
        remote_cmd = shlex.join(['run-as', PACKAGE, 'cat', RESULT_FILE])
        proc = self.run('shell', remote_cmd, check=False)
        if proc.returncode != 0:
            return None
        raw = proc.stdout.decode('utf-8', errors='replace').strip()
        if not raw:
            return None
        try:
            decoded = json.loads(raw)
        except json.JSONDecodeError as error:
            raise RuntimeError('Malformed stage_result.json payload.') from error
        if not isinstance(decoded, dict):
            raise RuntimeError('Stage result JSON was not an object.')
        return decoded

    def cleanup_harness_files(self) -> None:
        remote_cmd = shlex.join(['run-as', PACKAGE, 'rm', '-rf', HARNESS_DIR])
        self.run('shell', remote_cmd, check=False)

    def wait_for_pids_gone(self, timeout_s: float = 12.0) -> bool:
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            if not self.pids():
                return True
            time.sleep(0.3)
        return not self.pids()

    def _wait_activity_left_foreground(self, timeout_s: float = 10.0) -> bool:
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            activities = self.shell('dumpsys', 'activity', 'activities', check=False)
            resumed = [
                line for line in activities.splitlines()
                if ('mResumedActivity' in line or 'topResumedActivity' in line) and PACKAGE in line
            ]
            if not resumed:
                return True
            time.sleep(0.3)
        return False

    def exit_normal_close(self) -> dict[str, object]:
        """Natural Activity.finish() close: observe natural process state, NO am kill."""
        left_foreground = self._wait_activity_left_foreground(timeout_s=10.0)
        time.sleep(1.5)
        pid_gone_naturally = not self.pids()
        return {
            'method': 'normal_close',
            'artificialProcessKillUsed': False,
            'activityLeftForeground': left_foreground,
            'pidGoneNaturally': pid_gone_naturally,
            'processStillAliveNaturally': not pid_gone_naturally,
            'pidGoneAfterExit': pid_gone_naturally,
        }

    def exit_am_kill_reclaim(self) -> dict[str, object]:
        """Explicit artificial background process reclaim (am kill), separate from normal_close."""
        left_foreground = self._wait_activity_left_foreground(timeout_s=10.0)
        time.sleep(1.5)
        pid_gone_naturally = not self.pids()
        self.shell('input', 'keyevent', 'KEYCODE_HOME', check=False)
        self.shell('am', 'make-uid-idle', PACKAGE, check=False)
        self.shell('am', 'kill', '--user', '0', PACKAGE, check=False)
        pid_gone_after_am_kill = self.wait_for_pids_gone(timeout_s=6.0)
        if not pid_gone_after_am_kill:
            time.sleep(1.0)
            self.shell('am', 'kill', '--user', '0', PACKAGE, check=False)
            pid_gone_after_am_kill = self.wait_for_pids_gone(timeout_s=4.0)
        return {
            'method': 'am_kill_reclaim',
            'artificialProcessKillUsed': True,
            'activityLeftForeground': left_foreground,
            'pidGoneNaturallyBeforeAmKill': pid_gone_naturally,
            'pidGoneAfterAmKill': pid_gone_after_am_kill,
            'pidGoneAfterExit': pid_gone_after_am_kill,
        }

    def read_recents(self) -> list[dict[str, object]]:
        """Read and parse `dumpsys activity recents`; fail loudly on empty/error."""
        out = self.shell('dumpsys', 'activity', 'recents', check=True, timeout=15)
        return parse_recents_tasks(out)

    def _wait_for_target_foreground(self, timeout_s: float = 6.0) -> bool:
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            activities = self.shell('dumpsys', 'activity', 'activities', check=False)
            if is_target_foreground(activities, package=PACKAGE):
                return True
            time.sleep(0.25)
        return False

    def _wait_for_overview_ready(self, timeout_s: float = 6.0) -> dict[str, object]:
        deadline = time.monotonic() + timeout_s
        last_state: dict[str, object] = {
            'launcherOrRecentsResumed': False,
            'visibleRecentsView': False,
            'visibleTaskView': False,
            'overviewReady': False,
            'targetHintSeen': False,
        }
        while time.monotonic() < deadline:
            activities = self.shell('dumpsys', 'activity', 'activities', check=False)
            top = self.shell('dumpsys', 'activity', 'top', check=False)
            last_state = parse_overview_state(activities, top, package=PACKAGE)
            if last_state['overviewReady']:
                return last_state
            time.sleep(0.3)
        return last_state

    def _prepare_target_card_in_overview(
        self,
        *,
        overview_timeout_s: float = 6.0,
        settle_s: float = 0.7,
    ) -> dict[str, object]:
        """Ensure target app is top recent and Overview is open on its card without double-toggling."""
        activities = self.shell('dumpsys', 'activity', 'activities', check=False)
        top = self.shell('dumpsys', 'activity', 'top', check=False)
        overview_state = parse_overview_state(activities, top, package=PACKAGE)
        recents_now = self.read_recents()
        summary_now = target_recents_summary(recents_now, package=PACKAGE)

        foreground_confirmed = is_target_foreground(activities, package=PACKAGE)
        if overview_state['overviewReady'] and summary_now['topNonHomeIsTarget']:
            # Already in Overview focused on target card: do NOT press APP_SWITCH again.
            return {
                'foregroundConfirmed': True,
                'overviewReady': True,
                'targetCardConfirmed': True,
                'targetHintSeen': bool(overview_state['targetHintSeen']),
                'reusedOpenOverview': True,
            }

        # Bring target Activity to foreground (singleTop preserves existing process)
        # so it is guaranteed topmost Recent #0 before entering Overview once.
        if not foreground_confirmed or not summary_now['topNonHomeIsTarget']:
            self.ensure_awake_and_unlocked()
            self.shell('am', 'start', '-W', '-n', ACTIVITY, timeout=30)
            foreground_confirmed = self._wait_for_target_foreground(timeout_s=6.0)
            recents_now = self.read_recents()
            summary_now = target_recents_summary(recents_now, package=PACKAGE)

        if not foreground_confirmed or not summary_now['topNonHomeIsTarget']:
            return {
                'foregroundConfirmed': foreground_confirmed,
                'overviewReady': False,
                'targetCardConfirmed': False,
                'targetHintSeen': False,
                'reusedOpenOverview': False,
            }

        # Press APP_SWITCH once to open Overview, then poll until Overview UI is ready.
        self.shell('input', 'keyevent', 'KEYCODE_APP_SWITCH')
        overview_state = self._wait_for_overview_ready(timeout_s=overview_timeout_s)
        if overview_state['overviewReady']:
            time.sleep(settle_s)
            recents_check = self.read_recents()
            card_ok = bool(target_recents_summary(recents_check, package=PACKAGE)['topNonHomeIsTarget'])
        else:
            card_ok = False
        return {
            'foregroundConfirmed': True,
            'overviewReady': bool(overview_state['overviewReady']),
            'targetCardConfirmed': bool(overview_state['overviewReady'] and card_ok),
            'targetHintSeen': bool(overview_state['targetHintSeen']),
            'reusedOpenOverview': False,
        }

    def exit_swipe_recents(self) -> dict[str, object]:
        """Swipe target task away from Recents after confirming foreground, Overview, and card.

        Never substitutes force-stop, am kill, or task-removal commands. Requires valid
        non-empty `dumpsys activity recents` before and after to confirm task removal.
        """
        width, height = parse_wm_size(self.shell('wm', 'size'))
        cx = width // 2

        before_tasks = self.read_recents()
        before_summary = target_recents_summary(before_tasks, package=PACKAGE)
        if not before_summary['present']:
            raise RuntimeError('Target task was not present in valid recents before swipe.')

        attempts = 0
        task_removed = False
        pid_gone_after_swipe = False
        recents_after_valid = False
        foreground_confirmed = False
        overview_ready_confirmed = False
        target_card_confirmed = False
        target_hint_seen = False

        # Generous upward travel with varied durations for headless SwiftShader stability.
        swipe_profiles = (
            (0.68, 0.06, 360),
            (0.64, 0.05, 500),
            (0.72, 0.08, 280),
        )
        for y_start_ratio, y_end_ratio, duration_ms in swipe_profiles:
            prep = self._prepare_target_card_in_overview()
            foreground_confirmed = foreground_confirmed or bool(prep['foregroundConfirmed'])
            overview_ready_confirmed = overview_ready_confirmed or bool(prep['overviewReady'])
            target_card_confirmed = target_card_confirmed or bool(prep['targetCardConfirmed'])
            target_hint_seen = target_hint_seen or bool(prep['targetHintSeen'])
            if not prep['targetCardConfirmed']:
                # Refuse to blind-swipe when Overview or target card is not confirmed.
                continue

            attempts += 1
            self.shell(
                'input', 'swipe',
                str(cx), str(int(height * y_start_ratio)),
                str(cx), str(int(height * y_end_ratio)),
                str(duration_ms),
            )
            time.sleep(1.2)
            after_tasks = self.read_recents()
            recents_after_valid = True
            task_removed = compare_recents_task_removal(
                before_tasks, after_tasks, package=PACKAGE
            )
            pid_gone_after_swipe = self.wait_for_pids_gone(timeout_s=5.0)
            if task_removed:
                break

        self.shell('input', 'keyevent', 'KEYCODE_HOME', check=False)
        time.sleep(0.5)
        pid_gone_final = not self.pids()
        return {
            'method': 'swipe',
            'artificialProcessKillUsed': False,
            'foregroundConfirmedBeforeSwipe': foreground_confirmed,
            'overviewReadyConfirmed': overview_ready_confirmed,
            'targetCardConfirmedBeforeSwipe': target_card_confirmed,
            'targetHintSeenInOverview': target_hint_seen,
            'recentsBeforeReadValid': True,
            'recentsAfterReadValid': recents_after_valid,
            'swipeAttempts': attempts,
            'taskRemovedFromRecents': bool(recents_after_valid and task_removed),
            'pidGoneAfterSwipe': pid_gone_after_swipe,
            'processStillAliveAfterSwipe': not pid_gone_final,
            'taskRemovedButProcessSurvived': bool(recents_after_valid and task_removed and not pid_gone_final),
            'pidGoneAfterExit': pid_gone_final,
        }

    def exit_force_stop(self) -> dict[str, object]:
        self.shell('am', 'force-stop', PACKAGE)
        pid_gone = self.wait_for_pids_gone(timeout_s=8.0)
        return {
            'method': 'force_stop',
            'artificialProcessKillUsed': True,
            'pidGoneAfterExit': pid_gone,
        }

    def exit_reboot(
        self,
        expected_avd: str,
        forbidden: tuple[str, ...],
        baseline_pkg: dict[str, object],
        enable_airplane_mode: bool,
    ) -> dict[str, object]:
        boot_before = self.boot_id()
        uptime_before = self.uptime_seconds()
        self.run('reboot', check=True, timeout=30)

        disconnect_deadline = time.monotonic() + 45.0
        while time.monotonic() < disconnect_deadline:
            if self.get_state(timeout=10) != 'device':
                break
            try:
                validate_expected_avd(self.avd_name(), expected_avd, forbidden=forbidden)
            except Exception as error:
                raise TargetVerificationError(str(error)) from error
            current_boot = self.shell('cat', '/proc/sys/kernel/random/boot_id', check=False)
            if current_boot and current_boot != boot_before:
                break
            time.sleep(1.0)

        self.run('wait-for-device', check=True, timeout=180)

        # Immediately after reconnect: verify emu avd name FIRST, then qemu,
        # before issuing any further shell/boot/offline/package commands.
        identity_deadline = time.monotonic() + 90.0
        last_identity_error: Exception | None = None
        while time.monotonic() < identity_deadline:
            if self.get_state(timeout=10) == 'device':
                try:
                    actual_avd = self.avd_name()
                except Exception as error:
                    last_identity_error = error
                    time.sleep(1.0)
                    continue
                # Hard fail immediately if another AVD answered on this port.
                try:
                    validate_expected_avd(actual_avd, expected_avd, forbidden=forbidden)
                except ValueError as mismatch:
                    raise TargetVerificationError(str(mismatch)) from mismatch
                if self.shell('getprop', 'ro.kernel.qemu', check=False) == '1':
                    last_identity_error = None
                    break
                last_identity_error = TargetVerificationError('Target did not report ro.kernel.qemu=1 after reboot.')
            time.sleep(1.0)
        else:
            detail = (
                sanitize_error_message(last_identity_error, device=self.device, expected_avd=expected_avd)
                if last_identity_error is not None
                else 'timeout'
            )
            raise TargetVerificationError(
                f'Failed to re-verify target AVD and qemu after reboot ({detail}).'
            )

        boot_after = ''
        ready_deadline = time.monotonic() + 180.0
        while time.monotonic() < ready_deadline:
            completed = self.shell('getprop', 'sys.boot_completed', check=False)
            if completed == '1':
                candidate = self.shell('cat', '/proc/sys/kernel/random/boot_id', check=False)
                activity_svc = self.shell('service', 'check', 'activity', check=False)
                if candidate and candidate != boot_before and 'found' in activity_svc:
                    boot_after = candidate
                    break
            time.sleep(2.0)

        if not boot_after or boot_after == boot_before:
            raise RuntimeError('Device reboot did not produce a fresh kernel boot_id.')

        # Check offline mode and install metadata right after identity + boot.
        offline_after = self.is_offline()
        if not offline_after:
            if enable_airplane_mode:
                self.enable_airplane_mode()
                offline_after = self.is_offline()
            else:
                raise TargetVerificationError('Emulator exited airplane mode after reboot.')

        post_reboot_pkg = self.package_fingerprint()
        same_install = (
            post_reboot_pkg['firstInstallTime'] == baseline_pkg['firstInstallTime']
            and post_reboot_pkg['lastUpdateTime'] == baseline_pkg['lastUpdateTime']
        )
        if not same_install or not post_reboot_pkg['debuggable']:
            raise TargetVerificationError(
                'Install metadata changed or lost debuggable flag after reboot.'
            )

        self.ensure_awake_and_unlocked()
        time.sleep(1.5)
        uptime_after = self.uptime_seconds()
        return {
            'method': 'reboot',
            'artificialProcessKillUsed': False,
            'targetReverifiedAfterReconnect': True,
            'bootIdChanged': boot_after != boot_before,
            'uptimeResetObserved': (
                uptime_before is not None
                and uptime_after is not None
                and uptime_after < uptime_before
            ),
            'airplaneModePreservedAfterReboot': offline_after,
            'installTimestampsUnchangedAfterReboot': same_install,
            'pidGoneAfterExit': not self.pids(),
        }


def git_head_sha() -> str:
    try:
        return subprocess.check_output(
            ['git', 'rev-parse', 'HEAD'],
            cwd=ROOT,
            stderr=subprocess.DEVNULL,
            text=True,
        ).strip()
    except Exception:
        return 'unknown'


def run_self_test() -> None:
    """Offline static self-checks (no adb, no emulator, no Flutter/Gradle)."""
    validate_emulator_serial('emulator-5556')
    for bad in ('8560efd2', '127.0.0.1:5555', 'emulator-abc', ''):
        try:
            validate_emulator_serial(bad)
        except ValueError:
            pass
        else:
            raise AssertionError(f'Accepted non-emulator serial: {bad!r}')

    validate_expected_avd('P4_1_Empty_API_36', 'P4_1_Empty_API_36')
    for actual, expected in (
        ('Pixel_8_API_36', 'Pixel_8_API_36'),
        ('pixel_8_api_36', 'pixel_8_api_36'),
        ('P4_1_Empty_API_36', 'Other_AVD'),
        ('P4_1_Empty_API_36', ''),
        ('', 'P4_1_Empty_API_36'),
    ):
        try:
            validate_expected_avd(actual, expected)
        except ValueError:
            pass
        else:
            raise AssertionError(f'Accepted invalid AVD pair: {actual!r} vs {expected!r}')

    assert requires_pid_change_after_exit(None) is False
    assert requires_pid_change_after_exit('normal_close') is False
    assert requires_pid_change_after_exit('swipe') is False
    assert requires_pid_change_after_exit('am_kill_reclaim') is True
    assert requires_pid_change_after_exit('force_stop') is True
    assert requires_pid_change_after_exit('reboot') is True

    sample_dumpsys = (
        '  versionCode=24 minSdk=26 targetSdk=36\n'
        '  versionName=0.64\n'
        '  pkgFlags=[ DEBUGGABLE HAS_CODE ALLOW_CLEAR_USER_DATA ]\n'
        '  firstInstallTime=2026-12-29 14:00:00\n'
        '  lastUpdateTime=2026-12-29 14:00:00\n'
    )
    parsed = parse_dumpsys_package(sample_dumpsys)
    assert parsed['versionCode'] == 24
    assert parsed['versionName'] == '0.64'
    assert parsed['debuggable'] is True
    assert parsed['firstInstallTime'] == '2026-12-29 14:00:00'
    assert parsed['lastUpdateTime'] == '2026-12-29 14:00:00'

    assert parse_wm_size('Physical size: 1080x2400\n') == (1080, 2400)
    assert parse_wm_size('Physical size: 1080x2400\nOverride size: 720x1600\n') == (720, 1600)

    full_plan = build_stage_plan('all')
    assert len(full_plan) == 19
    assert full_plan[0].stage == 'preflight'
    assert full_plan[-1].stage == 'verify_after_logout'
    assert sum(1 for s in full_plan if s.exit_mode == 'normal_close') == 5
    assert sum(1 for s in full_plan if s.exit_mode == 'am_kill_reclaim') == 3
    assert sum(1 for s in full_plan if s.exit_mode == 'swipe') == 2
    assert sum(1 for s in full_plan if s.exit_mode == 'force_stop') == 7
    assert sum(1 for s in full_plan if s.exit_mode == 'reboot') == 2

    summary = summarize_webview_contrast([
        {'cycleTag': 'rb', 'stage': 'cycle_write', 'webViewContrast': {'writeEarlyLoadStopFired': False}},
        {
            'cycleTag': 'rb',
            'stage': 'cycle_verify_ready_and_take',
            'processBoundaryScope': 'cross_process',
            'pidChangedFromPrevious': True,
            'bootChangedSincePrevious': True,
            'webViewContrast': {'normalCookieSurvived': True, 'earlyCookieSurvived': False},
        },
        {
            'cycleTag': 'nc',
            'stage': 'cycle_verify_ready_and_take',
            'processBoundaryScope': 'same_process',
            'pidChangedFromPrevious': False,
            'bootChangedSincePrevious': False,
            'webViewContrast': {'normalCookieSurvived': True, 'earlyCookieSurvived': True},
        },
    ])
    assert summary['rb']['normalCookieSurvived'] is True
    assert summary['rb']['earlyCookieSurvived'] is False
    assert summary['rb']['processBoundaryScope'] == 'cross_process'
    assert summary['nc']['processBoundaryScope'] == 'same_process'

    # Same-process reopen must never be reported as cross-process.
    raw_paused = {'pausedSurvivedCrossProcess': True, 'staleConfirmRejected': True}
    nc_assertions = normalize_stage_assertions(raw_paused, pid_changed=False)
    assert 'pausedSurvivedCrossProcess' not in nc_assertions
    assert nc_assertions['pausedSurvivedSameProcessReopen'] is True
    assert nc_assertions['staleConfirmRejected'] is True
    assert process_boundary_scope(False) == 'same_process'

    fs_assertions = normalize_stage_assertions(raw_paused, pid_changed=True)
    assert fs_assertions['pausedSurvivedCrossProcess'] is True
    assert process_boundary_scope(True) == 'cross_process'
    assert process_boundary_scope(None) == 'initial'

    # Verify targeted adb ordering: get-state -> emu avd name -> qemu;
    # AVD mismatch must abort BEFORE qemu or any cleanup.
    class _FakeAdbClient(AdbClient):
        def __init__(self, avd: str, qemu: str = '1') -> None:
            super().__init__(Path('fake-adb'), 'emulator-5556')
            self.avd = avd
            self.qemu = qemu
            self.calls: list[tuple[str, ...]] = []
            self.inputs: list[bytes | None] = []

        def run(
            self,
            *args: str,
            input_bytes: bytes | None = None,
            check: bool = True,
            timeout: int = 30,
        ) -> subprocess.CompletedProcess[bytes]:
            self.calls.append(args)
            self.inputs.append(input_bytes)
            if args == ('get-state',):
                out = b'device\n'
            elif args == ('emu', 'avd', 'name'):
                out = f'{self.avd}\nOK\n'.encode('utf-8')
            elif args == ('shell', 'getprop ro.kernel.qemu'):
                out = f'{self.qemu}\n'.encode('utf-8')
            elif args[0] == 'shell' and 'cat' in args[1]:
                out = b'{"status":"passed"}\n'
            else:
                out = b''
            return subprocess.CompletedProcess(
                [self.adb, '-s', self.device, *args], 0, stdout=out, stderr=b''
            )

    ok_client = _FakeAdbClient('P4_1_Empty_API_36')
    ok_client.verify_target_identity('P4_1_Empty_API_36')
    assert ok_client.calls == [
        ('get-state',),
        ('emu', 'avd', 'name'),
        ('shell', 'getprop ro.kernel.qemu'),
    ]

    # Offline mock regression for adb shell wire reassembly (adb joins args after
    # 'shell' with spaces before Android remote /system/bin/sh parses them).
    ok_client.calls.clear()
    ok_client.inputs.clear()
    ok_client.write_stage_request({'stage': 'preflight', 'isolatedSyntheticRun': True})
    assert len(ok_client.calls) == 1
    write_call = ok_client.calls[0]
    assert write_call[0] == 'shell' and len(write_call) == 2
    wire_cmd = ' '.join(write_call[1:])
    remote_argv = shlex.split(wire_cmd)
    expected_inner = f'mkdir -p {HARNESS_DIR} && rm -f {RESULT_FILE} && cat > {REQUEST_FILE}'
    assert remote_argv == ['run-as', PACKAGE, 'sh', '-c', expected_inner]
    assert json.loads(ok_client.inputs[0].decode('utf-8'))['stage'] == 'preflight'
    # Confirm unquoted multi-arg adb shell concatenation would split inner_cmd.
    broken_wire = ' '.join(['run-as', PACKAGE, 'sh', '-c', expected_inner])
    assert shlex.split(broken_wire) != ['run-as', PACKAGE, 'sh', '-c', expected_inner]

    ok_client.calls.clear()
    res = ok_client.read_stage_result()
    assert res == {'status': 'passed'}
    assert shlex.split(' '.join(ok_client.calls[0][1:])) == ['run-as', PACKAGE, 'cat', RESULT_FILE]

    ok_client.calls.clear()
    ok_client.cleanup_harness_files()
    assert shlex.split(' '.join(ok_client.calls[0][1:])) == ['run-as', PACKAGE, 'rm', '-rf', HARNESS_DIR]

    bad_client = _FakeAdbClient('Pixel_8_API_36')
    try:
        bad_client.verify_target_identity('P4_1_Empty_API_36')
    except TargetVerificationError:
        pass
    else:
        raise AssertionError('Expected TargetVerificationError for mismatched AVD')
    # Must stop right after emu avd name; never query qemu or touch shell.
    assert bad_client.calls == [('get-state',), ('emu', 'avd', 'name')]

    # Verify reboot reconnect also checks emu avd name FIRST after wait-for-device,
    # and aborts BEFORE qemu/offline/package/cleanup on AVD mismatch.
    class _FakeRebootMismatchClient(AdbClient):
        def __init__(self) -> None:
            super().__init__(Path('fake-adb'), 'emulator-5556')
            self.calls: list[tuple[str, ...]] = []
            self._after_wait = False

        def run(
            self,
            *args: str,
            input_bytes: bytes | None = None,
            check: bool = True,
            timeout: int = 30,
        ) -> subprocess.CompletedProcess[bytes]:
            self.calls.append(args)
            if args == ('wait-for-device',):
                self._after_wait = True
                out = b''
            elif args == ('get-state',):
                out = b'device\n' if self._after_wait else b''
            elif args == ('emu', 'avd', 'name'):
                out = b'Pixel_8_API_36\nOK\n'
            elif args == ('shell', 'cat /proc/sys/kernel/random/boot_id'):
                out = b'boot-before-1\n'
            elif args == ('shell', 'cat /proc/uptime'):
                out = b'120.0 100.0\n'
            else:
                out = b''
            return subprocess.CompletedProcess(
                [self.adb, '-s', self.device, *args], 0, stdout=out, stderr=b''
            )

    reboot_bad = _FakeRebootMismatchClient()
    try:
        reboot_bad.exit_reboot(
            expected_avd='P4_1_Empty_API_36',
            forbidden=DEFAULT_FORBIDDEN_AVDS,
            baseline_pkg=parsed,
            enable_airplane_mode=False,
        )
    except TargetVerificationError:
        pass
    else:
        raise AssertionError('Expected TargetVerificationError on post-reboot AVD mismatch')
    wait_idx = reboot_bad.calls.index(('wait-for-device',))
    assert reboot_bad.calls[wait_idx + 1 :] == [('get-state',), ('emu', 'avd', 'name')]

    # Error and cleanup sanitization regression: no serial, AVD name, path, or raw response.
    leaked_cpe = subprocess.CalledProcessError(
        1,
        [r'C:\Android\platform-tools\adb.exe', '-s', 'emulator-5628', 'shell', 'raw-secret'],
        output=b'RAW_STDOUT_BODY',
        stderr=b'RAW_STDERR_BODY',
    )
    sanitized_cpe = sanitize_error_message(
        leaked_cpe, device='emulator-5628', expected_avd='P41A_Isolated_5628'
    )
    for forbidden_token in ('emulator-5628', 'adb.exe', 'RAW_STDOUT_BODY', 'RAW_STDERR_BODY', 'raw-secret'):
        assert forbidden_token not in sanitized_cpe

    leaked_text = sanitize_error_message(
        r'Failed on emulator-5628 AVD P41A_Isolated_5628 at C:\sdk\adb.exe id 12345678-1234-1234-1234-123456789abc',
        device='emulator-5628',
        expected_avd='P41A_Isolated_5628',
    )
    for forbidden_token in ('emulator-5628', 'P41A_Isolated_5628', r'C:\sdk\adb.exe', '12345678-1234-1234-1234-123456789abc'):
        assert forbidden_token not in leaked_text

    try:
        parse_wm_size('SECRET_RAW_DEVICE_OUTPUT_12345')
    except ValueError as err:
        assert 'SECRET_RAW_DEVICE_OUTPUT_12345' not in str(err)
    else:
        raise AssertionError('Expected ValueError from parse_wm_size')

    orig_subprocess_run = subprocess.run
    try:
        def _raise_cpe(*_args, **_kwargs):
            raise leaked_cpe

        subprocess.run = _raise_cpe  # type: ignore[assignment]
        err_client = AdbClient(Path(r'C:\Android\platform-tools\adb.exe'), 'emulator-5628')
        try:
            err_client.run('shell', 'id')
        except AdbCommandError as err:
            msg = str(err)
            assert 'emulator-5628' not in msg
            assert 'adb.exe' not in msg
            assert 'RAW_STDOUT_BODY' not in msg
            assert 'exit=1' in msg
        else:
            raise AssertionError('Expected AdbCommandError from wrapped CalledProcessError')
    finally:
        subprocess.run = orig_subprocess_run

    # Recents parser & swipe state-machine offline mock regressions.
    for bad_recents in ('', '   \n', 'unknown output without header'):
        try:
            parse_recents_tasks(bad_recents)
        except ValueError:
            pass
        else:
            raise AssertionError(f'Accepted invalid recents output: {bad_recents!r}')

    recents_target_top = (
        'ACTIVITY MANAGER RECENT TASKS (dumpsys activity recents)\n'
        '  * Recent #0: Task{aaa #42 type=standard A=10215:cn.bucm.campus_schedule}\n'
        '    realActivity=cn.bucm.campus_schedule/.MainActivity\n'
        '    Activities=[ActivityRecord{1 u0 cn.bucm.campus_schedule/.MainActivity t42}]\n'
        '    hasTask=true\n'
        '  * Recent #1: Task{bbb #1 type=home A=10150:com.google.android.apps.nexuslauncher}\n'
        '    hasTask=true\n'
    )
    recents_other_top = (
        'ACTIVITY MANAGER RECENT TASKS (dumpsys activity recents)\n'
        '  * Recent #0: Task{ccc #99 type=standard A=10300:com.other.app}\n'
        '    realActivity=com.other.app/.OtherActivity\n'
        '    hasTask=true\n'
        '  * Recent #1: Task{aaa #42 type=standard A=10215:cn.bucm.campus_schedule}\n'
        '    realActivity=cn.bucm.campus_schedule/.MainActivity\n'
        '    hasTask=true\n'
    )
    recents_after_removed = (
        'ACTIVITY MANAGER RECENT TASKS (dumpsys activity recents)\n'
        '  * Recent #0: Task{bbb #1 type=home A=10150:com.google.android.apps.nexuslauncher}\n'
        '    hasTask=true\n'
    )
    tasks_before = parse_recents_tasks(recents_target_top)
    tasks_after = parse_recents_tasks(recents_after_removed)
    assert target_recents_summary(tasks_before)['topNonHomeIsTarget'] is True
    assert compare_recents_task_removal(tasks_before, tasks_after) is True
    assert compare_recents_task_removal(tasks_before, tasks_before) is False
    assert target_recents_summary(parse_recents_tasks(recents_other_top))['topNonHomeIsTarget'] is False

    act_app_fg = '  topResumedActivity=ActivityRecord{1 u0 cn.bucm.campus_schedule/.MainActivity t42}\n'
    act_launcher = '  topResumedActivity=ActivityRecord{2 u0 com.google.android.apps.nexuslauncher/.NexusLauncherActivity t1}\n'
    top_home_only = '  com.android.quickstep.views.LauncherRecentsView{111 I.E...... 0,0-1080,2400}\n'
    top_overview_open = (
        '  com.android.quickstep.views.LauncherRecentsView{111 V.E...... 0,0-1080,2400}\n'
        '    com.android.quickstep.views.TaskView{222 V.E...... 162,480-918,1920} 小杏er\n'
    )
    assert parse_overview_state(act_launcher, top_home_only)['overviewReady'] is False
    ov = parse_overview_state(act_launcher, top_overview_open)
    assert ov['overviewReady'] is True and ov['targetHintSeen'] is True

    orig_sleep = time.sleep
    try:
        time.sleep = lambda _s: None  # type: ignore[assignment]

        # 1) Retry when Overview stays open must NOT press APP_SWITCH a second time.
        class _FakeSwipeRetryClient(AdbClient):
            def __init__(self) -> None:
                super().__init__(Path('fake-adb'), 'emulator-5556')
                self.shell_cmds: list[str] = []
                self.in_overview = False
                self.swipe_count = 0
                self.removed = False

            def run(
                self,
                *args: str,
                input_bytes: bytes | None = None,
                check: bool = True,
                timeout: int = 30,
            ) -> subprocess.CompletedProcess[bytes]:
                cmd = args[1] if len(args) > 1 else ''
                self.shell_cmds.append(cmd)
                if cmd == 'wm size':
                    out = b'Physical size: 1080x2400\n'
                elif cmd == 'dumpsys activity recents':
                    out = (recents_after_removed if self.removed else recents_target_top).encode('utf-8')
                elif cmd == 'dumpsys activity activities':
                    out = (act_launcher if self.in_overview else act_app_fg).encode('utf-8')
                elif cmd == 'dumpsys activity top':
                    out = (top_overview_open if self.in_overview else '').encode('utf-8')
                elif cmd == 'input keyevent KEYCODE_APP_SWITCH':
                    self.in_overview = not self.in_overview
                    out = b''
                elif cmd.startswith('input swipe '):
                    self.swipe_count += 1
                    if self.swipe_count >= 2:
                        self.removed = True
                    out = b''
                elif cmd == f'pidof {PACKAGE}':
                    out = b'' if self.removed else b'12345\n'
                else:
                    out = b''
                return subprocess.CompletedProcess(
                    [self.adb, '-s', self.device, *args], 0, stdout=out, stderr=b''
                )

        swipe_ok = _FakeSwipeRetryClient()
        swipe_ok.wait_for_pids_gone = lambda timeout_s=5.0: not swipe_ok.pids()  # type: ignore[method-assign]
        ev_ok = swipe_ok.exit_swipe_recents()
        assert ev_ok['taskRemovedFromRecents'] is True
        assert ev_ok['swipeAttempts'] == 2
        assert ev_ok['recentsBeforeReadValid'] is True
        assert ev_ok['recentsAfterReadValid'] is True
        assert swipe_ok.shell_cmds.count('input keyevent KEYCODE_APP_SWITCH') == 1
        assert not any('force-stop' in c or 'am kill' in c or 'remove' in c for c in swipe_ok.shell_cmds)

        # 2) Other app on top of Recents must NOT be swiped blindly.
        class _FakeOtherTopClient(_FakeSwipeRetryClient):
            def run(
                self,
                *args: str,
                input_bytes: bytes | None = None,
                check: bool = True,
                timeout: int = 30,
            ) -> subprocess.CompletedProcess[bytes]:
                cmd = args[1] if len(args) > 1 else ''
                if cmd == 'dumpsys activity recents':
                    return subprocess.CompletedProcess(
                        [self.adb, '-s', self.device, *args],
                        0,
                        stdout=recents_other_top.encode('utf-8'),
                        stderr=b'',
                    )
                return super().run(*args, input_bytes=input_bytes, check=check, timeout=timeout)

        other_top = _FakeOtherTopClient()
        other_top._wait_for_target_foreground = lambda timeout_s=6.0: True  # type: ignore[method-assign]
        other_top.wait_for_pids_gone = lambda timeout_s=5.0: False  # type: ignore[method-assign]
        ev_other = other_top.exit_swipe_recents()
        assert ev_other['swipeAttempts'] == 0
        assert ev_other['targetCardConfirmedBeforeSwipe'] is False
        assert ev_other['taskRemovedFromRecents'] is False

        # 3) Home screen (Overview not ready) must refuse to blind-swipe.
        class _FakeSwipeHomeOnlyClient(AdbClient):
            def __init__(self) -> None:
                super().__init__(Path('fake-adb'), 'emulator-5556')
                self.shell_cmds: list[str] = []
                self.foreground = True

            def run(
                self,
                *args: str,
                input_bytes: bytes | None = None,
                check: bool = True,
                timeout: int = 30,
            ) -> subprocess.CompletedProcess[bytes]:
                cmd = args[1] if len(args) > 1 else ''
                self.shell_cmds.append(cmd)
                if cmd == 'wm size':
                    out = b'Physical size: 1080x2400\n'
                elif cmd == 'dumpsys activity recents':
                    out = recents_target_top.encode('utf-8')
                elif cmd == 'dumpsys activity activities':
                    out = (act_app_fg if self.foreground else act_launcher).encode('utf-8')
                elif cmd == 'dumpsys activity top':
                    out = top_home_only.encode('utf-8')
                elif cmd == 'input keyevent KEYCODE_APP_SWITCH':
                    self.foreground = False
                    out = b''
                elif cmd.startswith('am start '):
                    self.foreground = True
                    out = b''
                elif cmd == f'pidof {PACKAGE}':
                    out = b'12345\n'
                else:
                    out = b''
                return subprocess.CompletedProcess(
                    [self.adb, '-s', self.device, *args], 0, stdout=out, stderr=b''
                )

        # Shorten Overview poll timeout in test by overriding helper timeout.
        home_only = _FakeSwipeHomeOnlyClient()
        orig_wait_ov = home_only._wait_for_overview_ready
        home_only._wait_for_overview_ready = lambda timeout_s=6.0: orig_wait_ov(timeout_s=0.01)  # type: ignore[method-assign]
        ev_home = home_only.exit_swipe_recents()
        assert ev_home['swipeAttempts'] == 0
        assert ev_home['overviewReadyConfirmed'] is False
        assert ev_home['taskRemovedFromRecents'] is False

        # 4) Empty recents after swipe must raise (never pass as taskRemoved=True).
        class _FakeEmptyRecentsAfterSwipeClient(_FakeSwipeRetryClient):
            def run(
                self,
                *args: str,
                input_bytes: bytes | None = None,
                check: bool = True,
                timeout: int = 30,
            ) -> subprocess.CompletedProcess[bytes]:
                cmd = args[1] if len(args) > 1 else ''
                if cmd == 'dumpsys activity recents' and self.swipe_count >= 1:
                    return subprocess.CompletedProcess(
                        [self.adb, '-s', self.device, *args], 0, stdout=b'', stderr=b''
                    )
                return super().run(*args, input_bytes=input_bytes, check=check, timeout=timeout)

        empty_after = _FakeEmptyRecentsAfterSwipeClient()
        empty_after.wait_for_pids_gone = lambda timeout_s=5.0: False  # type: ignore[method-assign]
        try:
            empty_after.exit_swipe_recents()
        except ValueError:
            pass
        else:
            raise AssertionError('Empty recents after swipe must raise ValueError')
    finally:
        time.sleep = orig_sleep

    # 5) Exit validation failure must mark stage failed (and require valid recents reads).
    swipe_spec = StageSpec(stage='cycle_write', cycle_tag='sw', exit_mode='swipe', auto_pop=False)
    assert validate_exit_evidence(swipe_spec, 8, {'taskRemovedFromRecents': True}) is not None
    assert validate_exit_evidence(
        swipe_spec,
        8,
        {'recentsBeforeReadValid': True, 'recentsAfterReadValid': True, 'taskRemovedFromRecents': False},
    ) is not None
    assert validate_exit_evidence(
        swipe_spec,
        8,
        {'recentsBeforeReadValid': True, 'recentsAfterReadValid': True, 'taskRemovedFromRecents': True},
    ) is None

    print('P4.1 runner static self-test passed (offline, 0 adb/emulator/Flutter calls).')


def execute_suite(args: argparse.Namespace) -> int:
    if not args.allow_isolated_emulator:
        raise SystemExit(
            'Refusing --run without --allow-isolated-emulator. '
            'Use a brand-new empty synthetic emulator only.'
        )
    if not args.device:
        raise SystemExit('--run requires --device emulator-XXXX.')
    if not args.expected_avd:
        raise SystemExit('--run requires --expected-avd <EXACT_AVD_NAME> to verify target AVD.')
    validate_emulator_serial(args.device)
    adb_path = find_adb(args.adb)

    forbidden = tuple(DEFAULT_FORBIDDEN_AVDS) + tuple(args.forbid_avd or ())
    client = AdbClient(adb_path, args.device)
    # Strict startup order: targeted get-state -> exact emu avd name -> qemu,
    # then offline check, then install info. Any failure exits before cleanup.
    try:
        client.verify_target_identity(args.expected_avd, forbidden=forbidden)
    except Exception as error:
        raise SystemExit(
            sanitize_error_message(error, device=args.device, expected_avd=args.expected_avd)
        ) from None

    try:
        if args.enable_airplane_mode:
            client.enable_airplane_mode()
        elif not client.is_offline():
            raise SystemExit(
                'Emulator is not in airplane mode (airplane_mode_on != 1). '
                'Enable airplane mode first or pass --enable-airplane-mode on the empty emulator.'
            )

        if args.install_once:
            if not args.apk or not Path(args.apk).is_file():
                raise SystemExit('--install-once requires --apk pointing to the pre-built debug APK.')
            client.run('install', str(Path(args.apk).resolve()), check=True, timeout=120)

        baseline_pkg = client.package_fingerprint()
        if not baseline_pkg['debuggable']:
            raise SystemExit(f'{PACKAGE} must be a debuggable build for run-as stage handoff.')
    except SystemExit:
        raise
    except Exception as error:
        raise SystemExit(
            sanitize_error_message(error, device=args.device, expected_avd=args.expected_avd)
        ) from None

    run_id = f'p4-1-{time.strftime("%Y%m%d-%H%M%S")}-{uuid.uuid4().hex[:6]}'
    marker_nonce = uuid.uuid4().hex[:10]
    plan = build_stage_plan(args.only_cycle)
    stage_records: list[dict[str, object]] = []
    previous_pid: int | None = None
    previous_boot_id: str | None = None
    previous_exit_mode: str | None = None
    failure_reason: str | None = None
    target_verified = True

    print(
        f'Starting P4.1 same-install lifecycle run={run_id} expectedAvdMatched=true '
        f'stages={len(plan)} version={baseline_pkg["versionName"]}/{baseline_pkg["versionCode"]}',
        flush=True,
    )

    try:
        for index, spec in enumerate(plan, 1):
            t0 = time.monotonic()
            current_pkg = client.package_fingerprint()
            same_install = (
                current_pkg['firstInstallTime'] == baseline_pkg['firstInstallTime']
                and current_pkg['lastUpdateTime'] == baseline_pkg['lastUpdateTime']
            )
            if not same_install:
                target_verified = False
                raise TargetVerificationError(
                    f'Install timestamp changed before stage {index} ({spec.stage}); '
                    'reinstall or pm clear detected.'
                )
            if not client.is_offline():
                if args.enable_airplane_mode:
                    client.enable_airplane_mode()
                else:
                    target_verified = False
                    raise TargetVerificationError(
                        f'Emulator exited airplane mode before stage {index} ({spec.stage}); aborting.'
                    )

            live_before_launch = bool(client.pids())
            if requires_pid_change_after_exit(previous_exit_mode) and live_before_launch:
                raise RuntimeError(
                    f'Unexpected live process before stage {index} ({spec.stage}) '
                    f'following {previous_exit_mode}.'
                )

            boot_before = client.boot_id()
            boot_changed_since_prev = (
                previous_boot_id is not None and boot_before != previous_boot_id
            )
            previous_boot_id = boot_before

            client.write_stage_request({
                'isolatedSyntheticRun': True,
                'runId': run_id,
                'stage': spec.stage,
                'cycleTag': spec.cycle_tag,
                'markerNonce': marker_nonce,
                'credVersion': spec.cred_version,
                'takeTarget': spec.take_target,
                'autoPop': spec.auto_pop,
            })
            client.ensure_awake_and_unlocked()
            client.shell('am', 'start', '-W', '-n', ACTIVITY, timeout=30)

            deadline = time.monotonic() + args.stage_timeout
            stage_result: dict[str, object] | None = None
            pid_present_during_stage = False
            while time.monotonic() < deadline:
                if client.pids():
                    pid_present_during_stage = True
                stage_result = client.read_stage_result()
                if (
                    stage_result is not None
                    and stage_result.get('runId') == run_id
                    and stage_result.get('stage') == spec.stage
                ):
                    break
                time.sleep(0.35)

            if stage_result is None:
                raise RuntimeError(
                    f'Timed out waiting for stage_result.json on stage {index} ({spec.stage}).'
                )

            dart_pid = stage_result.get('dartPid')
            pid_changed = (
                None
                if previous_pid is None
                else (isinstance(dart_pid, int) and dart_pid != previous_pid)
            )
            boundary_scope = process_boundary_scope(pid_changed)
            normalized_assertions = normalize_stage_assertions(
                stage_result.get('assertions', {}), pid_changed
            )

            if stage_result.get('status') != 'passed':
                sanitized_stage_err = sanitize_error_message(
                    str(stage_result.get('error') or 'stage failed'),
                    device=args.device,
                    expected_avd=args.expected_avd,
                )
                stage_records.append({
                    'index': index,
                    'stage': spec.stage,
                    'cycleTag': spec.cycle_tag,
                    'previousExitMode': previous_exit_mode,
                    'exitMode': spec.exit_mode,
                    'processBoundaryScope': boundary_scope,
                    'processAliveBeforeLaunch': live_before_launch,
                    'pidPresentDuringStage': pid_present_during_stage,
                    'pidChangedFromPrevious': pid_changed,
                    'bootChangedSincePrevious': boot_changed_since_prev,
                    'installTimestampsUnchanged': same_install,
                    'elapsedSeconds': round(time.monotonic() - t0, 2),
                    'status': 'failed',
                    'error': sanitized_stage_err,
                    'assertions': normalized_assertions,
                    'webViewContrast': stage_result.get('webViewContrast', {}),
                })
                raise RuntimeError(
                    f'Stage {index} ({spec.stage}/{spec.cycle_tag}) failed: {sanitized_stage_err}'
                )

            if requires_pid_change_after_exit(previous_exit_mode) and pid_changed is not True:
                pid_err = (
                    f'Stage {index} ({spec.stage}) reused prior process after {previous_exit_mode}; '
                    'expected a fresh OS process.'
                )
                stage_records.append({
                    'index': index,
                    'stage': spec.stage,
                    'cycleTag': spec.cycle_tag,
                    'previousExitMode': previous_exit_mode,
                    'exitMode': spec.exit_mode,
                    'processBoundaryScope': boundary_scope,
                    'processAliveBeforeLaunch': live_before_launch,
                    'pidPresentDuringStage': pid_present_during_stage,
                    'pidChangedFromPrevious': pid_changed,
                    'bootChangedSincePrevious': boot_changed_since_prev,
                    'installTimestampsUnchanged': same_install,
                    'elapsedSeconds': round(time.monotonic() - t0, 2),
                    'status': 'failed',
                    'stageBodyStatus': stage_result.get('status'),
                    'exitStatus': 'skipped',
                    'error': pid_err,
                    'assertions': normalized_assertions,
                    'webViewContrast': stage_result.get('webViewContrast', {}),
                })
                raise RuntimeError(pid_err)
            if isinstance(dart_pid, int):
                previous_pid = dart_pid

            exit_evidence: dict[str, object] = {'method': spec.exit_mode}
            exit_error: str | None = None
            try:
                if spec.exit_mode == 'normal_close':
                    exit_evidence = client.exit_normal_close()
                elif spec.exit_mode == 'am_kill_reclaim':
                    exit_evidence = client.exit_am_kill_reclaim()
                elif spec.exit_mode == 'swipe':
                    exit_evidence = client.exit_swipe_recents()
                elif spec.exit_mode == 'force_stop':
                    exit_evidence = client.exit_force_stop()
                elif spec.exit_mode == 'reboot':
                    target_verified = False
                    exit_evidence = client.exit_reboot(
                        expected_avd=args.expected_avd,
                        forbidden=forbidden,
                        baseline_pkg=baseline_pkg,
                        enable_airplane_mode=args.enable_airplane_mode,
                    )
                    target_verified = True
                else:
                    raise ValueError(f'Unsupported exit_mode: {spec.exit_mode}')

                exit_error = validate_exit_evidence(spec, index, exit_evidence)
            except Exception as exc:
                if isinstance(exc, TargetVerificationError):
                    target_verified = False
                exit_error = sanitize_error_message(
                    exc, device=args.device, expected_avd=args.expected_avd
                )
                stage_records.append({
                    'index': index,
                    'stage': spec.stage,
                    'cycleTag': spec.cycle_tag,
                    'previousExitMode': previous_exit_mode,
                    'exitMode': spec.exit_mode,
                    'processBoundaryScope': boundary_scope,
                    'processAliveBeforeLaunch': live_before_launch,
                    'pidPresentDuringStage': pid_present_during_stage,
                    'pidChangedFromPrevious': pid_changed,
                    'bootChangedSincePrevious': boot_changed_since_prev,
                    'bootChangedDuringStageExit': False,
                    'installTimestampsUnchanged': same_install,
                    'elapsedSeconds': round(time.monotonic() - t0, 2),
                    'status': 'failed',
                    'stageBodyStatus': stage_result.get('status'),
                    'exitStatus': 'failed',
                    'error': exit_error,
                    'assertions': normalized_assertions,
                    'webViewContrast': stage_result.get('webViewContrast', {}),
                    'exitEvidence': exit_evidence,
                })
                raise

            record = {
                'index': index,
                'stage': spec.stage,
                'cycleTag': spec.cycle_tag,
                'previousExitMode': previous_exit_mode,
                'exitMode': spec.exit_mode,
                'processBoundaryScope': boundary_scope,
                'processAliveBeforeLaunch': live_before_launch,
                'pidPresentDuringStage': pid_present_during_stage,
                'pidChangedFromPrevious': pid_changed,
                'bootChangedSincePrevious': boot_changed_since_prev,
                'bootChangedDuringStageExit': bool(exit_evidence.get('bootIdChanged', False)),
                'installTimestampsUnchanged': same_install,
                'elapsedSeconds': round(time.monotonic() - t0, 2),
                'status': 'passed' if exit_error is None else 'failed',
                'stageBodyStatus': stage_result.get('status'),
                'exitStatus': 'passed' if exit_error is None else 'failed',
                'assertions': normalized_assertions,
                'webViewContrast': stage_result.get('webViewContrast', {}),
                'exitEvidence': exit_evidence,
            }
            if exit_error is not None:
                record['error'] = exit_error
            stage_records.append(record)

            if exit_error is not None:
                raise RuntimeError(exit_error)

            previous_exit_mode = spec.exit_mode
            print(
                f'  [{index:02d}/{len(plan):02d}] {spec.stage} ({spec.cycle_tag}) '
                f'scope={boundary_scope} pidChanged={pid_changed} exit={spec.exit_mode} '
                f'pidGone={exit_evidence.get("pidGoneAfterExit")} -> OK ({record["elapsedSeconds"]}s)',
                flush=True,
            )
    except Exception as error:
        if isinstance(error, TargetVerificationError):
            target_verified = False
        failure_reason = sanitize_error_message(
            error, device=args.device, expected_avd=args.expected_avd
        )
    finally:
        cleanup_status = 'skipped_keep_flag' if args.keep_harness_files else 'skipped_unverified'
        cleanup_error: str | None = None
        if not args.keep_harness_files and target_verified:
            try:
                client.verify_target_identity(args.expected_avd, forbidden=forbidden)
                final_pkg = client.package_fingerprint()
                if (
                    final_pkg['firstInstallTime'] != baseline_pkg['firstInstallTime']
                    or final_pkg['lastUpdateTime'] != baseline_pkg['lastUpdateTime']
                ):
                    target_verified = False
                    raise TargetVerificationError(
                        'Install metadata changed before cleanup; skipping cleanup.'
                    )
                client.cleanup_harness_files()
                cleanup_status = 'completed'
            except Exception as err:
                if isinstance(err, TargetVerificationError):
                    target_verified = False
                cleanup_status = 'failed'
                cleanup_error = sanitize_error_message(
                    err, device=args.device, expected_avd=args.expected_avd
                )
                if failure_reason is None:
                    failure_reason = cleanup_error
        report_dir = Path(args.report_dir) if args.report_dir else (ROOT / 'build' / 'p4_1')
        report_dir.mkdir(parents=True, exist_ok=True)
        report_path = report_dir / f'report-{run_id}.json'
        report = {
            'scope': 'synthetic-isolated-emulator-p4-1',
            'runId': run_id,
            'gitHead': git_head_sha(),
            'packageName': PACKAGE,
            'expectedAvdMatched': target_verified,
            'cleanupStatus': cleanup_status,
            'cleanupError': cleanup_error,
            'installMetadata': {
                'versionCode': baseline_pkg['versionCode'],
                'versionName': baseline_pkg['versionName'],
                'debuggable': baseline_pkg['debuggable'],
                'sameInstallAcrossAllCompletedStages': all(
                    bool(r.get('installTimestampsUnchanged')) for r in stage_records
                ),
            },
            'overallStatus': 'passed' if failure_reason is None else 'failed',
            'failureReason': failure_reason,
            'stageCount': len(stage_records),
            'plannedStageCount': len(plan),
            'webViewPersistenceMatrix': summarize_webview_contrast(stage_records),
            'stages': stage_records,
        }
        report_path.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
        if failure_reason is None:
            print(
                f'P4.1 completed all {len(stage_records)} stages; sanitized report saved to {report_path}',
                flush=True,
            )
        else:
            print(
                f'P4.1 failed ({failure_reason}); partial sanitized report saved to {report_path}',
                file=sys.stderr,
                flush=True,
            )

    return 0 if failure_reason is None else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', action='store_true', help='Execute against an explicit empty emulator (default is dry-run).')
    parser.add_argument('--allow-isolated-emulator', action='store_true', help='Required with --run to confirm target is a brand-new empty synthetic emulator.')
    parser.add_argument('--device', help='Target emulator serial (must match emulator-XXXX).')
    parser.add_argument('--expected-avd', help='Required with --run: exact AVD name expected on the target emulator (strict match; Pixel_8_API_36 blocked).')
    parser.add_argument('--adb', help='Optional explicit path to adb executable.')
    parser.add_argument('--apk', help='Path to pre-built debug APK for --install-once.')
    parser.add_argument('--install-once', action='store_true', help='Install --apk once before Stage 1 (never reinstalled between stages).')
    parser.add_argument('--enable-airplane-mode', action='store_true', help='Enable airplane mode and disable wifi/data on the empty emulator before running.')
    parser.add_argument(
        '--only-cycle',
        choices=('all', 'normal_close', 'am_kill_reclaim', 'swipe', 'force_stop', 'reboot', 'separation'),
        default='all',
    )
    parser.add_argument('--forbid-avd', action='append', help='Additional AVD names to block (Pixel_8_API_36 is always blocked).')
    parser.add_argument('--stage-timeout', type=int, default=60, help='Per-stage timeout in seconds (default: 60).')
    parser.add_argument('--report-dir', help='Optional directory for sanitized JSON report (default: build/p4_1).')
    parser.add_argument('--keep-harness-files', action='store_true', help='Keep files/p4_1_harness inside app sandbox for debugging.')
    parser.add_argument('--self-test', action='store_true', help='Run offline parser/guard unit self-checks without adb or emulator.')
    args = parser.parse_args()

    if args.self_test:
        run_self_test()
        return 0

    if not args.run:
        plan = build_stage_plan(args.only_cycle)
        print('P4.1 dry-run plan (no adb/emulator/Flutter commands executed):')
        print(f'  1. Build once (from mobile/): {BUILD_COMMAND_HINT}')
        print('  2. Install once on brand-new offline emulator (exact --expected-avd match, NOT Pixel_8_API_36): adb -s <emulator> install build/app/outputs/flutter-apk/app-debug.apk')
        print(f'  3. Execute {len(plan)} lifecycle stages on the SAME install:')
        for idx, spec in enumerate(plan, 1):
            print(f'     [{idx:02d}] {spec.stage} (tag={spec.cycle_tag}, exit={spec.exit_mode}, autoPop={spec.auto_pop}) - {spec.description}')
        print('  Pass --run --allow-isolated-emulator --device emulator-XXXX --expected-avd <AVD_NAME> to execute.')
        return 0

    return execute_suite(args)


if __name__ == '__main__':
    raise SystemExit(main())
