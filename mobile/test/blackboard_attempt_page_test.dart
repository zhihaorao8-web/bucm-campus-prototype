import 'dart:async';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/blackboard_attempt_controller.dart';
import 'package:campus_schedule/application/blackboard_controller.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_session.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_attempt_page.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_page.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';

class _OfflineGuardController extends ChangeNotifier
    implements BlackboardController {
  int connectCalls = 0;

  @override
  bool get connected => false;
  @override
  bool get busy => false;
  @override
  bool get ready => false;
  @override
  BlackboardPage? get page => null;

  @override
  void connect() {
    connectCalls++;
  }

  @override
  void attach(BlackboardSession session, Future<void> Function(Uri) navigate) {}
  @override
  bool owns(BlackboardSession session) => false;
  @override
  void loading(BlackboardSession session) {}
  @override
  void loaded(BlackboardSession session) {}
  @override
  void historyChanged(BlackboardSession session) {}
  @override
  void failed(BlackboardSession session, BlackboardIssue issue) {}
  @override
  void foreground(bool value) {}
  @override
  void showOfficial() {}
  @override
  Future<void> read() async {}
  @override
  Future<void> open(BlackboardItem item) async {}
  @override
  void disconnect() {}
}

class _FakeBlackboardAttemptController extends ChangeNotifier
    implements BlackboardAttemptController {
  _FakeBlackboardAttemptController({this.stage = AttemptStage.loading});

  @override
  AttemptStage stage;
  @override
  bool resumeAllowed = false;
  @override
  bool multipleAllowed = false;

  int attachCalls = 0;
  int inspectCalls = 0;
  int closeCalls = 0;
  bool disposed = false;
  Future<void> Function()? onInspect;

  @override
  bool get showWeb => switch (stage) {
    AttemptStage.loading ||
    AttemptStage.auth ||
    AttemptStage.school ||
    AttemptStage.catalog ||
    AttemptStage.rules ||
    AttemptStage.checking => true,
    AttemptStage.restricted ||
    AttemptStage.failed ||
    AttemptStage.closed ||
    AttemptStage.unconfirmed => false,
  };

  @override
  bool get canInspect => stage == AttemptStage.rules;

  void emit(AttemptStage next, {bool? resumeAllowed, bool? multipleAllowed}) {
    if (disposed) {
      return;
    }
    stage = next;
    if (resumeAllowed != null) {
      this.resumeAllowed = resumeAllowed;
    }
    if (multipleAllowed != null) {
      this.multipleAllowed = multipleAllowed;
    }
    notifyListeners();
  }

  @override
  Future<void> attach(int id) async {
    if (disposed || !showWeb) {
      return;
    }
    attachCalls++;
  }

  @override
  Future<void> inspect() async {
    if (disposed || !canInspect) {
      return;
    }
    inspectCalls++;
    if (onInspect != null) {
      await onInspect!();
    }
  }

  @override
  void close() {
    if (disposed || !showWeb) {
      return;
    }
    closeCalls++;
    stage = AttemptStage.closed;
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class _WebViewMountProbe extends StatefulWidget {
  const _WebViewMountProbe({required this.onMount, required this.onDispose});

  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_WebViewMountProbe> createState() => _WebViewMountProbeState();
}

class _WebViewMountProbeState extends State<_WebViewMountProbe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(
    key: ValueKey('synthetic-attempt-webview'),
    color: Colors.transparent,
    child: Center(child: Text('合成测验说明官方页占位')),
  );
}

class _ChannelAttachWebView extends StatefulWidget {
  const _ChannelAttachWebView({
    required this.controller,
    required this.viewId,
    required this.onMount,
    required this.onDispose,
  });

  final BlackboardAttemptController controller;
  final int viewId;
  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_ChannelAttachWebView> createState() => _ChannelAttachWebViewState();
}

class _ChannelAttachWebViewState extends State<_ChannelAttachWebView> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
    unawaited(widget.controller.attach(widget.viewId));
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand(
    key: ValueKey('real-attempt-webview-stub'),
    child: Center(child: Text('合成原生测验说明网页')),
  );
}

Widget _wrapPage(
  Widget home, {
  bool dark = false,
  double scale = 1.0,
  bool highContrast = false,
  bool reduceMotion = false,
  AppearanceSettings settings = const AppearanceSettings(),
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(settings),
    ),
    currentAppearanceProvider.overrideWithValue(settings),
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
    home: home,
  ),
);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

Widget _launcherFor(WidgetBuilder pageBuilder) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: FilledButton(
        key: const ValueKey('launch-attempt'),
        onPressed: () {
          Navigator.of(
            context,
          ).push<void>(MaterialPageRoute<void>(builder: pageBuilder));
        },
        child: const Text('打开'),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'pre-connect unattempted entry requires confirmation, cancel and dismiss never create controller or WebView, and ordinary review and independent bank stay intact',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ordinary = _OfflineGuardController();
      addTearDown(ordinary.dispose);
      final builtControllers = <_FakeBlackboardAttemptController>[];
      var webMounts = 0;
      var webDisposes = 0;

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: ordinary,
            webViewBuilder: (_, _) => const SizedBox.expand(),
            attemptControllerBuilder: () {
              final created = _FakeBlackboardAttemptController();
              builtControllers.add(created);
              return created;
            },
            attemptWebViewBuilder: (_, _) => _WebViewMountProbe(
              onMount: () => webMounts++,
              onDispose: () => webDisposes++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ordinary review, independent bank, and unattempted entry all coexist.
      expect(
        find.byKey(const ValueKey('blackboard-connect-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-card')),
        findsOneWidget,
      );
      expect(find.text('未做测验'), findsOneWidget);
      expect(find.textContaining('仅核对测验说明'), findsOneWidget);
      expect(find.textContaining('不读取真题'), findsOneWidget);
      expect(find.textContaining('可能消耗测验次数'), findsOneWidget);

      final openImport = find.byKey(const ValueKey('blackboard-open-import'));
      await _scrollTo(tester, openImport);
      expect(openImport, findsOneWidget);

      final openAttempt = find.byKey(const ValueKey('blackboard-open-attempt'));
      await _scrollTo(tester, openAttempt);
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();

      // Confirmation sheet opens without creating controller or WebView.
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
        findsOneWidget,
      );
      expect(find.textContaining('不代表已退出学校账号'), findsOneWidget);
      expect(builtControllers, isEmpty);
      expect(webMounts, 0);
      expect(ordinary.connectCalls, 0);

      // Cancel keeps controller/WebView uncreated.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-entry-cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
        findsNothing,
      );
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(builtControllers, isEmpty);
      expect(webMounts, 0);

      // Dismissing sheet via back route also keeps controller/WebView uncreated.
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(builtControllers, isEmpty);
      expect(webMounts, 0);

      // Confirm opens attempt page, mounts WebView once, and disposes owned controller on exit.
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-entry-confirm')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BlackboardAttemptPage), findsOneWidget);
      expect(builtControllers, hasLength(1));
      expect(builtControllers.single.closeCalls, 0);
      expect(webMounts, 1);
      expect(webDisposes, 0);
      expect(ordinary.connectCalls, 0);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(builtControllers.single.closeCalls, 1);
      expect(builtControllers.single.disposed, isTrue);
      expect(webDisposes, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'entry blocks double-tap reentry, stale confirmation after background or logout, and background replay',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      final ordinary = _OfflineGuardController();
      addTearDown(ordinary.dispose);
      var controllerBuilds = 0;
      var webMounts = 0;

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: ordinary,
            webViewBuilder: (_, _) => const SizedBox.expand(),
            attemptControllerBuilder: () {
              controllerBuilds++;
              return _FakeBlackboardAttemptController();
            },
            attemptWebViewBuilder: (_, _) => _WebViewMountProbe(
              onMount: () => webMounts++,
              onDispose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openAttempt = find.byKey(const ValueKey('blackboard-open-attempt'));
      await _scrollTo(tester, openAttempt);
      VoidCallback openAttemptCallback() => tester
          .widget<OutlinedButton>(
            find.descendant(
              of: openAttempt,
              matching: find.byType(OutlinedButton),
            ),
          )
          .onPressed!;

      // Double-tap / immediate reentry opens only a single confirmation sheet.
      final trigger = openAttemptCallback();
      trigger();
      trigger();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-entry-cancel')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
        findsNothing,
      );
      expect(controllerBuilds, 0);

      // Stale confirmation after background + return to foreground is rejected.
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-entry-confirm')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(controllerBuilds, 0);
      expect(webMounts, 0);

      // Background replay (confirming while hidden) is rejected.
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();
      final confirmCallback = tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(
                const ValueKey('blackboard-attempt-entry-confirm'),
              ),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed!;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      confirmCallback();
      await tester.pump();
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(controllerBuilds, 0);
      expect(webMounts, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
        findsNothing,
      );

      // Triggering entry while backgrounded does not open confirmation sheet.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      openAttemptCallback()();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
        findsNothing,
      );
      expect(controllerBuilds, 0);
      expect(webMounts, 0);

      // School logout while confirmation sheet is open invalidates confirmation.
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();
      invalidateSchoolSession();
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-entry-confirm')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(controllerBuilds, 0);
      expect(webMounts, 0);

      // A fresh foreground confirmation after stale rejections succeeds once.
      await tester.tap(openAttempt);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-entry-confirm')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BlackboardAttemptPage), findsOneWidget);
      expect(controllerBuilds, 1);
      expect(webMounts, 1);

      await tester.pump(const Duration(seconds: 4));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'active stages keep one WebView mounted, enable inspect only on rules, guard inspect reentry, and display recognized rules and missing evidence on restricted',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final inspectGate = Completer<void>();
      final controller = _FakeBlackboardAttemptController();
      controller.onInspect = () => inspectGate.future;
      addTearDown(controller.dispose);

      var mounts = 0;
      var disposes = 0;

      await tester.pumpWidget(
        _wrapPage(
          _launcherFor(
            (_) => BlackboardAttemptPage(
              controller: controller,
              webViewBuilder: (_, _) => _WebViewMountProbe(
                onMount: () => mounts++,
                onDispose: () => disposes++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('launch-attempt')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.closeCalls, 0);
      expect(mounts, 1);
      expect(disposes, 0);

      final inspectBtn = find.byKey(
        const ValueKey('blackboard-attempt-inspect-button'),
      );
      VoidCallback? inspectCallback() => tester
          .widget<FilledButton>(
            find.descendant(
              of: inspectBtn,
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed;

      // Loading/auth/school/catalog keep the same WebView mounted and disable inspect.
      for (final stage in const [
        AttemptStage.loading,
        AttemptStage.auth,
        AttemptStage.school,
        AttemptStage.catalog,
      ]) {
        controller.emit(stage);
        await tester.pump();
        expect(mounts, 1);
        expect(disposes, 0);
        expect(inspectCallback(), isNull);
      }
      expect(find.textContaining('选课 → 自我测验 → 点标题到说明页'), findsOneWidget);

      // Rules stage locks native touch and enables 读取本页 without remounting WebView.
      controller.emit(AttemptStage.rules);
      await tester.pump();
      expect(mounts, 1);
      expect(disposes, 0);
      expect(inspectCallback(), isNotNull);
      expect(find.text('读取本页'), findsOneWidget);
      expect(find.textContaining('网页已锁定'), findsOneWidget);
      expect(find.textContaining('不可点击「开始」或「继续」'), findsOneWidget);
      expect(find.textContaining('不读取真题'), findsOneWidget);

      // Double-tap on 读取本页 triggers inspect() only once while pending.
      await tester.tap(inspectBtn);
      await tester.tap(inspectBtn);
      await tester.pump();
      expect(controller.inspectCalls, 1);

      // Checking keeps the same WebView mounted until teardown receipt arrives.
      controller.emit(AttemptStage.checking);
      await tester.pump();
      expect(mounts, 1);
      expect(disposes, 0);
      expect(inspectCallback(), isNull);
      expect(find.text('正在核对…'), findsOneWidget);

      // Restricted unmounts WebView and presents recognized rules + missing evidence.
      inspectGate.complete();
      controller.emit(
        AttemptStage.restricted,
        resumeAllowed: true,
        multipleAllowed: true,
      );
      await tester.pumpAndSettle();
      expect(mounts, 1);
      expect(disposes, 1);
      expect(
        find.byKey(
          const ValueKey('synthetic-attempt-webview'),
          skipOffstage: false,
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-attempt-terminal-restricted')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-attempt-rules-card')),
        findsOneWidget,
      );
      expect(find.text('无法确认全部测验规则'), findsOneWidget);
      expect(find.textContaining('网页已关闭，未读取题目'), findsOneWidget);
      expect(find.textContaining('允许保存并稍后继续'), findsOneWidget);
      expect(find.textContaining('允许多次尝试（不等于不限次数）'), findsOneWidget);
      expect(find.textContaining('多次尝试不等于不限次数'), findsOneWidget);
      expect(find.textContaining('是否计时、有无截止时间不明确'), findsOneWidget);
      expect(find.textContaining('是否允许回退改题不明确'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-attempt-logout-disclaimer')),
        findsOneWidget,
      );
      expect(find.textContaining('不代表已退出学校账号'), findsOneWidget);
      // No practice, submit, answer sheet, or reconnect controls.
      expect(
        find.byKey(const ValueKey('blackboard-practice-launcher')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-answer-sheet')),
        findsNothing,
      );
      expect(find.textContaining('重新连接'), findsNothing);

      // Verify restricted with unrecognized rules (both false) stays truthful.
      controller.emit(
        AttemptStage.restricted,
        resumeAllowed: false,
        multipleAllowed: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('未看到明确说明'), findsNWidgets(2));
      expect(find.textContaining('是否允许稍后继续不明确'), findsOneWidget);
      expect(find.textContaining('是否允许多次尝试不明确'), findsOneWidget);

      final returnBtn = find.byKey(
        const ValueKey('blackboard-attempt-return-button'),
      );
      await _scrollTo(tester, returnBtn);
      await tester.tap(returnBtn);
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardAttemptPage), findsNothing);
      expect(controller.disposed, isFalse);
      expect(mounts, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'failed, closed, and unconfirmed terminal stages unmount WebView, never auto-reconnect, never claim school logout, and return cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final terminal in const [
        AttemptStage.failed,
        AttemptStage.closed,
        AttemptStage.unconfirmed,
      ]) {
        final controller = _FakeBlackboardAttemptController(
          stage: AttemptStage.catalog,
        );
        var mounts = 0;
        var disposes = 0;

        await tester.pumpWidget(
          _wrapPage(
            _launcherFor(
              (_) => BlackboardAttemptPage(
                key: ValueKey('attempt-terminal-page-${terminal.name}'),
                controller: controller,
                webViewBuilder: (_, _) => _WebViewMountProbe(
                  onMount: () => mounts++,
                  onDispose: () => disposes++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('launch-attempt')));
        await tester.pumpAndSettle();
        expect(controller.closeCalls, 0);
        expect(mounts, 1);
        expect(disposes, 0);

        controller.emit(terminal);
        await tester.pumpAndSettle();

        expect(disposes, 1);
        expect(
          find.byKey(
            const ValueKey('synthetic-attempt-webview'),
            skipOffstage: false,
          ),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('blackboard-attempt-terminal-${terminal.name}')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('blackboard-attempt-rules-card')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('blackboard-attempt-logout-disclaimer')),
          findsOneWidget,
        );
        expect(find.textContaining('不代表已退出学校账号'), findsOneWidget);
        if (terminal == AttemptStage.unconfirmed) {
          expect(find.text('无法确认网页是否已关闭'), findsOneWidget);
        }

        final returnBtn = find.byKey(
          const ValueKey('blackboard-attempt-return-button'),
        );
        await _scrollTo(tester, returnBtn);
        await tester.tap(returnBtn);
        await tester.pumpAndSettle();
        expect(find.byType(BlackboardAttemptPage), findsNothing);
        expect(mounts, 1);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        controller.dispose();
      }
    },
  );

  testWidgets(
    'manual close, hidden/paused lifecycle, route coverage, and exit close and clean up without auto-reconnect',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      // 1. Manual close button closes and unmounts WebView.
      final manualController = _FakeBlackboardAttemptController(
        stage: AttemptStage.school,
      );
      var manualMounts = 0;
      var manualDisposes = 0;
      await tester.pumpWidget(
        _wrapPage(
          BlackboardAttemptPage(
            controller: manualController,
            webViewBuilder: (_, _) => _WebViewMountProbe(
              onMount: () => manualMounts++,
              onDispose: () => manualDisposes++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-close-button')),
      );
      await tester.pumpAndSettle();
      expect(manualController.closeCalls, 1);
      expect(manualMounts, 1);
      expect(manualDisposes, 1);
      expect(
        find.byKey(const ValueKey('blackboard-attempt-terminal-closed')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      manualController.dispose();

      // 2. Hidden and paused lifecycle states close immediately and never auto-reconnect on resume.
      for (final state in const [
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final controller = _FakeBlackboardAttemptController(
          stage: AttemptStage.catalog,
        );
        var mounts = 0;
        var disposes = 0;
        await tester.pumpWidget(
          _wrapPage(
            BlackboardAttemptPage(
              key: ValueKey('attempt-lifecycle-${state.name}'),
              controller: controller,
              webViewBuilder: (_, _) => _WebViewMountProbe(
                onMount: () => mounts++,
                onDispose: () => disposes++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Hidden/paused suppresses frame rendering: verify close() immediately,
        // then verify WebView unmounted and never auto-reconnected on resume.
        tester.binding.handleAppLifecycleStateChanged(state);
        expect(controller.closeCalls, 1);
        expect(controller.showWeb, isFalse);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(mounts, 1);
        expect(disposes, 1);
        expect(
          find.byKey(
            const ValueKey('synthetic-attempt-webview'),
            skipOffstage: false,
          ),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('blackboard-attempt-terminal-closed')),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        controller.dispose();
      }

      // 3. Covering route closes immediately and stays closed after covering route pops.
      final coveredController = _FakeBlackboardAttemptController(
        stage: AttemptStage.rules,
      );
      var coveredMounts = 0;
      var coveredDisposes = 0;
      await tester.pumpWidget(
        _wrapPage(
          BlackboardAttemptPage(
            controller: coveredController,
            webViewBuilder: (_, _) => _WebViewMountProbe(
              onMount: () => coveredMounts++,
              onDispose: () => coveredDisposes++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final navigator = Navigator.of(
        tester.element(find.byType(BlackboardAttemptPage)),
      );
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('覆盖路由')),
        ),
      );
      await tester.pumpAndSettle();
      expect(coveredController.closeCalls, 1);
      expect(coveredDisposes, 1);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(coveredMounts, 1);
      expect(
        find.byKey(const ValueKey('blackboard-attempt-terminal-closed')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      coveredController.dispose();

      // 4. Leaving route closes injected controller without disposing it, and disposes owned controller.
      final injected = _FakeBlackboardAttemptController(
        stage: AttemptStage.auth,
      );
      addTearDown(injected.dispose);
      await tester.pumpWidget(
        _wrapPage(
          _launcherFor(
            (_) => BlackboardAttemptPage(
              controller: injected,
              webViewBuilder: (_, _) => const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('launch-attempt')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-official-back')),
      );
      await tester.pumpAndSettle();
      expect(injected.closeCalls, 1);
      expect(injected.disposed, isFalse);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      final owned = _FakeBlackboardAttemptController(stage: AttemptStage.auth);
      await tester.pumpWidget(
        _wrapPage(
          _launcherFor(
            (_) => BlackboardAttemptPage(
              key: const ValueKey('attempt-owned-cleanup'),
              controllerBuilder: () => owned,
              webViewBuilder: (_, _) => const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('launch-attempt')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(owned.closeCalls, 1);
      expect(owned.disposed, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'integrates with real BlackboardAttemptController over synthetic channel for rules inspection and school logout',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      Future<void> emitPlatformEvent(
        MethodChannel channel,
        String method,
        Object? args,
      ) => messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, args)),
        null,
      );

      // 1. Rules inspection flow with real BlackboardAttemptController.
      const inspectChannel = MethodChannel(
        '${BlackboardAttemptController.viewType}/41',
      );
      final inspectMethods = <String>[];
      messenger.setMockMethodCallHandler(inspectChannel, (call) async {
        inspectMethods.add(call.method);
        return switch (call.method) {
          'start' => null,
          'rules' => '[true,true]',
          'destroy' => {'destroyed': true, 'valid': true},
          _ => throw StateError('unexpected call ${call.method}'),
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(inspectChannel, null),
      );

      var mounts = 0;
      var disposes = 0;
      await tester.pumpWidget(
        _wrapPage(
          BlackboardAttemptPage(
            key: const ValueKey('attempt-real-inspect'),
            webViewBuilder: (_, controller) => _ChannelAttachWebView(
              controller: controller,
              viewId: 41,
              onMount: () => mounts++,
              onDispose: () => disposes++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(mounts, 1);
      expect(inspectMethods, ['start']);

      await emitPlatformEvent(inspectChannel, 'ready', {
        'kind': 'RULES',
        'generation': 1,
      });
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-inspect-button')),
      );
      await tester.pumpAndSettle();

      expect(inspectMethods, ['start', 'rules', 'destroy']);
      expect(disposes, 1);
      expect(
        find.byKey(const ValueKey('blackboard-attempt-terminal-restricted')),
        findsOneWidget,
      );
      expect(find.textContaining('允许保存并稍后继续'), findsOneWidget);
      expect(find.textContaining('允许多次尝试（不等于不限次数）'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      // 2. School logout closes real BlackboardAttemptController and unmounts WebView.
      const logoutChannel = MethodChannel(
        '${BlackboardAttemptController.viewType}/42',
      );
      final logoutMethods = <String>[];
      messenger.setMockMethodCallHandler(logoutChannel, (call) async {
        logoutMethods.add(call.method);
        return switch (call.method) {
          'start' => null,
          'destroy' => {'destroyed': true, 'valid': true},
          _ => throw StateError('unexpected call ${call.method}'),
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(logoutChannel, null),
      );

      var logoutDisposes = 0;
      await tester.pumpWidget(
        _wrapPage(
          BlackboardAttemptPage(
            key: const ValueKey('attempt-real-logout'),
            webViewBuilder: (_, controller) => _ChannelAttachWebView(
              controller: controller,
              viewId: 42,
              onMount: () {},
              onDispose: () => logoutDisposes++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(logoutMethods, ['start']);
      await emitPlatformEvent(logoutChannel, 'ready', {
        'kind': 'CATALOG',
        'generation': 2,
      });
      await tester.pump();

      invalidateSchoolSession();
      await tester.pumpAndSettle();
      expect(logoutMethods, ['start', 'destroy']);
      expect(logoutDisposes, 1);
      expect(
        find.byKey(const ValueKey('blackboard-attempt-terminal-closed')),
        findsOneWidget,
      );
      expect(find.textContaining('不代表已退出学校账号'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '320dp 2.0x text scale across light/dark, reduced motion and high contrast preserves WebView area and controls without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final scenario in const [
        (dark: false, reduceMotion: true, highContrast: false),
        (dark: true, reduceMotion: true, highContrast: true),
        (dark: true, reduceMotion: false, highContrast: false),
      ]) {
        final settings = AppearanceSettings(
          glass: !scenario.highContrast,
          blur: !scenario.highContrast,
          contrast: scenario.highContrast ? 1 : 0,
        );

        // Pre-connect entry card and confirmation sheet at 320dp 2.0x.
        final ordinary = _OfflineGuardController();
        await tester.pumpWidget(
          _wrapPage(
            BlackboardPageView(
              controller: ordinary,
              webViewBuilder: (_, _) => const SizedBox.expand(),
              attemptControllerBuilder: () =>
                  _FakeBlackboardAttemptController(),
              attemptWebViewBuilder: (_, _) => const SizedBox.expand(),
            ),
            dark: scenario.dark,
            scale: 2.0,
            highContrast: scenario.highContrast,
            reduceMotion: scenario.reduceMotion,
            settings: settings,
          ),
        );
        await tester.pumpAndSettle();
        final openAttempt = find.byKey(
          const ValueKey('blackboard-open-attempt'),
        );
        await _scrollTo(tester, openAttempt);
        await tester.tap(openAttempt);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-attempt-entry-sheet')),
          findsOneWidget,
        );
        final cancelSheetBtn = find.byKey(
          const ValueKey('blackboard-attempt-entry-cancel'),
        );
        await Scrollable.ensureVisible(tester.element(cancelSheetBtn));
        await tester.pumpAndSettle();
        await tester.tap(cancelSheetBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        ordinary.dispose();

        // Active loading & rules stages preserve WebView height and reachable buttons.
        final attemptController = _FakeBlackboardAttemptController(
          stage: AttemptStage.loading,
        );
        await tester.pumpWidget(
          _wrapPage(
            BlackboardAttemptPage(
              controller: attemptController,
              webViewBuilder: (_, _) => const SizedBox.expand(
                key: ValueKey('compact-attempt-webview'),
                child: Center(child: Text('测验说明网页空间')),
              ),
            ),
            dark: scenario.dark,
            scale: 2.0,
            highContrast: scenario.highContrast,
            reduceMotion: scenario.reduceMotion,
            settings: settings,
          ),
        );
        await tester.pump();
        if (scenario.reduceMotion) {
          expect(
            find.byKey(const ValueKey('blackboard-attempt-static-loading-bar')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('blackboard-attempt-loading-bar')),
            findsNothing,
          );
        } else {
          expect(
            find.byKey(const ValueKey('blackboard-attempt-loading-bar')),
            findsOneWidget,
          );
        }
        expect(
          tester
              .getSize(find.byKey(const ValueKey('compact-attempt-webview')))
              .height,
          greaterThanOrEqualTo(240),
        );

        attemptController.emit(AttemptStage.rules);
        await tester.pump();
        final rulesWebHeight = tester
            .getSize(find.byKey(const ValueKey('compact-attempt-webview')))
            .height;
        expect(rulesWebHeight, greaterThanOrEqualTo(240));

        // Collapsing guide keeps controls reachable and preserves or expands WebView area.
        await tester.tap(
          find.byKey(const ValueKey('blackboard-attempt-guide-toggle')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-attempt-official-guide')),
          findsNothing,
        );
        expect(
          tester
              .getSize(find.byKey(const ValueKey('compact-attempt-webview')))
              .height,
          greaterThanOrEqualTo(rulesWebHeight),
        );
        final inspectBtn = find.byKey(
          const ValueKey('blackboard-attempt-inspect-button'),
        );
        await Scrollable.ensureVisible(tester.element(inspectBtn));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(
                find.descendant(
                  of: inspectBtn,
                  matching: find.byType(FilledButton),
                ),
              )
              .onPressed,
          isNotNull,
        );
        expect(tester.takeException(), isNull);

        // Terminal restricted and unconfirmed views render cleanly without overflow.
        attemptController.emit(
          AttemptStage.restricted,
          resumeAllowed: true,
          multipleAllowed: true,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-attempt-rules-card')),
          findsOneWidget,
        );
        final returnBtn = find.byKey(
          const ValueKey('blackboard-attempt-return-button'),
        );
        await _scrollTo(tester, returnBtn);
        expect(returnBtn, findsOneWidget);
        expect(tester.takeException(), isNull);

        attemptController.emit(AttemptStage.unconfirmed);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-attempt-terminal-unconfirmed')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        attemptController.dispose();
      }
    },
  );
}
