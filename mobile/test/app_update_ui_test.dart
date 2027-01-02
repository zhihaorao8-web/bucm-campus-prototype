import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:campus_schedule/application/app_update_controller.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/update_config.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/update/update_manifest.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/ui/common/app_icon_controls.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/settings/app_settings_page.dart';
import 'package:campus_schedule/ui/settings/project_info_page.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';
import 'support/memory_schedule_repository.dart';
import 'support/sample_course.dart';

Future<UpdateManifest> _syntheticManifest({
  UpdateEnvironment environment = UpdateEnvironment.production,
  UpdateBuild build = UpdateBuild.release,
  int sequence = 25,
  String versionName = '0.65',
  int versionCode = 25,
  int minSdk = 26,
  int size = 70463740,
  String publishedAt = '2026-12-12T00:00:00Z',
  List<String> features = const ['新增应用内更新检查提示'],
  List<String> improvements = const ['优化更新日志阅读与大字排版'],
  List<String> fixes = const ['修复部分极端窄屏文字折行问题'],
}) {
  final payload = <String, Object>{
    'schemaVersion': 1,
    'keyId': 'synthetic-key',
    'environment': environment.name,
    'sequence': sequence,
    'packageName': UpdateConfig.packageName,
    'versionName': versionName,
    'versionCode': versionCode,
    'buildType': build.name,
    'minSdk': minSdk,
    'publishedAt': publishedAt,
    'sourceSha': 'a' * 40,
    'changelog': {
      'features': features,
      'improvements': improvements,
      'fixes': fixes,
    },
    'apk': {
      'fileName': 'campus-schedule-$versionName-android-${build.name}.apk',
      'size': size,
      'sha256': 'b' * 64,
      'signerSha256': 'c' * 64,
    },
  };
  final envelope = <String, Object>{
    'schemaVersion': 1,
    'keyId': 'synthetic-key',
    'payload': base64Encode(utf8.encode(jsonEncode(payload))),
    'signature': base64Encode(const [1, 2, 3, 4]),
  };
  final bytes = Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  return UpdateManifest.verify(
    bytes,
    check: (_, _, _) async => true,
    environment: environment,
    build: build,
  );
}

class _FakeAppUpdateController extends AppUpdateController {
  _FakeAppUpdateController(this.initial);

  final AppUpdateState initial;
  int autoChecks = 0;
  int manualChecks = 0;
  int laterCalls = 0;
  int skipCalls = 0;
  int restoreCalls = 0;
  int setAutoCalls = 0;
  int openReleaseCalls = 0;
  int openArchiveCalls = 0;
  int backgroundCalls = 0;
  int startDownloadCalls = 0;
  int pauseDownloadCalls = 0;
  int cancelDownloadCalls = 0;
  int installUpdateCalls = 0;
  int openInstallSettingsCalls = 0;
  bool? lastAutoValue;

  Future<bool> Function(_FakeAppUpdateController self, bool automatic)? onCheck;
  Future<bool> Function(_FakeAppUpdateController self)? onSkip;
  Future<bool> Function(_FakeAppUpdateController self)? onRestore;
  Future<bool> Function(_FakeAppUpdateController self, bool value)? onSetAuto;
  Future<bool> Function(_FakeAppUpdateController self)? onOpenRelease;
  Future<bool> Function(_FakeAppUpdateController self)? onOpenArchive;
  Future<void> Function(_FakeAppUpdateController self)? onStartDownload;
  void Function(_FakeAppUpdateController self)? onPauseDownload;
  Future<void> Function(_FakeAppUpdateController self)? onCancelDownload;
  Future<void> Function(_FakeAppUpdateController self)? onInstallUpdate;
  Future<void> Function(_FakeAppUpdateController self)? onOpenInstallSettings;
  void Function(_FakeAppUpdateController self)? onBackground;

  @override
  AppUpdateState build() => initial;

  void emit(AppUpdateState next) => state = next;

  @override
  Future<bool> check({required bool automatic}) async {
    if (automatic) {
      autoChecks++;
    } else {
      manualChecks++;
    }
    if (onCheck != null) return onCheck!(this, automatic);
    return false;
  }

  @override
  void later() {
    laterCalls++;
  }

  @override
  Future<bool> skip() async {
    skipCalls++;
    if (onSkip != null) return onSkip!(this);
    return true;
  }

  @override
  Future<bool> restore() async {
    restoreCalls++;
    if (onRestore != null) return onRestore!(this);
    return true;
  }

  @override
  Future<bool> setAuto(bool value) async {
    setAutoCalls++;
    lastAutoValue = value;
    if (onSetAuto != null) return onSetAuto!(this, value);
    return true;
  }

  @override
  Future<bool> openRelease() async {
    openReleaseCalls++;
    if (onOpenRelease != null) return onOpenRelease!(this);
    return true;
  }

  @override
  Future<bool> openArchive() async {
    openArchiveCalls++;
    if (onOpenArchive != null) return onOpenArchive!(this);
    return true;
  }

  @override
  void background() {
    backgroundCalls++;
    onBackground?.call(this);
  }

  @override
  Future<void> startDownload() async {
    startDownloadCalls++;
    if (onStartDownload != null) await onStartDownload!(this);
  }

  @override
  void pauseDownload() {
    pauseDownloadCalls++;
    onPauseDownload?.call(this);
  }

  @override
  Future<void> cancelDownload() async {
    cancelDownloadCalls++;
    if (onCancelDownload != null) await onCancelDownload!(this);
  }

  @override
  Future<void> installUpdate() async {
    installUpdateCalls++;
    if (onInstallUpdate != null) await onInstallUpdate!(this);
  }

  @override
  Future<void> openInstallSettings() async {
    openInstallSettingsCalls++;
    if (onOpenInstallSettings != null) await onOpenInstallSettings!(this);
  }
}

class _GateScheduleRepository extends MemoryRepository {
  _GateScheduleRepository(super.value);

  Completer<ScheduleData>? loadGate;
  bool failLoad = false;

  @override
  Future<ScheduleData> load() async {
    if (loadGate != null) return loadGate!.future;
    if (failLoad) throw StateError('Synthetic schedule read failure');
    return super.load();
  }
}

Widget _buildTestApp({
  required _FakeAppUpdateController updateController,
  MemoryRepository? repository,
  Widget? home,
  bool dark = false,
  double scale = 1,
  bool highContrast = false,
  bool reduceMotion = false,
  bool blur = true,
  PinnedDockFeature pinnedDockFeature = PinnedDockFeature.none,
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    repositoryProvider.overrideWithValue(
      repository ?? MemoryRepository(ScheduleData(courses: [sample()])),
    ),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(
        AppearanceSettings(
          blur: blur,
          glass: blur,
          pinnedDockFeature: pinnedDockFeature,
        ),
      ),
    ),
    appInfoProvider.overrideWith(
      (ref) async => const AppPlatformInfo(
        version: '0.64',
        build: '24',
        sdk: 36,
        systemAccent: 0xff00897b,
      ),
    ),
    appUpdateProvider.overrideWith(() => updateController),
  ],
  child: MaterialApp(
    theme: appTheme(dark ? Brightness.dark : Brightness.light),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        highContrast: highContrast,
        disableAnimations: reduceMotion,
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: home ?? const AppShell(),
  ),
);

Future<void> _reveal(WidgetTester tester, Finder target) async {
  final list = find.byType(CustomScrollView).last;
  if (target.evaluate().isEmpty) {
    final scrollable = find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(target, 160, scrollable: scrollable);
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
}

Future<void> _goBackground(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }
}

Future<void> _goForeground(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'download bar interpolates bytes and respects reduced motion (reduced=$reduced)',
      (tester) async {
        final manifest = await _syntheticManifest(size: 1024 * 1024);
        AppUpdateState state(DownloadPhase phase, int bytes) => AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(phase: phase, bytes: bytes),
        );
        final controller = _FakeAppUpdateController(
          state(DownloadPhase.idle, 0),
        );
        await tester.pumpWidget(
          _buildTestApp(
            updateController: controller,
            reduceMotion: reduced,
            home: const ProjectInfoPage(),
          ),
        );
        await tester.pumpAndSettle();
        final check = find.byKey(const ValueKey('project-update-check'));
        await _reveal(tester, check);
        await tester.tap(check);
        await tester.pumpAndSettle();

        final bar = find.byKey(const ValueKey('update-sheet-progress-bar'));
        double? value() => tester.widget<LinearProgressIndicator>(bar).value;
        controller.emit(state(DownloadPhase.downloading, manifest.size ~/ 4));
        await tester.pump();
        expect(value(), .25);
        controller.emit(
          state(DownloadPhase.downloading, manifest.size * 3 ~/ 4),
        );
        await tester.pump();
        expect(find.text('75%'), findsOneWidget);
        if (!reduced) {
          expect(value(), .25);
          await tester.pump(AppMotion.contentEnter ~/ 3);
          expect(value(), allOf(greaterThan(.25), lessThan(.75)));
          await tester.pump(AppMotion.contentEnter);
        }
        expect(value(), .75);
        expect(
          find.ancestor(of: bar, matching: find.byType(ExcludeSemantics)),
          findsWidgets,
        );
        controller.emit(state(DownloadPhase.verifying, manifest.size));
        await tester.pump();
        expect(value(), reduced ? 1.0 : null);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'cold start auto-check presents update sheet, later suppresses session, badges and semantics update across tabs and settings',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final manifest = await _syntheticManifest();
        final controller = _FakeAppUpdateController(
          const AppUpdateState(
            status: UpdateStatus.idle,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        controller.onCheck = (self, automatic) async {
          if (automatic && self.autoChecks == 1) {
            self.emit(
              AppUpdateState(
                status: UpdateStatus.available,
                manifest: manifest,
                currentVersion: '0.64',
                sdk: 36,
                lastCheck: DateTime.utc(2026, 12, 12, 0, 0),
              ),
            );
            return true;
          }
          return false;
        };

        await tester.pumpWidget(_buildTestApp(updateController: controller));
        await tester.pumpAndSettle();

        expect(controller.autoChecks, 1);
        expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);
        expect(find.text('v0.65 (25)'), findsOneWidget);
        expect(find.text('0.64'), findsOneWidget);
        expect(find.text('2026-12-12 08:00'), findsOneWidget);
        expect(find.text('67.2 MB'), findsOneWidget);
        expect(find.text('CNB 官方源 · 发布构建'), findsOneWidget);
        expect(find.text('新增应用内更新检查提示'), findsOneWidget);
        expect(find.text('优化更新日志阅读与大字排版'), findsOneWidget);
        expect(find.text('修复部分极端窄屏文字折行问题'), findsOneWidget);
        expect(find.textContaining('Android 系统安装器升级'), findsNothing);
        await tester.tap(
          find.byKey(const ValueKey('update-sheet-install-info')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Android 系统安装器升级'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('跳过此版本'), findsOneWidget);
        expect(find.text('浏览器下载'), findsOneWidget);
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('update-sheet-later')))
              .dy,
          lessThan(
            tester
                .getTopLeft(find.byKey(const ValueKey('update-sheet-download')))
                .dy,
          ),
        );
        expect(
          find.byKey(const ValueKey('update-sheet-start-download')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('update-sheet-download')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('update-sheet-later')));
        await tester.pumpAndSettle();
        expect(controller.laterCalls, 1);
        expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);

        expect(
          find.byKey(const ValueKey('today-settings-update-badge')),
          findsOneWidget,
        );
        expect(find.byTooltip('应用设置，有可用更新'), findsAtLeastNWidgets(1));
        expect(
          tester.getSemantics(
            find.byKey(const ValueKey('today-settings-button')),
          ),
          matchesSemantics(
            label: '应用设置，有可用更新',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );

        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('more-settings-update-badge')),
          findsOneWidget,
        );
        expect(
          tester.getSemantics(
            find.byKey(const ValueKey('more-settings-button')),
          ),
          matchesSemantics(
            label: '应用设置，有可用更新',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );

        await tester.tap(find.byKey(const ValueKey('more-settings-button')));
        await tester.pumpAndSettle();
        expect(find.text('发现新版本 0.65'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings-project-info-badge')),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        // Background cancels in-flight; resume re-checks and stays silent on error.
        controller.onCheck = (_, _) async => throw StateError('silent failure');
        await _goBackground(tester);
        expect(controller.backgroundCalls, 1);
        await _goForeground(tester);
        await tester.pumpAndSettle();
        expect(controller.autoChecks, 2);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'automatic check defers without re-popping when schedule is loading, errored, or on non-core pinned tab',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest();

      // Case 1: schedule still loading.
      final gateRepo = _GateScheduleRepository(const ScheduleData());
      gateRepo.loadGate = Completer<ScheduleData>();
      final loadingController = _FakeAppUpdateController(
        const AppUpdateState(status: UpdateStatus.idle, currentVersion: '0.64'),
      );
      loadingController.onCheck = (self, automatic) async {
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        return true;
      };
      await tester.pumpWidget(
        _buildTestApp(
          updateController: loadingController,
          repository: gateRepo,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(loadingController.autoChecks, 1);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(
        find.byKey(const ValueKey('today-settings-update-badge')),
        findsOneWidget,
      );
      // Completing schedule load must NOT retroactively open the sheet.
      gateRepo.loadGate!.complete(ScheduleData(courses: [sample()]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(loadingController.laterCalls, 0);
      await tester.pumpWidget(const SizedBox());

      // Case 2: schedule load error.
      final errRepo = _GateScheduleRepository(const ScheduleData())
        ..failLoad = true;
      final errController = _FakeAppUpdateController(
        const AppUpdateState(status: UpdateStatus.idle, currentVersion: '0.64'),
      );
      errController.onCheck = (self, automatic) async {
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        return true;
      };
      await tester.pumpWidget(
        _buildTestApp(updateController: errController, repository: errRepo),
      );
      await tester.pumpAndSettle();
      expect(errController.autoChecks, 1);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(
        find.byKey(const ValueKey('today-settings-update-badge')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());

      // Case 3: pinned exam destination active when resumed check completes.
      final pinnedGate = Completer<bool>();
      final pinnedController = _FakeAppUpdateController(
        const AppUpdateState(status: UpdateStatus.idle, currentVersion: '0.64'),
      );
      pinnedController.onCheck = (self, automatic) async {
        if (self.autoChecks == 1) return false;
        final result = await pinnedGate.future;
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        return result;
      };
      await tester.pumpWidget(
        _buildTestApp(
          updateController: pinnedController,
          pinnedDockFeature: PinnedDockFeature.exam,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await _goBackground(tester);
      await _goForeground(tester);
      pinnedGate.complete(true);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      // Returning to Today still leaves badge only, no retroactive popup.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(
        find.byKey(const ValueKey('today-settings-update-badge')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'automatic check defers when route is covered, backgrounded mid-flight, or in demo mode',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest();
      final routeGate = Completer<bool>();
      final controller = _FakeAppUpdateController(
        const AppUpdateState(status: UpdateStatus.idle, currentVersion: '0.64'),
      );
      controller.onCheck = (self, automatic) async {
        final ok = await routeGate.future;
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        return ok;
      };

      await tester.pumpWidget(
        _buildTestApp(
          updateController: controller,
          repository: MemoryRepository(const ScheduleData()),
        ),
      );
      await tester.pump();
      // Open settings while cold-start check is in flight.
      await tester.tap(find.byKey(const ValueKey('today-settings-button')));
      await tester.pumpAndSettle();
      routeGate.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(AppSettingsPage), findsOneWidget);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);

      // Pop back to shell: no retroactive popup, only badge remains.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(
        find.byKey(const ValueKey('today-settings-update-badge')),
        findsOneWidget,
      );

      // Enter demo mode: cancels in-flight and disables resumed auto-checks.
      final checksBeforeDemo = controller.autoChecks;
      final bgBeforeDemo = controller.backgroundCalls;
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      expect(controller.backgroundCalls, bgBeforeDemo + 1);
      await _goBackground(tester);
      await _goForeground(tester);
      await tester.pumpAndSettle();
      expect(controller.autoChecks, checksBeforeDemo);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'automatic popup requires hasBadge and autoEnabled, and open sheet refuses stale actions after background/resume version change',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final v65 = await _syntheticManifest(
        sequence: 25,
        versionName: '0.65',
        versionCode: 25,
      );
      final v66 = await _syntheticManifest(
        sequence: 26,
        versionName: '0.66',
        versionCode: 26,
      );

      // Auto check returning true while autoEnabled is false must not open sheet.
      final disabledAuto = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          autoEnabled: false,
          manifest: v65,
          currentVersion: '0.64',
          sdk: 36,
        ),
      );
      disabledAuto.onCheck = (_, _) async => true;
      await tester.pumpWidget(_buildTestApp(updateController: disabledAuto));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      await tester.pumpWidget(const SizedBox());

      // Background/resume round-trip updating manifest while sheet is open locks out stale actions.
      final controller = _FakeAppUpdateController(
        const AppUpdateState(status: UpdateStatus.idle, currentVersion: '0.64'),
      );
      controller.onCheck = (self, automatic) async {
        if (self.autoChecks == 1) {
          self.emit(
            AppUpdateState(
              status: UpdateStatus.available,
              manifest: v65,
              currentVersion: '0.64',
              sdk: 36,
            ),
          );
          return true;
        }
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: v66,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        return true;
      };
      await tester.pumpWidget(_buildTestApp(updateController: controller));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);
      expect(find.text('v0.65 (25)'), findsOneWidget);

      await _goBackground(tester);
      await _goForeground(tester);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('update-sheet-stale-notice')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('update-sheet-download')));
      await tester.tap(find.byKey(const ValueKey('update-sheet-skip')));
      await tester.tap(find.byKey(const ValueKey('update-sheet-later')));
      await tester.pumpAndSettle();
      expect(controller.openReleaseCalls, 0);
      expect(controller.skipCalls, 0);
      expect(controller.laterCalls, 0);

      // Closing stale v0.65 sheet must not suppress newer v0.66 via later().
      await tester.tap(find.byKey(const ValueKey('update-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(controller.laterCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ProjectInfoPage supports direct sheet for unskipped update, skip, manual re-check ignoring skip, restore, auto toggle and anti-double-tap',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest();
      final controller = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          autoEnabled: true,
        ),
      );
      controller.onSkip = (self) async {
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            autoEnabled: self.state.autoEnabled,
            skippedCode: manifest.versionCode,
            skippedName: manifest.versionName,
          ),
        );
        return true;
      };
      controller.onRestore = (self) async {
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            autoEnabled: self.state.autoEnabled,
          ),
        );
        return true;
      };
      controller.onCheck = (self, automatic) async {
        expect(automatic, isFalse);
        return true;
      };
      controller.onSetAuto = (self, value) async {
        self.emit(
          AppUpdateState(
            status: self.state.status,
            manifest: self.state.manifest,
            currentVersion: self.state.currentVersion,
            sdk: self.state.sdk,
            autoEnabled: value,
            skippedCode: self.state.skippedCode,
            skippedName: self.state.skippedName,
          ),
        );
        return true;
      };

      await tester.pumpWidget(
        _buildTestApp(
          updateController: controller,
          home: const ProjectInfoPage(),
        ),
      );
      await tester.pumpAndSettle();

      // Tapping check row when unskipped update is available opens details directly.
      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();
      expect(controller.manualChecks, 0);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);

      // Skip version from sheet.
      await tester.tap(find.byKey(const ValueKey('update-sheet-skip')));
      await tester.pumpAndSettle();
      expect(controller.skipCalls, 1);
      expect(controller.laterCalls, 0);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(find.text('已跳过版本 0.65'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('project-update-restore')),
        findsOneWidget,
      );

      // Manual check ignores skip and opens sheet with restore button.
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();
      expect(controller.manualChecks, 1);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-restore')),
        findsOneWidget,
      );

      // Restore inside sheet flips action back to skip.
      await tester.tap(find.byKey(const ValueKey('update-sheet-restore')));
      await tester.pumpAndSettle();
      expect(controller.restoreCalls, 1);
      expect(find.byKey(const ValueKey('update-sheet-skip')), findsOneWidget);

      // Anti-double-tap on openRelease inside sheet.
      final releaseGate = Completer<bool>();
      controller.onOpenRelease = (_) => releaseGate.future;
      await tester.tap(find.byKey(const ValueKey('update-sheet-download')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('update-sheet-download')));
      await tester.pump();
      expect(controller.openReleaseCalls, 1);
      releaseGate.complete(true);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);

      // Toggle auto-update off.
      await _reveal(tester, find.byKey(const ValueKey('project-update-auto')));
      await tester.tap(find.byKey(const ValueKey('project-update-auto')));
      await tester.pumpAndSettle();
      expect(controller.setAutoCalls, 1);
      expect(controller.lastAutoValue, isFalse);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ProjectInfoPage handles unconfigured build, debug reminder, failure retry, openRelease error and late manual check guard',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Case 1: unconfigured + debug build.
      final unconfigured = _FakeAppUpdateController(
        const AppUpdateState(
          status: UpdateStatus.unconfigured,
          autoEnabled: true,
          debug: true,
        ),
      );
      unconfigured.onOpenArchive = (_) async => false;
      await tester.pumpWidget(
        _buildTestApp(
          updateController: unconfigured,
          home: const ProjectInfoPage(),
        ),
      );
      await tester.pumpAndSettle();

      final checkRow = find.byKey(const ValueKey('project-update-check'));
      await _reveal(tester, checkRow);
      expect(tester.widget<AppArrowPreference>(checkRow).enabled, isFalse);
      expect(find.textContaining('未启用'), findsOneWidget);
      final autoSwitch = find.byKey(const ValueKey('project-update-auto'));
      expect(tester.widget<MiuixSwitchPreference>(autoSwitch).enabled, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(autoSwitch).value, isFalse);
      expect(
        find.byKey(const ValueKey('project-update-debug-notice')),
        findsOneWidget,
      );

      final archiveRow = find.byKey(const ValueKey('project-update-archive'));
      await _reveal(tester, archiveRow);
      await tester.tap(archiveRow);
      await tester.pumpAndSettle();
      expect(unconfigured.openArchiveCalls, 1);
      expect(find.text('无法打开 GitHub 发布页，请稍后重试'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // Case 2: network error retry -> current + incompatible + openRelease failure.
      final manifest = await _syntheticManifest(
        build: UpdateBuild.debug,
        environment: UpdateEnvironment.test,
      );
      final failing = _FakeAppUpdateController(
        const AppUpdateState(
          status: UpdateStatus.networkError,
          currentVersion: '0.64',
          sdk: 36,
          debug: true,
        ),
      );
      failing.onCheck = (self, automatic) async {
        if (self.manualChecks == 1) {
          self.emit(
            const AppUpdateState(
              status: UpdateStatus.invalid,
              currentVersion: '0.64',
              sdk: 36,
              debug: true,
            ),
          );
          return false;
        }
        if (self.manualChecks == 2) {
          self.emit(
            AppUpdateState(
              status: UpdateStatus.current,
              currentVersion: '0.64',
              sdk: 36,
              debug: true,
              lastCheck: DateTime.utc(2026, 12, 12, 1, 30),
            ),
          );
          return false;
        }
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            debug: true,
          ),
        );
        return true;
      };
      failing.onOpenRelease = (_) async => false;

      await tester.pumpWidget(
        _buildTestApp(updateController: failing, home: const ProjectInfoPage()),
      );
      await tester.pumpAndSettle();

      await _reveal(tester, checkRow);
      expect(find.text('重新检查更新'), findsOneWidget);
      await tester.tap(checkRow);
      await tester.pumpAndSettle();
      expect(failing.manualChecks, 1);
      expect(find.text('更新清单校验未通过，已忽略本次结果'), findsOneWidget);

      await tester.tap(checkRow);
      await tester.pumpAndSettle();
      expect(failing.manualChecks, 2);
      expect(find.text('当前已是最新版本'), findsOneWidget);

      await tester.tap(checkRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-debug-notice')),
        findsOneWidget,
      );
      expect(find.text('CNB 测试源 · 调试构建'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('update-sheet-download')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-inline-error')),
        findsOneWidget,
      );
      expect(find.text('无法打开下载页面，请稍后重试'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // Case 3: late manual check after leaving ProjectInfoPage must not pop sheet.
      final lateGate = Completer<bool>();
      final lateController = _FakeAppUpdateController(
        const AppUpdateState(status: UpdateStatus.idle, currentVersion: '0.64'),
      );
      lateController.onCheck = (self, automatic) async {
        final ok = await lateGate.future;
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
        return ok;
      };
      await tester.pumpWidget(
        _buildTestApp(
          updateController: lateController,
          home: AppSettingsPage(demo: false, onScheduleCleared: () {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('project-info-entry')));
      await tester.pumpAndSettle();
      await _reveal(tester, checkRow);
      await tester.tap(checkRow);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      lateGate.complete(true);
      await tester.pumpAndSettle();
      expect(find.byType(ProjectInfoPage), findsNothing);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    (
      name: 'light-1.5x',
      dark: false,
      scale: 1.5,
      hc: false,
      reduce: false,
      blur: true,
    ),
    (
      name: 'dark-2.0x-hc-reduced',
      dark: true,
      scale: 2.0,
      hc: true,
      reduce: true,
      blur: false,
    ),
  ]) {
    testWidgets(
      '320dp narrow screen with large text and visual degradation keeps update UI accessible: ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final manifest = await _syntheticManifest(
          build: UpdateBuild.debug,
          features: const ['支持在超窄屏幕与两倍系统字号下完整换行显示较长的纯文本更新日志说明'],
        );
        final controller = _FakeAppUpdateController(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            debug: true,
          ),
        );

        await tester.pumpWidget(
          _buildTestApp(
            updateController: controller,
            dark: scenario.dark,
            scale: scenario.scale,
            highContrast: scenario.hc,
            reduceMotion: scenario.reduce,
            blur: scenario.blur,
          ),
        );
        await tester.pumpAndSettle();

        final settingsBtn = find.byKey(const ValueKey('today-settings-button'));
        expect(tester.getSize(settingsBtn).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(settingsBtn).height, greaterThanOrEqualTo(48));
        expect(
          find.byKey(const ValueKey('today-settings-update-badge')),
          findsOneWidget,
        );

        await tester.tap(settingsBtn);
        await tester.pumpAndSettle();
        final projectEntry = find.byKey(const ValueKey('project-info-entry'));
        await _reveal(tester, projectEntry);
        final entryRect = tester.getRect(projectEntry);
        expect(entryRect.height, greaterThanOrEqualTo(48));
        expect(entryRect.right, lessThanOrEqualTo(320.5));

        await tester.tap(projectEntry);
        await tester.pumpAndSettle();
        final checkRow = find.byKey(const ValueKey('project-update-check'));
        await _reveal(tester, checkRow);
        await tester.tap(checkRow);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);
        final sheetFilter = tester.widget<BackdropFilter>(
          find.descendant(
            of: find.byType(QuietSheet),
            matching: find.byType(BackdropFilter),
          ),
        );
        expect(sheetFilter.enabled, !scenario.hc && scenario.blur);

        for (final keyName in [
          'update-sheet-close',
          'update-sheet-start-download',
          'update-sheet-download',
          'update-sheet-later',
          'update-sheet-skip',
        ]) {
          final btn = find.byKey(ValueKey(keyName));
          final rect = tester.getRect(btn);
          expect(rect.height, greaterThanOrEqualTo(48), reason: keyName);
          expect(rect.right, lessThanOrEqualTo(320.5), reason: keyName);
        }

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'U3 download lifecycle supports non-blocking start, pause, resume, verifying cancel, ready cleanup and hides skip while active',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest(size: 10 * 1024 * 1024);
      final downloadRun = Completer<void>();
      final controller = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
        ),
      );

      void setDownload(DownloadPhase phase, int bytes) {
        controller.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            download: UpdateDownload(phase: phase, bytes: bytes),
          ),
        );
      }

      controller.onStartDownload = (self) async {
        final nextBytes = self.state.download.bytes;
        setDownload(DownloadPhase.downloading, nextBytes);
        await downloadRun.future;
      };
      controller.onPauseDownload = (self) {
        setDownload(DownloadPhase.paused, self.state.download.bytes);
      };
      controller.onCancelDownload = (self) async {
        setDownload(DownloadPhase.idle, 0);
      };

      await tester.pumpWidget(
        _buildTestApp(
          updateController: controller,
          home: const ProjectInfoPage(),
        ),
      );
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();

      // Start download is unawaited: pause and cancel are immediately usable even while startDownload() is pending.
      await tester.tap(
        find.byKey(const ValueKey('update-sheet-start-download')),
      );
      await tester.pump();
      expect(controller.startDownloadCalls, 1);
      expect(find.byKey(const ValueKey('update-sheet-skip')), findsNothing);
      expect(find.byKey(const ValueKey('update-sheet-pause')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-sheet-cancel')), findsOneWidget);

      setDownload(DownloadPhase.downloading, 4 * 1024 * 1024);
      await tester.pump();
      expect(find.text('40%'), findsOneWidget);
      expect(find.text('4.0 MB / 10.0 MB'), findsOneWidget);
      final percentStyle = tester
          .widget<Text>(
            find.byKey(const ValueKey('update-sheet-download-percent')),
          )
          .style;
      expect(percentStyle?.fontFeatures, tabularTime);
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('update-sheet-progress-bar')),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );

      // Pause while startDownload Future is still pending.
      await tester.tap(find.byKey(const ValueKey('update-sheet-pause')));
      await tester.pump();
      expect(controller.pauseDownloadCalls, 1);
      expect(find.byKey(const ValueKey('update-sheet-resume')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-sheet-skip')), findsNothing);

      // Resume download.
      await tester.tap(find.byKey(const ValueKey('update-sheet-resume')));
      await tester.pump();
      expect(controller.startDownloadCalls, 2);
      expect(find.byKey(const ValueKey('update-sheet-pause')), findsOneWidget);

      // Transition to verifying: cancel stays available, no skip.
      setDownload(DownloadPhase.verifying, manifest.size);
      await tester.pump();
      expect(find.text('正在校验安装包'), findsOneWidget);
      expect(find.byKey(const ValueKey('update-sheet-cancel')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-sheet-skip')), findsNothing);

      // Transition to ready: verified copy, install action, browser fallback, cleanup & close.
      setDownload(DownloadPhase.ready, manifest.size);
      await tester.pumpAndSettle();
      expect(find.text('安装包已校验'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-install')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('update-sheet-download')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('update-sheet-cleanup')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('update-sheet-done-close')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('update-sheet-skip')), findsNothing);
      expect(controller.installUpdateCalls, 0);

      // Cleanup calls cancelDownload, returns to idle and notifies user.
      await tester.tap(find.byKey(const ValueKey('update-sheet-cleanup')));
      await tester.pumpAndSettle();
      expect(controller.cancelDownloadCalls, 1);
      expect(find.text('已清理已下载的安装包'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-start-download')),
        findsOneWidget,
      );

      downloadRun.complete();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'U3 download failure phases classify network resume, invalid restart and storage error with retry, cancel and browser fallback',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest(size: 10 * 1024 * 1024);
      final controller = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: const UpdateDownload(
            phase: DownloadPhase.networkError,
            bytes: 3 * 1024 * 1024,
          ),
        ),
      );
      controller.onCancelDownload = (self) async {
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
          ),
        );
      };

      await tester.pumpWidget(
        _buildTestApp(
          updateController: controller,
          home: const ProjectInfoPage(),
        ),
      );
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();

      // Network error with partial bytes shows resumable retry + browser + cancel, no skip.
      expect(find.textContaining('断点续传'), findsOneWidget);
      expect(find.text('继续重试'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-download')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('update-sheet-cancel')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-sheet-skip')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('update-sheet-retry')));
      await tester.pump();
      expect(controller.startDownloadCalls, 1);

      // Invalid verification failure explains restart from scratch.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: const UpdateDownload(phase: DownloadPhase.invalid),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('安装包校验未通过'), findsOneWidget);
      expect(find.text('重新下载'), findsOneWidget);

      // Storage error explains storage space + retry + browser + cancel.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: const UpdateDownload(phase: DownloadPhase.storageError),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('存储写入失败'), findsOneWidget);
      expect(find.text('重试下载'), findsOneWidget);

      // Cancel returns to idle; browser button opens release page.
      await tester.tap(find.byKey(const ValueKey('update-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(controller.cancelDownloadCalls, 1);
      await tester.tap(find.byKey(const ValueKey('update-sheet-download')));
      await tester.pumpAndSettle();
      expect(controller.openReleaseCalls, 1);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'closing sheet preserves active download, background pause re-enters via settings and project info, and shell ready notice fires only when safe and sheet closed',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest(size: 10 * 1024 * 1024);
      final controller = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
        ),
      );
      controller.onStartDownload = (self) async {
        self.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            download: const UpdateDownload(
              phase: DownloadPhase.downloading,
              bytes: 5 * 1024 * 1024,
            ),
          ),
        );
      };
      controller.onBackground = (self) {
        if (self.state.download.phase == DownloadPhase.downloading) {
          self.emit(
            AppUpdateState(
              status: UpdateStatus.available,
              manifest: manifest,
              currentVersion: '0.64',
              sdk: 36,
              download: UpdateDownload(
                phase: DownloadPhase.paused,
                bytes: self.state.download.bytes,
              ),
            ),
          );
        }
      };

      await tester.pumpWidget(_buildTestApp(updateController: controller));
      await tester.pumpAndSettle();

      // Open sheet via settings -> project info and start download.
      await tester.tap(find.byKey(const ValueKey('today-settings-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('project-info-entry')));
      await tester.pumpAndSettle();
      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('update-sheet-start-download')),
      );
      await tester.pump();
      expect(find.text('50%'), findsOneWidget);

      // Closing sheet does NOT cancel download or call later().
      await tester.tap(find.byKey(const ValueKey('update-sheet-close')));
      await tester.pumpAndSettle();
      expect(controller.cancelDownloadCalls, 0);
      expect(controller.laterCalls, 0);
      expect(find.text('正在下载 0.65'), findsOneWidget);
      expect(find.textContaining('50%'), findsOneWidget);

      // Return to AppShell, go background (pauses download), return foreground.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('正在下载 0.65（50%）'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await _goBackground(tester);
      await _goForeground(tester);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('today-settings-update-badge')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);

      // Re-enter paused download via settings summary and project info row.
      await tester.tap(find.byKey(const ValueKey('today-settings-button')));
      await tester.pumpAndSettle();
      expect(find.text('下载已暂停（50%）'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('project-info-entry')));
      await tester.pumpAndSettle();
      expect(find.text('下载已暂停 · 0.65'), findsOneWidget);
      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('update-sheet-resume')), findsOneWidget);

      // While sheet is open, verifying -> ready must NOT fire shell SnackBar.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(
            phase: DownloadPhase.verifying,
            bytes: manifest.size,
          ),
        ),
      );
      await tester.pump();
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(
            phase: DownloadPhase.ready,
            bytes: manifest.size,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);

      // Close sheet and pop back to safe AppShell foreground Today tab.
      await tester.tap(find.byKey(const ValueKey('update-sheet-done-close')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Transition verifying -> ready while sheet closed on safe foreground shell shows notice.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(
            phase: DownloadPhase.verifying,
            bytes: manifest.size,
          ),
        ),
      );
      await tester.pump();
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(
            phase: DownloadPhase.ready,
            bytes: manifest.size,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('小杏er 0.65 安装包已校验，可在项目信息中确认安装'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    (
      name: 'light-1.5x',
      dark: false,
      scale: 1.5,
      hc: false,
      reduce: false,
      blur: true,
    ),
    (
      name: 'dark-2.0x-hc-reduced',
      dark: true,
      scale: 2.0,
      hc: true,
      reduce: true,
      blur: false,
    ),
  ]) {
    testWidgets(
      'U3 download phases stay reachable without overflow on 320dp narrow screen with long changelog: ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final manifest = await _syntheticManifest(
          size: 10 * 1024 * 1024,
          features: List.generate(
            8,
            (i) => '更新功能说明条目 ${i + 1}，验证窄屏大字长日志下底部动作可达',
          ),
        );
        final controller = _FakeAppUpdateController(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            download: const UpdateDownload(
              phase: DownloadPhase.downloading,
              bytes: 6 * 1024 * 1024,
            ),
          ),
        );

        await tester.pumpWidget(
          _buildTestApp(
            updateController: controller,
            home: const ProjectInfoPage(),
            dark: scenario.dark,
            scale: scenario.scale,
            highContrast: scenario.hc,
            reduceMotion: scenario.reduce,
            blur: scenario.blur,
          ),
        );
        await tester.pumpAndSettle();

        final checkRow = find.byKey(const ValueKey('project-update-check'));
        await _reveal(tester, checkRow);
        await tester.tap(checkRow);
        await tester.pumpAndSettle();

        for (final (phase, bytes, title, cardTitle, keys) in [
          (
            DownloadPhase.downloading,
            6 * 1024 * 1024,
            '正在下载',
            '下载进度',
            ['update-sheet-pause', 'update-sheet-cancel'],
          ),
          (
            DownloadPhase.verifying,
            manifest.size,
            '正在校验',
            '核对文件',
            ['update-sheet-cancel'],
          ),
          (
            DownloadPhase.networkError,
            6 * 1024 * 1024,
            '下载失败',
            '网络中断',
            [
              'update-sheet-retry',
              'update-sheet-download',
              'update-sheet-cancel',
            ],
          ),
          (
            DownloadPhase.ready,
            manifest.size,
            '已校验',
            '校验通过',
            [
              'update-sheet-install',
              'update-sheet-download',
              'update-sheet-done-close',
              'update-sheet-cleanup',
            ],
          ),
        ]) {
          controller.emit(
            AppUpdateState(
              status: UpdateStatus.available,
              manifest: manifest,
              currentVersion: '0.64',
              sdk: 36,
              download: UpdateDownload(phase: phase, bytes: bytes),
            ),
          );
          await tester.pump();
          expect(find.text(title), findsOneWidget, reason: '$phase title');
          expect(find.text(cardTitle), findsOneWidget, reason: '$phase card');
          final scheme = Theme.of(
            tester.element(find.byKey(const ValueKey('app-update-sheet'))),
          ).colorScheme;
          final detailColor = tester
              .widget<Text>(
                find.byKey(const ValueKey('update-sheet-download-detail')),
              )
              .style
              ?.color;
          if (phase == DownloadPhase.ready) {
            final bytesColor = tester
                .widget<Text>(
                  find.byKey(const ValueKey('update-sheet-download-bytes')),
                )
                .style
                ?.color;
            expect(bytesColor, scheme.onSurface);
            expect(detailColor, scheme.onSurface);
          } else if (scenario.hc &&
              (phase == DownloadPhase.downloading ||
                  phase == DownloadPhase.verifying)) {
            expect(detailColor, scheme.onSurface);
            if (phase == DownloadPhase.downloading) {
              final bytesColor = tester
                  .widget<Text>(
                    find.byKey(const ValueKey('update-sheet-download-bytes')),
                  )
                  .style
                  ?.color;
              expect(bytesColor, scheme.onSurface);
            }
          }
          if (phase == DownloadPhase.verifying) {
            final bar = tester.widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('update-sheet-progress-bar')),
            );
            expect(bar.value, scenario.reduce ? 1.0 : isNull);
          }
          for (final keyName in keys) {
            final rect = tester.getRect(find.byKey(ValueKey(keyName)));
            expect(
              rect.height,
              greaterThanOrEqualTo(48),
              reason: '$phase:$keyName',
            );
            expect(
              rect.right,
              lessThanOrEqualTo(320.5),
              reason: '$phase:$keyName',
            );
            expect(
              rect.bottom,
              lessThanOrEqualTo(720.5),
              reason: '$phase:$keyName',
            );
          }
        }

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'U4 install flow enforces explicit confirmation, permission guidance, busy lockout, no auto-install on authorized, retry and invalid fallback',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final manifest = await _syntheticManifest(size: 10 * 1024 * 1024);
      final controller = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(
            phase: DownloadPhase.ready,
            bytes: manifest.size,
          ),
        ),
      );

      void setInstall(InstallPhase install) {
        controller.emit(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            download: UpdateDownload(
              phase: DownloadPhase.ready,
              bytes: manifest.size,
            ),
            install: install,
          ),
        );
      }

      final installGate = Completer<void>();
      controller.onInstallUpdate = (_) => installGate.future;
      final authGate = Completer<void>();
      controller.onOpenInstallSettings = (_) => authGate.future;

      await tester.pumpWidget(
        _buildTestApp(
          updateController: controller,
          home: const ProjectInfoPage(),
        ),
      );
      await tester.pumpAndSettle();

      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();

      // Explicit confirmation triggers installUpdate; rapid double-tap is ignored.
      await tester.tap(find.byKey(const ValueKey('update-sheet-install')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('update-sheet-install')));
      await tester.pump();
      expect(controller.installUpdateCalls, 1);

      // checking: conflicting actions disabled, close still available.
      setInstall(InstallPhase.checking);
      await tester.pump();
      expect(find.text('正在复验安装包'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-sheet-install')));
      await tester.tap(find.byKey(const ValueKey('update-sheet-cleanup')));
      await tester.pump();
      expect(controller.installUpdateCalls, 1);
      expect(controller.cancelDownloadCalls, 0);
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('update-sheet-close')),
            )
            .onPressed,
        isNotNull,
      );

      // needsPermission: explains purpose and cancel; authorize button calls openInstallSettings once.
      setInstall(InstallPhase.needsPermission);
      await tester.pumpAndSettle();
      expect(find.text('需要安装授权'), findsOneWidget);
      expect(find.textContaining('仅用于调起 Android 系统安装器'), findsOneWidget);
      expect(find.textContaining('也可取消'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('update-sheet-download')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('update-sheet-cleanup')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('update-sheet-authorize')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('update-sheet-authorize')));
      await tester.pump();
      expect(controller.openInstallSettingsCalls, 1);

      // authorizing: conflicting actions disabled, close available.
      setInstall(InstallPhase.authorizing);
      await tester.pump();
      expect(find.text('等待系统授权'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-sheet-cleanup')));
      await tester.pump();
      expect(controller.cancelDownloadCalls, 0);

      // denied: allows retry authorization, cleanup, browser fallback.
      authGate.complete();
      setInstall(InstallPhase.denied);
      await tester.pumpAndSettle();
      expect(find.text('未授予安装权限'), findsOneWidget);
      controller.onOpenInstallSettings = (_) async {};
      await tester.tap(find.byKey(const ValueKey('update-sheet-authorize')));
      await tester.pumpAndSettle();
      expect(controller.openInstallSettingsCalls, 2);

      // authorized: NEVER auto-installs; waits for user to tap 确认安装 again.
      installGate.complete();
      controller.onInstallUpdate = (_) async {};
      setInstall(InstallPhase.authorized);
      await tester.pumpAndSettle();
      expect(find.text('已获安装授权'), findsOneWidget);
      expect(find.textContaining('不会自动安装'), findsOneWidget);
      expect(controller.installUpdateCalls, 1);
      await tester.tap(find.byKey(const ValueKey('update-sheet-install')));
      await tester.pumpAndSettle();
      expect(controller.installUpdateCalls, 2);

      // installing: busy lockout, close still enabled.
      setInstall(InstallPhase.installing);
      await tester.pump();
      expect(find.text('正在打开安装器'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-sheet-cleanup')));
      await tester.pump();
      expect(controller.cancelDownloadCalls, 0);

      // cancelled: file preserved, 继续安装 invokes installUpdate.
      setInstall(InstallPhase.cancelled);
      await tester.pumpAndSettle();
      expect(find.text('安装未完成'), findsOneWidget);
      expect(find.textContaining('仍保留在本地'), findsOneWidget);
      expect(find.text('继续安装'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-sheet-install')));
      await tester.pumpAndSettle();
      expect(controller.installUpdateCalls, 3);

      // unavailable: allows retry + browser fallback + cleanup.
      setInstall(InstallPhase.unavailable);
      await tester.pumpAndSettle();
      expect(find.text('系统安装不可用'), findsOneWidget);
      expect(find.text('重试安装'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-sheet-install')));
      await tester.pumpAndSettle();
      expect(controller.installUpdateCalls, 4);

      // Re-verification failure returns to U3 DownloadPhase.invalid.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: manifest,
          currentVersion: '0.64',
          sdk: 36,
          download: const UpdateDownload(phase: DownloadPhase.invalid),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('安装包校验未通过'), findsOneWidget);
      expect(find.byKey(const ValueKey('update-sheet-retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'U4 closing sheet does not authorize or install, reopen preserves state across settings/project info, stale version locks out install, and authorized does not auto-pop on shell resume',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final v65 = await _syntheticManifest(
        sequence: 25,
        versionName: '0.65',
        versionCode: 25,
        size: 10 * 1024 * 1024,
      );
      final v66 = await _syntheticManifest(
        sequence: 26,
        versionName: '0.66',
        versionCode: 26,
        size: 10 * 1024 * 1024,
      );
      final controller = _FakeAppUpdateController(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: v65,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(phase: DownloadPhase.ready, bytes: v65.size),
          install: InstallPhase.authorized,
        ),
      );

      await tester.pumpWidget(_buildTestApp(updateController: controller));
      await tester.pumpAndSettle();

      // Shell resume while authorized/ready must NOT auto-install or auto-pop sheet.
      await _goBackground(tester);
      await _goForeground(tester);
      await tester.pumpAndSettle();
      expect(controller.installUpdateCalls, 0);
      expect(controller.openInstallSettingsCalls, 0);
      expect(find.byKey(const ValueKey('app-update-sheet')), findsNothing);

      // Settings summary and ProjectInfo row reflect authorized state and reopen sheet.
      await tester.tap(find.byKey(const ValueKey('today-settings-button')));
      await tester.pumpAndSettle();
      expect(find.text('已获授权，待确认安装（0.65）'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('project-info-entry')));
      await tester.pumpAndSettle();
      expect(find.text('已获安装授权 · 0.65'), findsOneWidget);

      await _reveal(tester, find.byKey(const ValueKey('project-update-check')));
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('app-update-sheet')), findsOneWidget);

      // Closing during busy installing does NOT trigger install/authorize/cleanup.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: v65,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(phase: DownloadPhase.ready, bytes: v65.size),
          install: InstallPhase.installing,
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('update-sheet-done-close')));
      final sheetFinder = find.byKey(const ValueKey('app-update-sheet'));
      await tester.pump();
      for (var i = 0; i < 12 && sheetFinder.evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump();
      expect(sheetFinder, findsNothing);
      expect(find.text('正在安装 · 0.65'), findsOneWidget);
      expect(controller.installUpdateCalls, 0);
      expect(controller.openInstallSettingsCalls, 0);
      expect(controller.cancelDownloadCalls, 0);

      // Reopen in needsPermission, close via top-right X -> no implicit authorization.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: v65,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(phase: DownloadPhase.ready, bytes: v65.size),
          install: InstallPhase.needsPermission,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('需要安装授权 · 0.65'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('update-sheet-close')));
      await tester.pumpAndSettle();
      expect(controller.openInstallSettingsCalls, 0);

      // Reopen in idle ready, switch manifest to v66 -> stale lockout prevents installing v66.
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: v65,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(phase: DownloadPhase.ready, bytes: v65.size),
          install: InstallPhase.idle,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('project-update-check')));
      await tester.pumpAndSettle();
      controller.emit(
        AppUpdateState(
          status: UpdateStatus.available,
          manifest: v66,
          currentVersion: '0.64',
          sdk: 36,
          download: UpdateDownload(phase: DownloadPhase.ready, bytes: v66.size),
          install: InstallPhase.idle,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('update-sheet-stale-notice')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('update-sheet-install')), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('update-sheet-start-download')),
      );
      await tester.tap(find.byKey(const ValueKey('update-sheet-download')));
      await tester.pumpAndSettle();
      expect(controller.installUpdateCalls, 0);
      expect(controller.startDownloadCalls, 0);
      expect(controller.openReleaseCalls, 0);
      expect(controller.cancelDownloadCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    (
      name: 'light-1.5x',
      dark: false,
      scale: 1.5,
      hc: false,
      reduce: false,
      blur: true,
    ),
    (
      name: 'dark-2.0x-hc-reduced',
      dark: true,
      scale: 2.0,
      hc: true,
      reduce: true,
      blur: false,
    ),
  ]) {
    testWidgets(
      'U4 install phases keep compact titles, readability and 48dp actions reachable on 320dp: ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final manifest = await _syntheticManifest(
          size: 10 * 1024 * 1024,
          features: List.generate(
            6,
            (i) => '更新说明条目 ${i + 1}，验证窄屏大字下安装授权与确认按钮均可达',
          ),
        );
        final controller = _FakeAppUpdateController(
          AppUpdateState(
            status: UpdateStatus.available,
            manifest: manifest,
            currentVersion: '0.64',
            sdk: 36,
            download: UpdateDownload(
              phase: DownloadPhase.ready,
              bytes: manifest.size,
            ),
          ),
        );

        await tester.pumpWidget(
          _buildTestApp(
            updateController: controller,
            home: const ProjectInfoPage(),
            dark: scenario.dark,
            scale: scenario.scale,
            highContrast: scenario.hc,
            reduceMotion: scenario.reduce,
            blur: scenario.blur,
          ),
        );
        await tester.pumpAndSettle();

        final checkRow = find.byKey(const ValueKey('project-update-check'));
        await _reveal(tester, checkRow);
        await tester.tap(checkRow);
        await tester.pumpAndSettle();

        for (final (install, title, cardTitle, busy, keys) in [
          (
            InstallPhase.idle,
            '已校验',
            '校验通过',
            false,
            [
              'update-sheet-install',
              'update-sheet-download',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.checking,
            '正在复验',
            '复验文件',
            true,
            [
              'update-sheet-install',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.needsPermission,
            '需要授权',
            '安装授权',
            false,
            [
              'update-sheet-authorize',
              'update-sheet-download',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.authorizing,
            '等待授权',
            '系统授权中',
            true,
            [
              'update-sheet-authorize',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.denied,
            '未获授权',
            '未授权',
            false,
            [
              'update-sheet-authorize',
              'update-sheet-download',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.authorized,
            '已获授权',
            '权限就绪',
            false,
            [
              'update-sheet-install',
              'update-sheet-download',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.installing,
            '正在安装',
            '系统安装中',
            true,
            [
              'update-sheet-install',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.cancelled,
            '安装取消',
            '文件已保留',
            false,
            [
              'update-sheet-install',
              'update-sheet-download',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
          (
            InstallPhase.unavailable,
            '无法安装',
            '暂不可用',
            false,
            [
              'update-sheet-install',
              'update-sheet-download',
              'update-sheet-cleanup',
              'update-sheet-done-close',
            ],
          ),
        ]) {
          controller.emit(
            AppUpdateState(
              status: UpdateStatus.available,
              manifest: manifest,
              currentVersion: '0.64',
              sdk: 36,
              download: UpdateDownload(
                phase: DownloadPhase.ready,
                bytes: manifest.size,
              ),
              install: install,
            ),
          );
          await tester.pump();
          if (title == cardTitle) {
            expect(find.text(title), findsNWidgets(2), reason: '$install');
          } else {
            expect(find.text(title), findsOneWidget, reason: '$install title');
            expect(
              find.text(cardTitle),
              findsOneWidget,
              reason: '$install card',
            );
          }
          final detailText =
              tester
                  .widget<Text>(
                    find.byKey(const ValueKey('update-sheet-download-detail')),
                  )
                  .data ??
              '';
          expect(detailText.length, lessThanOrEqualTo(22), reason: '$install');
          if (install == InstallPhase.needsPermission) {
            expect(detailText, contains('仅用于安装小杏er更新'));
          } else if (install == InstallPhase.authorized) {
            expect(detailText, contains('不会自动安装'));
            expect(detailText, contains('确认安装'));
          }
          if (busy) {
            final bar = tester.widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('update-sheet-progress-bar')),
            );
            expect(bar.value, scenario.reduce ? 1.0 : isNull);
          }
          for (final keyName in keys) {
            final rect = tester.getRect(find.byKey(ValueKey(keyName)));
            expect(
              rect.height,
              greaterThanOrEqualTo(48),
              reason: '$install:$keyName',
            );
            expect(
              rect.right,
              lessThanOrEqualTo(320.5),
              reason: '$install:$keyName',
            );
            expect(
              rect.bottom,
              lessThanOrEqualTo(720.5),
              reason: '$install:$keyName',
            );
          }
        }

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
