import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/ui/common/app_icon_controls.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/settings/privacy_data_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';
import 'support/memory_schedule_repository.dart';
import 'support/sample_course.dart';

const _consentSwitchKey = ValueKey('privacy-teaching-consent');
const _clearCredentialsKey = ValueKey('privacy-clear-credentials');
const _clearSessionKey = ValueKey('privacy-clear-session');
const _clearScheduleKey = ValueKey('privacy-clear-schedule');

Widget _buildPrivacyApp({
  required MemoryRepository repo,
  bool demo = false,
  bool dark = false,
  double scale = 1,
  bool highContrast = false,
  bool reduceMotion = false,
  bool blur = true,
  VoidCallback? onScheduleCleared,
}) {
  final settings = AppearanceSettings(
    mode: dark ? ThemeMode.dark : ThemeMode.light,
    blur: blur,
    glass: blur,
    contrast: highContrast ? 1 : 0,
  );
  return ProviderScope(
    overrides: [
      ambientMotionEnabledProvider.overrideWithValue(false),
      appearanceRepositoryProvider.overrideWithValue(
        MemoryAppearanceRepository(settings),
      ),
      currentAppearanceProvider.overrideWithValue(settings),
      repositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      theme: appTheme(
        dark ? Brightness.dark : Brightness.light,
        settings: settings,
      ),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: const EdgeInsets.only(top: 24, bottom: 20),
          textScaler: TextScaler.linear(scale),
          highContrast: highContrast,
          disableAnimations: reduceMotion,
        ),
        child: MiuixThemeBridge(child: child!),
      ),
      home: PrivacyDataPage(
        demo: demo,
        onScheduleCleared: onScheduleCleared ?? () {},
      ),
    ),
  );
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  final list = find.byType(CustomScrollView).last;
  if (target.evaluate().isEmpty) {
    final scrollable = find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    if (position.pixels > position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
      await tester.pump();
    }
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(target, 180, scrollable: scrollable);
    }
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
}

void main() {
  // Shared queues must be created outside each widget test's FakeAsync zone.
  setUpAll(() {
    expect(ClassroomLibrary.shared.revision, greaterThanOrEqualTo(0));
    expect(
      ClassroomPlaybackProgressStore.shared.revision,
      greaterThanOrEqualTo(0),
    );
  });

  testWidgets(
    'teaching consent disables when unsaved or unavailable without affecting credential clear',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      var hasSaved = false;
      var failConsentRead = false;
      var setCalls = 0;

      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        methods.add(call.method);
        switch (call.method) {
          case 'hasSaved':
            return hasSaved;
          case 'teachingConsent':
            if (failConsentRead) {
              throw MissingPluginException('teachingConsent unavailable');
            }
            return <String, Object>{
              'hasSaved': hasSaved,
              'enabled': false,
              'generation': 0,
            };
          case 'setTeachingConsent':
            setCalls++;
            return true;
          default:
            return null;
        }
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );

      // 1. Unsaved credentials keep teaching consent off and disabled.
      final repo = MemoryRepository(ScheduleData(courses: [sample()]));
      await tester.pumpWidget(_buildPrivacyApp(repo: repo));
      await tester.pumpAndSettle();

      final toggle = find.byKey(_consentSwitchKey);
      final clearCreds = find.byKey(_clearCredentialsKey);
      await _reveal(tester, toggle);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isFalse);
      expect(find.text('需先保存校园账号密码'), findsOneWidget);
      expect(tester.widget<AppArrowPreference>(clearCreds).enabled, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('开启教务查询单独授权？'), findsNothing);
      expect(setCalls, 0);
      expect(methods, isNot(contains('takeForRecovery')));

      // 2. Consent read failure disables only consent toggle; hasSaved clear stays active.
      await tester.pumpWidget(const SizedBox());
      hasSaved = true;
      failConsentRead = true;
      await tester.pumpWidget(_buildPrivacyApp(repo: repo));
      await tester.pumpAndSettle();

      await _reveal(tester, toggle);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isFalse);
      expect(find.text('无法确认教务查询授权状态，暂不可修改'), findsOneWidget);
      expect(tester.widget<AppArrowPreference>(clearCreds).enabled, isTrue);
      expect(find.text('保留学校会话与离线课表'), findsOneWidget);
      expect(methods, isNot(contains('takeForRecovery')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'teaching consent requires confirmation to enable, cancels cleanly, and revokes independently',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var hasSaved = true;
      var consentEnabled = false;
      const generation = 7;
      var clearCalls = 0;
      var consentReads = 0;
      final setCalls = <Map<Object?, Object?>>[];

      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        switch (call.method) {
          case 'hasSaved':
            return hasSaved;
          case 'teachingConsent':
            consentReads++;
            return <String, Object>{
              'hasSaved': hasSaved,
              'enabled': consentEnabled,
              'generation': generation,
            };
          case 'setTeachingConsent':
            final args = Map<Object?, Object?>.from(
              call.arguments as Map<Object?, Object?>,
            );
            setCalls.add(args);
            if (args['generation'] != generation || !hasSaved) return false;
            consentEnabled = args['enabled'] == true;
            return true;
          case 'clear':
            clearCalls++;
            hasSaved = false;
            consentEnabled = false;
            return null;
          default:
            return null;
        }
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );

      final repo = MemoryRepository(ScheduleData(courses: [sample()]));
      await tester.pumpWidget(_buildPrivacyApp(repo: repo));
      await tester.pumpAndSettle();

      final toggle = find.byKey(_consentSwitchKey);
      final clearCreds = find.byKey(_clearCredentialsKey);
      await _reveal(tester, toggle);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(find.text('已关闭 · 仅限前台直连'), findsOneWidget);
      expect(find.textContaining('每次至多提交一次'), findsNothing);

      // Cancel confirmation dialog does not write.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('开启教务查询单独授权？'), findsOneWidget);
      expect(find.textContaining('每次至多提交一次'), findsAtLeastNWidgets(1));
      expect(find.textContaining('短信等学校验证仍由本人完成'), findsOneWidget);
      expect(find.textContaining('登录后仅准备可选学期'), findsOneWidget);
      expect(find.textContaining('不覆盖课表导入、通用登录或 WebVPN'), findsOneWidget);
      expect(find.textContaining('直连考试安排、课程成绩和体测成绩'), findsOneWidget);
      expect(find.textContaining('仅限本人前台主动直连'), findsOneWidget);
      expect(find.textContaining('关闭开关可单独撤销'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(setCalls, isEmpty);
      expect(consentEnabled, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);

      // Confirm writes with exact generation and re-reads via changes listener.
      final readsBeforeEnable = consentReads;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认授权'));
      await tester.pumpAndSettle();

      expect(setCalls, [
        {'generation': generation, 'enabled': true},
      ]);
      expect(consentReads, greaterThan(readsBeforeEnable));
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);
      expect(find.text('已开启 · 关闭仅撤销授权'), findsOneWidget);
      expect(find.text('已开启教务查询单独授权'), findsOneWidget);

      // Turning off revokes teaching consent alone without clearing saved credentials.
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(find.text('开启教务查询单独授权？'), findsNothing);
      expect(setCalls, [
        {'generation': generation, 'enabled': true},
        {'generation': generation, 'enabled': false},
      ]);
      expect(clearCalls, 0);
      expect(hasSaved, isTrue);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);
      expect(tester.widget<AppArrowPreference>(clearCreds).enabled, isTrue);
      expect(find.text('已撤销教务查询单独授权，已保存账密仍保留'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'account switch, credential clear, and session logout refresh teaching consent promptly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-teaching-consent-'),
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var hasSaved = true;
      var consentEnabled = true;
      var generation = 11;
      final setCalls = <Map<Object?, Object?>>[];

      messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        switch (call.method) {
          case 'hasSaved':
            return hasSaved;
          case 'teachingConsent':
            return <String, Object>{
              'hasSaved': hasSaved,
              'enabled': consentEnabled,
              'generation': generation,
            };
          case 'setTeachingConsent':
            final args = Map<Object?, Object?>.from(
              call.arguments as Map<Object?, Object?>,
            );
            setCalls.add(args);
            if (args['generation'] != generation || !hasSaved) return false;
            consentEnabled = args['enabled'] == true;
            return true;
          case 'save':
            hasSaved = true;
            consentEnabled = false;
            generation++;
            return null;
          case 'clear':
            hasSaved = false;
            consentEnabled = false;
            generation++;
            return null;
          default:
            return null;
        }
      });
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
        call,
      ) async {
        if (call.method == 'clearSession') {
          hasSaved = false;
          consentEnabled = false;
          generation++;
        }
        return null;
      });
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        if (folder!.existsSync()) await folder.delete(recursive: true);
      });

      final repo = MemoryRepository(ScheduleData(courses: [sample()]));
      await tester.pumpWidget(_buildPrivacyApp(repo: repo));
      await tester.pumpAndSettle();

      final toggle = find.byKey(_consentSwitchKey);
      final clearCreds = find.byKey(_clearCredentialsKey);
      final clearSession = find.byKey(_clearSessionKey);
      await _reveal(tester, toggle);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);

      // 1. Account save/replacement resets consent and bumps generation.
      await CampusNativeLogin.save(
        const CampusCredentials(
          account: '20260002',
          password: 'synthetic-password',
        ),
      );
      await tester.pumpAndSettle();

      expect(generation, 12);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);

      // Re-enabling sends the new generation.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认授权'));
      await tester.pumpAndSettle();
      expect(setCalls.last, {'generation': 12, 'enabled': true});
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);

      // 2. Clearing saved credentials disables and turns off consent while preserving courses.
      await _reveal(tester, clearCreds);
      await tester.tap(clearCreds);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认清除'));
      await tester.pumpAndSettle();

      await _reveal(tester, toggle);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isFalse);
      expect(find.text('需先保存校园账号密码'), findsOneWidget);
      expect(repo.value.courses, hasLength(1));

      // 3. Session logout also refreshes an active consent to disabled/off.
      await CampusNativeLogin.save(
        const CampusCredentials(
          account: '20260003',
          password: 'synthetic-password',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认授权'));
      await tester.pumpAndSettle();
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);

      await _reveal(tester, clearSession);
      await tester.tap(clearSession);
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('确认退出')));
      await tester.pumpAndSettle();
      for (
        var i = 0;
        i < 100 &&
            (!tester.widget<AppArrowPreference>(clearSession).enabled ||
                find.text('正在检查教务查询授权状态').evaluate().isNotEmpty);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pumpAndSettle();
      }
      expect(tester.widget<AppArrowPreference>(clearSession).enabled, isTrue);

      await _reveal(tester, toggle);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isFalse);
      expect(repo.value.courses, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'teaching consent blocks double taps, recovers from write failures, and rejects stale open dialog',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var hasSaved = true;
      var consentEnabled = false;
      var generation = 20;
      var setCount = 0;
      Completer<bool>? writeGate;
      var throwOnWrite = false;
      var commitBeforeThrow = false;
      var failConsentRead = false;

      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        switch (call.method) {
          case 'hasSaved':
            return hasSaved;
          case 'teachingConsent':
            if (failConsentRead) {
              throw PlatformException(code: 'CONSENT_READ_FAILED');
            }
            return <String, Object>{
              'hasSaved': hasSaved,
              'enabled': consentEnabled,
              'generation': generation,
            };
          case 'setTeachingConsent':
            setCount++;
            if (writeGate != null) {
              return writeGate.future;
            }
            final args = call.arguments as Map<Object?, Object?>;
            if (throwOnWrite) {
              if (commitBeforeThrow &&
                  args['generation'] == generation &&
                  hasSaved) {
                consentEnabled = args['enabled'] == true;
              }
              throw PlatformException(code: 'CONSENT_WRITE_FAILED');
            }
            if (args['generation'] != generation || !hasSaved) return false;
            consentEnabled = args['enabled'] == true;
            return true;
          case 'save':
            hasSaved = true;
            consentEnabled = false;
            generation++;
            return null;
          default:
            return null;
        }
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );

      final repo = MemoryRepository(ScheduleData(courses: [sample()]));
      await tester.pumpWidget(_buildPrivacyApp(repo: repo));
      await tester.pumpAndSettle();

      final toggle = find.byKey(_consentSwitchKey);
      final clearSession = find.byKey(_clearSessionKey);
      final clearCreds = find.byKey(_clearCredentialsKey);
      final clearSchedule = find.byKey(_clearScheduleKey);
      await _reveal(tester, toggle);

      // 1. In-flight write disables controls and blocks duplicate taps; false response restores off state.
      writeGate = Completer<bool>();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认授权'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(setCount, 1);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(find.text('正在保存教务查询授权状态'), findsOneWidget);
      expect(tester.widget<AppArrowPreference>(clearSession).enabled, isFalse);
      expect(tester.widget<AppArrowPreference>(clearCreds).enabled, isFalse);
      expect(tester.widget<AppArrowPreference>(clearSchedule).enabled, isFalse);

      await tester.tap(toggle);
      await tester.pump();
      expect(setCount, 1);

      writeGate.complete(false);
      writeGate = null;
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(find.text('未能开启教务查询授权，当前仍为关闭，请重试'), findsOneWidget);

      // 2. Exception after native commit reports the re-read state instead of claiming unchanged.
      throwOnWrite = true;
      commitBeforeThrow = true;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认授权'));
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);
      expect(find.text('当前已开启教务查询单独授权'), findsOneWidget);

      // 3. Exception during revoke with unchanged re-read keeps switch on and reports current state.
      commitBeforeThrow = false;
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isTrue);
      expect(find.text('未能撤销教务查询授权，当前仍为开启，请重试'), findsOneWidget);

      // 4. Account change while confirmation dialog is open rejects stale snapshot without writing.
      throwOnWrite = false;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      final writesBeforeStaleDialog = setCount;

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('开启教务查询单独授权？'), findsOneWidget);

      await CampusNativeLogin.save(
        const CampusCredentials(
          account: '20260004',
          password: 'synthetic-password',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('确认授权'));
      await tester.pumpAndSettle();
      expect(setCount, writesBeforeStaleDialog);
      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(find.text('已保存账密状态已变化，请确认后重试'), findsOneWidget);

      // 5. Write error plus re-read error reports unconfirmed status and disables toggle.
      throwOnWrite = true;
      failConsentRead = true;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认授权'));
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixSwitchPreference>(toggle).value, isFalse);
      expect(tester.widget<MiuixSwitchPreference>(toggle).enabled, isFalse);
      expect(find.text('操作结果未确认，请核对当前授权状态'), findsOneWidget);
      expect(find.text('无法确认教务查询授权状态，暂不可修改'), findsOneWidget);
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
      '320dp narrow viewport preserves layout, 48dp target, dialog scroll and semantics: ${scenario.name}',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.view.physicalSize = const Size(320, 720);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          var consentEnabled = false;
          const generation = 30;
          messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
            call,
          ) async {
            switch (call.method) {
              case 'hasSaved':
                return true;
              case 'teachingConsent':
                return <String, Object>{
                  'hasSaved': true,
                  'enabled': consentEnabled,
                  'generation': generation,
                };
              case 'setTeachingConsent':
                final args = call.arguments as Map<Object?, Object?>;
                if (args['generation'] != generation) return false;
                consentEnabled = args['enabled'] == true;
                return true;
              default:
                return null;
            }
          });
          addTearDown(
            () => messenger.setMockMethodCallHandler(
              CampusNativeLogin.channel,
              null,
            ),
          );

          await tester.pumpWidget(
            _buildPrivacyApp(
              repo: MemoryRepository(ScheduleData(courses: [sample()])),
              dark: scenario.dark,
              scale: scenario.scale,
              highContrast: scenario.hc,
              reduceMotion: scenario.reduce,
              blur: scenario.blur,
            ),
          );
          await tester.pumpAndSettle();

          final toggle = find.byKey(_consentSwitchKey);
          await _reveal(tester, toggle);
          final rect = tester.getRect(toggle);
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.right, lessThanOrEqualTo(320.5));

          final node = tester.getSemantics(toggle);
          expect(
            node,
            matchesSemantics(
              label:
                  '教务查询单独授权\n已关闭。仅限本人前台主动连接直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，登录后仅准备学期，不覆盖课表与 WebVPN',
              hasToggledState: true,
              isToggled: false,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
            ),
          );

          // Activate through accessibility action and confirm in narrow large-text dialog.
          node.owner!.performAction(node.id, ui.SemanticsAction.tap);
          await tester.pumpAndSettle();
          expect(find.text('开启教务查询单独授权？'), findsOneWidget);
          expect(find.text('确认授权'), findsOneWidget);
          expect(find.text('取消'), findsOneWidget);
          await tester.tap(find.text('确认授权'));
          await tester.pumpAndSettle();

          expect(tester.widget<MiuixSwitchPreference>(toggle).value, isTrue);
          expect(
            tester.getSemantics(toggle),
            matchesSemantics(
              label:
                  '教务查询单独授权\n已开启。仅限本人前台主动连接直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，登录后仅准备学期，不覆盖课表与 WebVPN，关闭可单独撤销',
              hasToggledState: true,
              isToggled: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
            ),
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
