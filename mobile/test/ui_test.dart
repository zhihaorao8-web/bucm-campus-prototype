import 'package:campus_schedule/application/campus_login_recovery.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/shell/school_clock.dart';
import 'package:campus_schedule/ui/common/app_info_disclosure.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'support/sample_course.dart';
import 'support/memory_schedule_repository.dart';
import 'support/memory_appearance.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/platform/app_platform.dart';

Widget app(
  MemoryRepository repo, {
  bool dark = false,
  double scale = 1,
  bool highContrast = false,
  double colorContrast = 0,
  bool reduceMotion = false,
  LibrarySeatReader? libraryReader,
  SchoolSessionController? schoolSession,
  PinnedDockFeature pinnedDockFeature = PinnedDockFeature.none,
  MemoryAppearanceRepository? appearanceRepository,
  DateTime? now,
}) => ProviderScope(
  overrides: [
    if (schoolSession != null)
      schoolSessionControllerProvider.overrideWithValue(schoolSession),
    if (now != null) schoolTimeSourceProvider.overrideWithValue(() => now),
    ambientMotionEnabledProvider.overrideWithValue(false),
    repositoryProvider.overrideWithValue(repo),
    appearanceRepositoryProvider.overrideWithValue(
      appearanceRepository ??
          MemoryAppearanceRepository(
            AppearanceSettings(
              contrast: colorContrast,
              pinnedDockFeature: pinnedDockFeature,
            ),
          ),
    ),
    appInfoProvider.overrideWith(
      (ref) async => const AppPlatformInfo(
        version: 'test',
        build: '7',
        sdk: 36,
        systemAccent: 0xff00897b,
      ),
    ),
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
    home: AppShell(libraryReader: libraryReader),
  ),
);

class _TestSession implements SchoolSessionController {
  int clears = 0;

  @override
  Future<void> clearSession() async {
    clears++;
    invalidateSchoolSession();
  }
}

void main() {
  group('More 03', () {
    late _TestSession session;
    late MemoryRepository repo;
    var saved = false;
    var reads = 0;

    Future<void> showMore(WidgetTester tester, {double scale = 1}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 880);
      addTearDown(tester.view.reset);
      session = _TestSession();
      repo = MemoryRepository(ScheduleData(courses: [sample()]));
      saved = false;
      reads = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        expect(call.method, 'hasSaved');
        reads++;
        return saved;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );
      await tester.pumpWidget(
        app(
          repo,
          scale: scale,
          now: DateTime(2026, 9, 8),
          schoolSession: session,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    Future<bool> login() => CampusLoginCoordinator.run(
      CampusLoginTarget.teaching,
      () async => true,
    );

    testWidgets(
      'More fits the account card below the inline title without reading credentials',
      (tester) async {
        await showMore(tester);
        final card = tester.getRect(
          find.byKey(const ValueKey('more-campus-account-card')),
        );
        final settings = tester.getRect(
          find.byKey(const ValueKey('more-settings-button')),
        );
        expect(card.top, greaterThanOrEqualTo(settings.bottom));
        expect(card.height, 168);
        expect(card.width, 352);
        expect(find.text('未登录'), findsOneWidget);
        expect(reads, 0);
      },
    );

    testWidgets('More stacks services and sync buttons at large text sizes', (
      tester,
    ) async {
      await showMore(tester, scale: 2);
      final seat = find.byKey(const ValueKey('more-library-seat'));
      final exam = find.byKey(const ValueKey('settings-teaching-exam'));
      expect(
        tester.getBottomLeft(seat).dy,
        lessThan(tester.getTopLeft(exam).dy),
      );
      final recordings = find.byKey(
        const ValueKey('settings-import-recordings'),
      );
      await tester.scrollUntilVisible(
        recordings,
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('more-page')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(recordings).dy,
        greaterThan(
          tester
              .getBottomLeft(
                find.byKey(const ValueKey('settings-import-schedule')),
              )
              .dy,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'More ignores cancelled or stale logins and clears on external logout',
      (tester) async {
        await showMore(tester);
        await CampusLoginCoordinator.run(
          CampusLoginTarget.teaching,
          () async => false,
        );
        final stale = login();
        invalidateSchoolSession();
        expect(await stale, isFalse);
        await tester.pumpAndSettle();
        expect(find.text('未登录'), findsOneWidget);
        await login();
        await tester.pumpAndSettle();
        expect(find.text('已登录'), findsOneWidget);
        invalidateSchoolSession();
        await tester.pumpAndSettle();
        expect(find.text('登录校园账号'), findsOneWidget);
        expect(reads, 0);
      },
    );

    testWidgets(
      'More logout requires confirmation and preserves the offline timetable',
      (tester) async {
        await showMore(tester);
        await login();
        await tester.pumpAndSettle();
        await press(tester, '退出登录');
        expect(find.text('离线课表'), findsOneWidget);
        await press(tester, '取消');
        expect(session.clears, 0);
        expect(find.text('已登录'), findsOneWidget);
        await press(tester, '退出登录');
        await press(tester, '确认退出');
        expect(session.clears, 1);
        expect(reads, 1);
        expect(find.text('已清除本机学校会话'), findsOneWidget);
        expect(find.text('登录校园账号'), findsOneWidget);
        expect(repo.value.courses, hasLength(1));
      },
    );

    testWidgets('More does not announce logout success if credentials remain', (
      tester,
    ) async {
      await showMore(tester);
      saved = true;
      await login();
      await tester.pumpAndSettle();
      await press(tester, '退出登录');
      await press(tester, '确认退出');
      expect(find.textContaining('已保存的账密清理未完成'), findsOneWidget);
      expect(find.text('已清除本机学校会话'), findsNothing);
    });
  });
  testWidgets('Today switches the active term through the week chip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      app(
        MemoryRepository(
          ScheduleData(
            courses: [
              sample(name: '合成甲课'),
              sample(id: 'second', name: '合成乙课', term: '2025-2026-2'),
            ],
          ),
        ),
        now: DateTime(2026, 9, 7, 9),
      ),
    );
    await tester.pumpAndSettle();
    final focus = find.byKey(const ValueKey('today-focus'));
    final chip = find.byKey(const ValueKey('today-select-term'));
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
    expect(
      find.descendant(of: focus, matching: find.text('合成甲课')),
      findsOneWidget,
    );
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025-2026-2 学期').hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: focus, matching: find.text('合成乙课')),
      findsOneWidget,
    );
    expect(find.text('合成甲课'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final pinned in [PinnedDockFeature.none, PinnedDockFeature.library]) {
    testWidgets(
      '320dp demo shows the next day, time, entire name and location before scrolling ($pinned)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(
            MemoryRepository(const ScheduleData()),
            scale: 1.5,
            pinnedDockFeature: pinned,
            now: DateTime(2026, 9, 8, 20, 30),
          ),
        );
        await tester.pumpAndSettle();
        final preview = find.text('先体验合成示例');
        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        await tester.tap(preview);
        await tester.pumpAndSettle();
        final focus = find.byKey(const ValueKey('today-focus'));
        expect(Scrollable.of(tester.element(focus)).position.pixels, 0);
        final top = tester
            .getRect(find.byKey(const ValueKey('topbar-0')))
            .bottom;
        final bottom = tester.getRect(find.byType(GlassNavigation)).top;
        for (final label in ['明天 · 9月9日', '10:30', '示例课程：阅读讨论', '示例研讨室']) {
          final field = find.descendant(of: focus, matching: find.text(label));
          final rect = tester.getRect(field);
          expect(rect.top, greaterThanOrEqualTo(top), reason: label);
          expect(rect.bottom, lessThanOrEqualTo(bottom), reason: label);
          expect(tester.widget<Text>(field).maxLines, isNull);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'switching tabs preserves each page position without transferring scroll offset',
    (tester) async {
      tester.view.physicalSize = const Size(390, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(MemoryRepository(ScheduleData(courses: [sample()])), scale: 1.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const PageStorageKey('timetable-page')),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ScrollView>(
              find.byKey(const PageStorageKey('timetable-page')),
            )
            .controller!
            .offset,
        greaterThan(100),
      );
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CustomScrollView>(
              find.byKey(const PageStorageKey('more-page')),
            )
            .controller!
            .offset,
        0,
      );
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ScrollView>(
              find.byKey(const PageStorageKey('timetable-page')),
            )
            .controller!
            .offset,
        greaterThan(100),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final contrast in [0.0, .5, 1.0]) {
    testWidgets(
      'high contrast uses opaque dock and reduced motion keeps tabs operable: app=$contrast',
      (tester) async {
        await tester.pumpWidget(
          app(
            MemoryRepository(const ScheduleData()),
            highContrast: contrast == 0,
            colorContrast: contrast,
            reduceMotion: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<BackdropFilter>(find.byKey(const ValueKey('dock-blur')))
              .enabled,
          isFalse,
        );
        final filter = tester.widget<BackdropFilter>(
          find.byKey(const ValueKey('dock-blur')),
        );
        final material =
            (filter.child! as DecoratedBox).decoration as BoxDecoration;
        expect(material.color!.a, 1);
        expect(material.gradient, isNull);
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
              .properties
              .selected,
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'floating glass dock has real blur, safe hit targets and reachable page end',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsAtLeastNWidgets(2));
      final dock = tester.getRect(find.byKey(const ValueKey('dock-blur')));
      expect(dock.left, greaterThan(0));
      expect(dock.right, lessThan(390));
      expect(dock.bottom, lessThanOrEqualTo(832));
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      for (var i = 0; i < 3; i++) {
        final bounds = tester.getSize(find.byKey(ValueKey('tab-$i')));
        expect(bounds.width, greaterThanOrEqualTo(48));
        expect(bounds.height, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      final selected = tester.widget<Semantics>(
        find.byKey(const ValueKey('tab-2')),
      );
      expect(selected.properties.selected, isTrue);
      final footer = find.byKey(const ValueKey('settings-import-recordings'));
      await tester.scrollUntilVisible(
        footer,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('more-page')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(footer);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(footer).bottom,
        lessThan(tester.getRect(find.byKey(const ValueKey('dock-blur'))).top),
      );
      expect(find.byType(GlassNavigation), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'empty, preview, navigation, course details and restore ${dark ? 'dark' : 'light'}',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = MemoryRepository(const ScheduleData());
        await tester.pumpWidget(app(repo, dark: dark));
        await tester.pumpAndSettle();
        expect(find.text('从学校导入课表'), findsOneWidget);
        expect(find.text('默认不保存密码'), findsOneWidget);
        expect(find.textContaining('本机加密保存'), findsNothing);
        await tester.tap(find.byType(AppInfoDisclosure));
        await tester.pumpAndSettle();
        expect(find.text('密码保存说明'), findsOneWidget);
        expect(
          find.textContaining('仅在本人勾选、完成学校全部验证并匹配本次服务回跳后，才在本机加密保存一组账号密码'),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.textContaining('应用不保存你的密码'), findsNothing);
        await tester.tap(find.text('先体验合成示例'));
        await tester.pumpAndSettle();
        expect(find.textContaining('合成示例 · 非本人课表'), findsOneWidget);
        expect(repo.value.courses, isEmpty);
        await tester.tap(find.text('课表').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('第 10 周'), findsOneWidget);
        await tester.tap(find.text('日'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('示例课程：中医基础').first);
        await tester.pumpAndSettle();
        expect(find.text('示例教师'), findsOneWidget);
        await tester.tap(find.text('完成'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('退出示例'));
        await tester.pumpAndSettle();
        expect(find.text('从学校导入课表'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  for (final scale in [1.5, 2.0]) {
    testWidgets(
      'small phone and large system text ($scale) keep 3-slot and 4-slot navigation labels usable',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(MemoryRepository(const ScheduleData()), scale: scale),
        );
        await tester.pumpAndSettle();
        for (final label in GlassNavigation.labels) {
          expect(find.text(label), findsWidgets);
        }
        await tester.drag(
          find.byKey(const PageStorageKey('empty-page-0')),
          const Offset(0, -240),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('先体验合成示例'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);
        expect(find.byKey(const ValueKey('more-campus-login')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('more-settings-button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-route-应用设置')),
          findsOneWidget,
        );
        expect(find.text('外观设置'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());

        // 4-slot dock with pinned library also fits 320dp and large text.
        await tester.pumpWidget(
          app(
            MemoryRepository(const ScheduleData()),
            scale: scale,
            pinnedDockFeature: PinnedDockFeature.library,
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 4; i++) {
          final bounds = tester.getSize(find.byKey(ValueKey('tab-$i')));
          expect(bounds.width, greaterThanOrEqualTo(48));
          expect(bounds.height, greaterThanOrEqualTo(48));
        }
        for (final label in GlassNavigation.labelsFor(
          PinnedDockFeature.library,
        )) {
          expect(find.text(label), findsWidgets);
        }
        await tester.ensureVisible(find.text('先体验合成示例'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('先体验合成示例'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(find.text('合成示例模式'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('tab-3')));
        await tester.pumpAndSettle();
        expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
