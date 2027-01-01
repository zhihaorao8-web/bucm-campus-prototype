import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:campus_schedule/main.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/config/runtime_config.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/common/acrylic_surface.dart';
import 'package:campus_schedule/ui/common/app_icon_controls.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_info_disclosure.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/settings/app_settings_page.dart';
import 'package:campus_schedule/ui/settings/project_info_page.dart';
import 'package:campus_schedule/ui/settings/settings_scaffold.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'package:flutter_miuix/miuix.dart';
import 'support/sample_course.dart';
import 'support/memory_schedule_repository.dart';
import 'support/campus_login_webview.dart';
import 'support/memory_appearance.dart';
import 'ui_test.dart' show app;

Future<void> reveal(WidgetTester tester, Finder target) async {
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
    expect(ClassroomLibrary.shared.revision, 0);
    expect(ClassroomPlaybackProgressStore.shared.revision, 0);
  });
  test('campus login permits only HTTPS CAS and the selected service', () {
    const target = CampusLoginTarget.portal;
    expect(target.allows('https://cas.bucm.edu.cn/cas/login'), isTrue);
    expect(
      campusCasForm(
        'https://cas.bucm.edu.cn/cas//login?service=https%3A%2F%2Fi.bucm.edu.cn%2Ftp_up%2F',
      ),
      isTrue,
    );
    expect(campusCasForm('https://cas.bucm.edu.cn/cas/logout'), isFalse);
    expect(target.isDestination('https://i.bucm.edu.cn/tp_nup/'), isTrue);
    expect(target.isDestination('https://cas.bucm.edu.cn/cas/login'), isFalse);
    expect(target.isDestination('https://i.bucm.edu.cn/'), isFalse);
    const teaching = CampusLoginTarget.teaching;
    expect(teaching.loginEntry, SchoolEndpoints.teachingCasLogin);
    expect(teaching.allows(teaching.loginEntry), isTrue);
    expect(target.loginEntry, target.entry);
    expect(teaching.allows('https://cas.bucm.edu.cn/cas/login'), isTrue);
    expect(teaching.isDestination('https://jw.bucm.edu.cn/'), isTrue);
    expect(
      teaching.isDestination('https://cas.bucm.edu.cn/cas/login'),
      isFalse,
    );
    expect(teaching.allows('http://jw.bucm.edu.cn/'), isFalse);
    expect(teaching.allows('https://i.bucm.edu.cn/tp_nup/'), isFalse);
    expect(
      teaching.upgradeSameHostHttps('http://jw.bucm.edu.cn/jsxsd/').toString(),
      'https://jw.bucm.edu.cn/jsxsd/',
    );
    expect(
      teaching
          .upgradeSameHostHttps('http://jw.bucm.edu.cn:80/a?x=1')
          .toString(),
      'https://jw.bucm.edu.cn/a?x=1',
    );
    for (final blockedUpgrade in [
      'https://jw.bucm.edu.cn/',
      'http://@jw.bucm.edu.cn/',
      'http://jw.bucm.edu.cn:8080/',
      'http://i.bucm.edu.cn/',
    ]) {
      expect(
        teaching.upgradeSameHostHttps(blockedUpgrade),
        isNull,
        reason: blockedUpgrade,
      );
    }
    expect(
      CampusLoginTarget.portal.upgradeSameHostHttps('http://i.bucm.edu.cn/'),
      isNull,
    );
    expect(
      CampusLoginTarget.library.upgradeSameHostHttps(
        'http://kjyy.bucm.edu.cn/',
      ),
      isNull,
    );
    expect(
      CampusLoginTarget.vpn.upgradeSameHostHttps('http://webvpn.bucm.edu.cn/'),
      isNull,
    );
    const library = CampusLoginTarget.library;
    expect(library.allows('https://kjyy.bucm.edu.cn/#/ic/home'), isTrue);
    expect(library.allows('https://cas.bucm.edu.cn/cas/login'), isTrue);
    expect(library.allows('http://kjyy.bucm.edu.cn/'), isFalse);
    expect(library.allows('https://kjyy.bucm.edu.cn:444/'), isFalse);
    expect(library.allows('https://jw.bucm.edu.cn/'), isFalse);
    expect(library.isDestination('https://kjyy.bucm.edu.cn/#/ic/home'), isTrue);
    expect(library.isDestination('https://cas.bucm.edu.cn/cas/login'), isFalse);
    expect(library.asyncReadiness, isTrue);
    expect(library.readinessScript, contains('/ic-web/seatMenu'));
    expect(
      campusLoginTargetFor(
        'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fkjyy.bucm.edu.cn%2F',
        CampusLoginTarget.portal,
      ),
      CampusLoginTarget.library,
    );
    for (final address in [
      'http://i.bucm.edu.cn/tp_nup/',
      'https://@cas.bucm.edu.cn/cas/login',
      'https://cas.bucm.edu.cn:444/cas/login',
      'https://cas.bucm.edu.cn.example/cas/login',
      'https://jw.bucm.edu.cn/',
      'wxwork://login',
    ]) {
      expect(target.allows(address), isFalse, reason: address);
    }
  });

  testWidgets(
    'More login keeps the official page until teaching service is ready',
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(MemoryRepository(const ScheduleData()), dark: true, scale: 2),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      final login = find.text('登录校园账号');
      await reveal(tester, login);
      await tester.tap(login);
      await tester.pump();
      final view = platform.views.single;
      expect(
        view.params.initialUrlRequest?.url.toString(),
        SchoolEndpoints.teachingCasLogin,
      );
      const cas = 'https://cas.bucm.edu.cn/cas/login';
      view.visit(cas);
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录'), findsOneWidget);
      expect(find.text('账号密码'), findsOneWidget);
      expect(view.controller.scripts.single, contains('a#password_login'));
      await tester.tap(find.widgetWithText(ChoiceChip, '手机号'));
      await tester.pumpAndSettle();
      expect(
        view.controller.scripts.last,
        contains("querySelector('a#loginByMobile').click()"),
      );
      const redirected = 'http://jw.bucm.edu.cn/jsxsd/';
      const upgraded = 'https://jw.bucm.edu.cn/jsxsd/';
      expect(await view.navigate(redirected), NavigationActionPolicy.CANCEL);
      expect(view.controller.loads, [upgraded]);
      final scriptsBeforeRedirect = view.controller.scripts.length;
      view.params.onLoadStart?.call(view.web, WebUri(redirected));
      view.failLoad(redirected);
      view.params.onLoadStop?.call(view.web, WebUri(redirected));
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsNothing);
      expect(view.controller.scripts, hasLength(scriptsBeforeRedirect));

      view.visit(upgraded);
      await tester.pump();
      expect(find.text('校园账号登录'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsOneWidget,
      );
      view.controller.ready = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('校园账号登录成功'), findsOneWidget);
      expect(find.text('已登录'), findsOneWidget);
      expect(find.byKey(const ValueKey('more-campus-logout')), findsOneWidget);
      expect(find.text('未完成登录，可重新尝试。'), findsNothing);
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).behavior,
        SnackBarBehavior.floating,
      );
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('campus login retries a timeout and exits on cancellation', (
    tester,
  ) async {
    final platform = CampusLoginTestPlatform();
    final previous = InAppWebViewPlatform.instance;
    InAppWebViewPlatform.instance = platform;
    if (previous != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previous);
    }
    final outcomes = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => outcomes.add(
              await openCampusLogin(
                context,
                target: CampusLoginTarget.vpn,
                reason: '继续访问教务系统',
              ),
            ),
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 26));
    await tester.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(platform.views, hasLength(2));
    platform.views.last.visit('https://cas.bucm.edu.cn/cas/login');
    await tester.pumpAndSettle();
    expect(find.text('用另一台设备的企业微信扫描官方页面二维码。'), findsOneWidget);
    expect(platform.views.last.controller.scripts, isEmpty);
    final vpn = platform.views.last;
    vpn.controller.execute = (source) => source == campusVpnLoginScript;
    vpn.visit(CampusLoginTarget.vpn.entry, loaded: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 26));
    expect(find.text('重试'), findsNothing);
    expect(find.byType(CampusLoginPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(outcomes, [false]);
    await tester.tap(find.text('打开'));
    await tester.pump();
    platform.views.last.controller.execute = (source) =>
        source == campusVpnLoginScript;
    await tester.pump(const Duration(seconds: 26));
    await tester.pumpAndSettle();
    expect(find.text('重试'), findsNothing);
    expect(find.byType(CampusLoginPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  for (final pageRead in [false, true]) {
    testWidgets(
      'course import waits for another click after login (page read: $pageRead)',
      (tester) async {
        final platform = CampusLoginTestPlatform();
        final previous = InAppWebViewPlatform.instance;
        InAppWebViewPlatform.instance = platform;
        if (previous != null) {
          addTearDown(() => InAppWebViewPlatform.instance = previous);
        }
        final course = sample();
        final repo = MemoryRepository(ScheduleData(courses: [course]));
        await tester.pumpWidget(app(repo));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('刷新课表'));
        await tester.tap(find.text('刷新课表'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('导入课表'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('import-open-school-page')),
          findsOneWidget,
        );
        final importer = platform.views.single;
        final controller = importer.controller;
        await tester.tap(find.byKey(const ValueKey('import-route')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.text('教务系统（校内）'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        const teaching = CampusLoginTarget.teaching;
        const cas =
            'https://cas.bucm.edu.cn/cas/login'
            '?service=https%3A%2F%2Fjw.bucm.edu.cn%2F';
        expect(controller.loads, [teaching.entry]);
        importer.visit(cas);
        await tester.pumpAndSettle();
        expect(find.text('自动导入'), findsNothing);
        expect(find.text('页面读取（备用）'), findsNothing);
        final action = find.text('登录校园账号');
        await tester.tap(action);
        await tester.pump();
        platform.views.last.visit(cas);
        await tester.pumpAndSettle();
        expect(find.byType(CampusLoginPage), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('已取消登录，离线课表保留。'), findsOneWidget);
        expect(controller.loads, [teaching.entry]);
        expect(controller.scripts, isEmpty);

        await tester.tap(action);
        await tester.pump();
        final login = platform.views.last;
        login.controller.ready = true;
        login.visit(teaching.entry);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(login.controller.scripts, hasLength(1));
        expect(controller.loads, [teaching.entry, teaching.entry]);
        expect(controller.scripts, isEmpty);
        importer.visit(teaching.entry);
        importer.visit(teaching.entry);
        await tester.pumpAndSettle();
        expect(controller.scripts, isEmpty);
        expect(repo.value.courses, [course]);
        await tester.runAsync(() async {
          final operation = Completer<void>();
          controller.execute = (_) {
            if (!operation.isCompleted) operation.complete();
            return pageRead
                ? {'full': false, 'refreshing': true}
                : {'state': 'waiting'};
          };
          await tester.tap(find.text(pageRead ? '页面读取（备用）' : '自动导入'));
          await operation.future.timeout(const Duration(seconds: 5));
        });
        await tester.pump();
        expect(controller.scripts.length, 1);
        expect(repo.value.courses, [course]);
        if (pageRead) {
          expect(find.textContaining('学校课表仍在刷新'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }
  testWidgets('WebVPN sign-in at its root is recognized before page reading', (
    tester,
  ) async {
    final platform = CampusLoginTestPlatform();
    final previous = InAppWebViewPlatform.instance;
    InAppWebViewPlatform.instance = platform;
    if (previous != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previous);
    }
    await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从学校导入课表'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final view = platform.views.single;
    view.controller.execute = (source) => source == campusVpnLoginScript;
    view.visit(CampusLoginTarget.vpn.entry, loaded: false);
    await tester.pumpAndSettle();
    expect(find.text('需要登录'), findsOneWidget);
    await tester.tap(find.text('登录校园账号'));
    await tester.pump();
    platform.views.last.visit('https://webvpn.bucm.edu.cn/login');
    await tester.pumpAndSettle();
    expect(find.text('登录后返回课表导入'), findsOneWidget);
    expect(view.controller.scripts, [campusVpnLoginScript]);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  testWidgets(
    'campus login retries default password tab on loadStop and ignores stale WebView',
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final outcomes = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => outcomes.add(
                await openCampusLogin(
                  context,
                  target: CampusLoginTarget.portal,
                  reason: '登录后返回设置',
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      final first = platform.views.single;
      const cas =
          'https://cas.bucm.edu.cn/cas//login'
          '?service=https%3A%2F%2Fi.bucm.edu.cn%2Ftp_up%2F';
      var calls = 0;
      first.controller.execute = (_) => ++calls > 1;
      first.visit(cas, loaded: false);
      first.params.onLoadStop?.call(first.web, WebUri(cas));
      await tester.pumpAndSettle();
      expect(
        first.controller.scripts.where((s) => s.contains('a#password_login')),
        hasLength(2),
      );
      expect(find.widgetWithText(ChoiceChip, '账号密码'), findsOneWidget);

      first.failLoad(cas);
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(platform.views, hasLength(2));
      final second = platform.views.last;

      first.controller.ready = true;
      first.visit(CampusLoginTarget.portal.entry);
      await tester.pump(const Duration(seconds: 1));
      expect(outcomes, isEmpty);
      expect(find.byType(CampusLoginPage), findsOneWidget);

      second.controller.ready = true;
      second.visit(CampusLoginTarget.portal.entry);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(find.byType(CampusLoginPage), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'course import waits for loadStop before returning to manual controls',
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('从学校导入课表'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final importer = platform.views.single;
      final controller = importer.controller;
      await tester.tap(find.byKey(const ValueKey('import-route')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('教务系统（校内）'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      const teaching = CampusLoginTarget.teaching;
      importer.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      await tester.tap(find.text('登录校园账号'));
      await tester.pump();
      final login = platform.views.last;
      login.controller.ready = true;
      login.visit(teaching.entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('校园账号登录成功，正在返回教务系统'), findsOneWidget);
      expect(find.text('校园账号登录成功，正在返回教务系统。'), findsOneWidget);

      importer.visit(teaching.entry, loaded: false);
      await tester.pump();
      expect(controller.scripts, isEmpty);
      expect(find.text('校园账号登录成功，正在返回教务系统。'), findsOneWidget);

      importer.params.onLoadStop?.call(importer.web, WebUri(teaching.entry));
      await tester.pumpAndSettle();
      expect(find.text('已登录 · 请再次点击导入'), findsOneWidget);
      expect(controller.scripts, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  for (final scale in [1.0, 1.5]) {
    testWidgets('settings reverse keyboard focus clears the header: $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final nodes = List.generate(10, (_) => FocusNode());
      addTearDown(() {
        for (final node in nodes) {
          node.dispose();
        }
      });
      const settings = AppearanceSettings();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(settings),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.dark, settings: settings),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(top: 24, bottom: 20),
                textScaler: TextScaler.linear(scale),
              ),
              child: MiuixThemeBridge(child: child!),
            ),
            home: SettingsScaffold(
              title: '设置合成测试',
              children: [
                for (var i = 0; i < nodes.length; i++)
                  settingsGroup([
                    ListTile(
                      key: ValueKey('focus-setting-$i'),
                      focusNode: nodes[i],
                      title: Text('设置项目 $i'),
                      onTap: () {},
                    ),
                  ]),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final last = find.byKey(const ValueKey('focus-setting-9'));
      await tester.scrollUntilVisible(last, 180);
      await Scrollable.ensureVisible(tester.element(last));
      nodes.last.requestFocus();
      await tester.pumpAndSettle();
      for (var i = nodes.length - 2; i >= 0; i--) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
        await tester.pumpAndSettle();
        expect(
          nodes[i].hasFocus,
          isTrue,
          reason:
              'setting $i; focused: ${nodes.indexWhere((node) => node.hasFocus)}',
        );
        final tile = tester.getRect(find.byKey(ValueKey('focus-setting-$i')));
        final header = tester.getRect(find.byType(AppAdaptiveTopBar));
        expect(tile.top, greaterThanOrEqualTo(header.bottom - .5));
        expect(tile.bottom, lessThanOrEqualTo(700.5));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final scale in [1.0, 1.5]) {
    testWidgets('settings homepage reveal clears the header: $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(MemoryRepository(const ScheduleData()), dark: true, scale: scale),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const PageStorageKey('more-page')),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      final appearance = find.text('外观设置');
      await reveal(tester, appearance);
      await Scrollable.ensureVisible(tester.element(appearance));
      await tester.pumpAndSettle();
      final header = tester.getRect(
        find.descendant(
          of: find.byType(AppSettingsPage),
          matching: find.byType(AppAdaptiveTopBar),
        ),
      );
      expect(
        tester.getRect(appearance).top,
        greaterThanOrEqualTo(header.bottom),
      );
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-route-外观设置')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final mode in ['glass', 'no-blur', 'no-glass', 'system-contrast']) {
    testWidgets('settings surfaces and scrolled header: $mode', (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = AppearanceSettings(
        blur: mode != 'no-blur',
        glass: mode != 'no-glass',
      );
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(settings),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.dark, settings: settings),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                highContrast: mode == 'system-contrast',
                textScaler: const TextScaler.linear(1.5),
              ),
              child: MiuixThemeBridge(child: child!),
            ),
            home: SettingsScaffold(
              title: '设置合成测试',
              scrollController: scroll,
              children: [
                for (var i = 0; i < 12; i++)
                  settingsGroup([ListTile(title: Text('设置项目 $i'))]),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final header = find.byType(AppAdaptiveTopBar);
      expect(tester.widget<AppAdaptiveTopBar>(header).blurred, mode == 'glass');
      final surface = find.byType(CourseSurface).first;
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: surface,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      expect(decoration.gradient != null, mode == 'glass');
      expect(
        tester.widget<AppAdaptiveTopBar>(header).blurTintAlpha,
        closeTo(.04, .001),
      );
      scroll.jumpTo(40);
      await tester.pumpAndSettle();
      final midpoint = tester.widget<AppAdaptiveTopBar>(header);
      expect(midpoint.blurTintAlpha, closeTo(.42, .001));
      scroll.jumpTo(41);
      await tester.pumpAndSettle();
      expect(tester.widget<AppAdaptiveTopBar>(header), same(midpoint));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      final saturated = tester.widget<AppAdaptiveTopBar>(header);
      expect(saturated.blurTintAlpha, closeTo(.8, .001));
      scroll.jumpTo(100);
      await tester.pumpAndSettle();
      expect(tester.widget<AppAdaptiveTopBar>(header), same(saturated));
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppAdaptiveTopBar>(header).blurTintAlpha,
        closeTo(.04, .001),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  test('build identity distinguishes unknown, clean and modified sources', () {
    expect(const AppPlatformInfo().name, '小杏er');
    expect(const AppPlatformInfo().sourceLabel, '源码未知');
    expect(const AppPlatformInfo(source: 'untrusted text').sourceLabel, '源码未知');
    const sha = '0123456789abcdef0123456789abcdef01234567';
    expect(const AppPlatformInfo(source: sha).sourceLabel, '源码 01234567');
    expect(
      const AppPlatformInfo(source: '$sha-modified').sourceLabel,
      '源码 01234567 · 含未提交修改',
    );
  });
  testWidgets(
    'settings exposes new sync card, retries partial logout and preserves separate session/course confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MemoryRepository(
        ScheduleData(courses: [sample()], summary: '合成导入摘要'),
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final folder = Directory.systemTemp.createTempSync(
        'synthetic-logout-ui-',
      );
      final firstReply = (await tester.runAsync(
        () async => Completer<void>(),
      ))!;
      var sessionClears = 0;
      var reads = 0;
      var localFailure = false;
      bool? hasSaved = true;
      messenger.setMockMethodCallHandler(paths, (_) async {
        if (localFailure) throw PlatformException(code: 'IO');
        return folder.path;
      });
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'teachingConsent') return null;
        expect(call.method, 'hasSaved');
        reads++;
        return hasSaved;
      });
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
        call,
      ) async {
        expect(call.method, 'clearSession');
        sessionClears++;
        if (sessionClears == 1) {
          await firstReply.future;
          hasSaved = false;
          throw PlatformException(
            code: 'WEBVIEW_CLEAR',
            message: 'synthetic-detail',
          );
        }
        if (sessionClears == 2) {
          hasSaved = true;
          throw PlatformException(code: 'CREDENTIAL_CLEAR');
        }
        if (sessionClears == 3) throw PlatformException(code: 'UNKNOWN');
        hasSaved = sessionClears == 4 ? null : false;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        folder.deleteSync(recursive: true);
      });
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('schedule-sync-card')), findsOneWidget);
      expect(find.text('刷新课表'), findsOneWidget);
      expect(find.text('更新时间未知'), findsOneWidget);
      for (final removed in [
        '体验合成示例',
        '导入结果',
        '合成导入摘要',
        '外观设置',
        '隐私与数据',
        '登录与隐私',
        '退出学校会话',
        '清空本地课表',
      ]) {
        expect(find.text(removed), findsNothing);
      }
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      expect(find.text('外观设置'), findsOneWidget);
      expect(find.text('隐私与数据'), findsOneWidget);
      expect(find.text('学校会话与本地课表'), findsOneWidget);
      expect(find.text('登录与隐私'), findsNothing);
      expect(find.text('退出学校会话'), findsNothing);
      expect(find.text('清空本地课表'), findsNothing);
      await reveal(tester, find.byKey(const ValueKey('privacy-data-entry')));
      await tester.tap(find.byKey(const ValueKey('privacy-data-entry')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-route-隐私与数据')),
        findsOneWidget,
      );
      expect(find.text('默认不保存密码 · 凭据仅存本机'), findsOneWidget);
      expect(find.textContaining('本次服务回跳'), findsNothing);
      await tester.tap(find.byType(AppInfoDisclosure));
      await tester.pumpAndSettle();
      expect(find.text('凭据与授权说明'), findsOneWidget);
      expect(
        find.textContaining(
          '默认不保存密码；仅在本人勾选、完成学校全部验证并匹配本次服务回跳后，在本机加密保存一组账号密码，手机号登录不保存账号密码。',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('课表与凭据不会上传至开发者服务器'), findsOneWidget);
      expect(find.textContaining('教务查询须单独授权'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('学校会话'), findsOneWidget);
      expect(find.text('本地数据'), findsOneWidget);
      final credentialsControl = find.descendant(
        of: find.byKey(const ValueKey('privacy-clear-credentials')),
        matching: find.byType(MiuixBasicComponent),
      );
      expect(
        tester
            .widget<AppArrowPreference>(
              find.byKey(const ValueKey('privacy-clear-credentials')),
            )
            .enabled,
        isTrue,
      );
      expect(
        tester.widget<MiuixBasicComponent>(credentialsControl).enabled,
        isTrue,
      );
      expect(find.text('保留学校会话与离线课表'), findsOneWidget);

      await reveal(tester, find.text('退出学校会话'));
      await tester.tap(find.text('退出学校会话'));
      await tester.pumpAndSettle();
      expect(find.text('退出学校会话？'), findsOneWidget);
      expect(find.text('将清除'), findsOneWidget);
      expect(find.textContaining('录播目录和本机观看进度'), findsOneWidget);
      expect(find.text('会保留'), findsOneWidget);
      expect(find.text('离线课表'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(sessionClears, 0);
      expect(repo.value.courses.length, 1);
      final session = find.byKey(const ValueKey('privacy-clear-session'));
      final credentials = find.byKey(
        const ValueKey('privacy-clear-credentials'),
      );
      final schedule = find.byKey(const ValueKey('privacy-clear-schedule'));
      bool enabled(Finder row) =>
          tester.widget<AppArrowPreference>(row).enabled;
      Future<void> logout({bool cancel = false}) async {
        await reveal(tester, session);
        await tester.tap(session);
        await tester.pumpAndSettle();
        expect(find.text('退出学校会话？'), findsOneWidget);
        if (cancel) {
          await tester.tap(find.text('取消'));
          await tester.pumpAndSettle();
          return;
        }
        final before = reads;
        await tester.runAsync(() => tester.tap(find.text('确认退出')));
        await tester.pumpAndSettle();
        if (!firstReply.isCompleted) {
          expect(enabled(session), isFalse);
          expect(enabled(credentials), isFalse);
          expect(enabled(schedule), isFalse);
          expect(reads, before);
          await tester.runAsync(() async {
            firstReply.complete();
            await Future<void>.delayed(Duration.zero);
          });
          await tester.pumpAndSettle();
        }
        for (var i = 0; i < 100 && !enabled(session); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pumpAndSettle();
        }
        expect(
          enabled(session),
          isTrue,
          reason: 'sessionClears $sessionClears, reads $reads',
        );
        expect(enabled(schedule), isTrue);
        expect(reads, before + 1);
        expect(repo.value.courses, hasLength(1));
        expect(find.textContaining('原有数据保留'), findsNothing);
        expect(find.textContaining('synthetic-detail'), findsNothing);
        expect(tester.takeException(), isNull);
      }

      await logout();
      expect(find.textContaining('部分数据可能已清除'), findsOneWidget);
      expect(find.text('网页会话清理未完成，点此重试'), findsOneWidget);
      expect(find.text('已清除本机学校会话'), findsNothing);
      expect(enabled(credentials), isFalse);
      await logout(cancel: true);
      expect(sessionClears, 1);
      await logout();
      expect(find.text('已保存的账密清理未完成，点此重试'), findsOneWidget);
      expect(enabled(credentials), isTrue);
      await logout();
      expect(find.text('无法确认学校会话是否已清除，点此重试'), findsOneWidget);
      await logout();
      expect(find.text('无法确认账密是否已清除，点此重试'), findsOneWidget);
      expect(find.textContaining('无法确认本机保存状态'), findsOneWidget);
      expect(enabled(credentials), isTrue);
      localFailure = true;
      await logout();
      expect(find.text('录播目录、观看进度清理未完成，点此重试'), findsOneWidget);
      expect(enabled(credentials), isFalse);
      localFailure = false;
      await logout();
      expect(sessionClears, 6);
      expect(find.text('已清除本机学校会话'), findsOneWidget);
      expect(find.textContaining('点此重试'), findsNothing);
      final confirmedExits = sessionClears;
      final sessionRevision = schoolSessionEpoch.capture();
      final credentialRevision = CampusNativeLogin.revision;

      final sessionControl = find.ancestor(
        of: find.text('退出学校会话'),
        matching: find.byType(MiuixBasicComponent),
      );
      expect(
        tester.widget<MiuixBasicComponent>(sessionControl).enabled,
        isTrue,
      );
      expect(hasSaved, isFalse);
      expect(
        tester
            .widget<AppArrowPreference>(
              find.byKey(const ValueKey('privacy-clear-credentials')),
            )
            .enabled,
        isFalse,
      );
      expect(find.text('当前没有已保存的校园账号密码'), findsOneWidget);
      expect(repo.value.courses.length, 1);

      await reveal(tester, find.text('清空本地课表'));
      final clearControl = find.ancestor(
        of: find.text('清空本地课表'),
        matching: find.byType(MiuixBasicComponent),
      );
      expect(tester.widget<MiuixBasicComponent>(clearControl).enabled, isTrue);
      await tester.tap(find.text('清空本地课表'));
      await tester.pumpAndSettle();
      expect(find.text('清空本地课表？'), findsOneWidget);
      expect(find.text('本机所有学期的课表'), findsOneWidget);
      expect(find.text('学校会话和已保存的校园账号密码'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.value.courses.length, 1);
      expect(sessionClears, confirmedExits);
      await tester.tap(find.text('清空本地课表'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认清空'));
      await tester.pumpAndSettle();
      expect(repo.value.courses, isEmpty);
      expect(sessionClears, confirmedExits);
      expect(schoolSessionEpoch.capture(), sessionRevision);
      expect(CampusNativeLogin.revision, credentialRevision);
      expect(tester.widget<MiuixBasicComponent>(clearControl).enabled, isFalse);
      expect(find.text('当前没有已保存的本地课表'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-route-隐私与数据')), findsNothing);
      await reveal(tester, find.byKey(const ValueKey('project-info-entry')));
      expect(find.text('项目信息'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  void expectToolLayout(WidgetTester tester, {required bool twoColumns}) {
    final tools = [
      for (final id in ['chatgpt', 'gemini', 'deepseek', 'minimax'])
        tester.getRect(find.byKey(ValueKey('project-card-$id'))),
    ];
    final columns = twoColumns ? 2 : 1;
    for (var i = 1; i < tools.length; i++) {
      if (i % columns != 0) {
        expect(tools[i].top, lessThan(tools[i - 1].bottom));
        expect(tools[i].bottom, greaterThan(tools[i - 1].top));
        expect(tools[i].left, greaterThan(tools[i - 1].right));
      }
      if (i >= columns) {
        expect(tools[i].left, tools[i - columns].left);
        expect(tools[i].top, greaterThan(tools[i - columns].bottom));
      }
    }
  }

  testWidgets(
    'project page groups updates, shows four static tools and links only author and repository',
    (tester) async {
      tester.view.physicalSize = const Size(400, 880);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final links = <String>[];
      var browserAvailable = false;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(appChannel, (call) async {
        if (call.method == 'openProjectLink') {
          links.add(call.arguments as String);
          if (call.arguments == 'repository' && !browserAvailable) {
            throw PlatformException(code: 'NO_BROWSER');
          }
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(appChannel, null);
      });
      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
          repositoryProvider.overrideWithValue(
            MemoryRepository(const ScheduleData()),
          ),
          appInfoProvider.overrideWith(
            (ref) async => const AppPlatformInfo(
              name: '合成应用名称',
              version: '9.9-test',
              build: '99',
              sdk: 36,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CampusApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('project-info-entry')));
      await tester.tap(find.text('项目信息'));
      await tester.pumpAndSettle();
      expect(find.text('合成应用名称'), findsOneWidget);
      expect(find.text('版本 9.9-test (99)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('project-build-identity')),
        findsNothing,
      );
      final icon = find.byKey(const ValueKey('project-app-icon'));
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(icon).image,
          tester.element(icon),
        ),
      );
      await tester.pump();
      expect(
        tester
            .widget<RawImage>(
              find.descendant(of: icon, matching: find.byType(RawImage)),
            )
            .image,
        isNotNull,
      );
      expect(tester.getSize(icon), const Size.square(92));
      expect(tester.getCenter(icon).dx, closeTo(200, 1));
      await reveal(tester, find.text('构建信息'));
      final updates = find.ancestor(
        of: find.text('构建信息'),
        matching: find.byType(QuietCard),
      );
      expect(updates, findsOneWidget);
      for (final key in ['project-update-check', 'project-update-auto']) {
        expect(
          find.descendant(of: updates, matching: find.byKey(ValueKey(key))),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: updates, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      await tester.tap(find.text('构建信息'));
      await tester.pumpAndSettle();
      expect(find.text('调试构建\n源码未知'), findsOneWidget);
      await reveal(tester, find.text(developerName));
      final avatar = find.byKey(const ValueKey('developer-avatar'));
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(avatar).image,
          tester.element(avatar),
        ),
      );
      await tester.pump();
      expect(
        tester
            .widget<RawImage>(
              find.descendant(of: avatar, matching: find.byType(RawImage)),
            )
            .image,
        isNotNull,
      );
      await tester.tap(avatar);
      await tester.pumpAndSettle();
      expect(links, ['developer']);
      final repository = find.byKey(const ValueKey('project-card-repository'));
      for (final (id, title, brandAsset) in [
        ('developer', developerName, null),
        ('chatgpt', 'ChatGPT', AppAssets.chatGptIcon),
        ('gemini', 'Gemini', AppAssets.geminiIcon),
        ('deepseek', 'DeepSeek', AppAssets.deepSeekIcon),
        ('minimax', 'MiniMax', AppAssets.miniMaxIcon),
        ('repository', 'bucm-campus-prototype', null),
      ]) {
        final card = find.byKey(ValueKey('project-card-$id'));
        await reveal(tester, card);
        expect(tester.widget(card), isA<QuietCard>());
        expect(
          find.descendant(of: card, matching: find.byType(BackdropFilter)),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.text(title)),
          findsOneWidget,
        );
        if (brandAsset != null) {
          await tester.tapAt(tester.getCenter(card));
          await tester.pumpAndSettle();
          expect(links, ['developer']);
          final logo = find.descendant(of: card, matching: find.byType(Image));
          expect(logo, findsOneWidget);
          final image = tester.widget<Image>(logo);
          expect(image.image, AssetImage(brandAsset));
          await tester.runAsync(
            () => precacheImage(image.image, tester.element(logo)),
          );
          await tester.pump();
          expect(
            tester
                .widget<RawImage>(
                  find.descendant(of: logo, matching: find.byType(RawImage)),
                )
                .image,
            isNotNull,
          );
        }
      }
      expectToolLayout(tester, twoColumns: true);
      expect(tester.getSize(repository).height, greaterThanOrEqualTo(48));
      expect(find.text(AppLinks.repository), findsNothing);
      expect(find.byKey(const ValueKey('copy-repository')), findsNothing);
      await tester.tapAt(tester.getCenter(repository));
      await tester.pumpAndSettle();
      expect(links, ['developer', 'repository']);
      expect(find.text('无法打开链接'), findsOneWidget);
      browserAvailable = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(repository));
      await tester.pumpAndSettle();
      expect(links, ['developer', 'repository', 'repository']);
      expect(find.text('无法打开链接'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'project info falls back to default display name when platform info fails',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            appearanceRepositoryProvider.overrideWithValue(
              MemoryAppearanceRepository(),
            ),
            appInfoProvider.overrideWith(
              (ref) async => throw PlatformException(code: 'NO_APP_INFO'),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: const ProjectInfoPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('小杏er'), findsOneWidget);
      expect(find.text('校园课表'), findsNothing);
      expect(find.text('重新读取版本信息'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'small dark phone with large text keeps appearance and project pages usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(MemoryRepository(const ScheduleData()), dark: true, scale: 1.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('外观设置'));
      await tester.tap(find.text('外观设置'));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        find.byKey(const ValueKey('interface-scale-slider')),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('project-info-entry')));
      await tester.tap(find.text('项目信息'));
      await tester.pumpAndSettle();
      expect(find.text('小杏er'), findsOneWidget);
      expect(find.text('校园课表'), findsNothing);
      await reveal(tester, find.byKey(const ValueKey('project-card-gemini')));
      expectToolLayout(tester, twoColumns: false);
      await reveal(
        tester,
        find.byKey(const ValueKey('project-card-repository')),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'teaching campus login upgrades same-host HTTP redirects to HTTPS within bound',
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => openCampusLogin(
                context,
                target: CampusLoginTarget.teaching,
                reason: '登录后返回设置',
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      final view = platform.views.single;
      final policy = await view.navigate('http://jw.bucm.edu.cn/jsxsd/');
      await tester.pump();
      expect(policy, NavigationActionPolicy.CANCEL);
      expect(view.controller.loads, ['https://jw.bucm.edu.cn/jsxsd/']);
      expect(find.text('已停止打开非当前学校服务或统一身份认证的页面。'), findsNothing);

      for (var i = 1; i < CampusLoginPolicy.maxHttpsUpgrades; i++) {
        await view.navigate('http://jw.bucm.edu.cn/jsxsd/');
      }
      expect(
        view.controller.loads,
        hasLength(CampusLoginPolicy.maxHttpsUpgrades),
      );
      await view.navigate('http://jw.bucm.edu.cn/jsxsd/');
      await tester.pumpAndSettle();
      expect(find.text('已停止打开非当前学校服务或统一身份认证的页面。'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'library campus login auto-closes once async seatMenu readiness succeeds',
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final outcomes = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => outcomes.add(
                await openCampusLogin(
                  context,
                  target: CampusLoginTarget.library,
                  reason: '登录后自动获取座位状态',
                ),
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      final view = platform.views.single;
      view.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      expect(find.text('学校官方页面 · 图书馆座位预约'), findsOneWidget);
      view.visit(SchoolEndpoints.librarySeatHome);
      await tester.pump();
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(view.controller.scripts.last, contains('/ic-web/seatMenu'));

      view.controller.ready = true;
      await tester.pump(CampusLoginPolicy.readinessPoll);
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(find.byType(CampusLoginPage), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'settings stage 1 orders account, combined schedule/recordings and appearance and handles empty, populated, demo, busy and canceled login states',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool buttonEnabled(String key, {bool skipOffstage = true}) => tester
          .widget<FilledButton>(
            find.byKey(ValueKey(key), skipOffstage: skipOffstage),
          )
          .enabled;

      // 1. Empty schedule state
      await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      final accountCard = find.byKey(
        const ValueKey('more-campus-account-card'),
      );
      final syncCard = find.byKey(const ValueKey('schedule-sync-card'));
      final loginRow = find.byKey(const ValueKey('more-campus-login'));
      final scheduleCta = find.byKey(
        const ValueKey('settings-import-schedule'),
      );
      final recordingsRow = find.byKey(
        const ValueKey('settings-import-recordings'),
      );

      expect(accountCard, findsOneWidget);
      final accountSurface = tester.widget<AcrylicSurface>(
        find.descendant(of: accountCard, matching: find.byType(AcrylicSurface)),
      );
      expect(accountSurface.liquidGlass, isTrue);
      expect(syncCard, findsOneWidget);
      expect(find.text('课表与录播'), findsOneWidget);
      expect(find.text('教务课表'), findsOneWidget);
      expect(find.text('尚未导入课表'), findsOneWidget);
      expect(find.text('从学校导入课表'), findsOneWidget);
      expect(find.text('请先导入本学期课表'), findsOneWidget);
      expect(
        find.descendant(of: syncCard, matching: recordingsRow),
        findsOneWidget,
      );
      await reveal(tester, loginRow);
      await reveal(tester, syncCard);
      expect(
        tester.getTopLeft(loginRow).dy,
        lessThan(tester.getTopLeft(syncCard).dy),
      );
      expect(
        tester.getCenter(scheduleCta).dy,
        tester.getCenter(recordingsRow).dy,
      );
      expect(
        tester.getTopRight(scheduleCta).dx,
        lessThan(tester.getTopLeft(recordingsRow).dx),
      );
      expect(buttonEnabled('more-campus-login'), isTrue);
      expect(tester.widget<FilledButton>(scheduleCta).onPressed, isNotNull);
      expect(buttonEnabled('settings-import-recordings'), isFalse);

      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      expect(find.text('登录校园账号'), findsNothing);
      expect(find.text('外观设置'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 2. Demo state disables account, schedule and recordings entries
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await reveal(tester, syncCard);
      expect(find.text('示例模式 · 校园服务不可用'), findsOneWidget);
      expect(find.text('退出示例后导入本人课表'), findsOneWidget);
      expect(find.text('请先退出示例'), findsOneWidget);
      expect(buttonEnabled('more-campus-login'), isFalse);
      expect(tester.widget<FilledButton>(scheduleCta).onPressed, isNull);
      expect(buttonEnabled('settings-import-recordings'), isFalse);
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      expect(find.text('登录校园账号'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      // 3. Populated schedule + canceled login + busy state
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }

      final repo = _PendingRepository(ScheduleData(courses: [sample()]));
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      await reveal(tester, syncCard);
      expect(find.text('2026-2027-1 学期'), findsOneWidget);
      expect(find.text('刷新课表'), findsOneWidget);
      expect(find.text('导入录播'), findsOneWidget);
      expect(buttonEnabled('more-campus-login'), isTrue);
      expect(tester.widget<FilledButton>(scheduleCta).onPressed, isNotNull);
      expect(buttonEnabled('settings-import-recordings'), isTrue);

      // Cancel campus login and verify busy state while CampusLoginPage is open
      await reveal(tester, loginRow);
      await tester.tap(loginRow);
      await tester.pump();
      expect(buttonEnabled('more-campus-login', skipOffstage: false), isFalse);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(
                const ValueKey('settings-import-schedule'),
                skipOffstage: false,
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        buttonEnabled('settings-import-recordings', skipOffstage: false),
        isFalse,
      );
      expect(
        platform.views.single.params.initialUrlRequest?.url.toString(),
        SchoolEndpoints.teachingCasLogin,
      );
      platform.views.single.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      expect(find.byType(CampusLoginPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('未完成登录，可重新尝试。'), findsOneWidget);
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).behavior,
        SnackBarBehavior.floating,
      );
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('校园账号登录成功'), findsNothing);
      expect(buttonEnabled('more-campus-login'), isTrue);
      expect(tester.widget<FilledButton>(scheduleCta).onPressed, isNotNull);
      expect(buttonEnabled('settings-import-recordings'), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'more campus login can retry after cancel and shows no notice when unmounted',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }

      await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      final loginRow = find.byKey(const ValueKey('more-campus-login'));
      await reveal(tester, loginRow);
      await tester.tap(loginRow);
      await tester.pump();
      expect(platform.views, hasLength(1));
      platform.views.last.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('未完成登录，可重新尝试。'), findsOneWidget);
      expect(find.text('校园账号登录成功'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);

      await tester.tap(loginRow);
      await tester.pump();
      expect(platform.views, hasLength(2));
      platform.views.last.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      expect(find.byType(CampusLoginPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(find.text('校园账号登录成功'), findsNothing);
      expect(find.text('未完成登录，可重新尝试。'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'privacy and data subpage distinguishes destructive action and handles demo, busy and failure states',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
            if (call.method == 'hasSaved') return false;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );

      // 1. Demo mode enables session exit and disables schedule deletion
      await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('privacy-data-entry')));
      await tester.tap(find.byKey(const ValueKey('privacy-data-entry')));
      await tester.pumpAndSettle();

      final sessionRow = find.byKey(const ValueKey('privacy-clear-session'));
      final scheduleRow = find.byKey(const ValueKey('privacy-clear-schedule'));
      expect(tester.widget<AppArrowPreference>(sessionRow).enabled, isTrue);
      expect(tester.widget<AppArrowPreference>(scheduleRow).enabled, isFalse);
      expect(find.text('退出示例后可管理本人本地课表'), findsOneWidget);

      final sessionMiuix = tester.widget<MiuixBasicComponent>(
        find.descendant(
          of: sessionRow,
          matching: find.byType(MiuixBasicComponent),
        ),
      );
      final scheduleMiuix = tester.widget<MiuixBasicComponent>(
        find.descendant(
          of: scheduleRow,
          matching: find.byType(MiuixBasicComponent),
        ),
      );
      final errorColor = Theme.of(
        tester.element(scheduleRow),
      ).colorScheme.error;
      expect(sessionMiuix.titleColor, isNull);
      expect(scheduleMiuix.titleColor?.color, errorColor);
      await tester.pumpWidget(const SizedBox());

      // 2. Busy state and failure recovery keep courses and re-enable controls
      final repo = _PendingRepository(ScheduleData(courses: [sample()]))
        ..gate = Completer<void>()
        ..fail = true;
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('privacy-data-entry')));
      await tester.tap(find.byKey(const ValueKey('privacy-data-entry')));
      await tester.pumpAndSettle();

      expect(tester.widget<AppArrowPreference>(sessionRow).enabled, isTrue);
      expect(tester.widget<AppArrowPreference>(scheduleRow).enabled, isTrue);
      final activeError = Theme.of(
        tester.element(scheduleRow),
      ).colorScheme.error;
      expect(
        tester
            .widget<AppIcon>(
              find.descendant(
                of: scheduleRow,
                matching: find.byWidgetPredicate(
                  (w) => w is AppIcon && w.icon == AppIcons.trash,
                ),
              ),
            )
            .color,
        activeError,
      );

      await reveal(tester, scheduleRow);
      await tester.tap(scheduleRow);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认清空'));
      await tester.pump();
      expect(tester.widget<AppArrowPreference>(sessionRow).enabled, isFalse);
      expect(tester.widget<AppArrowPreference>(scheduleRow).enabled, isFalse);

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(repo.value.courses.length, 1);
      expect(find.text('操作未完成，原有数据保留，请重试'), findsOneWidget);
      expect(tester.widget<AppArrowPreference>(sessionRow).enabled, isTrue);
      expect(tester.widget<AppArrowPreference>(scheduleRow).enabled, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'more hub and app settings organize modules and round-trip all subpages',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
            if (call.method == 'hasSaved') return false;
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(CampusNativeLogin.channel, null),
      );

      await tester.pumpWidget(
        app(MemoryRepository(ScheduleData(courses: [sample()]))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      for (final removed in ['登录与隐私', '外观设置', '隐私与数据', '项目信息']) {
        expect(find.text(removed), findsNothing);
      }

      expect(find.text('底栏常用入口'), findsNothing);
      final servicesCard = find.byKey(
        const ValueKey('teaching-exam-entry-card'),
      );
      final servicesTop = tester.getTopLeft(servicesCard).dy;
      Rect entryRect(String key) => tester.getRect(find.byKey(ValueKey(key)));
      final library = entryRect('more-library-seat');
      final exam = entryRect('settings-teaching-exam');
      final grade = entryRect('settings-teaching-grade');
      final fitness = entryRect('settings-teaching-fitness');
      final accountTop = tester
          .getTopLeft(find.byKey(const ValueKey('more-campus-account-card')))
          .dy;
      final syncCard = find.byKey(const ValueKey('schedule-sync-card'));
      final syncTop = tester.getTopLeft(syncCard).dy;
      final schedule = entryRect('settings-import-schedule');
      final recordings = entryRect('settings-import-recordings');

      expect(accountTop, lessThan(servicesTop));
      expect(library.top, exam.top);
      expect(library.right, lessThan(exam.left));
      expect(library.bottom, lessThan(grade.top));
      expect(exam.bottom, lessThan(fitness.top));
      expect(grade.top, fitness.top);
      expect(grade.left, library.left);
      expect(fitness.left, exam.left);
      expect(tester.getBottomLeft(servicesCard).dy, lessThan(syncTop));
      expect(accountTop, lessThan(syncTop));
      expect(schedule.center.dy, recordings.center.dy);
      expect(schedule.right, lessThan(recordings.left));

      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-route-应用设置')), findsOneWidget);
      expect(find.text('登录校园账号'), findsNothing);
      final appearanceTop = tester
          .getTopLeft(find.byKey(const ValueKey('settings-appearance-entry')))
          .dy;
      final privacyTop = tester
          .getTopLeft(find.byKey(const ValueKey('privacy-data-entry')))
          .dy;
      final projectEntry = find.byKey(const ValueKey('project-info-entry'));
      final projectTop = tester.getTopLeft(projectEntry).dy;

      expect(appearanceTop, lessThan(privacyTop));
      expect(privacyTop, lessThan(projectTop));

      for (final (trigger, routeKey) in [
        (
          find.byKey(const ValueKey('settings-appearance-entry')),
          'settings-route-外观设置',
        ),
        (
          find.byKey(const ValueKey('privacy-data-entry')),
          'settings-route-隐私与数据',
        ),
        (projectEntry, 'settings-route-项目信息'),
      ]) {
        await reveal(tester, trigger);
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(routeKey)), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(routeKey)), findsNothing);
      }

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final scenario in [
    (name: 'light-1.5x-glass', dark: false, scale: 1.5, blur: true, hc: false),
    (name: 'dark-2.0x-glass', dark: true, scale: 2.0, blur: true, hc: false),
    (
      name: 'light-1.5x-no-blur',
      dark: false,
      scale: 1.5,
      blur: false,
      hc: false,
    ),
    (
      name: 'dark-2.0x-high-contrast',
      dark: true,
      scale: 2.0,
      blur: true,
      hc: true,
    ),
  ]) {
    testWidgets(
      'settings stage 3 narrow 320dp responsive, reachability and degradation: ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final settings = AppearanceSettings(
          blur: scenario.blur,
          glass: scenario.blur,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ambientMotionEnabledProvider.overrideWithValue(false),
              repositoryProvider.overrideWithValue(
                MemoryRepository(ScheduleData(courses: [sample()])),
              ),
              currentAppearanceProvider.overrideWithValue(settings),
              appInfoProvider.overrideWith(
                (ref) async =>
                    const AppPlatformInfo(version: 'test', build: '7', sdk: 36),
              ),
            ],
            child: MaterialApp(
              theme: appTheme(
                scenario.dark ? Brightness.dark : Brightness.light,
                settings: settings,
              ),
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: const EdgeInsets.only(top: 24, bottom: 20),
                  textScaler: TextScaler.linear(scenario.scale),
                  highContrast: scenario.hc,
                ),
                child: MiuixThemeBridge(child: child!),
              ),
              home: const AppShell(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();

        final expectedTranslucent = scenario.blur && !scenario.hc;
        final topBar = tester.widget<AppAdaptiveTopBar>(
          find.ancestor(
            of: find.byKey(const ValueKey('topbar-3')),
            matching: find.byType(AppAdaptiveTopBar),
          ),
        );
        expect(topBar.blurred, expectedTranslucent);

        final moreSurface = find
            .descendant(
              of: find.byKey(const PageStorageKey('more-page')),
              matching: find.byType(CourseSurface),
            )
            .first;
        final moreBox =
            tester
                    .widget<DecoratedBox>(
                      find
                          .descendant(
                            of: moreSurface,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as ShapeDecoration;
        expect(moreBox.gradient != null, expectedTranslucent);
        expect(moreBox.color != null, !expectedTranslucent);

        final recEntry = find.byKey(
          const ValueKey('settings-import-recordings'),
        );
        await reveal(tester, recEntry);
        final headerRect = tester.getRect(
          find.byKey(const ValueKey('topbar-3')),
        );
        final dockRect = tester.getRect(find.byType(GlassNavigation));
        final recRect = tester.getRect(recEntry);
        expect(recRect.top, greaterThanOrEqualTo(headerRect.bottom - .5));
        expect(recRect.bottom, lessThanOrEqualTo(dockRect.top + .5));

        await tester.tap(find.byKey(const ValueKey('more-settings-button')));
        await tester.pumpAndSettle();
        final settingsTopBar = find.descendant(
          of: find.byType(AppSettingsPage),
          matching: find.byType(AppAdaptiveTopBar),
        );
        expect(
          tester.widget<AppAdaptiveTopBar>(settingsTopBar).blurred,
          expectedTranslucent,
        );
        final surface = find
            .descendant(
              of: find.byType(AppSettingsPage),
              matching: find.byType(CourseSurface),
            )
            .first;
        final box =
            tester
                    .widget<DecoratedBox>(
                      find
                          .descendant(
                            of: surface,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as ShapeDecoration;
        expect(box.gradient != null, expectedTranslucent);
        expect(box.color != null, !expectedTranslucent);

        final projectEntry = find.byKey(const ValueKey('project-info-entry'));
        await reveal(tester, projectEntry);
        final settingsHeaderRect = tester.getRect(settingsTopBar);
        final projectRect = tester.getRect(projectEntry);
        expect(
          projectRect.top,
          greaterThanOrEqualTo(settingsHeaderRect.bottom - .5),
        );

        await tester.tap(projectEntry);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-route-项目信息')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'privacy and data subpage clears saved credentials independently from session and schedule',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-credentials-clear-'),
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var hasSaved = false;
      var failClear = false;
      var credentialClears = 0;
      var sessionClears = 0;

      messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        if (call.method == 'hasSaved') return hasSaved;
        if (call.method == 'clear') {
          if (failClear) throw PlatformException(code: 'CLEAR_FAILED');
          credentialClears++;
          hasSaved = false;
        }
        return null;
      });
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
        call,
      ) async {
        if (call.method == 'clearSession') {
          sessionClears++;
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
      Future<void> openPrivacyPage([MemoryRepository? customRepo]) async {
        await tester.pumpWidget(app(customRepo ?? repo));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('more-settings-button')));
        await tester.pumpAndSettle();
        await reveal(tester, find.byKey(const ValueKey('privacy-data-entry')));
        await tester.tap(find.byKey(const ValueKey('privacy-data-entry')));
        await tester.pumpAndSettle();
      }

      // 0. Disabled when no credentials are saved.
      await openPrivacyPage();
      final credRow = find.byKey(const ValueKey('privacy-clear-credentials'));
      final sessionRow = find.byKey(const ValueKey('privacy-clear-session'));
      final scheduleRow = find.byKey(const ValueKey('privacy-clear-schedule'));
      expect(tester.widget<AppArrowPreference>(credRow).enabled, isFalse);
      expect(find.text('当前没有已保存的校园账号密码'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // 1. Cancel keeps saved credentials; confirm clears only credentials.
      final sessionRevision = schoolSessionEpoch.capture();
      final credentialRevision = CampusNativeLogin.revision;
      hasSaved = true;
      await openPrivacyPage();
      expect(tester.widget<AppArrowPreference>(credRow).enabled, isTrue);
      expect(
        tester
            .widget<MiuixBasicComponent>(
              find.descendant(
                of: credRow,
                matching: find.byType(MiuixBasicComponent),
              ),
            )
            .titleColor,
        isNull,
      );
      expect(find.text('保留学校会话与离线课表'), findsOneWidget);

      await tester.tap(credRow);
      await tester.pumpAndSettle();
      expect(find.text('清除已保存的校园账号密码？'), findsOneWidget);
      expect(find.textContaining('关联的教务查询授权'), findsOneWidget);
      expect(find.text('当前学校会话、离线课表'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(credentialClears, 0);
      expect(sessionClears, 0);
      expect(repo.value.courses.length, 1);

      await tester.tap(credRow);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认清除'));
      await tester.pumpAndSettle();
      expect(credentialClears, 1);
      expect(schoolSessionEpoch.capture(), sessionRevision);
      expect(CampusNativeLogin.revision, credentialRevision + 1);
      expect(sessionClears, 0);
      expect(repo.value.courses.length, 1);
      expect(find.text('已清除已保存的校园账号密码'), findsOneWidget);
      expect(tester.widget<AppArrowPreference>(credRow).enabled, isFalse);
      expect(find.text('当前没有已保存的校园账号密码'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      // 2. Clear failure restores row and keeps saved status.
      hasSaved = true;
      failClear = true;
      await openPrivacyPage();
      expect(tester.widget<AppArrowPreference>(credRow).enabled, isTrue);
      await tester.tap(credRow);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认清除'));
      await tester.pumpAndSettle();
      expect(find.text('操作未完成，原有数据保留，请重试'), findsOneWidget);
      expect(hasSaved, isTrue);
      expect(tester.widget<AppArrowPreference>(credRow).enabled, isTrue);
      await tester.pumpWidget(const SizedBox());

      // 3. Demo mode keeps session and credential clear active while disabling schedule clear.
      hasSaved = true;
      failClear = false;
      await tester.pumpWidget(app(MemoryRepository(const ScheduleData())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('privacy-data-entry')));
      await tester.tap(find.byKey(const ValueKey('privacy-data-entry')));
      await tester.pumpAndSettle();
      expect(tester.widget<AppArrowPreference>(sessionRow).enabled, isTrue);
      expect(tester.widget<AppArrowPreference>(credRow).enabled, isTrue);
      expect(tester.widget<AppArrowPreference>(scheduleRow).enabled, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'top-bar settings return to origin; schedule shows search and sync',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        app(MemoryRepository(ScheduleData(courses: [sample()]))),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('today-settings-button')));
      await tester.pumpAndSettle();
      expect(find.byType(AppSettingsPage), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-route-应用设置')), findsOneWidget);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSettingsPage), findsNothing);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-0')))
            .properties
            .selected,
        isTrue,
      );

      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      final scheduleTopBar = find.byKey(const ValueKey('topbar-1'));
      expect(
        find.descendant(of: scheduleTopBar, matching: find.byTooltip('应用设置')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: scheduleTopBar,
          matching: find.byKey(const ValueKey('course-search-button')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: scheduleTopBar,
          matching: find.byTooltip('导入或刷新课表'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: scheduleTopBar, matching: find.byTooltip('统一导入录播')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-settings-button')));
      await tester.pumpAndSettle();
      expect(find.byType(AppSettingsPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AppSettingsPage), findsNothing);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
            .properties
            .selected,
        isTrue,
      );
      expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'page pin waits for persistence, preserves old selection on failure and can be retried',
    (tester) async {
      final appearanceRepo = _PendingAppearanceRepository();
      await tester.pumpWidget(
        app(
          MemoryRepository(const ScheduleData()),
          appearanceRepository: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('more-library-seat')));
      await tester.pumpAndSettle();
      final pin = find.byKey(const ValueKey('dock-pin-library'));
      expect(tester.widget<IconButton>(pin).isSelected, isFalse);
      expect(tester.widget<IconButton>(pin).tooltip, '固定到底栏');

      appearanceRepo.gate = Completer<void>();
      await tester.tap(pin);
      await tester.pump();
      expect(tester.widget<IconButton>(pin).onPressed, isNull);
      expect(appearanceRepo.saveCalls, 1);
      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.none);
      appearanceRepo.fail = true;
      appearanceRepo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('未能保存固定项，请重试'), findsOneWidget);
      expect(tester.widget<IconButton>(pin).isSelected, isFalse);

      appearanceRepo.fail = false;
      await tester.tap(pin);
      await tester.pumpAndSettle();
      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.library);
      expect(tester.widget<IconButton>(pin).isSelected, isTrue);
      expect(tester.widget<IconButton>(pin).tooltip, '从底栏移除');
      expect(find.text('图书馆座位预约'), findsOneWidget);

      await tester.tap(pin);
      await tester.pumpAndSettle();
      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.none);
      expect(find.text('图书馆座位预约'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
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
      '320dp dock, page pin and settings preserve 48dp targets and semantics: ${scenario.name}',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.view.physicalSize = const Size(320, 720);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final appearanceRepo = MemoryAppearanceRepository(
            AppearanceSettings(
              blur: scenario.blur,
              glass: scenario.blur,
              pinnedDockFeature: PinnedDockFeature.library,
            ),
          );
          await tester.pumpWidget(
            app(
              MemoryRepository(ScheduleData(courses: [sample()])),
              dark: scenario.dark,
              scale: scenario.scale,
              highContrast: scenario.hc,
              reduceMotion: scenario.reduce,
              appearanceRepository: appearanceRepo,
            ),
          );
          await tester.pumpAndSettle();

          final todayBtnSize = tester.getSize(
            find.byKey(const ValueKey('today-settings-button')),
          );
          expect(todayBtnSize.width, greaterThanOrEqualTo(48));
          expect(todayBtnSize.height, greaterThanOrEqualTo(48));

          for (var i = 0; i < 4; i++) {
            final size = tester.getSize(find.byKey(ValueKey('tab-$i')));
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
          }

          await tester.tap(find.byKey(const ValueKey('tab-3')));
          await tester.pumpAndSettle();
          final moreBtnSize = tester.getSize(
            find.byKey(const ValueKey('more-settings-button')),
          );
          expect(moreBtnSize.width, greaterThanOrEqualTo(48));
          expect(moreBtnSize.height, greaterThanOrEqualTo(48));

          await tester.tap(find.byKey(const ValueKey('tab-2')));
          await tester.pumpAndSettle();
          final pin = find.byKey(const ValueKey('dock-pin-library'));
          expect(tester.getSize(pin).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(pin).height, greaterThanOrEqualTo(48));
          expect(tester.getRect(pin).right, lessThanOrEqualTo(320.5));
          expect(tester.widget<IconButton>(pin).tooltip, '从底栏移除');
          await tester.tap(pin);
          await tester.pumpAndSettle();
          expect(
            appearanceRepo.value.pinnedDockFeature,
            PinnedDockFeature.none,
          );
          expect(find.byKey(const PageStorageKey('more-page')), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('more-settings-button')));
          await tester.pumpAndSettle();
          for (final keyName in [
            'settings-appearance-entry',
            'privacy-data-entry',
            'project-info-entry',
          ]) {
            final finder = find.byKey(ValueKey(keyName));
            await reveal(tester, finder);
            final rect = tester.getRect(finder);
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(rect.right, lessThanOrEqualTo(320.5));
          }

          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        } finally {
          semantics.dispose();
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );
  }

  testWidgets(
    'opening feature pages can replace the one pinned slot without changing pages',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final appearanceRepo = MemoryAppearanceRepository();
      await tester.pumpWidget(
        app(
          MemoryRepository(ScheduleData(courses: [sample()])),
          dark: true,
          scale: 2,
          highContrast: true,
          reduceMotion: true,
          appearanceRepository: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      for (final (feature, entryKey) in [
        (PinnedDockFeature.exam, 'settings-teaching-exam'),
        (PinnedDockFeature.grade, 'settings-teaching-grade'),
        (PinnedDockFeature.fitness, 'settings-teaching-fitness'),
        (PinnedDockFeature.library, 'more-library-seat'),
      ]) {
        final entry = find.byKey(ValueKey(entryKey));
        await reveal(tester, entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
        final pin = find.byKey(ValueKey('dock-pin-${feature.name}'));
        expect(tester.getSize(pin).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(pin).height, greaterThanOrEqualTo(48));
        expect(tester.getRect(pin).right, lessThanOrEqualTo(320.5));
        await tester.tap(pin);
        await tester.pumpAndSettle();
        expect(tester.widget<IconButton>(pin).isSelected, isTrue);
        expect(appearanceRepo.value.pinnedDockFeature, feature);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('dock-tab-${feature.name}')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('tab-4')), findsNothing);
      }
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}

class _PendingAppearanceRepository extends MemoryAppearanceRepository {
  _PendingAppearanceRepository();

  Completer<void>? gate;
  int saveCalls = 0;

  @override
  Future<void> save(AppearanceSettings next) async {
    saveCalls++;
    await gate?.future;
    await super.save(next);
  }
}

class _PendingRepository extends MemoryRepository {
  _PendingRepository(super.value);
  Completer<void>? gate;
  @override
  Future<void> save(ScheduleData next) async {
    await gate?.future;
    await super.save(next);
  }
}
