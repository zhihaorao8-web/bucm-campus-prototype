import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/teaching_grade.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:campus_schedule/platform/teaching_grade_session.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_skeleton.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:campus_schedule/ui/teaching/teaching_exam_page.dart';
import 'package:campus_schedule/ui/teaching/teaching_grade_page.dart';
import 'package:campus_schedule/ui/teaching/teaching_grade_skeleton.dart';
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

class _FakeTeachingGradeSession extends ChangeNotifier
    implements TeachingGradeSession {
  _FakeTeachingGradeSession({
    TeachingQueryStatus status = TeachingQueryStatus.idle,
    CampusLoginTarget target = CampusLoginTarget.teaching,
    List<String> terms = const [],
    String? selectedTerm,
    List<TeachingGrade> records = const [],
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
  List<TeachingGrade> _currentRecords;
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
  List<TeachingGrade> get records => _currentRecords;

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
    List<TeachingGrade>? records,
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

const _sampleGrades = <TeachingGrade>[
  TeachingGrade(
    term: '2026-2027-1',
    course: '合成中医基础理论',
    score: '91',
    originalScore: '89',
    credit: '3.5',
    gradePoint: '4.0',
    examNature: '正常考试',
    mark: '',
    retakeTerm: '',
  ),
  TeachingGrade(
    term: '2026-2027-1',
    course: '合成方剂学',
    score: '0',
    originalScore: '0',
    credit: '4.0',
    gradePoint: '0',
    examNature: '正常考试',
    mark: '实考零分',
    retakeTerm: '',
  ),
  TeachingGrade(
    term: '2025-2026-2',
    course: '合成正常人体解剖学',
    score: '',
    originalScore: '',
    credit: '2.0',
    gradePoint: '',
    examNature: '正常考试',
    mark: '缓考',
    retakeTerm: '',
  ),
  TeachingGrade(
    term: '2025-2026-2',
    course: '合成方剂学',
    score: '76',
    originalScore: '76',
    credit: '4.0',
    gradePoint: '2.6',
    examNature: '补考',
    mark: '',
    retakeTerm: '2025-2026-1',
  ),
];

void main() {
  testWidgets('an earlier all-terms request cannot replace the latest grades', (
    tester,
  ) async {
    final session = _FakeTeachingGradeSession();
    session.onConnect = (_) async => session.emit(
      status: TeachingQueryStatus.ready,
      terms: const ['', '2026-2027-1'],
      selectedTerm: '',
    );
    session.onQuery = (_) async => session.emit(
      status: TeachingQueryStatus.results,
      records: [_sampleGrades[session.queryCalls.length - 1]],
    );
    await tester.pumpWidget(
      _wrapPage(TeachingGradePage(sessionFactory: () => session)),
    );
    await tester.pumpAndSettle();
    final query = find.byKey(const ValueKey('teaching-grade-query-button'));
    await tester.tap(query);
    await tester.pumpAndSettle();
    final first = session.requestId;
    expect(find.text('合成中医基础理论'), findsOneWidget);
    await tester.tap(query);
    await tester.pumpAndSettle();
    expect(session.queryCalls, ['', '']);
    expect(session.requestId, isNot(same(first)));
    expect(find.text('合成方剂学'), findsOneWidget);

    // A missing term is not the all-terms value, even with a matching ID.
    session.emit(
      status: TeachingQueryStatus.empty,
      clearSelectedTerm: true,
      records: const [],
    );
    await tester.pumpAndSettle();
    expect(find.text('合成方剂学'), findsOneWidget);

    session.requestId = first;
    session.emit(
      status: TeachingQueryStatus.results,
      selectedTerm: '',
      records: [_sampleGrades.first],
    );
    await tester.pumpAndSettle();
    expect(find.text('合成中医基础理论'), findsNothing);
    expect(find.text('合成方剂学'), findsOneWidget);
    session.emit(status: TeachingQueryStatus.unsupported, records: const []);
    await tester.pumpAndSettle();
    expect(find.text('合成方剂学'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // Shared queues must be created outside each widget test's FakeAsync zone.
  setUpAll(() {
    expect(ClassroomLibrary.shared.revision, 0);
    expect(ClassroomPlaybackProgressStore.shared.revision, 0);
  });

  testWidgets(
    'more grade entry follows exam in the grid, prepares all-terms with zero auto query, disposes on pop and blocks demo mode',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final sessions = <_FakeTeachingGradeSession>[];
      await tester.pumpWidget(
        _wrapPage(
          AppShell(
            teachingGradeSessionFactory: () {
              final session = _FakeTeachingGradeSession()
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

      final examEntry = find.byKey(const ValueKey('settings-teaching-exam'));
      final gradeEntry = find.byKey(const ValueKey('settings-teaching-grade'));
      final teachingCard = find.byKey(
        const ValueKey('teaching-exam-entry-card'),
      );
      expect(examEntry, findsOneWidget);
      expect(gradeEntry, findsOneWidget);
      expect(
        find.descendant(of: examEntry, matching: find.text('考试安排')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: gradeEntry, matching: find.text('课程成绩')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: teachingCard, matching: gradeEntry),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(gradeEntry).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(examEntry).dy),
      );
      expect(
        tester.getTopRight(gradeEntry).dx,
        lessThan(tester.getTopLeft(examEntry).dx),
      );
      expect(tester.widget<MiuixPressable>(gradeEntry).enabled, isTrue);

      await tester.tap(gradeEntry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TeachingGradePage), findsOneWidget);
      expect(find.text('校内直连'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-grade-route-menu')),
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
        terms: const ['', '2026-2027-1', '2025-2026-2'],
        selectedTerm: '',
      );
      await tester.pumpAndSettle();
      expect(find.text('已就绪 · 全部学期'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-grade-term-selector')),
          matching: find.text('全部学期'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .getRect(find.byKey(const ValueKey('teaching-grade-controls')))
            .top,
        greaterThan(tester.getRect(find.byType(AppAdaptiveTopBar)).bottom + 80),
      );
      expect(find.byType(ChoiceChip), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-grade-controls')),
          matching: find.byKey(const ValueKey('teaching-grade-open-official')),
        ),
        findsNothing,
      );
      expect(session.queryCalls, isEmpty);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TeachingGradePage), findsNothing);
      expect(session.disposed, isTrue);

      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixPressable>(gradeEntry).enabled, isFalse);
      await tester.tap(gradeEntry);
      await tester.pumpAndSettle();
      expect(find.byType(TeachingGradePage), findsNothing);
      expect(sessions, hasLength(1));

      var demoFactoryCalls = 0;
      var exitedDemo = 0;
      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            demo: true,
            onExitDemo: () => exitedDemo++,
            sessionFactory: () {
              demoFactoryCalls++;
              return _FakeTeachingGradeSession();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-demo-card')),
        findsOneWidget,
      );
      expect(find.text('合成示例模式'), findsOneWidget);
      expect(demoFactoryCalls, 0);
      await tester.tap(find.byKey(const ValueKey('teaching-grade-exit-demo')));
      await tester.pump();
      expect(exitedDemo, 1);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'all-terms empty-string query, zero score vs missing value, school mark, retake, term switching and sign-out clear',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Completer<void>? connectGate;
      Completer<void>? queryGate;
      late _FakeTeachingGradeSession session;

      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            autoConnect: false,
            sessionFactory: () {
              session = _FakeTeachingGradeSession()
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
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );
      expect(find.text('准备课程成绩查询'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-grade-term-selector')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-query-button')),
        findsNothing,
      );
      final connect = tester.widget<AppActionButton>(
        find.byKey(const ValueKey('teaching-grade-connect-button')),
      );
      expect(connect.prominent, isTrue);
      expect(connect.onPressed, isNotNull);
      expect(session.connectCalls, isEmpty);
      expect(session.queryCalls, isEmpty);

      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-connect-button')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-grade-loading-card')),
        findsOneWidget,
      );
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-grade-open-official')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-cancel')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('teaching-grade-cancel')));
      await tester.pump();
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(session.cancelCalls, 1);
      expect(
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );

      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-connect-button')),
      );
      await tester.pump();
      session.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['', '2026-2027-1', '2025-2026-2'],
        selectedTerm: '',
      );
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-ready-card')),
        findsOneWidget,
      );
      expect(find.text('已就绪 · 全部学期'), findsOneWidget);
      expect(session.queryCalls, isEmpty);

      final controlsFinder = find.byKey(
        const ValueKey('teaching-grade-controls'),
      );
      final beforeRect = tester.getRect(controlsFinder);

      queryGate = Completer<void>();
      final queryButton = find.byKey(
        const ValueKey('teaching-grade-query-button'),
      );
      await tester.tap(queryButton);
      await tester.pump();

      expect(session.queryCalls, ['']);
      expect(find.byType(SchoolPageLoadingView), findsNothing);
      expect(find.text('全部学期课程成绩'), findsOneWidget);
      expect(find.text('正在读取…'), findsNothing);
      expect(find.text('本次筛选：全部学期'), findsNothing);
      expect(find.bySemanticsLabel('正在查询全部学期课程成绩'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-grade-skeleton-0')),
        findsOneWidget,
      );
      expect(find.text('取消查询'), findsOneWidget);
      expect(tester.widget<AppActionButton>(queryButton).onPressed, isNull);
      final routeMenu = find.byKey(const ValueKey('teaching-grade-route-menu'));
      expect(tester.widget<InkWell>(routeMenu).onTap, isNull);
      await tester.tap(routeMenu, warnIfMissed: false);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-grade-route-menu-popup')),
        findsNothing,
      );

      await tester.tap(queryButton, warnIfMissed: false);
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-term-selector')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-grade-term-menu')),
        findsNothing,
      );
      expect(session.queryCalls, ['']);

      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '',
        records: _sampleGrades,
      );
      queryGate.complete();
      await tester.pumpAndSettle();

      final compactRect = tester.getRect(controlsFinder);
      expect(compactRect.top, lessThan(beforeRect.top));
      expect(compactRect.height, lessThan(beforeRect.height));
      expect(
        find.descendant(of: controlsFinder, matching: find.text('本科课程成绩')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: controlsFinder,
          matching: find.byKey(const ValueKey('teaching-grade-open-official')),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-open-official')),
        findsOneWidget,
      );

      expect(find.text('全部学期课程成绩'), findsOneWidget);
      final countRect = tester.getRect(find.text('共 4 条记录'));
      final heading = tester.getRect(find.text('全部学期课程成绩'));
      final firstCard = tester.getRect(
        find.byKey(const ValueKey('teaching-grade-card-0')),
      );
      double baseline(String label) {
        final box = tester.renderObject<RenderBox>(find.text(label));
        final offset = box.getDryBaseline(
          box.constraints,
          TextBaseline.alphabetic,
        )!;
        return box.localToGlobal(Offset(0, offset)).dy;
      }

      expect(baseline('共 4 条记录'), closeTo(baseline('全部学期课程成绩'), 0.01));
      expect(countRect.right, closeTo(firstCard.right - AppSpace.xs, 0.01));
      expect(countRect.left - heading.right, greaterThanOrEqualTo(AppSpace.sm));
      expect(find.text('共 4 条记录'), findsOneWidget);
      expect(find.text('本次筛选：全部学期'), findsNothing);

      final card0 = find.byKey(const ValueKey('teaching-grade-card-0'));
      final card1 = find.byKey(const ValueKey('teaching-grade-card-1'));
      final card2 = find.byKey(const ValueKey('teaching-grade-card-2'));
      final card3 = find.byKey(const ValueKey('teaching-grade-card-3'));

      expect(card0, findsOneWidget);
      expect(
        find.descendant(of: card0, matching: find.text('合成中医基础理论')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('91')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('89')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('3.5')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card0, matching: find.text('4.0')),
        findsOneWidget,
      );

      // Card 1: real zero values ('0') stay verbatim and never turn into missing labels.
      expect(card1, findsOneWidget);
      expect(
        find.descendant(of: card1, matching: find.text('0')),
        findsNWidgets(3),
      );
      expect(
        find.descendant(of: card1, matching: find.text('实考零分')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('成绩标识')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('未填写')),
        findsNothing,
      );

      // Card 2: empty values stay explicit '未填写' and never default to '0'.
      await tester.scrollUntilVisible(
        card2,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(card2, findsOneWidget);
      expect(
        find.descendant(of: card2, matching: find.text('合成正常人体解剖学')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card2, matching: find.text('未填写')),
        findsNWidgets(3),
      );
      expect(
        find.descendant(of: card2, matching: find.text('0')),
        findsNothing,
      );
      expect(
        find.descendant(of: card2, matching: find.text('缓考')),
        findsOneWidget,
      );

      // Card 3: duplicate course name with retake term preserved separately.
      await tester.scrollUntilVisible(
        card3,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(card3, findsOneWidget);
      expect(
        find.descendant(of: card3, matching: find.text('合成方剂学')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card3, matching: find.text('补考')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card3, matching: find.text('补重学期')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card3, matching: find.text('2025-2026-1')),
        findsOneWidget,
      );

      // Term switching clears displayed results, keeps compact mode and requires explicit click.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('teaching-grade-term-selector')),
        -180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-term-selector')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-term-menu')),
        findsOneWidget,
      );
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.text('2025-2026-2').last);
      await tester.pumpAndSettle();

      expect(card0, findsNothing);
      expect(find.text('合成中医基础理论'), findsNothing);
      expect(find.text('已就绪 · 2025-2026-2 学期'), findsOneWidget);
      expect(tester.getRect(controlsFinder).top, lessThan(beforeRect.top - 80));
      expect(
        find.descendant(of: controlsFinder, matching: find.text('本科课程成绩')),
        findsNothing,
      );
      expect(session.queryCalls, ['']);

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-term-selector')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部学期').last);
      await tester.pumpAndSettle();
      expect(card0, findsNothing);
      expect(find.text('已就绪 · 全部学期'), findsOneWidget);
      expect(session.queryCalls, ['']);

      // Re-query all terms, then clear session to simulate sign-out/account clear.
      queryGate = null;
      await tester.tap(queryButton);
      await tester.pump();
      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '',
        records: [_sampleGrades.first],
      );
      await tester.pumpAndSettle();
      expect(card0, findsOneWidget);

      final folder = await tester.runAsync(
        () => Directory.systemTemp.createTemp('synthetic-grade-logout-'),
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

      await tester.runAsync(
        tester.container().read(schoolSessionControllerProvider).clearSession,
      );
      await tester.pumpAndSettle();
      expect(card0, findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );
      expect(tester.getRect(controlsFinder).top, lessThan(beforeRect.top - 80));
      expect(
        find.descendant(of: controlsFinder, matching: find.text('本科课程成绩')),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final embedded in [false, true]) {
    final count = embedded ? 400 : 200;
    final entry = embedded ? 'embedded' : 'standalone';
    testWidgets('$entry builds grade cards lazily in school order', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = ScrollController();
      addTearDown(controller.dispose);

      String courseName(int i) =>
          i.isEven ? '合成课程 $i' : '合成课程 $i：社区健康跨学科实践与研究方法长标题合成记录';
      final records = List.generate(
        count,
        (i) => TeachingGrade(
          term: '2026-2027-1',
          course: courseName(i),
          score: '91',
          originalScore: '89',
          credit: '3.5',
          gradePoint: '4.0',
          examNature: '正常考试',
          mark: '',
          retakeTerm: '',
        ),
      );
      late _FakeTeachingGradeSession session;
      final page = TeachingGradePage(
        embedded: embedded,
        scrollController: controller,
        contentInsets: const EdgeInsets.fromLTRB(8, 52, 10, 24),
        sessionFactory: () {
          session = _FakeTeachingGradeSession()
            ..onConnect = (target) async {
              session.emit(
                status: TeachingQueryStatus.ready,
                target: target,
                terms: const ['', '2026-2027-1'],
                selectedTerm: '',
              );
            }
            ..onQuery = (term) async {
              session.emit(
                status: TeachingQueryStatus.results,
                selectedTerm: term,
                records: records,
              );
            };
          return session;
        },
      );
      await tester.pumpWidget(
        _wrapPage(embedded ? Scaffold(body: page) : page, reduceMotion: true),
      );
      await tester.pumpAndSettle();
      if (embedded) {
        await tester.tap(
          find.byKey(const ValueKey('teaching-grade-connect-button')),
        );
        await tester.pumpAndSettle();
      }
      expect(session.connectCalls, [CampusLoginTarget.teaching]);
      expect(session.queryCalls, isEmpty);

      Finder card(int i) => find.byKey(ValueKey('teaching-grade-card-$i'));
      Finder indexedAncestors(Finder child) =>
          find.ancestor(of: child, matching: find.byType(IndexedSemantics));
      void expectCard(int index) {
        final item = card(index);
        expect(
          find.descendant(of: item, matching: find.text(courseName(index))),
          findsOneWidget,
        );
        expect(
          tester.widget<IndexedSemantics>(indexedAncestors(item)).index,
          index,
        );
      }

      expect(card(0), findsNothing);
      final queryButton = find.byKey(
        const ValueKey('teaching-grade-query-button'),
      );
      final querySemantics = tester
          .getSemantics(queryButton)
          .getSemanticsData();
      expect(querySemantics.label, contains('查询课程成绩'));
      expect(querySemantics.hasAction(SemanticsAction.tap), isTrue);
      await tester.tap(queryButton);
      await tester.pumpAndSettle();
      expect(session.queryCalls, ['']);

      final scrollView = find.byKey(
        ValueKey(
          embedded ? 'embedded-teaching-grade-page' : 'settings-route-课程成绩查询',
        ),
      );
      final scrollable = find.descendant(
        of: scrollView,
        matching: find.byType(Scrollable),
      );
      expect(scrollable, findsOneWidget);
      expect(
        tester.widget<CustomScrollView>(scrollView).controller,
        controller,
      );
      expect(
        tester.widget<CustomScrollView>(scrollView).semanticChildCount,
        count,
      );
      expect(find.text('共 $count 条记录'), findsOneWidget);
      expect(find.text('本次筛选：全部学期'), findsNothing);
      final mountedCards = find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> &&
            key.value.startsWith('teaching-grade-card-');
      });
      expect(mountedCards.evaluate().length, inInclusiveRange(2, 12));
      final resultGroup = find.descendant(
        of: scrollView,
        matching: find.byType(SliverMainAxisGroup),
      );
      final resultLayout = find.descendant(
        of: resultGroup,
        matching: find.byType(SliverLayoutBuilder),
      );
      expect(resultLayout, findsOneWidget);
      final resultList = find.descendant(
        of: resultLayout,
        matching: find.byType(SliverList),
      );
      final initialList = tester.widget<SliverList>(resultList);
      void expectNoCardLayoutBuilders() {
        expect(
          find.descendant(
            of: mountedCards,
            matching: find.byType(LayoutBuilder),
          ),
          findsNothing,
        );
      }

      expectNoCardLayoutBuilders();
      expect(card(0).hitTestable(), findsOneWidget);
      expectCard(0);
      expectCard(1);
      expect(
        tester.getTopLeft(card(0)).dy,
        lessThan(tester.getTopLeft(card(1)).dy),
      );
      expect(card(count - 1), findsNothing);
      final resultTitle = find.text('全部学期课程成绩');
      final official = find.byKey(
        const ValueKey('teaching-grade-open-official'),
      );
      expect(resultTitle, findsOneWidget);
      expect(official, findsOneWidget);
      for (final child in [queryButton, resultTitle, official]) {
        expect(indexedAncestors(child), findsNothing);
      }

      await tester.scrollUntilVisible(card(4), 240, scrollable: scrollable);
      expectCard(4);
      expectNoCardLayoutBuilders();
      expect(tester.widget<SliverList>(resultList), same(initialList));

      final lastCard = card(count - 1);
      await tester.scrollUntilVisible(
        lastCard,
        640,
        scrollable: scrollable,
        maxScrolls: count,
      );
      await tester.pumpAndSettle();
      expect(lastCard.hitTestable(), findsOneWidget);
      expectCard(count - 1);
      expectNoCardLayoutBuilders();
      expect(card(0), findsNothing);

      expect(find.textContaining('以上成绩读取自学校教务页面'), findsNothing);
      expect(indexedAncestors(lastCard), findsOneWidget);
      expect(session.queryCalls, ['']);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'empty state, route switch clearing old results, unavailable retry and unsupported pagination refusal',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingGradeSession session;
      var queryStep = 0;

      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            sessionFactory: () {
              session = _FakeTeachingGradeSession()
                ..onConnect = (target) async {
                  session.emit(
                    status: TeachingQueryStatus.ready,
                    target: target,
                    terms: target == CampusLoginTarget.vpn
                        ? const ['', '2026-2027-2', '2026-2027-1']
                        : const ['', '2026-2027-1'],
                    selectedTerm: target == CampusLoginTarget.vpn
                        ? '2026-2027-2'
                        : '',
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
                      records: [_sampleGrades.first],
                    );
                  } else if (queryStep == 3) {
                    session.emit(
                      status: TeachingQueryStatus.unavailable,
                      selectedTerm: term,
                      records: const [],
                    );
                  } else {
                    // Even if records are left behind, unsupported never renders partial samples.
                    session.emit(
                      status: TeachingQueryStatus.unsupported,
                      selectedTerm: term,
                      records: [_sampleGrades.first],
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
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-empty-card')),
        findsOneWidget,
      );
      expect(find.text('未查询到课程成绩'), findsOneWidget);
      expect(find.textContaining('未发布'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-requery-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-card-0')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('teaching-grade-route-menu')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-route-menu-popup')),
        findsOneWidget,
      );
      expect(find.text('校内直连'), findsNothing);
      expect(find.text('校园网直连'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('teaching-grade-target-vpn')));
      await tester.pumpAndSettle();
      expect(session.connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.vpn,
      ]);
      expect(find.byKey(const ValueKey('teaching-grade-card-0')), findsNothing);
      expect(find.text('已就绪 · 2026-2027-2 学期'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-grade-route-menu')),
          matching: find.text('学校 WebVPN'),
        ),
        findsOneWidget,
      );
      expect(session.queryCalls, ['', '']);

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-unavailable-card')),
        findsOneWidget,
      );
      expect(find.text('本次查询未完成'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-grade-query-button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-term-selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-retry-query')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-reconnect')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-retry-query')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-unsupported-card')),
        findsOneWidget,
      );
      expect(find.text('暂不支持解析此页面'), findsOneWidget);
      expect(find.text('请打开学校页面查看'), findsOneWidget);
      expect(find.byKey(const ValueKey('teaching-grade-card-0')), findsNothing);
      expect(
        tester
            .widget<AppActionButton>(
              find.byKey(const ValueKey('teaching-grade-open-official')),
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
        find.byKey(const ValueKey('teaching-grade-retry-query')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-grade-reconnect')),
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

        late _FakeTeachingGradeSession session;
        var loginCount = 0;

        await tester.pumpWidget(
          _wrapPage(
            TeachingGradePage(
              sessionFactory: () {
                session = _FakeTeachingGradeSession(target: target)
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
                        terms: const ['', '2026-2027-1'],
                        selectedTerm: '',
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
          find.byKey(const ValueKey('teaching-grade-login-card')),
          findsOneWidget,
        );
        expect(session.connectCalls, [target]);

        await tester.tap(
          find.byKey(const ValueKey('teaching-grade-login-button')),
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
        expect(find.text('已取消登录，未发起成绩查询'), findsOneWidget);
        expect(session.connectCalls, [target]);
        expect(session.queryCalls, isEmpty);

        loginCount++;
        await tester.tap(
          find.byKey(const ValueKey('teaching-grade-login-button')),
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
        expect(find.text('已就绪 · 全部学期'), findsOneWidget);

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
          'https://webvpn.bucm.edu.cn$vpnPrefix/jsxsd/kscj/cjcx_frm';
      late _FakeTeachingGradeSession session;

      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            sessionFactory: () {
              session = _FakeTeachingGradeSession(target: CampusLoginTarget.vpn)
                ..onConnect = (target) async {
                  session.emit(
                    status: TeachingQueryStatus.ready,
                    target: target,
                    terms: const ['', '2026-2027-1'],
                    selectedTerm: '',
                    officialEntry: officialUrl,
                    vpnPrefix: vpnPrefix,
                  );
                }
                ..onQuery = (term) async {
                  session.emit(
                    status: TeachingQueryStatus.results,
                    selectedTerm: term,
                    records: [_sampleGrades.first],
                  );
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-card-0')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-open-official')),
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
        find.byKey(const ValueKey('teaching-grade-official-reload')),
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
      expect(session.queryCalls, ['']);
      expect(find.byKey(const ValueKey('teaching-grade-card-0')), findsNothing);
      expect(find.text('已就绪 · 全部学期'), findsOneWidget);

      final untrustedSession = _FakeTeachingGradeSession(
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
        late _FakeTeachingGradeSession session;
        final gate = Completer<void>();

        await tester.pumpWidget(
          _wrapPage(
            TeachingGradePage(
              sessionFactory: () {
                session = _FakeTeachingGradeSession()
                  ..onConnect = (_) async {
                    await gate.future;
                  }
                  ..onQuery = (term) async {
                    session.emit(
                      status: TeachingQueryStatus.results,
                      selectedTerm: term,
                      records: const [
                        TeachingGrade(
                          term: '2025-2026-2',
                          course: '合成中医内科学长课程名称自动换行及成绩标识检查',
                          score: '0',
                          originalScore: '',
                          credit: '4.5',
                          gradePoint: '0',
                          examNature: '正常考试',
                          mark: '实考零分',
                          retakeTerm: '2026-2027-1',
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
          terms: const ['', '2026-2027-1', '2025-2026-2'],
          selectedTerm: '',
        );
        gate.complete();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('teaching-grade-term-selector')),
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
          ValueKey('teaching-grade-route-menu'),
          ValueKey('teaching-grade-term-selector'),
          ValueKey('teaching-grade-query-button'),
          ValueKey('teaching-grade-open-official'),
        ]) {
          final target = find.byKey(key);
          if (key != const ValueKey('teaching-grade-route-menu')) {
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
          find.byKey(const ValueKey('teaching-grade-term-selector')),
          -120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('teaching-grade-term-selector')),
        );
        await tester.pumpAndSettle();
        final menu = find.byKey(const ValueKey('teaching-grade-term-menu'));
        expect(menu, findsOneWidget);
        final menuRect = tester.getRect(menu);
        expect(menuRect.left, greaterThanOrEqualTo(0));
        expect(menuRect.right, lessThanOrEqualTo(320));
        expect(menuRect.top, greaterThanOrEqualTo(0));
        expect(menuRect.bottom, lessThanOrEqualTo(720));
        await tester.tap(find.text('2025-2026-2').last);
        await tester.pumpAndSettle();

        final queryButton = find.byKey(
          const ValueKey('teaching-grade-query-button'),
        );
        await tester.scrollUntilVisible(
          queryButton,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(queryButton);
        await tester.pumpAndSettle();

        final card = find.byKey(const ValueKey('teaching-grade-card-0'));
        await tester.scrollUntilVisible(
          card,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('合成中医内科学长课程名称自动换行及成绩标识检查'), findsOneWidget);
        expect(find.text('实考零分'), findsOneWidget);
        expect(find.text('未填写'), findsOneWidget);
        expect(find.text('0'), findsNWidgets(2));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  Widget wrapPinnedShell(
    AppShell shell, {
    required MemoryAppearanceRepository appearanceRepo,
    bool dark = false,
    double scale = 1.0,
    bool highContrast = false,
    bool reduceMotion = false,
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
      theme: appTheme(dark ? Brightness.dark : Brightness.light),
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
      home: shell,
    ),
  );

  testWidgets(
    'pinned grade tab preserves zero auto connect/query/auth, supports all-terms manual query and invalidates on leave/replace/remove',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var factoryCalls = 0;
      var loginCalls = 0;
      Completer<void>? queryGate;
      Completer<bool>? loginGate;
      final sessions = <_FakeTeachingGradeSession>[];
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.none,
        ),
      );

      await tester.pumpWidget(
        wrapPinnedShell(
          AppShell(
            teachingGradeSessionFactory: () {
              factoryCalls++;
              final session = _FakeTeachingGradeSession()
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
      final entry = find.byKey(const ValueKey('settings-teaching-grade'));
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
      await tester.tap(find.byKey(const ValueKey('dock-pin-grade')));
      await tester.pumpAndSettle();
      expect(standalone.connectCalls, connectsBeforePin);
      expect(standalone.queryCalls, isEmpty);
      expect(loginCalls, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      sessions.clear();
      factoryCalls = 0;

      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.grade);
      expect(find.byKey(const ValueKey('dock-tab-grade')), findsOneWidget);
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // Pass-through tab-3 -> tab-0 -> tab-3 never activates grade.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(factoryCalls, 0);

      // Select 成绩 tab -> idle, 0 auto calls -> explicit connect -> ready ('' 全部学期) -> explicit query.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );
      expect(factoryCalls, 0);

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-connect-button')),
      );
      await tester.pump();
      expect(factoryCalls, 1);
      expect(sessions[0].connectCalls, [CampusLoginTarget.teaching]);
      expect(sessions[0].queryCalls, isEmpty);

      sessions[0].emit(
        status: TeachingQueryStatus.ready,
        terms: const ['', '2026-2027-1'],
        selectedTerm: '',
      );
      await tester.pumpAndSettle();
      expect(find.text('已就绪 · 全部学期'), findsOneWidget);
      expect(sessions[0].queryCalls, isEmpty);

      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pump();
      expect(sessions[0].queryCalls, ['']);
      sessions[0].emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '',
        records: [_sampleGrades.first],
      );
      await tester.pumpAndSettle();
      expect(find.text('合成中医基础理论'), findsOneWidget);

      // Top-bar route switch clears old results without auto-query.
      await tester.tap(find.byKey(const ValueKey('teaching-grade-route-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teaching-grade-target-vpn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(sessions[0].connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.vpn,
      ]);
      expect(sessions[0].queryCalls, ['']);
      expect(find.byKey(const ValueKey('teaching-grade-card-0')), findsNothing);

      // Leaving during in-flight query disposes session & drops late completion.
      sessions[0].emit(
        status: TeachingQueryStatus.ready,
        target: CampusLoginTarget.vpn,
        terms: const ['', '2026-2027-1'],
        selectedTerm: '',
      );
      await tester.pumpAndSettle();
      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(sessions[0].disposed, isTrue);
      queryGate.complete();
      queryGate = null;
      await tester.pumpAndSettle();

      // Standalone entry from 更多 still works while pinned.
      final standaloneGrade = find.byKey(
        const ValueKey('settings-teaching-grade'),
      );
      await tester.ensureVisible(standaloneGrade);
      await tester.pumpAndSettle();
      await tester.tap(standaloneGrade);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(TeachingGradePage), findsOneWidget);
      expect(factoryCalls, 2);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sessions[1].disposed, isTrue);

      // Pending login opener discarded when replaced by fitness, and re-entry/remove stay clean.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-connect-button')),
      );
      await tester.pump();
      sessions[2].emit(status: TeachingQueryStatus.login);
      await tester.pumpAndSettle();
      loginGate = Completer<bool>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-login-button')),
      );
      await tester.pump();
      expect(loginCalls, 1);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change(
            (v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.fitness),
          );
      await tester.pumpAndSettle();
      expect(sessions[2].disposed, isTrue);
      loginGate.complete(true);
      loginGate = null;
      await tester.pumpAndSettle();
      expect(factoryCalls, 3);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'grade query skeleton shows shimmer on shapes only, aligns with real card, supports cancel and cleans up on completion',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingGradeSession session;
      Completer<void>? queryGate;

      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            sessionFactory: () {
              session = _FakeTeachingGradeSession()
                ..onConnect = (_) async {
                  session.emit(
                    status: TeachingQueryStatus.ready,
                    terms: const ['', '2026-2027-1'],
                    selectedTerm: '',
                  );
                }
                ..onQuery = (_) async {
                  await queryGate?.future;
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(SchoolPageLoadingView), findsNothing);
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      final skeleton0 = find.byKey(const ValueKey('teaching-grade-skeleton-0'));
      expect(skeleton0, findsOneWidget);
      final slotRect = tester.getRect(skeleton0);

      // Single region semantics announcement; decorative skeleton cards stay excluded.
      expect(find.bySemanticsLabel('正在查询全部学期课程成绩'), findsOneWidget);
      expect(
        find.descendant(of: skeleton0, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );

      // Cancel and official fallback remain reachable with >= 48dp touch height.
      final cancelButton = find.byKey(const ValueKey('teaching-grade-cancel'));
      final officialButton = find.byKey(
        const ValueKey('teaching-grade-open-official'),
      );
      expect(find.text('取消查询'), findsOneWidget);
      expect(tester.getSize(cancelButton).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(officialButton).height, greaterThanOrEqualTo(48));

      // Shimmer wraps only placeholder shape groups inside the card, never QuietCard itself.
      final masks = find.descendant(
        of: skeleton0,
        matching: find.byType(ShaderMask),
      );
      expect(masks, findsNWidgets(3));
      expect(
        find.ancestor(
          of: find.descendant(of: skeleton0, matching: find.byType(QuietCard)),
          matching: find.byType(ShaderMask),
        ),
        findsNothing,
      );
      expect(
        tester.widget<ShaderMask>(masks.first).blendMode,
        BlendMode.srcATop,
      );

      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getRect(skeleton0), slotRect);

      // Completing the query replaces skeletons cleanly at the exact same slot.
      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '',
        records: _sampleGrades,
      );
      queryGate.complete();
      await tester.pumpAndSettle();

      expect(skeleton0, findsNothing);
      expect(find.byType(AppSkeletonScope), findsNothing);
      final card0 = find.byKey(const ValueKey('teaching-grade-card-0'));
      expect(card0, findsOneWidget);
      final cardRect = tester.getRect(card0);
      expect((slotRect.top - cardRect.top).abs(), lessThan(2));
      expect(slotRect.width, cardRect.width);

      // Re-querying and tapping 取消查询 cancels cleanly and disposes shimmer.
      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pump();
      expect(skeleton0, findsOneWidget);
      await tester.tap(cancelButton);
      await tester.pump();
      queryGate.complete();
      await tester.pumpAndSettle();

      expect(session.cancelCalls, 1);
      expect(skeleton0, findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'grade query skeleton respects reduced motion and TickerMode disabling',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Reduced motion: static placeholders with zero ShaderMask.
      late _FakeTeachingGradeSession reducedSession;
      final reducedGate = Completer<void>();
      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            sessionFactory: () {
              reducedSession = _FakeTeachingGradeSession()
                ..onConnect = (_) async {
                  reducedSession.emit(
                    status: TeachingQueryStatus.ready,
                    terms: const ['2026-2027-1'],
                    selectedTerm: '2026-2027-1',
                  );
                }
                ..onQuery = (_) async => reducedGate.future;
              return reducedSession;
            },
          ),
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pumpAndSettle();

      final skeleton0 = find.byKey(const ValueKey('teaching-grade-skeleton-0'));
      expect(skeleton0, findsOneWidget);
      expect(find.bySemanticsLabel('正在查询 2026-2027-1 课程成绩'), findsOneWidget);
      expect(
        find.descendant(of: skeleton0, matching: find.byType(ShaderMask)),
        findsNothing,
      );
      reducedGate.complete();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      // 2. TickerMode toggle: disabling TickerMode stops shimmer immediately.
      final tickerEnabled = ValueNotifier<bool>(true);
      addTearDown(tickerEnabled.dispose);
      late _FakeTeachingGradeSession tickerSession;
      final tickerGate = Completer<void>();
      await tester.pumpWidget(
        _wrapPage(
          ValueListenableBuilder<bool>(
            valueListenable: tickerEnabled,
            builder: (_, enabled, child) =>
                TickerMode(enabled: enabled, child: child!),
            child: TeachingGradePage(
              sessionFactory: () {
                tickerSession = _FakeTeachingGradeSession()
                  ..onConnect = (_) async {
                    tickerSession.emit(
                      status: TeachingQueryStatus.ready,
                      terms: const ['', '2026-2027-1'],
                      selectedTerm: '',
                    );
                  }
                  ..onQuery = (_) async => tickerGate.future;
                return tickerSession;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pump();
      expect(
        find.descendant(of: skeleton0, matching: find.byType(ShaderMask)),
        findsWidgets,
      );

      tickerEnabled.value = false;
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: skeleton0, matching: find.byType(ShaderMask)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      tickerGate.complete();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'grade query skeleton adapts to 320dp narrow screen, 2.0x large text, dark mode shimmer and high contrast',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingGradeSession session;
      final queryGate = Completer<void>();
      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            sessionFactory: () {
              session = _FakeTeachingGradeSession()
                ..onConnect = (_) async {
                  session.emit(
                    status: TeachingQueryStatus.ready,
                    terms: const ['', '2026-2027-1'],
                    selectedTerm: '',
                  );
                }
                ..onQuery = (_) async => queryGate.future;
              return session;
            },
          ),
          dark: true,
          scale: 2.0,
          highContrast: true,
        ),
      );
      await tester.pumpAndSettle();

      final queryButton = find.byKey(
        const ValueKey('teaching-grade-query-button'),
      );
      await tester.ensureVisible(queryButton);
      await tester.pumpAndSettle();
      await tester.tap(queryButton);
      await tester.pump();
      // Continuous shimmer prevents pumpAndSettle; advance enough frames for
      // the top-bar entrance animation to finish before measuring slot geometry.
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      final skeleton0 = find.byKey(const ValueKey('teaching-grade-skeleton-0'));
      expect(skeleton0, findsOneWidget);
      final skeletonWidget = tester.widget<TeachingGradeSkeletonCard>(
        skeleton0,
      );
      expect(skeletonWidget.stacked, isTrue);
      expect(skeletonWidget.highContrast, isTrue);
      expect(find.text('正在读取…'), findsNothing);

      final darkMasks = find.descendant(
        of: skeleton0,
        matching: find.byType(ShaderMask),
      );
      expect(darkMasks, findsNWidgets(3));
      expect(
        tester.widget<ShaderMask>(darkMasks.first).blendMode,
        BlendMode.dstIn,
      );

      final cancelButton = find.byKey(const ValueKey('teaching-grade-cancel'));
      final officialButton = find.byKey(
        const ValueKey('teaching-grade-open-official'),
      );
      expect(
        find.descendant(of: queryButton, matching: find.text('查询中')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cancelButton, matching: find.text('取消')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: officialButton, matching: find.text('学校页面')),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(cancelButton).getSemanticsData().label,
        contains('取消查询'),
      );
      expect(
        tester.getSemantics(officialButton).getSemanticsData().label,
        contains('打开学校页面'),
      );
      expect(tester.getSize(cancelButton).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(officialButton).height, greaterThanOrEqualTo(48));
      expect(
        (tester.getCenter(cancelButton).dy -
                tester.getCenter(officialButton).dy)
            .abs(),
        lessThan(2),
      );

      final slotRect = tester.getRect(skeleton0);
      session.emit(
        status: TeachingQueryStatus.results,
        selectedTerm: '',
        records: [_sampleGrades.first],
      );
      queryGate.complete();
      await tester.pumpAndSettle();

      final card0 = find.byKey(const ValueKey('teaching-grade-card-0'));
      final cardRect = tester.getRect(card0);
      expect((slotRect.top - cardRect.top).abs(), lessThan(2));
      final status = find.text('共 1 条记录');
      expect(tester.widget<Text>(status).textAlign, TextAlign.end);
      expect(
        tester.getTopLeft(status).dy,
        greaterThan(tester.getBottomLeft(find.text('全部学期课程成绩')).dy),
      );
      expect(
        tester.getTopRight(status).dx,
        closeTo(tester.getTopRight(card0).dx - AppSpace.xs, 0.01),
      );

      expect(slotRect.width, cardRect.width);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'grade query skeleton keeps full labels at 320dp 1.5x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingGradeSession session;
      final queryGate = Completer<void>();
      await tester.pumpWidget(
        _wrapPage(
          TeachingGradePage(
            sessionFactory: () {
              session = _FakeTeachingGradeSession()
                ..onConnect = (_) async {
                  session.emit(
                    status: TeachingQueryStatus.ready,
                    terms: const ['', '2026-2027-1'],
                    selectedTerm: '',
                  );
                }
                ..onQuery = (_) async => queryGate.future;
              return session;
            },
          ),
          scale: 1.5,
        ),
      );
      await tester.pumpAndSettle();

      final queryButton = find.byKey(
        const ValueKey('teaching-grade-query-button'),
      );
      await tester.ensureVisible(queryButton);
      await tester.pumpAndSettle();
      await tester.tap(queryButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.descendant(of: queryButton, matching: find.text('正在查询课程成绩')),
        findsOneWidget,
      );
      expect(find.text('取消查询'), findsOneWidget);
      expect(find.text('打开学校页面'), findsOneWidget);

      queryGate.complete();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'embedded pinned grade tab keeps SchoolPageLoadingView on connect, shows skeleton on manual query and disposes cleanly on tab leave',
    (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Completer<void>? connectGate;
      Completer<void>? queryGate;
      final sessions = <_FakeTeachingGradeSession>[];
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.grade,
        ),
      );

      await tester.pumpWidget(
        wrapPinnedShell(
          AppShell(
            teachingGradeSessionFactory: () {
              final session = _FakeTeachingGradeSession();
              session.onConnect = (_) async {
                await connectGate?.future;
              };
              session.onQuery = (_) async {
                await queryGate?.future;
              };
              sessions.add(session);
              return session;
            },
          ),
          appearanceRepo: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-idle-card')),
        findsOneWidget,
      );

      // Connect still uses SchoolPageLoadingView, never skeleton cards.
      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-connect-button')),
      );
      await tester.pump();
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-grade-skeleton-0')),
        findsNothing,
      );

      sessions.single.emit(
        status: TeachingQueryStatus.ready,
        terms: const ['', '2026-2027-1'],
        selectedTerm: '',
      );
      connectGate.complete();
      await tester.pumpAndSettle();

      // Manual query shows skeleton list with cancel + open-official actions.
      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-grade-query-button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(SchoolPageLoadingView), findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-grade-skeleton-0')),
        findsOneWidget,
      );
      expect(find.text('取消查询'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-grade-open-official')),
        findsOneWidget,
      );

      // Switching away mid-query disposes session and skeleton animation cleanly.
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(sessions.single.disposed, isTrue);
      expect(find.byType(AppSkeletonScope), findsNothing);
      queryGate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
