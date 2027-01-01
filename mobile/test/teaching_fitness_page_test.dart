import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'dart:async';
import 'dart:io';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/teaching_fitness_result.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:campus_schedule/platform/teaching_fitness_session.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_skeleton.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:campus_schedule/ui/teaching/teaching_exam_page.dart';
import 'package:campus_schedule/ui/teaching/teaching_fitness_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart' show MiuixPressable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_schedule_repository.dart';
import 'support/campus_login_webview.dart';
import 'support/memory_appearance.dart';

class _FakeTeachingFitnessSession extends ChangeNotifier
    implements TeachingFitnessSession {
  _FakeTeachingFitnessSession({
    TeachingQueryStatus status = TeachingQueryStatus.idle,
    CampusLoginTarget target = CampusLoginTarget.teaching,
    List<String> terms = const [],
    String? selectedTerm,
    List<TeachingFitnessResult> records = const [],
    String? officialEntry,
  }) : _currentStatus = status,
       _currentTarget = target,
       _currentTerms = terms,
       _currentSelectedTerm = selectedTerm,
       _currentRecords = records,
       _currentOfficialEntry = officialEntry {
    _stopSessionListener = schoolSessionEpoch.listen(_onSchoolSessionChanged);
  }

  late final VoidCallback _stopSessionListener;
  TeachingQueryStatus _currentStatus;
  CampusLoginTarget _currentTarget;
  List<String> _currentTerms;
  String? _currentSelectedTerm;
  List<TeachingFitnessResult> _currentRecords;
  String? _currentOfficialEntry;
  String _vpnPrefix = '';

  final List<CampusLoginTarget> connectCalls = <CampusLoginTarget>[];
  final List<String> queryCalls = <String>[];
  int cancelCalls = 0;
  bool disposed = false;

  Future<void> Function(CampusLoginTarget target)? onConnect;
  Future<void> Function(String term)? onQuery;

  void _onSchoolSessionChanged() {
    if (disposed) return;
    requestId = null;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingQueryStatus.idle;
    notifyListeners();
  }

  @override
  TeachingQueryStatus get status => _currentStatus;

  @override
  CampusLoginTarget get target => _currentTarget;

  @override
  List<String> get terms => _currentTerms;

  @override
  String? get selectedTerm => _currentSelectedTerm;

  @override
  List<TeachingFitnessResult> get records => _currentRecords;

  @override
  Map<String, Object?> get queryMetadata => const {};

  @override
  String get officialEntry => _currentOfficialEntry ?? _currentTarget.entry;

  void emit({
    TeachingQueryStatus? status,
    CampusLoginTarget? target,
    List<String>? terms,
    String? selectedTerm,
    bool clearSelectedTerm = false,
    List<TeachingFitnessResult>? records,
    String? officialEntry,
    String? vpnPrefix,
  }) {
    if (disposed) return;
    if (status != null) _currentStatus = status;
    if (target != null) _currentTarget = target;
    if (terms != null) _currentTerms = List.unmodifiable(terms);
    if (clearSelectedTerm) {
      _currentSelectedTerm = null;
    } else if (selectedTerm != null) {
      _currentSelectedTerm = selectedTerm;
    }
    if (records != null) _currentRecords = List.unmodifiable(records);
    if (officialEntry != null) _currentOfficialEntry = officialEntry;
    if (vpnPrefix != null) _vpnPrefix = vpnPrefix;
    notifyListeners();
  }

  @override
  bool allowsNavigation(String? address) {
    if (!_currentTarget.allows(address)) return false;
    final uri = Uri.parse(address!);
    if (uri.host != SchoolEndpoints.vpnHost) return true;
    if (_currentTarget.isDestination(address) || campusLoginDocument(address)) {
      return true;
    }
    return _vpnPrefix.isNotEmpty &&
        (uri.path == _vpnPrefix || uri.path.startsWith('$_vpnPrefix/'));
  }

  @override
  Future<void> connect(CampusLoginTarget target, {Object? requestId}) async {
    if (disposed) return;
    this.requestId = requestId ?? Object();
    connectCalls.add(target);
    _currentTarget = target;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingQueryStatus.loading;
    notifyListeners();
    if (onConnect != null) {
      await onConnect!(target);
    }
  }

  @override
  Map<Enum, TeachingQueryStatus> get sourceStatuses => const {};

  @override
  Object? requestId;

  @override
  Future<void> query(String term, {Object? requestId}) async {
    if (disposed) return;
    this.requestId = requestId ?? Object();
    queryCalls.add(term);
    _currentSelectedTerm = term;
    _currentRecords = const [];
    _currentStatus = TeachingQueryStatus.loading;
    notifyListeners();
    if (onQuery != null) {
      await onQuery!(term);
    }
  }

  @override
  void cancel() {
    if (disposed) return;
    requestId = null;
    cancelCalls++;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingQueryStatus.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
    _stopSessionListener();
    super.dispose();
  }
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

final _sampleResults = <TeachingFitnessResult>[
  TeachingFitnessResult(
    term: '2025-2026-1',
    plan: '2025年秋季合成体质健康测试',
    score: '82.5',
    level: '良好',
    items: const {
      '身高': '172.5cm',
      '体重': '64.0',
      '肺活量': '4200ml',
      '50m跑': '7.8秒',
      '引体向上': '0',
      '坐位体前屈': '缺测',
      '女子800m跑': '免测',
      '空值过滤项': '   ',
    },
  ),
  TeachingFitnessResult(
    term: '2025-2026-1',
    plan: '2025年秋季合成体测补测计划',
    score: '0',
    level: '',
    items: const {},
  ),
  TeachingFitnessResult(
    term: '2025-2026-1',
    plan: '2025年秋季合成免测申请记录',
    score: '',
    level: '免测',
    items: const {},
  ),
];

void main() {
  // Shared queues must be created outside each widget test's FakeAsync zone.
  setUpAll(() {
    expect(ClassroomLibrary.shared.revision, 0);
    expect(ClassroomPlaybackProgressStore.shared.revision, 0);
  });

  testWidgets(
    'more fitness entry stays beside grades, prepares school terms with zero auto query, disposes on pop and blocks demo mode',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final sessions = <_FakeTeachingFitnessSession>[];
      await tester.pumpWidget(
        _wrapPage(
          AppShell(
            teachingFitnessSessionFactory: () {
              final session = _FakeTeachingFitnessSession()
                ..onConnect = (_) async {};
              sessions.add(session);
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tab-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      final gradeEntry = find.byKey(const ValueKey('settings-teaching-grade'));
      final fitnessEntry = find.byKey(
        const ValueKey('settings-teaching-fitness'),
      );
      final teachingCard = find.byKey(
        const ValueKey('teaching-exam-entry-card'),
      );
      expect(gradeEntry, findsOneWidget);
      expect(fitnessEntry, findsOneWidget);
      expect(
        find.descendant(of: teachingCard, matching: fitnessEntry),
        findsOneWidget,
      );
      expect(
        find.descendant(of: fitnessEntry, matching: find.text('体测成绩')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(fitnessEntry).dy,
        tester.getTopLeft(gradeEntry).dy,
      );
      expect(
        tester.getTopLeft(fitnessEntry).dx,
        greaterThan(tester.getTopRight(gradeEntry).dx),
      );
      expect(tester.widget<MiuixPressable>(fitnessEntry).enabled, isTrue);

      await tester.tap(fitnessEntry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TeachingFitnessPage), findsOneWidget);
      expect(find.text('校内直连'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-fitness-route-menu')),
          matching: find.text('校园网直连'),
        ),
        findsOneWidget,
      );
      expect(sessions, hasLength(1));
      final session = sessions.single;
      expect(session.connectCalls, [CampusLoginTarget.teaching]);
      expect(session.queryCalls, isEmpty);

      session.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['2025-2026-1', '2024-2025-2'],
        selectedTerm: '2025-2026-1',
      );
      await tester.pumpAndSettle();
      expect(find.text('已就绪 · 2025-2026-1 学期'), findsOneWidget);
      expect(find.text('全部学期'), findsNothing);
      expect(find.text('体测计划'), findsNothing);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('teaching-fitness-controls')))
            .top,
        greaterThan(tester.getRect(find.byType(AppAdaptiveTopBar)).bottom + 80),
      );
      expect(find.byType(ChoiceChip), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-fitness-controls')),
          matching: find.byKey(
            const ValueKey('teaching-fitness-open-official'),
          ),
        ),
        findsNothing,
      );
      expect(session.queryCalls, isEmpty);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TeachingFitnessPage), findsNothing);
      expect(session.disposed, isTrue);

      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixPressable>(fitnessEntry).enabled, isFalse);
      await tester.tap(fitnessEntry);
      await tester.pumpAndSettle();
      expect(find.byType(TeachingFitnessPage), findsNothing);
      expect(sessions, hasLength(1));

      var demoFactoryCalls = 0;
      var exitedDemo = 0;
      await tester.pumpWidget(
        _wrapPage(
          TeachingFitnessPage(
            demo: true,
            onExitDemo: () => exitedDemo++,
            sessionFactory: () {
              demoFactoryCalls++;
              return _FakeTeachingFitnessSession();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-demo-card')),
        findsOneWidget,
      );
      expect(find.text('合成示例模式'), findsOneWidget);
      expect(demoFactoryCalls, 0);
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-exit-demo')),
      );
      await tester.pump();
      expect(exitedDemo, 1);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'multi-plan results, zero vs missing values, verbatim items/units, empty items notice, term switch and late-response rejection',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Completer<void>? connectGate;
      Completer<void>? queryGate;
      late _FakeTeachingFitnessSession session;

      await tester.pumpWidget(
        _wrapPage(
          TeachingFitnessPage(
            autoConnect: false,
            sessionFactory: () {
              session = _FakeTeachingFitnessSession()
                ..onConnect = (_) async {
                  final gate = connectGate;
                  if (gate != null) await gate.future;
                }
                ..onQuery = (_) async {
                  final gate = queryGate;
                  if (gate != null) await gate.future;
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('teaching-fitness-idle-card')),
        findsOneWidget,
      );
      expect(find.text('准备体测成绩查询'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-fitness-term-selector')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
        findsNothing,
      );
      final connect = tester.widget<AppActionButton>(
        find.byKey(const ValueKey('teaching-fitness-connect-button')),
      );
      expect(connect.prominent, isTrue);
      expect(connect.onPressed, isNotNull);
      expect(session.connectCalls, isEmpty);
      expect(session.queryCalls, isEmpty);

      // Cancel mid-connect and verify late connect completion is rejected.
      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-connect-button')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-fitness-loading-card')),
        findsOneWidget,
      );
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-fitness-cancel')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('teaching-fitness-cancel')));
      await tester.pump();
      session.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['2025-2026-1', '2024-2025-2'],
        selectedTerm: '2025-2026-1',
      );
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(session.cancelCalls, 1);
      expect(
        find.byKey(const ValueKey('teaching-fitness-idle-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-ready-card')),
        findsNothing,
      );

      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-connect-button')),
      );
      await tester.pump();
      session.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['2025-2026-1', '2024-2025-2'],
        selectedTerm: '2025-2026-1',
      );
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-ready-card')),
        findsOneWidget,
      );
      expect(find.text('已就绪 · 2025-2026-1 学期'), findsOneWidget);
      expect(session.queryCalls, isEmpty);

      final controlsFinder = find.byKey(
        const ValueKey('teaching-fitness-controls'),
      );
      final beforeRect = tester.getRect(controlsFinder);

      queryGate = Completer<void>();
      final queryButton = find.byKey(
        const ValueKey('teaching-fitness-query-button'),
      );
      await tester.tap(queryButton);
      await tester.pump();

      expect(session.queryCalls, ['2025-2026-1']);
      final skeleton = find.byKey(
        const ValueKey('teaching-fitness-skeleton-0'),
      );
      expect(find.byType(SchoolPageLoadingView), findsNothing);
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      expect(skeleton, findsOneWidget);
      expect(find.text('正在读取…'), findsNothing);
      expect(find.bySemanticsLabel('正在查询 2025-2026-1 体测成绩'), findsOneWidget);
      expect(find.text('共 3 条记录'), findsNothing);
      expect(find.text('学校未提供单项成绩'), findsNothing);
      expect(find.text('未填写'), findsNothing);
      expect(
        find.descendant(of: skeleton, matching: find.byType(ShaderMask)),
        findsWidgets,
      );
      expect(tester.widget<AppActionButton>(queryButton).onPressed, isNull);
      final routeMenu = find.byKey(
        const ValueKey('teaching-fitness-route-menu'),
      );
      expect(tester.widget<InkWell>(routeMenu).onTap, isNull);
      await tester.tap(routeMenu, warnIfMissed: false);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-fitness-route-menu-popup')),
        findsNothing,
      );

      await tester.tap(queryButton, warnIfMissed: false);
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-term-selector')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-fitness-term-menu')),
        findsNothing,
      );
      expect(session.queryCalls, ['2025-2026-1']);

      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '2025-2026-1',
        records: _sampleResults,
      );
      queryGate.complete();
      await tester.pumpAndSettle();
      expect(skeleton, findsNothing);
      expect(find.byType(AppSkeletonScope), findsNothing);

      final compactRect = tester.getRect(controlsFinder);
      expect(compactRect.top, lessThan(beforeRect.top));
      expect(compactRect.height, lessThan(beforeRect.height));
      expect(
        find.descendant(of: controlsFinder, matching: find.text('本科体测成绩')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: controlsFinder,
          matching: find.byKey(
            const ValueKey('teaching-fitness-open-official'),
          ),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-open-official')),
        findsOneWidget,
      );

      expect(find.text('2025-2026-1 体测成绩'), findsOneWidget);
      expect(find.text('共 3 条记录'), findsOneWidget);

      final card0 = find.byKey(const ValueKey('teaching-fitness-card-0'));
      final card1 = find.byKey(const ValueKey('teaching-fitness-card-1'));
      final card2 = find.byKey(const ValueKey('teaching-fitness-card-2'));

      expect(card0, findsOneWidget);
      expect(
        find.descendant(of: card0, matching: find.text('2025年秋季合成体质健康测试')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('82.5')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('良好')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('172.5cm')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('64.0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('4200ml')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('7.8秒')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('引体向上')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('缺测')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('免测')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('空值过滤项')),
        findsNothing,
      );
      expect(
        find.descendant(of: card0, matching: find.text('64.0kg')),
        findsNothing,
      );
      expect(
        find.descendant(of: card0, matching: find.text('82.5分')),
        findsNothing,
      );
      expect(
        find.descendant(of: card0, matching: find.text('学校未提供单项成绩')),
        findsNothing,
      );

      // Card 1: second plan in the same term, real '0' score vs empty level + empty items.
      await tester.scrollUntilVisible(
        card1,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(card1, findsOneWidget);
      expect(
        find.descendant(of: card1, matching: find.text('2025年秋季合成体测补测计划')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('0')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('未填写')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('学校未提供单项成绩')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('不及格')),
        findsNothing,
      );

      // Card 2: third plan in the same term, missing score ('未填写') never becomes '0'.
      await tester.scrollUntilVisible(
        card2,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(card2, findsOneWidget);
      expect(
        find.descendant(of: card2, matching: find.text('2025年秋季合成免测申请记录')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card2, matching: find.text('未填写')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card2, matching: find.text('0')),
        findsNothing,
      );
      expect(
        find.descendant(of: card2, matching: find.text('免测')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card2, matching: find.text('学校未提供单项成绩')),
        findsOneWidget,
      );

      // Term switching hides old results, keeps compact mode, and rejects unrequested/late emissions.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('teaching-fitness-term-selector')),
        -180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-term-selector')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-term-menu')),
        findsOneWidget,
      );
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('全部学期'), findsNothing);
      await tester.tap(find.text('2024-2025-2').last);
      await tester.pumpAndSettle();

      expect(card0, findsNothing);
      expect(find.text('2025年秋季合成体质健康测试'), findsNothing);
      expect(find.text('已就绪 · 2024-2025-2 学期'), findsOneWidget);
      expect(tester.getRect(controlsFinder).top, lessThan(beforeRect.top - 80));
      expect(
        find.descendant(of: controlsFinder, matching: find.text('本科体测成绩')),
        findsNothing,
      );
      expect(session.queryCalls, ['2025-2026-1']);

      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '2025-2026-1',
        records: [_sampleResults.first],
      );
      await tester.pumpAndSettle();
      expect(card0, findsNothing);
      expect(find.text('已就绪 · 2024-2025-2 学期'), findsOneWidget);

      // Start query, then clear school session mid-flight and reject late result.
      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-fitness-logout-'),
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
      messenger.setMockMethodCallHandler(
        CampusNativeLogin.schoolChannel,
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(
        CampusNativeLogin.channel,
        (_) async => null,
      );
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
        if (folder!.existsSync()) await folder.delete(recursive: true);
      });

      queryGate = Completer<void>();
      await tester.tap(queryButton);
      await tester.pump();
      expect(session.queryCalls, ['2025-2026-1', '2024-2025-2']);
      expect(skeleton, findsOneWidget);

      await tester.runAsync(
        tester.container().read(schoolSessionControllerProvider).clearSession,
      );
      await tester.pump();
      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '2024-2025-2',
        records: [_sampleResults.first],
      );
      queryGate.complete();
      await tester.pumpAndSettle();

      expect(skeleton, findsNothing);
      expect(card0, findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-fitness-idle-card')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'cancelling a fitness query removes skeletons and rejects late records',
    (tester) async {
      final session = _FakeTeachingFitnessSession();
      final gate = Completer<void>();
      session.onConnect = (_) async => session.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['2025-2026-1'],
        selectedTerm: '2025-2026-1',
      );
      session.onQuery = (_) async => gate.future;
      await tester.pumpWidget(
        _wrapPage(TeachingFitnessPage(sessionFactory: () => session)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
      );
      await tester.pump();
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('teaching-fitness-cancel')));
      await tester.pump();
      expect(session.cancelCalls, 1);
      expect(find.byType(AppSkeletonScope), findsNothing);
      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '2025-2026-1',
        records: _sampleResults,
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-idle-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsNothing,
      );
      expect(session.queryCalls, ['2025-2026-1']);
    },
  );

  testWidgets(
    'empty state, route switch clearing and late target rejection, unavailable retry, and unsupported partial-sample refusal',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingFitnessSession session;
      Completer<void>? vpnConnectGate;
      final failureGate = Completer<void>();
      var queryStep = 0;

      await tester.pumpWidget(
        _wrapPage(
          TeachingFitnessPage(
            sessionFactory: () {
              session = _FakeTeachingFitnessSession()
                ..onConnect = (target) async {
                  if (target == CampusLoginTarget.vpn &&
                      vpnConnectGate != null) {
                    await vpnConnectGate.future;
                    return;
                  }
                  session.emit(
                    status: TeachingQueryStatus.ready,
                    target: target,
                    terms: const ['2025-2026-1', '2024-2025-2'],
                    selectedTerm: '2025-2026-1',
                  );
                }
                ..onQuery = (term) async {
                  queryStep++;
                  if (queryStep == 1) {
                    session.emit(
                      status: TeachingQueryStatus.empty,
                      selectedTerm: term,
                      records: const [],
                    );
                  } else if (queryStep == 2) {
                    session.emit(
                      status: TeachingQueryStatus.results,
                      selectedTerm: term,
                      records: [_sampleResults.first],
                    );
                  } else if (queryStep == 3) {
                    await failureGate.future;
                    session.emit(
                      status: TeachingQueryStatus.unavailable,
                      selectedTerm: term,
                      records: const [],
                    );
                  } else {
                    // Unsupported must never render leftover records.
                    session.emit(
                      status: TeachingQueryStatus.unsupported,
                      selectedTerm: term,
                      records: [_sampleResults.first],
                    );
                  }
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-empty-card')),
        findsOneWidget,
      );
      expect(find.text('未查询到体测成绩'), findsOneWidget);
      expect(find.textContaining('未发布'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-requery-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsOneWidget,
      );

      // Switch to WebVPN via header menu: clears old card and ignores stale direct-target emit.
      vpnConnectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-route-menu')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-route-menu-popup')),
        findsOneWidget,
      );
      expect(find.text('校内直连'), findsNothing);
      expect(find.text('校园网直连'), findsWidgets);
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-target-vpn')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsNothing,
      );
      session.emit(
        status: TeachingQueryStatus.results,
        target: CampusLoginTarget.teaching,
        selectedTerm: '2025-2026-1',
        records: [_sampleResults.first],
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-fitness-loading-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsNothing,
      );

      session.emit(
        status: TeachingQueryStatus.ready,
        target: CampusLoginTarget.vpn,
        terms: const ['2025-2026-2', '2025-2026-1'],
        selectedTerm: '2025-2026-2',
      );
      vpnConnectGate.complete();
      await tester.pumpAndSettle();
      expect(session.connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.vpn,
      ]);
      expect(find.text('已就绪 · 2025-2026-2 学期'), findsOneWidget);
      expect(session.queryCalls, ['2025-2026-1', '2025-2026-1']);

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
      );
      await tester.pump();
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      failureGate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-fitness-unavailable-card')),
        findsOneWidget,
      );
      expect(find.text('本次查询未完成'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-term-selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-retry-query')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-reconnect')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-retry-query')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-unsupported-card')),
        findsOneWidget,
      );
      expect(find.text('暂不支持解析此页面'), findsOneWidget);
      expect(find.text('请打开学校页面查看'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsNothing,
      );
      expect(
        tester
            .widget<AppActionButton>(
              find.byKey(const ValueKey('teaching-fitness-open-official')),
            )
            .outlined,
        isFalse,
      );

      session.emit(
        status: TeachingQueryStatus.unavailable,
        terms: const [],
        clearSelectedTerm: true,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-retry-query')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-fitness-reconnect')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final target in [CampusLoginTarget.teaching, CampusLoginTarget.vpn]) {
    testWidgets(
      'campus login reuses openCampusLogin with saved credential recovery false and zero auto query: ${target.name}',
      (tester) async {
        final platform = CampusLoginTestPlatform();
        final previous = InAppWebViewPlatform.instance;
        InAppWebViewPlatform.instance = platform;
        if (previous != null) {
          addTearDown(() => InAppWebViewPlatform.instance = previous);
        }
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.channel,
          (call) async => call.method == 'teachingConsent'
              ? {'hasSaved': false, 'enabled': false, 'generation': 0}
              : null,
        );
        addTearDown(
          () => messenger.setMockMethodCallHandler(
            CampusNativeLogin.channel,
            null,
          ),
        );

        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late _FakeTeachingFitnessSession session;
        var loginCount = 0;

        await tester.pumpWidget(
          _wrapPage(
            TeachingFitnessPage(
              sessionFactory: () {
                session = _FakeTeachingFitnessSession(target: target)
                  ..onConnect = (requested) async {
                    if (loginCount == 0) {
                      session.emit(
                        status: TeachingQueryStatus.login,
                        target: requested,
                      );
                    } else {
                      session.emit(
                        status: TeachingQueryStatus.ready,
                        target: requested,
                        terms: const ['2025-2026-1'],
                        selectedTerm: '2025-2026-1',
                      );
                    }
                  };
                return session;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('teaching-fitness-login-card')),
          findsOneWidget,
        );
        expect(session.connectCalls, [target]);

        await tester.tap(
          find.byKey(const ValueKey('teaching-fitness-login-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final loginPage = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(loginPage.target, target);
        expect(loginPage.recoverSavedCredentials, isFalse);

        platform.views.single.visit(
          target == CampusLoginTarget.vpn
              ? 'https://webvpn.bucm.edu.cn/login'
              : 'https://cas.bucm.edu.cn/cas/login',
        );
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('已取消登录，未发起体测查询'), findsOneWidget);
        expect(session.connectCalls, [target]);
        expect(session.queryCalls, isEmpty);

        loginCount++;
        await tester.tap(
          find.byKey(const ValueKey('teaching-fitness-login-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final loginView = platform.views.last;
        loginView.controller.ready = true;
        loginView.visit(target.entry);
        await tester.pump(CampusLoginPolicy.readinessPoll);
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(find.text('校园账号登录成功，正在准备可选学期'), findsOneWidget);
        expect(session.connectCalls, [target, target]);
        expect(session.queryCalls, isEmpty);
        expect(find.text('已就绪 · 2025-2026-1 学期'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'shared official page fallback enforces origin, blocks unsafe navigation/TLS and reconnects on return',
    (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }

      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const vpnPrefix =
          '/https/0123456789abcdef0123456789abcdef0123456789abcdef';
      const officialUrl =
          'https://webvpn.bucm.edu.cn$vpnPrefix${TeachingFitnessPolicy.queryPath}';
      late _FakeTeachingFitnessSession session;

      await tester.pumpWidget(
        _wrapPage(
          TeachingFitnessPage(
            sessionFactory: () {
              session =
                  _FakeTeachingFitnessSession(target: CampusLoginTarget.vpn)
                    ..onConnect = (target) async {
                      session.emit(
                        status: TeachingQueryStatus.ready,
                        target: target,
                        terms: const ['2025-2026-1'],
                        selectedTerm: '2025-2026-1',
                        officialEntry: officialUrl,
                        vpnPrefix: vpnPrefix,
                      );
                    }
                    ..onQuery = (term) async {
                      session.emit(
                        status: TeachingQueryStatus.results,
                        selectedTerm: term,
                        records: [_sampleResults.first],
                      );
                    };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-open-official')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TeachingQueryOfficialPage), findsOneWidget);
      final view = platform.views.single;
      expect(view.params.initialUrlRequest?.url.toString(), officialUrl);
      final settings = view.params.initialSettings!;
      expect(settings.javaScriptCanOpenWindowsAutomatically, isFalse);
      expect(settings.allowFileAccess, isFalse);
      expect(settings.allowContentAccess, isFalse);
      expect(settings.thirdPartyCookiesEnabled, isFalse);
      expect(settings.saveFormData, isFalse);
      expect(settings.isInspectable, isFalse);
      expect(
        settings.mixedContentMode,
        MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
      );

      expect(
        await view.params.onCreateWindow!(
          view.web,
          CreateWindowAction(
            request: URLRequest(url: WebUri(officialUrl)),
            isForMainFrame: true,
            windowId: 1,
          ),
        ),
        isFalse,
      );
      final perm = await view.params.onPermissionRequest!(
        view.web,
        PermissionRequest(
          origin: WebUri(officialUrl),
          resources: [PermissionResourceType.CAMERA],
        ),
      );
      expect(perm?.action, PermissionResponseAction.DENY);

      expect(await view.navigate(officialUrl), NavigationActionPolicy.ALLOW);
      expect(
        await view.navigate('https://webvpn.bucm.edu.cn/login'),
        NavigationActionPolicy.ALLOW,
      );
      expect(
        await view.navigate('http://webvpn.bucm.edu.cn/', hasGesture: true),
        NavigationActionPolicy.CANCEL,
      );
      await tester.pump();
      expect(find.textContaining('已拦截非学校官方 HTTPS 页面'), findsWidgets);

      expect(
        await view.navigate('https://evil.example/phish', hasGesture: true),
        NavigationActionPolicy.CANCEL,
      );

      final trust = await view.params.onReceivedServerTrustAuthRequest!(
        view.web,
        ServerTrustChallenge(
          protectionSpace: URLProtectionSpace(
            host: 'webvpn.bucm.edu.cn',
            protocol: 'https',
            port: 443,
          ),
        ),
      );
      expect(trust?.action, ServerTrustAuthResponseAction.CANCEL);
      await tester.pumpAndSettle();
      expect(find.text('学校页面安全证书校验未通过，已取消加载。'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-official-reload')),
      );
      await tester.pump();
      platform.views.last.failLoad(officialUrl);
      await tester.pumpAndSettle();
      expect(find.text('学校页面加载失败，请检查网络连接或返回查询页切换线路。'), findsOneWidget);

      await tester.tap(find.text('返回查询').first);
      await tester.pumpAndSettle();
      expect(find.byType(TeachingQueryOfficialPage), findsNothing);
      expect(session.connectCalls, [
        CampusLoginTarget.vpn,
        CampusLoginTarget.vpn,
      ]);
      expect(session.queryCalls, ['2025-2026-1']);
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsNothing,
      );
      expect(find.text('已就绪 · 2025-2026-1 学期'), findsOneWidget);

      final untrustedSession = _FakeTeachingFitnessSession(
        target: CampusLoginTarget.teaching,
        officialEntry: 'https://evil.example/untrusted',
      );
      addTearDown(untrustedSession.dispose);
      await tester.pumpWidget(
        _wrapPage(
          TeachingQueryOfficialPage(
            session: untrustedSession,
            target: CampusLoginTarget.teaching,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('当前学校入口来源不受信任，已停止加载。'), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final scenario in [
    (
      name: 'light-320-1.5x-glass',
      dark: false,
      scale: 1.5,
      blur: true,
      hc: false,
      reduced: false,
    ),
    (
      name: 'dark-320-2.0x-glass',
      dark: true,
      scale: 2.0,
      blur: true,
      hc: false,
      reduced: false,
    ),
    (
      name: 'light-320-2.0x-no-blur-reduced',
      dark: false,
      scale: 2.0,
      blur: false,
      hc: false,
      reduced: true,
    ),
    (
      name: 'dark-320-2.0x-high-contrast',
      dark: true,
      scale: 2.0,
      blur: true,
      hc: true,
      reduced: true,
    ),
  ]) {
    testWidgets(
      'responsive 320dp layout, large text and visual policy degradation: ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final settings = AppearanceSettings(
          blur: scenario.blur,
          glass: scenario.blur,
          contrast: scenario.hc ? 1 : 0,
        );
        late _FakeTeachingFitnessSession session;
        final gate = Completer<void>();
        final queryGate = Completer<void>();

        await tester.pumpWidget(
          _wrapPage(
            TeachingFitnessPage(
              sessionFactory: () {
                session = _FakeTeachingFitnessSession()
                  ..onConnect = (_) async {
                    await gate.future;
                  }
                  ..onQuery = (term) async {
                    await queryGate.future;
                    session.emit(
                      status: TeachingQueryStatus.results,
                      selectedTerm: term,
                      records: [
                        TeachingFitnessResult(
                          term: term,
                          plan: '2025年合成国家学生体质健康标准测试长名称自动换行检查',
                          score: '0',
                          level: '',
                          items: const {
                            '50米跑': '8.2秒',
                            '立定跳远': '215cm',
                            '引体向上': '0',
                            '坐位体前屈': '缺测',
                          },
                        ),
                        TeachingFitnessResult(
                          term: term,
                          plan: '2025年合成体测免测长计划名称记录',
                          score: '',
                          level: '免测',
                          items: const {},
                        ),
                      ],
                    );
                  };
                return session;
              },
            ),
            dark: scenario.dark,
            scale: scenario.scale,
            highContrast: scenario.hc,
            reduceMotion: scenario.reduced,
            settings: settings,
          ),
        );
        await tester.pump();
        await tester.pump();

        await tester.scrollUntilVisible(
          find.byType(SchoolPageLoadingView),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        final loadingView = tester.widget<SchoolPageLoadingView>(
          find.byType(SchoolPageLoadingView),
        );
        expect(loadingView.animate, !scenario.reduced);

        session.emit(
          status: TeachingQueryStatus.ready,
          terms: const ['2025-2026-1', '2024-2025-2'],
          selectedTerm: '2025-2026-1',
        );
        gate.complete();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('teaching-fitness-term-selector')),
          -120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        final expectedTranslucent = scenario.blur && !scenario.hc;
        final topBar = tester.widget<AppAdaptiveTopBar>(
          find.byType(AppAdaptiveTopBar),
        );
        expect(topBar.blurred, expectedTranslucent);

        final surface = find.byType(CourseSurface).first;
        final box = tester
            .widget<DecoratedBox>(
              find
                  .descendant(of: surface, matching: find.byType(DecoratedBox))
                  .first,
            )
            .decoration;
        final (gradient, color) = switch (box) {
          ShapeDecoration d => (d.gradient, d.color),
          BoxDecoration d => (d.gradient, d.color),
          _ => throw StateError('Unexpected course surface'),
        };
        expect(gradient != null, expectedTranslucent);
        expect(color != null, !expectedTranslucent);

        for (final key in const [
          ValueKey('teaching-fitness-route-menu'),
          ValueKey('teaching-fitness-term-selector'),
          ValueKey('teaching-fitness-query-button'),
          ValueKey('teaching-fitness-open-official'),
        ]) {
          final target = find.byKey(key);
          if (key != const ValueKey('teaching-fitness-route-menu')) {
            await tester.scrollUntilVisible(
              target,
              100,
              scrollable: find.byType(Scrollable).first,
            );
          }
          final size = tester.getSize(target);
          expect(size.height, greaterThanOrEqualTo(48));
        }

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('teaching-fitness-term-selector')),
          -120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('teaching-fitness-term-selector')),
        );
        await tester.pumpAndSettle();
        final menu = find.byKey(const ValueKey('teaching-fitness-term-menu'));
        expect(menu, findsOneWidget);
        final menuRect = tester.getRect(menu);
        expect(menuRect.left, greaterThanOrEqualTo(0));
        expect(menuRect.right, lessThanOrEqualTo(320));
        expect(menuRect.top, greaterThanOrEqualTo(0));
        expect(menuRect.bottom, lessThanOrEqualTo(720));
        await tester.tap(find.text('2024-2025-2').last);
        await tester.pumpAndSettle();

        final queryButton = find.byKey(
          const ValueKey('teaching-fitness-query-button'),
        );
        await tester.scrollUntilVisible(
          queryButton,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(queryButton);
        await tester.pump();
        // Advance the top bar while the query shimmer continues to tick.
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        final skeleton = find.byKey(
          const ValueKey('teaching-fitness-skeleton-0'),
        );
        final slot = tester.getRect(skeleton);
        expect(
          find.descendant(of: skeleton, matching: find.byType(ShaderMask)),
          scenario.reduced ? findsNothing : findsWidgets,
        );
        for (final action in ['cancel', 'open-official']) {
          final button = find.byKey(ValueKey('teaching-fitness-$action'));
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        }
        queryGate.complete();
        await tester.pumpAndSettle();

        final card0 = find.byKey(const ValueKey('teaching-fitness-card-0'));
        expect(skeleton, findsNothing);
        final result = tester.getRect(card0);
        expect(result.width, slot.width);
        expect((result.top - slot.top).abs(), lessThan(2));
        await tester.scrollUntilVisible(
          card0,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('2025年合成国家学生体质健康标准测试长名称自动换行检查'), findsOneWidget);
        expect(find.text('8.2秒'), findsOneWidget);
        expect(find.text('215cm'), findsOneWidget);
        expect(find.text('缺测'), findsOneWidget);
        expect(
          find.descendant(of: card0, matching: find.text('0')),
          findsNWidgets(2),
        );

        final card1 = find.byKey(const ValueKey('teaching-fitness-card-1'));
        await tester.scrollUntilVisible(
          card1,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('2025年合成体测免测长计划名称记录'), findsOneWidget);
        expect(find.text('学校未提供单项成绩'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  Widget wrapPinnedShell(
    AppShell shell, {
    required MemoryAppearanceRepository appearanceRepo,
  }) => ProviderScope(
    overrides: [
      ambientMotionEnabledProvider.overrideWithValue(false),
      repositoryProvider.overrideWithValue(
        MemoryRepository(const ScheduleData()),
      ),
      appearanceRepositoryProvider.overrideWithValue(appearanceRepo),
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
      theme: appTheme(Brightness.light),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(padding: const EdgeInsets.only(top: 24, bottom: 20)),
        child: MiuixThemeBridge(child: child!),
      ),
      home: shell,
    ),
  );

  testWidgets(
    'pinned fitness tab preserves zero auto connect/query/auth, supports manual connect/query/route switch and invalidates on leave/replace/remove',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var factoryCalls = 0;
      var loginCalls = 0;
      Completer<void>? queryGate;
      Completer<bool>? loginGate;
      final sessions = <_FakeTeachingFitnessSession>[];
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.none,
        ),
      );

      await tester.pumpWidget(
        wrapPinnedShell(
          AppShell(
            teachingFitnessSessionFactory: () {
              factoryCalls++;
              final session = _FakeTeachingFitnessSession()
                ..onConnect = (_) async {}
                ..onQuery = (_) async {
                  await queryGate?.future;
                };
              sessions.add(session);
              return session;
            },
            teachingLoginOpener:
                (context, {required target, required reason}) async {
                  loginCalls++;
                  return await (loginGate?.future ?? Future.value(false));
                },
          ),
          appearanceRepo: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('settings-teaching-fitness'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pump();
      final standalone = sessions.single;
      standalone.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['2026-2027-1'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpAndSettle();
      final connectsBeforePin = List.of(standalone.connectCalls);
      await tester.tap(find.byKey(const ValueKey('dock-pin-fitness')));
      await tester.pumpAndSettle();
      expect(standalone.connectCalls, connectsBeforePin);
      expect(standalone.queryCalls, isEmpty);
      expect(loginCalls, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      sessions.clear();
      factoryCalls = 0;

      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.fitness);
      expect(find.byKey(const ValueKey('dock-tab-fitness')), findsOneWidget);
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // Pass-through tab-3 -> tab-0 -> tab-3 never activates fitness.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(factoryCalls, 0);

      // Select 体测 tab -> idle, 0 auto calls -> explicit connect -> ready -> explicit query.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-idle-card')),
        findsOneWidget,
      );
      expect(factoryCalls, 0);

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-connect-button')),
      );
      await tester.pump();
      expect(factoryCalls, 1);
      expect(sessions[0].connectCalls, [CampusLoginTarget.teaching]);
      expect(sessions[0].queryCalls, isEmpty);

      sessions[0].emit(
        status: TeachingQueryStatus.ready,
        terms: const ['2025-2026-1', '2024-2025-2'],
        selectedTerm: '2025-2026-1',
      );
      await tester.pumpAndSettle();
      expect(find.text('已就绪 · 2025-2026-1 学期'), findsOneWidget);
      expect(sessions[0].queryCalls, isEmpty);

      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
      );
      await tester.pump();
      expect(sessions[0].queryCalls, ['2025-2026-1']);
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      sessions[0].emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '2025-2026-1',
        records: [_sampleResults.first],
      );
      await tester.pumpAndSettle();
      expect(find.text('2025年秋季合成体质健康测试'), findsOneWidget);

      // Top-bar route switch clears old results without auto-query.
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-route-menu')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-target-vpn')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(sessions[0].connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.vpn,
      ]);
      expect(sessions[0].queryCalls, ['2025-2026-1']);
      expect(
        find.byKey(const ValueKey('teaching-fitness-card-0')),
        findsNothing,
      );

      // Leaving during in-flight query disposes session & drops late completion.
      sessions[0].emit(
        status: TeachingQueryStatus.ready,
        target: CampusLoginTarget.vpn,
        terms: const ['2025-2026-1'],
        selectedTerm: '2025-2026-1',
      );
      await tester.pumpAndSettle();
      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-query-button')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(sessions[0].disposed, isTrue);
      expect(find.byType(AppSkeletonScope), findsNothing);
      queryGate.complete();
      queryGate = null;
      await tester.pumpAndSettle();

      // Standalone entry from 更多 still works while pinned.
      final standaloneFitness = find.byKey(
        const ValueKey('settings-teaching-fitness'),
      );
      await tester.ensureVisible(standaloneFitness);
      await tester.pumpAndSettle();
      await tester.tap(standaloneFitness);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(TeachingFitnessPage), findsOneWidget);
      expect(factoryCalls, 2);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sessions[1].disposed, isTrue);

      // Pending login opener discarded when removed back to 3 slots.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-connect-button')),
      );
      await tester.pump();
      sessions[2].emit(status: TeachingQueryStatus.login);
      await tester.pumpAndSettle();
      loginGate = Completer<bool>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-fitness-login-button')),
      );
      await tester.pump();
      expect(loginCalls, 1);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.none));
      await tester.pumpAndSettle();
      expect(sessions[2].disposed, isTrue);
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      loginGate.complete(true);
      loginGate = null;
      await tester.pumpAndSettle();
      expect(factoryCalls, 3);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
