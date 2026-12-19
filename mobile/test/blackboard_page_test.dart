import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/blackboard_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/blackboard_session.dart';
import 'package:campus_schedule/ui/blackboard/blackboard_page.dart';
import 'package:campus_schedule/ui/common/app_icon_controls.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';
import 'support/memory_schedule_repository.dart';

class _FakeBlackboardController extends ChangeNotifier
    implements BlackboardController {
  _FakeBlackboardController({
    this.connected = false,
    this.ready = false,
    this.page,
  });

  @override
  bool connected;
  @override
  bool busy = false;
  @override
  bool ready;
  @override
  BlackboardPage? page;

  int connectCalls = 0;
  int showOfficialCalls = 0;
  int readCalls = 0;
  int disconnectCalls = 0;
  final List<BlackboardItem> openedItems = <BlackboardItem>[];
  bool disposed = false;

  Future<void> Function()? onRead;
  Future<void> Function(BlackboardItem item)? onOpen;

  void emit({
    bool? connected,
    bool? busy,
    bool? ready,
    BlackboardPage? page,
    bool clearPage = false,
  }) {
    if (disposed) {
      return;
    }
    if (connected != null) {
      this.connected = connected;
    }
    if (busy != null) {
      this.busy = busy;
    }
    if (ready != null) {
      this.ready = ready;
    }
    if (clearPage) {
      this.page = null;
    } else if (page != null) {
      this.page = page;
    }
    notifyListeners();
  }

  @override
  void connect() {
    if (disposed || connected) {
      return;
    }
    connectCalls++;
    connected = true;
    busy = true;
    ready = false;
    page = null;
    notifyListeners();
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
  void showOfficial() {
    if (disposed || !connected || busy || page == null) {
      return;
    }
    showOfficialCalls++;
    page = null;
    notifyListeners();
  }

  @override
  Future<void> read() async {
    if (disposed || !ready || busy || page != null) {
      return;
    }
    readCalls++;
    if (onRead != null) {
      await onRead!();
    }
  }

  @override
  Future<void> open(BlackboardItem item) async {
    final current = page;
    if (disposed ||
        !ready ||
        busy ||
        current is! BlackboardList ||
        !current.items.contains(item) ||
        item.destination == null) {
      return;
    }
    openedItems.add(item);
    if (onOpen != null) {
      await onOpen!(item);
    }
  }

  @override
  void disconnect() {
    if (disposed || !connected) {
      return;
    }
    disconnectCalls++;
    connected = false;
    busy = false;
    ready = false;
    page = null;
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
    key: ValueKey('synthetic-bb-webview'),
    color: Colors.transparent,
    child: Center(child: Text('合成官方网页占位')),
  );
}

class _SessionAttachStub extends StatefulWidget {
  const _SessionAttachStub({
    required this.controller,
    required this.address,
    required this.payload,
  });

  final BlackboardController controller;
  final String address;
  final Object? payload;

  @override
  State<_SessionAttachStub> createState() => _SessionAttachStubState();
}

class _SessionAttachStubState extends State<_SessionAttachStub> {
  late final BlackboardSession _session;

  @override
  void initState() {
    super.initState();
    _session = BlackboardSession(
      address: () async => widget.address,
      evaluate: () async => widget.payload,
    );
    widget.controller.attach(_session, (_) async {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.controller.loaded(_session);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand(
    key: ValueKey('real-controller-webview-stub'),
    child: Center(child: Text('合成会话网页')),
  );
}

Widget _wrapPage(
  Widget home, {
  bool dark = false,
  double scale = 1.0,
  bool highContrast = false,
  bool reduceMotion = false,
  AppearanceSettings settings = const AppearanceSettings(),
  ScheduleData schedule = const ScheduleData(),
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    repositoryProvider.overrideWithValue(MemoryRepository(schedule)),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(settings),
    ),
    currentAppearanceProvider.overrideWithValue(settings),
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

Uri _courseUri(String id) => Uri.parse(
  'https://${SchoolEndpoints.blackboardHost}/webapps/blackboard/execute/launcher?type=Course&id=$id&url=',
);

Uri _gradedUri(String id) => Uri.parse(
  'https://${SchoolEndpoints.blackboardHost}/webapps/gradebook/do/student/viewAttempts?method=list&course_id=_1_1&outcome_id=$id&outcome_definition_id=_3_1',
);

Uri _attemptUri(String id) => Uri.parse(
  'https://${SchoolEndpoints.blackboardHost}/webapps/assessment/review/review.jsp?attempt_id=$id&course_id=_1_1&content_id=_5_1',
);

BlackboardReview _sampleReview() => BlackboardReview([
  BlackboardChoice(
    1,
    '合成题干一\n第二行内容',
    '1.5 分，满分 2.5 分',
    BlackboardQuestionType.unknown,
    const ['甲选项', '乙选项', '丙选项'],
    const {0, 2},
    const {1, 2},
  ),
  BlackboardChoice(
    2,
    '合成题干二（重复干扰项）',
    '0 分，满分 2 分',
    BlackboardQuestionType.singleChoice,
    const ['相同项', '唯一正确项', '相同项'],
    const {1},
    null,
  ),
  const BlackboardStem(3, '合成仅题干回顾题目', '2 分，满分 2 分'),
  const OfficialOnly(4),
]);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'More tab exposes more-blackboard respecting demo and busy without pinning',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrapPage(const AppShell()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      final entry = find.byKey(const ValueKey('more-blackboard'));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-entry-card')),
          matching: entry,
        ),
        findsOneWidget,
      );
      expect(find.text('刷题'), findsOneWidget);
      expect(find.text('Blackboard 已交复习'), findsOneWidget);
      expect(tester.widget<AppArrowPreference>(entry).enabled, isTrue);

      // Demo mode disables the Blackboard entry.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(tester.widget<AppArrowPreference>(entry).enabled, isFalse);

      // Exit demo and open BlackboardPageView.
      await tester.tap(find.text('退出示例'));
      await tester.pumpAndSettle();
      expect(tester.widget<AppArrowPreference>(entry).enabled, isTrue);

      await _scrollTo(tester, entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();

      expect(find.byType(BlackboardPageView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-preconnect-view')),
        findsOneWidget,
      );
      // No dock pin button is offered for Blackboard.
      expect(find.byKey(const ValueKey('dock-pin-button')), findsNothing);
      // Shell marks busy while route is open, disabling repeated opens.
      expect(
        tester
            .widget<AppArrowPreference>(
              find.byKey(
                const ValueKey('more-blackboard'),
                skipOffstage: false,
              ),
            )
            .enabled,
        isFalse,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardPageView), findsNothing);
      expect(tester.widget<AppArrowPreference>(entry).enabled, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'explicit connect keeps single WebView mounted via Offstage and unmounts on disconnect',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _FakeBlackboardController();
      addTearDown(controller.dispose);
      var mounts = 0;
      var disposes = 0;

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, _) => _WebViewMountProbe(
              onMount: () => mounts++,
              onDispose: () => disposes++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pre-connect: never auto-connects or mounts WebView.
      expect(controller.connectCalls, 0);
      expect(mounts, 0);
      expect(
        find.byKey(const ValueKey('blackboard-preconnect-view')),
        findsOneWidget,
      );

      // Explicit connect mounts WebView once.
      await tester.tap(find.byKey(const ValueKey('blackboard-connect-button')));
      await tester.pump();
      expect(controller.connectCalls, 1);
      expect(mounts, 1);
      expect(disposes, 0);
      expect(
        find.byKey(const ValueKey('blackboard-official-guide')),
        findsOneWidget,
      );
      // Read button is disabled while loading / not ready.
      final readButton = find.byKey(const ValueKey('blackboard-read-button'));
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: readButton,
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );

      // Become ready: read button enables and triggers read().
      controller.emit(busy: false, ready: true);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: readButton,
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNotNull,
      );

      await tester.tap(readButton);
      await tester.pump();
      expect(controller.readCalls, 1);

      // Emitting native list hides WebView via Offstage without unmounting it.
      controller.emit(
        page: BlackboardList(BlackboardListKind.courses, [
          BlackboardItem('合成课程一', '2026-2027-1', _courseUri('_1_1')),
        ]),
      );
      await tester.pumpAndSettle();
      expect(mounts, 1);
      expect(disposes, 0);
      expect(find.byKey(const ValueKey('synthetic-bb-webview')), findsNothing);
      expect(
        find.byKey(const ValueKey('synthetic-bb-webview'), skipOffstage: false),
        findsOneWidget,
      );

      // Return to official page: same WebView becomes visible again.
      await _scrollTo(
        tester,
        find.byKey(const ValueKey('blackboard-list-official')),
      );
      await tester.tap(find.byKey(const ValueKey('blackboard-list-official')));
      await tester.pumpAndSettle();
      expect(controller.showOfficialCalls, 1);
      expect(mounts, 1);
      expect(disposes, 0);
      expect(
        find.byKey(const ValueKey('synthetic-bb-webview')),
        findsOneWidget,
      );

      // Disconnect unmounts WebView and returns to pre-connect screen.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-disconnect-button')),
      );
      await tester.pumpAndSettle();
      expect(controller.disconnectCalls, 1);
      expect(disposes, 1);
      expect(
        find.byKey(const ValueKey('synthetic-bb-webview'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-preconnect-view')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'system back returns from native view to official WebView then disconnects on exit without disposing injected controller',
    (tester) async {
      final controller = _FakeBlackboardController(
        connected: true,
        ready: true,
        page: BlackboardList(BlackboardListKind.courses, [
          BlackboardItem('合成课程', null, _courseUri('_1_1')),
        ]),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapPage(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const ValueKey('launch-bb'),
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => BlackboardPageView(
                          controller: controller,
                          webViewBuilder: (_, _) =>
                              const SizedBox.expand(child: Text('官方页')),
                        ),
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('launch-bb')));
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardPageView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-list-courses')),
        findsOneWidget,
      );

      // First system back returns to official WebView rather than closing session.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardPageView), findsOneWidget);
      expect(controller.showOfficialCalls, 1);
      expect(controller.disconnectCalls, 0);
      expect(
        find.byKey(const ValueKey('blackboard-official-view')),
        findsOneWidget,
      );

      // Second system back exits route and disconnects, keeping injected controller alive.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BlackboardPageView), findsNothing);
      expect(controller.disconnectCalls, 1);
      expect(controller.disposed, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'lists branch by kind, restrict taps to valid destinations, guide when no targets exist, and confirm before opening attempts',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final courseValid = BlackboardItem(
        '合成中药学',
        '课程编号 101',
        _courseUri('_1_1'),
      );
      const courseNoTarget = BlackboardItem('无链接课程', '仅展示', null);

      final controller = _FakeBlackboardController(
        connected: true,
        ready: true,
        page: BlackboardList(BlackboardListKind.courses, [
          courseValid,
          courseNoTarget,
        ]),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('课程列表'), findsOneWidget);
      // Informational row is non-interactive semantically and tapping its center does nothing.
      final infoRow = find.byKey(const ValueKey('blackboard-item-1'));
      await _scrollTo(tester, infoRow);
      expect(
        tester.widget<Semantics>(infoRow).properties.button,
        isNot(isTrue),
      );
      expect(
        find.descendant(of: infoRow, matching: find.byType(InkWell)),
        findsNothing,
      );
      await tester.tapAt(tester.getCenter(infoRow));
      await tester.pumpAndSettle();
      expect(controller.openedItems, isEmpty);

      // Tapping valid course row calls open() directly.
      await tester.tap(find.byKey(const ValueKey('blackboard-item-0')));
      await tester.pumpAndSettle();
      expect(controller.openedItems, [courseValid]);

      // Graded list with zero valid targets shows official guidance.
      controller.emit(
        page: BlackboardList(BlackboardListKind.graded, const [
          BlackboardItem('单元测验一', '已评分 18/20', null),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('已评分项目'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-list-no-targets')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('blackboard-list-no-target-official')),
      );
      await tester.pumpAndSettle();
      expect(controller.showOfficialCalls, 1);

      // Empty list shows recoverable empty card.
      controller.emit(
        page: BlackboardList(BlackboardListKind.graded, const []),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-list-empty')),
        findsOneWidget,
      );

      // Attempts list requires explicit confirmation sheet before open().
      final attemptItem = BlackboardItem(
        '第 1 次已交记录',
        '得分 19/20',
        _attemptUri('_4_1'),
      );
      controller.emit(
        page: BlackboardList(BlackboardListKind.attempts, [
          attemptItem,
          BlackboardItem('另一条有效已评分测试', null, _gradedUri('_2_1')),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('历次提交记录'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('blackboard-item-0')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-confirm-sheet')),
        findsOneWidget,
      );
      expect(controller.openedItems.length, 1);

      // Cancel keeps open count unchanged.
      await tester.tap(find.byKey(const ValueKey('blackboard-attempt-cancel')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-attempt-confirm-sheet')),
        findsNothing,
      );
      expect(controller.openedItems.length, 1);

      // Confirm proceeds to open attempt.
      await tester.tap(find.byKey(const ValueKey('blackboard-item-0')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-attempt-confirm')),
      );
      await tester.pumpAndSettle();
      expect(controller.openedItems, [courseValid, attemptItem]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'review collapses answer by default, separates original selection and correct marks, never guesses unknown type, resets on switch, and degrades stem/OfficialOnly',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _FakeBlackboardController(
        connected: true,
        ready: true,
        page: _sampleReview(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Q1: unknown type with multiple flags & multiple selections is never guessed.
      expect(find.text('第 1 题'), findsOneWidget);
      expect(find.text('1 / 4'), findsOneWidget);
      expect(find.text('题型未明示'), findsOneWidget);
      expect(find.text('多选'), findsNothing);
      expect(find.text('单选'), findsNothing);
      expect(find.text('得分：1.5 分，满分 2.5 分'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-answer-panel')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-correct-0')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-selected-1')),
        findsNothing,
      );
      // Prev button disabled on Q1.
      final prevButton = find.byKey(const ValueKey('blackboard-prev-question'));
      expect(
        tester
            .widget<OutlinedButton>(
              find.descendant(
                of: prevButton,
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );

      // Reveal answer: correct marks and original selections are shown separately.
      final toggle = find.byKey(const ValueKey('blackboard-toggle-answer'));
      await _scrollTo(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('blackboard-answer-panel')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-correct-0')),
        findsOneWidget,
      );
      final correctBadgeBox = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('blackboard-option-correct-0')),
      );
      final selectedBadgeBox = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('blackboard-option-selected-1')),
      );
      final scheme = Theme.of(
        tester.element(
          find.byKey(const ValueKey('blackboard-option-correct-0')),
        ),
      ).colorScheme;
      expect(
        (correctBadgeBox.decoration as BoxDecoration).color,
        scheme.tertiaryContainer,
      );
      expect(
        (selectedBadgeBox.decoration as BoxDecoration).color,
        scheme.primaryContainer,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-selected-0')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-selected-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-correct-1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-correct-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-option-selected-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-correct-summary')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('blackboard-selected-summary')),
        findsOneWidget,
      );
      expect(find.text('本次提交记录包含多项原选，但学校未明示题型。'), findsOneWidget);

      // Next question resets answer to collapsed!
      final nextButton = find.byKey(const ValueKey('blackboard-next-question'));
      await _scrollTo(tester, nextButton);
      await tester.tap(nextButton);
      await tester.pumpAndSettle();

      expect(find.text('第 2 题'), findsOneWidget);
      expect(find.text('单选'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-answer-panel')),
        findsNothing,
      );

      // Q2 ambiguous original selection explains clearly when revealed.
      await _scrollTo(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.textContaining('原选未唯一对应'), findsOneWidget);

      // Q3 stem-only degrades cleanly without answer toggle.
      await _scrollTo(tester, nextButton);
      await tester.tap(nextButton);
      await tester.pumpAndSettle();
      expect(find.text('第 3 题'), findsOneWidget);
      expect(find.text('仅题干与得分'), findsOneWidget);
      expect(find.text('合成仅题干回顾题目'), findsOneWidget);
      expect(find.text('得分：2 分，满分 2 分'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-stem-notice')),
        findsOneWidget,
      );
      expect(toggle, findsNothing);

      // Answer sheet jumps directly to Q4 (OfficialOnly) and resets answer state.
      final sheetButton = find.byKey(const ValueKey('blackboard-sheet-button'));
      await _scrollTo(tester, sheetButton);
      await tester.tap(sheetButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('blackboard-answer-sheet')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('blackboard-jump-4')));
      await tester.pumpAndSettle();
      expect(find.text('第 4 题'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-official-only-notice')),
        findsOneWidget,
      );
      // Next button disabled on last question.
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: nextButton,
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );

      // OfficialOnly fallback button returns to official page.
      await tester.tap(
        find.byKey(const ValueKey('blackboard-official-only-open')),
      );
      await tester.pumpAndSettle();
      expect(controller.showOfficialCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'all failure states are recoverable via official page, retry, or disconnect',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _FakeBlackboardController(
        connected: true,
        ready: true,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final issue in BlackboardIssue.values) {
        controller.emit(
          connected: true,
          busy: false,
          ready: issue != BlackboardIssue.gateway,
          page: BlackboardFailure(issue),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('blackboard-failure-${issue.name}')),
          findsOneWidget,
        );

        if (issue == BlackboardIssue.timeout) {
          final beforeReads = controller.readCalls;
          final beforeOfficial = controller.showOfficialCalls;
          await tester.tap(
            find.byKey(const ValueKey('blackboard-failure-retry')),
          );
          // Must switch to official view first and wait until next frame before reading.
          expect(controller.showOfficialCalls, beforeOfficial + 1);
          expect(controller.readCalls, beforeReads);
          await tester.pump();
          expect(controller.readCalls, beforeReads + 1);
          await tester.pumpAndSettle();
        } else {
          final beforeOfficial = controller.showOfficialCalls;
          await tester.tap(
            find.byKey(const ValueKey('blackboard-failure-official')),
          );
          await tester.pumpAndSettle();
          expect(controller.showOfficialCalls, beforeOfficial + 1);
        }
      }

      // Retry read must cancel if disconnected before the next frame runs.
      controller.emit(
        connected: true,
        busy: false,
        ready: true,
        page: BlackboardFailure(BlackboardIssue.network),
      );
      await tester.pumpAndSettle();
      final readsBeforeDisconnect = controller.readCalls;
      await tester.tap(find.byKey(const ValueKey('blackboard-failure-retry')));
      controller.disconnect();
      await tester.pumpAndSettle();
      expect(controller.readCalls, readsBeforeDisconnect);

      // Retry read must also cancel if another route covers this page before next frame.
      controller.emit(
        connected: true,
        busy: false,
        ready: true,
        page: BlackboardFailure(BlackboardIssue.timeout),
      );
      await tester.pumpAndSettle();
      final readsBeforeCover = controller.readCalls;
      final navigator = Navigator.of(
        tester.element(find.byType(BlackboardPageView)),
      );
      await tester.tap(find.byKey(const ValueKey('blackboard-failure-retry')));
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('前景覆盖页')),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.readCalls, readsBeforeCover);
      navigator.pop();
      await tester.pumpAndSettle();

      // Gateway failure recovers cleanly via disconnect.
      final disconnectsBeforeGateway = controller.disconnectCalls;
      controller.emit(
        connected: true,
        busy: false,
        ready: false,
        page: BlackboardFailure(BlackboardIssue.gateway),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('blackboard-failure-disconnect')),
      );
      await tester.pumpAndSettle();
      expect(controller.disconnectCalls, disconnectsBeforeGateway + 1);
      expect(
        find.byKey(const ValueKey('blackboard-preconnect-view')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '320dp 2.0x text scale across light/dark, reduced motion and high contrast lays out without overflow and preserves WebView space',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final scenario in [
        (dark: false, reduceMotion: true, highContrast: false),
        (dark: true, reduceMotion: true, highContrast: true),
        (dark: true, reduceMotion: false, highContrast: false),
      ]) {
        final controller = _FakeBlackboardController();
        final settings = AppearanceSettings(
          glass: !scenario.highContrast,
          blur: !scenario.highContrast,
          contrast: scenario.highContrast ? 1 : 0,
        );

        await tester.pumpWidget(
          _wrapPage(
            BlackboardPageView(
              controller: controller,
              webViewBuilder: (_, _) => const SizedBox.expand(
                key: ValueKey('compact-bb-webview'),
                child: Center(child: Text('认证页面空间')),
              ),
            ),
            dark: scenario.dark,
            scale: 2.0,
            highContrast: scenario.highContrast,
            reduceMotion: scenario.reduceMotion,
            settings: settings,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-preconnect-view')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Connected busy official page: static bar in reduced motion, generous WebView space.
        controller.emit(
          connected: true,
          busy: true,
          ready: false,
          clearPage: true,
        );
        await tester.pump();
        if (scenario.reduceMotion) {
          expect(
            find.byKey(const ValueKey('blackboard-static-loading-bar')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('blackboard-loading-bar')),
            findsNothing,
          );
        } else {
          expect(
            find.byKey(const ValueKey('blackboard-loading-bar')),
            findsOneWidget,
          );
        }
        final webViewSize = tester.getSize(
          find.byKey(const ValueKey('compact-bb-webview')),
        );
        expect(webViewSize.height, greaterThanOrEqualTo(240));
        expect(tester.takeException(), isNull);

        // Review view + answer panel + answer sheet at 320dp 2.0x.
        controller.emit(busy: false, ready: true, page: _sampleReview());
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('blackboard-toggle-answer'));
        await _scrollTo(tester, toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-answer-panel')),
          findsOneWidget,
        );
        final sheetBtn = find.byKey(const ValueKey('blackboard-sheet-button'));
        await _scrollTo(tester, sheetBtn);
        await tester.tap(sheetBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('blackboard-answer-sheet')),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'integrates cleanly with real BlackboardController and synthetic BlackboardSession',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = BlackboardController();
      addTearDown(controller.dispose);
      final reviewUrl = _attemptUri('_9_1').toString();
      const reviewPayload = [
        'review',
        [
          [
            1,
            'choice',
            '真实控制器联调合成题干',
            '2 分，满分 2 分',
            'unknown',
            [
              ['选项甲', false],
              ['选项乙', true],
            ],
            ['选项乙'],
          ],
        ],
      ];

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, ctrl) => _SessionAttachStub(
              controller: ctrl,
              address: reviewUrl,
              payload: reviewPayload,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('blackboard-connect-button')));
      await tester.pumpAndSettle();
      expect(controller.connected, isTrue);
      expect(controller.ready, isTrue);

      await tester.tap(find.byKey(const ValueKey('blackboard-read-button')));
      await tester.pumpAndSettle();
      expect(controller.page, isA<BlackboardReview>());
      expect(find.text('真实控制器联调合成题干'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('blackboard-answer-panel')),
        findsNothing,
      );

      final reviewDisconnect = find.byKey(
        const ValueKey('blackboard-review-disconnect'),
      );
      await _scrollTo(tester, reviewDisconnect);
      await tester.tap(reviewDisconnect);
      await tester.pumpAndSettle();
      expect(controller.connected, isFalse);
      expect(controller.page, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'catalog list renders read-only titles and count without clicks, no-target official hint, or practice',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = _FakeBlackboardController(
        connected: true,
        ready: true,
        page: BlackboardList(BlackboardListKind.catalog, const [
          BlackboardItem('第一章自我测验', null, null),
          BlackboardItem('第二章单元测验', null, null),
        ]),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrapPage(
          BlackboardPageView(
            controller: controller,
            webViewBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('blackboard-list-catalog')),
        findsOneWidget,
      );
      expect(find.text('2 项'), findsOneWidget);
      expect(find.text('第一章自我测验'), findsOneWidget);
      expect(find.text('第二章单元测验'), findsOneWidget);
      expect(find.text('目录不能证明是否已交。请从我的成绩复查已交记录，不要打开未做测验。'), findsOneWidget);
      // No ordinary no-target guidance, official row click guidance, or practice entry.
      expect(
        find.byKey(const ValueKey('blackboard-list-no-targets')),
        findsNothing,
      );
      expect(find.textContaining('请在官方页查看'), findsNothing);
      expect(find.textContaining('直接点击进入'), findsNothing);
      expect(
        find.byKey(const ValueKey('blackboard-practice-launcher')),
        findsNothing,
      );

      final firstRow = find.byKey(const ValueKey('blackboard-item-0'));
      await _scrollTo(tester, firstRow);
      expect(
        tester.widget<Semantics>(firstRow).properties.button,
        isNot(isTrue),
      );
      expect(
        find.descendant(of: firstRow, matching: find.byType(InkWell)),
        findsNothing,
      );
      await tester.tapAt(tester.getCenter(firstRow));
      await tester.pumpAndSettle();
      expect(controller.openedItems, isEmpty);

      // Official page and disconnect controls remain available.
      await _scrollTo(
        tester,
        find.byKey(const ValueKey('blackboard-list-official')),
      );
      await tester.tap(find.byKey(const ValueKey('blackboard-list-official')));
      await tester.pumpAndSettle();
      expect(controller.showOfficialCalls, 1);

      await tester.tap(
        find.byKey(const ValueKey('blackboard-disconnect-button')),
      );
      await tester.pumpAndSettle();
      expect(controller.disconnectCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
