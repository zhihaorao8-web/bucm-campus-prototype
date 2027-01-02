import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/teaching_exam.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/platform/teaching_exam_session.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_info_disclosure.dart';
import 'package:campus_schedule/ui/common/app_skeleton.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:campus_schedule/ui/teaching/teaching_exam_page.dart';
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

class _FakeTeachingExamSession extends ChangeNotifier
    implements TeachingExamSession {
  _FakeTeachingExamSession({
    TeachingExamStatus status = TeachingExamStatus.idle,
    CampusLoginTarget target = CampusLoginTarget.teaching,
    List<String> terms = const [],
    String? selectedTerm,
    List<TeachingExam> records = const [],
    Map<TeachingExamCategory, TeachingExamStatus> sourceStatuses = const {},
    String? officialEntry,
  }) : _currentStatus = status,
       _currentTarget = target,
       _currentTerms = terms,
       _currentSelectedTerm = selectedTerm,
       _currentRecords = records,
       _currentSourceStatuses = sourceStatuses,
       _currentOfficialEntry = officialEntry {
    _stopSessionListener = schoolSessionEpoch.listen(_onSchoolSessionChanged);
  }

  late final VoidCallback _stopSessionListener;
  TeachingExamStatus _currentStatus;
  CampusLoginTarget _currentTarget;
  List<String> _currentTerms;
  String? _currentSelectedTerm;
  List<TeachingExam> _currentRecords;
  Map<TeachingExamCategory, TeachingExamStatus> _currentSourceStatuses;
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
    _currentSourceStatuses = const {};
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingExamStatus.idle;
    notifyListeners();
  }

  @override
  TeachingExamStatus get status => _currentStatus;

  @override
  CampusLoginTarget get target => _currentTarget;

  @override
  List<String> get terms => _currentTerms;

  @override
  String? get selectedTerm => _currentSelectedTerm;

  @override
  List<TeachingExam> get records => _currentRecords;

  @override
  Map<String, Object?> get queryMetadata => const {};

  @override
  Map<TeachingExamCategory, TeachingExamStatus> get sourceStatuses =>
      _currentSourceStatuses;

  @override
  String get officialEntry => _currentOfficialEntry ?? _currentTarget.entry;

  void emit({
    TeachingExamStatus? status,
    CampusLoginTarget? target,
    List<String>? terms,
    String? selectedTerm,
    bool clearSelectedTerm = false,
    List<TeachingExam>? records,
    Map<TeachingExamCategory, TeachingExamStatus>? sourceStatuses,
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
    if (sourceStatuses != null) {
      _currentSourceStatuses = Map.unmodifiable(sourceStatuses);
    }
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
    _currentSourceStatuses = const {};
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingExamStatus.loading;
    notifyListeners();
    if (onConnect != null) {
      await onConnect!(target);
    }
  }

  @override
  Object? requestId;

  @override
  Future<void> query(String term, {Object? requestId}) async {
    if (disposed) return;
    this.requestId = requestId ?? Object();
    queryCalls.add(term);
    _currentSelectedTerm = term;
    _currentRecords = const [];
    _currentSourceStatuses = const {};
    _currentStatus = TeachingExamStatus.loading;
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
    _currentSourceStatuses = const {};
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingExamStatus.idle;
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

const _sampleExams = <TeachingExam>[
  TeachingExam(
    course: '合成中医基础理论（提前）',
    time: '2099-01-05 第15周 周一 09:00-11:00（学校原文）',
    campus: '良乡校区',
    room: '教学楼A101',
    examiner: '提前主考',
    note: '随堂提前考试',
    category: TeachingExamCategory.early,
  ),
  TeachingExam(
    course: '合成中药学',
    time: '2099-01-14 下午场',
    campus: '',
    room: '',
    examiner: '',
    note: '',
  ),
];

void _expectBorderlessAnchoredMenu(
  WidgetTester tester,
  Finder menuFinder, {
  required Finder selectedItemFinder,
  required bool highContrast,
}) {
  final menuMaterial = tester.widget<Material>(menuFinder);
  final menuShape = menuMaterial.shape as RoundedRectangleBorder;
  expect(menuShape.side, BorderSide.none);
  expect(menuShape.borderRadius, isNot(BorderRadius.zero));
  expect(menuMaterial.color, isNotNull);
  expect(menuMaterial.elevation, greaterThan(0));
  expect(
    find.descendant(of: menuFinder, matching: find.byType(Divider)),
    findsOneWidget,
  );
  final selectedTileMaterial = tester.widget<Material>(
    find
        .ancestor(of: selectedItemFinder, matching: find.byType(Material))
        .first,
  );
  final selectedTileShape =
      selectedTileMaterial.shape as RoundedRectangleBorder;
  expect(selectedTileShape.side != BorderSide.none, highContrast);
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets('3B exam handoff respects reduced motion $reduced', (
      tester,
    ) async {
      final gate = Completer<void>();
      const term = '2026-2027-1';
      final session = _FakeTeachingExamSession(
        status: TeachingExamStatus.ready,
        terms: const [term],
        selectedTerm: term,
      )..onQuery = (_) => gate.future;
      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(autoConnect: false, sessionFactory: () => session),
          reduceMotion: reduced,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final notice = find.byKey(const ValueKey('teaching-exam-ready-card'));
      expect(notice, findsOneWidget);
      final opacity = find.ancestor(
        of: notice,
        matching: find.byWidgetPredicate(
          (w) => w is Opacity && w.alwaysIncludeSemantics,
        ),
      );
      if (reduced) {
        expect(opacity, findsNothing);
        final controls = find.byKey(const ValueKey('teaching-exam-controls'));
        expect(
          find.ancestor(of: controls, matching: find.byType(AnimatedAlign)),
          findsNothing,
        );
        for (final type in [AnimatedSize, AnimatedPadding]) {
          expect(
            find.descendant(of: controls, matching: find.byType(type)),
            findsNothing,
          );
        }
      } else {
        expect(tester.widget<Opacity>(opacity).opacity, inExclusiveRange(0, 1));
      }
      await tester.pumpAndSettle();
      expect(session.connectCalls, isEmpty);
      expect(session.queryCalls, isEmpty);
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pump();
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      session.emit(
        status: TeachingExamStatus.results,
        selectedTerm: term,
        records: _sampleExams,
        sourceStatuses: const {
          TeachingExamCategory.early: TeachingExamStatus.results,
          TeachingExamCategory.finalExam: TeachingExamStatus.results,
        },
      );
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byType(AppSkeletonScope), findsNothing);
      final card = find.byKey(const ValueKey('teaching-exam-card-0'));
      expect(card, findsOneWidget);
      final fade = find.ancestor(
        of: card,
        matching: find.byType(SliverOpacity),
      );
      if (reduced) {
        expect(fade, findsNothing);
      } else {
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          tester.widget<SliverOpacity>(fade).opacity,
          inExclusiveRange(0, 1),
        );
        await tester.pump(AppMotion.contentEnter);
        expect(tester.widget<SliverOpacity>(fade).opacity, 1);
      }
      expect(session.queryCalls, [term]);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'more entry shows 考试安排, prepares terms centered with zero auto query, disposes on pop and blocks demo mode',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final sessions = <_FakeTeachingExamSession>[];
      await tester.pumpWidget(
        _wrapPage(
          AppShell(
            teachingExamSessionFactory: () {
              final session = _FakeTeachingExamSession()
                ..onConnect = (target) async {};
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

      final entry = find.byKey(const ValueKey('settings-teaching-exam'));
      expect(entry, findsOneWidget);
      expect(
        find.descendant(of: entry, matching: find.text('考试安排')),
        findsOneWidget,
      );
      expect(find.text('期末考试查询'), findsNothing);
      expect(tester.widget<MiuixPressable>(entry).enabled, isTrue);

      await tester.tap(entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TeachingExamPage), findsOneWidget);
      expect(find.text('考试安排查询'), findsWidgets);
      expect(find.text('校内直连'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-route-menu')),
          matching: find.text('校园网直连'),
        ),
        findsOneWidget,
      );
      expect(sessions, hasLength(1));
      final session = sessions.single;
      expect(session.connectCalls, [CampusLoginTarget.teaching]);
      expect(session.queryCalls, isEmpty);

      session.emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1', '2025-2026-2'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpAndSettle();
      expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);
      expect(session.queryCalls, isEmpty);

      // Before first query, controls card is centered vertically in available viewport.
      final controlsFinder = find.byKey(
        const ValueKey('teaching-exam-controls'),
      );
      final topBarRect = tester.getRect(find.byType(AppAdaptiveTopBar));
      final controlsRect = tester.getRect(controlsFinder);
      expect(controlsRect.top, greaterThan(topBarRect.bottom + 80));
      expect(
        controlsRect.center.dy,
        closeTo((topBarRect.bottom + 880) / 2, 120),
      );
      expect(find.byType(ChoiceChip), findsNothing);
      expect(
        find.descendant(
          of: controlsFinder,
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsNothing,
      );
      expect(
        tester.widget<TextButton>(
          find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        isA<TextButton>(),
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TeachingExamPage), findsNothing);
      expect(session.disposed, isTrue);

      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();

      expect(tester.widget<MiuixPressable>(entry).enabled, isFalse);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byType(TeachingExamPage), findsNothing);
      expect(sessions, hasLength(1));

      var demoFactoryCalls = 0;
      var exitedDemo = 0;
      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(
            demo: true,
            onExitDemo: () => exitedDemo++,
            sessionFactory: () {
              demoFactoryCalls++;
              return _FakeTeachingExamSession();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-demo-card')),
        findsOneWidget,
      );
      expect(find.text('合成示例模式'), findsOneWidget);
      expect(demoFactoryCalls, 0);
      await tester.tap(find.byKey(const ValueKey('teaching-exam-exit-demo')));
      await tester.pump();
      expect(exitedDemo, 1);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'centered pre-query collapses to two-control top card after query, resets on re-enter, shows dual categories and clears on term switch',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Completer<void>? connectGate;
      Completer<void>? queryGate;
      late _FakeTeachingExamSession session;

      Widget buildExamRoute() => TeachingExamPage(
        autoConnect: false,
        sessionFactory: () {
          session = _FakeTeachingExamSession()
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
      );

      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(builder: (_) => buildExamRoute()),
                  ),
                  child: const Text('打开考试页'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开考试页'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('teaching-exam-idle-card')),
        findsOneWidget,
      );
      expect(find.text('准备考试安排查询'), findsOneWidget);
      expect(find.text('线路 · 校园网直连'), findsOneWidget);
      expect(find.textContaining('连接后仅获取可选学期'), findsNothing);
      await tester.tap(find.byType(AppInfoDisclosure));
      await tester.pumpAndSettle();
      expect(find.text('查询说明'), findsOneWidget);
      expect(find.textContaining('查询须由本人发起，结果不保存在本机'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-term-selector')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-query-button')),
        findsNothing,
      );
      final connect = tester.widget<AppActionButton>(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      expect(connect.prominent, isTrue);
      expect(connect.onPressed, isNotNull);
      expect(session.connectCalls, isEmpty);
      expect(session.queryCalls, isEmpty);
      final idleBeforeTop = tester
          .getRect(find.byKey(const ValueKey('teaching-exam-controls')))
          .top;

      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-exam-loading-card')),
        findsOneWidget,
      );
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(find.text('获取可选学期'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-exam-open-official')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-cancel')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('teaching-exam-cancel')));
      await tester.pump();
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(session.cancelCalls, 1);
      expect(
        find.byKey(const ValueKey('teaching-exam-idle-card')),
        findsOneWidget,
      );

      connectGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      session.emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1', '2025-2026-2'],
        selectedTerm: '2026-2027-1',
      );
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-ready-card')),
        findsOneWidget,
      );
      expect(find.textContaining('个可选学期。'), findsNothing);
      expect(find.textContaining('仅本人点击查询'), findsNothing);
      await tester.tap(find.byType(AppInfoDisclosure));
      await tester.pumpAndSettle();
      expect(find.textContaining('仅本人点击查询，不保存在本机；包含提前与期末考试'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(session.queryCalls, isEmpty);

      final controlsFinder = find.byKey(
        const ValueKey('teaching-exam-controls'),
      );
      final beforeRect = tester.getRect(controlsFinder);

      queryGate = Completer<void>();
      final queryButton = find.byKey(
        const ValueKey('teaching-exam-query-button'),
      );
      await tester.tap(queryButton);
      await tester.pump();

      expect(session.queryCalls, ['2026-2027-1']);
      expect(find.byType(SchoolPageLoadingView), findsNothing);
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      expect(find.bySemanticsLabel('正在查询 2026-2027-1 考试安排'), findsOneWidget);
      expect(find.text('正在读取…'), findsNothing);
      expect(find.text('共 2 条安排'), findsNothing);
      expect(find.text('提前考试'), findsNothing);
      expect(find.text('期末考试'), findsNothing);
      final placeholder = find.byKey(
        const ValueKey('teaching-exam-skeleton-0'),
      );
      expect(placeholder, findsOneWidget);
      for (final name in ['cancel', 'open-official']) {
        final action = find.byKey(ValueKey('teaching-exam-$name'));
        expect(action.hitTestable(), findsOneWidget);
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
      }
      expect(tester.widget<AppActionButton>(queryButton).onPressed, isNull);
      final routeMenu = find.byKey(const ValueKey('teaching-exam-route-menu'));
      expect(tester.widget<InkWell>(routeMenu).onTap, isNull);

      await tester.tap(routeMenu, warnIfMissed: false);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-exam-route-menu-popup')),
        findsNothing,
      );

      await tester.tap(queryButton, warnIfMissed: false);
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-term-selector')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('teaching-exam-term-menu')),
        findsNothing,
      );
      expect(session.queryCalls, ['2026-2027-1']);

      // Advance the compact header while the shimmer keeps scheduling frames.
      await tester.pump(const Duration(milliseconds: 400));
      final slot = tester.getRect(placeholder);
      session.emit(
        status: TeachingExamStatus.results,
        selectedTerm: '2026-2027-1',
        records: _sampleExams,
        sourceStatuses: const {
          TeachingExamCategory.early: TeachingExamStatus.results,
          TeachingExamCategory.finalExam: TeachingExamStatus.results,
        },
      );
      queryGate.complete();
      await tester.pumpAndSettle();

      final compactRect = tester.getRect(controlsFinder);
      expect(compactRect.top, lessThan(beforeRect.top));
      expect(compactRect.height, lessThan(beforeRect.height));
      expect(
        find.descendant(
          of: controlsFinder,
          matching: find.byKey(const ValueKey('teaching-exam-term-selector')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: controlsFinder, matching: queryButton),
        findsOneWidget,
      );
      expect(
        find.descendant(of: controlsFinder, matching: find.text('本科考试安排')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: controlsFinder,
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-open-official')),
        findsOneWidget,
      );

      final card0 = find.byKey(const ValueKey('teaching-exam-card-0'));
      final card1 = find.byKey(const ValueKey('teaching-exam-card-1'));
      expect(card0, findsOneWidget);
      expect(card1, findsOneWidget);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(tester.getRect(card0).top, closeTo(slot.top, 2));
      expect(tester.getRect(card0).width, slot.width);
      expect(
        tester.getTopLeft(card0).dy,
        lessThan(tester.getTopLeft(card1).dy),
      );
      expect(find.text('2026-2027-1 考试安排'), findsOneWidget);
      expect(find.text('共 2 条安排'), findsOneWidget);
      expect(
        find.descendant(of: card0, matching: find.text('提前考试')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('期末考试')),
        findsOneWidget,
      );
      expect(find.text('合成中医基础理论（提前）'), findsOneWidget);
      expect(find.text('2099-01-05 第15周 周一 09:00-11:00（学校原文）'), findsOneWidget);
      expect(find.text('良乡校区'), findsOneWidget);
      expect(find.text('教学楼A101'), findsOneWidget);
      expect(find.text('提前主考'), findsOneWidget);
      expect(find.text('随堂提前考试'), findsOneWidget);
      expect(find.text('合成中药学'), findsOneWidget);
      expect(find.text('2099-01-14 下午场'), findsOneWidget);
      expect(find.text('校区'), findsOneWidget);
      expect(find.text('考场'), findsNWidgets(2));
      expect(
        find.descendant(of: card1, matching: find.text('未提供')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card1, matching: find.text('去学校页面核对')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-term-selector')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-term-menu')),
        findsOneWidget,
      );
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.text('2025-2026-2').last);
      await tester.pumpAndSettle();

      expect(card0, findsNothing);
      expect(find.text('合成中医基础理论（提前）'), findsNothing);
      expect(find.text('已就绪 · 2025-2026-2 学期'), findsOneWidget);
      // Stays in compact top layout after term switch once a query has occurred.
      expect(tester.getRect(controlsFinder).top, closeTo(compactRect.top, 2));
      expect(session.queryCalls, ['2026-2027-1']);

      queryGate = Completer<void>();
      await tester.tap(queryButton);
      await tester.pump();
      expect(placeholder, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('teaching-exam-cancel')));
      queryGate.complete();
      await tester.pumpAndSettle();
      expect(session.cancelCalls, 2);
      expect(session.queryCalls, ['2026-2027-1', '2025-2026-2']);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(card0, findsNothing);

      // Leaving the page and re-entering resets to centered pre-query stage.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TeachingExamPage), findsNothing);

      connectGate = null;
      await tester.tap(find.text('打开考试页'));
      await tester.pumpAndSettle();
      expect(tester.getRect(controlsFinder).top, closeTo(idleBeforeTop, 2));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'anchored term popover stays inside bounds, flips near bottom, scrolls long lists, supports keyboard/Escape/system-back and instant reduced motion',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final longTerms = List.generate(16, (i) => '${2026 - i}-${2027 - i}-1');
      late _FakeTeachingExamSession session;

      // 1) Reduced motion performs layout transition immediately without multi-frame delay.
      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(
            sessionFactory: () {
              session = _FakeTeachingExamSession()
                ..onConnect = (target) async {
                  session.emit(
                    status: TeachingExamStatus.ready,
                    target: target,
                    terms: longTerms,
                    selectedTerm: longTerms.first,
                  );
                }
                ..onQuery = (term) async {
                  session.emit(
                    status: TeachingExamStatus.empty,
                    selectedTerm: term,
                    sourceStatuses: const {
                      TeachingExamCategory.early: TeachingExamStatus.empty,
                      TeachingExamCategory.finalExam: TeachingExamStatus.empty,
                    },
                  );
                };
              return session;
            },
          ),
          reduceMotion: true,
        ),
      );
      await tester.pump();
      await tester.pump();

      final controlsFinder = find.byKey(
        const ValueKey('teaching-exam-controls'),
      );
      final centeredTop = tester.getRect(controlsFinder).top;

      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pump();
      expect(tester.getRect(controlsFinder).top, lessThan(centeredTop - 100));

      // 2) Focus trigger, open via keyboard, traverse with ArrowDown, cancel with Escape & restore focus.
      final selectorFinder = find.byKey(
        const ValueKey('teaching-exam-term-selector'),
      );
      final selectorNode = Focus.of(
        tester.element(
          find
              .descendant(
                of: selectorFinder,
                matching: find.byType(ConstrainedBox),
              )
              .first,
        ),
      );
      selectorNode.requestFocus();
      await tester.pump();
      expect(selectorNode.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      final menuFinder = find.byKey(const ValueKey('teaching-exam-term-menu'));
      expect(menuFinder, findsOneWidget);
      final selectorRect = tester.getRect(selectorFinder);
      final menuRect = tester.getRect(menuFinder);
      expect(menuRect.left, greaterThanOrEqualTo(0));
      expect(menuRect.right, lessThanOrEqualTo(390));
      expect(menuRect.top, greaterThanOrEqualTo(selectorRect.bottom));
      expect(menuRect.bottom, lessThanOrEqualTo(900));

      final selectedOptionFinder = find.descendant(
        of: menuFinder,
        matching: find.text(longTerms.first),
      );
      expect(
        tester.getSemantics(selectedOptionFinder).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      _expectBorderlessAnchoredMenu(
        tester,
        menuFinder,
        selectedItemFinder: selectedOptionFinder,
        highContrast: false,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(menuFinder, findsNothing);
      expect(selectorNode.hasFocus, isTrue);

      // 3) Open again and dismiss via system back without changing term.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(menuFinder, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(menuFinder, findsNothing);
      expect(
        find.descendant(
          of: selectorFinder,
          matching: find.text(longTerms.first),
        ),
        findsOneWidget,
      );

      // 4) Open via keyboard, ArrowDown -> Enter selects second term.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(menuFinder, findsNothing);
      expect(
        find.descendant(of: selectorFinder, matching: find.text(longTerms[1])),
        findsOneWidget,
      );

      // 5) Open by tap and scroll to the last term in the 16-item popover.
      await tester.tap(selectorFinder);
      await tester.pump();
      expect(menuFinder, findsOneWidget);
      final lastTermFinder = find.text(longTerms.last).last;
      await tester.scrollUntilVisible(
        lastTermFinder,
        140,
        scrollable: find
            .descendant(of: menuFinder, matching: find.byType(Scrollable))
            .first,
      );
      await tester.pump();
      await tester.tap(lastTermFinder);
      await tester.pump();
      expect(menuFinder, findsNothing);
      expect(
        find.descendant(
          of: selectorFinder,
          matching: find.text(longTerms.last),
        ),
        findsOneWidget,
      );

      // 6) Near-bottom anchor in short viewport flips popover above anchor.
      tester.view.physicalSize = const Size(390, 420);
      addTearDown(tester.view.resetPhysicalSize);
      final anchorKey = GlobalKey();
      String? picked;
      await tester.pumpWidget(
        _wrapPage(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Builder(
                  key: anchorKey,
                  builder: (context) => ElevatedButton(
                    onPressed: () async {
                      picked = await showTeachingTermPopover(
                        context: context,
                        anchorContext: anchorKey.currentContext!,
                        menuKey: const ValueKey('bottom-term-menu'),
                        terms: longTerms,
                        selected: longTerms.first,
                      );
                    },
                    child: const Text('底部学期触发'),
                  ),
                ),
              ),
            ),
          ),
          reduceMotion: true,
        ),
      );
      await tester.pump();
      await tester.tap(find.text('底部学期触发'));
      await tester.pump();

      final bottomMenu = find.byKey(const ValueKey('bottom-term-menu'));
      expect(bottomMenu, findsOneWidget);
      final bottomAnchorRect = tester.getRect(find.text('底部学期触发'));
      final bottomMenuRect = tester.getRect(bottomMenu);
      expect(bottomMenuRect.bottom, lessThanOrEqualTo(bottomAnchorRect.top));
      expect(bottomMenuRect.top, greaterThanOrEqualTo(0));
      await tester.tap(find.text(longTerms[2]).last);
      await tester.pump();
      expect(picked, longTerms[2]);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dual-category empty, partial failure with results, zero-record source failure, and header route switch preserve safety',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingExamSession session;
      var queryStep = 0;

      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(
            sessionFactory: () {
              session = _FakeTeachingExamSession()
                ..onConnect = (target) async {
                  session.emit(
                    status: TeachingExamStatus.ready,
                    target: target,
                    terms: target == CampusLoginTarget.vpn
                        ? const ['2026-2027-2', '2026-2027-1']
                        : const ['2026-2027-1'],
                    selectedTerm: target == CampusLoginTarget.vpn
                        ? '2026-2027-2'
                        : '2026-2027-1',
                  );
                }
                ..onQuery = (term) async {
                  queryStep++;
                  if (queryStep == 1) {
                    session.emit(
                      status: TeachingExamStatus.empty,
                      selectedTerm: term,
                      records: const [],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.empty,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.empty,
                      },
                    );
                  } else if (queryStep == 2) {
                    // One empty + one results: clean category badge, no unpublished copy.
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      records: [_sampleExams[1]],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.empty,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.results,
                      },
                    );
                  } else if (queryStep == 3) {
                    // Partial failure: early unavailable, finalExam has records.
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      records: [_sampleExams[1]],
                      sourceStatuses: const {
                        TeachingExamCategory.early:
                            TeachingExamStatus.unavailable,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.results,
                      },
                    );
                  } else if (queryStep == 4) {
                    // Partial failure: early has records, finalExam needs login.
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      records: [_sampleExams[0]],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.results,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.login,
                      },
                    );
                  } else if (queryStep == 5) {
                    // Partial failure: early results, finalExam unsupported.
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      records: [_sampleExams[0]],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.results,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.unsupported,
                      },
                    );
                  } else if (queryStep == 6) {
                    // Zero records + partial failure (early unavailable, finalExam empty).
                    session.emit(
                      status: TeachingExamStatus.unavailable,
                      selectedTerm: term,
                      records: const [],
                      sourceStatuses: const {
                        TeachingExamCategory.early:
                            TeachingExamStatus.unavailable,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.empty,
                      },
                    );
                  } else {
                    // Zero records + unsupported finalExam.
                    session.emit(
                      status: TeachingExamStatus.unsupported,
                      selectedTerm: term,
                      records: const [],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.empty,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.unsupported,
                      },
                    );
                  }
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: both empty -> 没有考试安排.
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-empty-card')),
        findsOneWidget,
      );
      expect(find.text('没有考试安排'), findsOneWidget);
      expect(find.textContaining('未发布'), findsNothing);

      // Step 2: early empty + finalExam results.
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-requery-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-card-0')),
        findsOneWidget,
      );
      expect(find.text('期末考试'), findsOneWidget);
      expect(find.text('提前考试无安排'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-exam-partial-failure')),
        findsNothing,
      );
      expect(find.textContaining('未发布'), findsNothing);

      final completeRequest = session.requestId;
      // Step 3: partial failure (early unavailable, finalExam results).
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-card-0')),
        findsOneWidget,
      );
      expect(find.text('合成中药学'), findsOneWidget);
      final partialCard = find.byKey(
        const ValueKey('teaching-exam-partial-failure'),
      );
      expect(partialCard, findsOneWidget);
      expect(
        find.descendant(of: partialCard, matching: find.textContaining('提前考试')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.textContaining('暂时无法连接'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-open-official')),
        findsOneWidget,
      );

      // A late response for the same term cannot remove the source warning
      // or replace just the records of the newer partial result.
      session.requestId = completeRequest;
      session.emit(
        status: TeachingExamStatus.results,
        records: [_sampleExams.first],
        sourceStatuses: const {},
      );
      await tester.pumpAndSettle();
      expect(partialCard, findsOneWidget);
      expect(find.text('合成中药学'), findsOneWidget);
      expect(find.text('合成中医基础理论（提前）'), findsNothing);

      // Step 4: partial failure (early results, finalExam login).
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-card-0')),
        findsOneWidget,
      );
      expect(find.text('合成中医基础理论（提前）'), findsOneWidget);
      expect(
        find.descendant(of: partialCard, matching: find.textContaining('期末考试')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.textContaining('需要登录认证'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.byKey(const ValueKey('teaching-exam-login-button')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsOneWidget,
      );

      // Step 5: partial failure (early results, finalExam unsupported).
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-card-0')),
        findsOneWidget,
      );
      expect(find.text('合成中医基础理论（提前）'), findsOneWidget);
      expect(
        find.descendant(of: partialCard, matching: find.textContaining('期末考试')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.textContaining('页面暂无法读取'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: partialCard,
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsOneWidget,
      );

      // Switch route via header menu -> clears old results, keeps compact mode.
      await tester.tap(find.byKey(const ValueKey('teaching-exam-route-menu')));
      await tester.pumpAndSettle();
      final routeMenuPopup = find.byKey(
        const ValueKey('teaching-exam-route-menu-popup'),
      );
      expect(routeMenuPopup, findsOneWidget);
      _expectBorderlessAnchoredMenu(
        tester,
        routeMenuPopup,
        selectedItemFinder: find.byKey(
          const ValueKey('teaching-exam-target-teaching'),
        ),
        highContrast: false,
      );
      expect(find.text('校内直连'), findsNothing);
      expect(find.text('校园网直连'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('teaching-exam-target-vpn')));
      await tester.pumpAndSettle();
      expect(session.connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.vpn,
      ]);
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);
      expect(find.text('已就绪 · 2026-2027-2 学期'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-route-menu')),
          matching: find.text('学校 WebVPN'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-controls')),
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsNothing,
      );
      expect(session.queryCalls, [
        '2026-2027-1',
        '2026-2027-1',
        '2026-2027-1',
        '2026-2027-1',
        '2026-2027-1',
      ]);

      // Step 6: zero records + partial source unavailable -> names 提前考试, never 没有考试安排.
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pumpAndSettle();
      final unavailCard = find.byKey(
        const ValueKey('teaching-exam-unavailable-card'),
      );
      expect(unavailCard, findsOneWidget);
      expect(find.textContaining('没有考试安排'), findsNothing);
      expect(
        find.descendant(of: unavailCard, matching: find.textContaining('提前考试')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-retry-query')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-reconnect')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: unavailCard,
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsOneWidget,
      );

      // Step 7: zero records + unsupported finalExam -> names 期末考试, prominent official button.
      await tester.tap(find.byKey(const ValueKey('teaching-exam-retry-query')));
      await tester.pumpAndSettle();
      final unsupCard = find.byKey(
        const ValueKey('teaching-exam-unsupported-card'),
      );
      expect(unsupCard, findsOneWidget);
      expect(find.textContaining('没有考试安排'), findsNothing);
      expect(
        find.descendant(of: unsupCard, matching: find.textContaining('期末考试')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<AppActionButton>(
              find.byKey(const ValueKey('teaching-exam-open-official')),
            )
            .outlined,
        isFalse,
      );

      // Defensive zero records even if session status emits empty while a source failed.
      session.emit(
        status: TeachingExamStatus.empty,
        records: const [],
        sourceStatuses: const {
          TeachingExamCategory.early: TeachingExamStatus.login,
          TeachingExamCategory.finalExam: TeachingExamStatus.empty,
        },
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('没有考试安排'), findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-exam-login-card')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-login-card')),
          matching: find.textContaining('提前考试'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-login-card')),
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        ),
        findsOneWidget,
      );

      // Connection-level failure without query sourceStatuses.
      session.emit(
        status: TeachingExamStatus.unavailable,
        terms: const [],
        clearSelectedTerm: true,
        sourceStatuses: const {},
      );
      await tester.pumpAndSettle();
      expect(find.text('连接失败'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-exam-retry-query')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-reconnect')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-open-official')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final missing in [false, true]) {
    testWidgets(
      'partial results use the shared official-page lifecycle (missing details: $missing)',
      (tester) async {
        const term = '2026-2027-1';
        final session = _FakeTeachingExamSession();
        session.onConnect = (target) async => session.emit(
          status: TeachingExamStatus.ready,
          target: target,
          terms: const [term],
          selectedTerm: term,
        );
        session.onQuery = (term) async => session.emit(
          status: TeachingExamStatus.results,
          selectedTerm: term,
          records: [
            if (missing)
              const TeachingExam(
                course: '合成考试',
                time: '',
                room: '',
                campus: '',
                examiner: '',
                note: '',
                category: TeachingExamCategory.early,
              )
            else
              _sampleExams.first,
          ],
          sourceStatuses: const {
            TeachingExamCategory.early: TeachingExamStatus.results,
            TeachingExamCategory.finalExam: TeachingExamStatus.unsupported,
          },
        );
        final official = find.byKey(const ValueKey('fake-official-route'));
        await tester.pumpWidget(
          _wrapPage(
            TeachingExamPage(
              sessionFactory: () => session,
              officialPageBuilder: (_, openedSession, target) {
                expect(openedSession, same(session));
                expect(target, CampusLoginTarget.teaching);
                return const Scaffold(key: ValueKey('fake-official-route'));
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-query-button')),
        );
        await tester.pumpAndSettle();

        final record = find.byKey(
          const ValueKey('teaching-exam-card-0'),
          skipOffstage: false,
        );
        expect(record, findsOneWidget);
        final openOfficial = find.descendant(
          of: find.byKey(const ValueKey('teaching-exam-partial-failure')),
          matching: find.byKey(const ValueKey('teaching-exam-open-official')),
        );
        if (missing) {
          expect(find.text('时间未提供'), findsOneWidget);
          expect(find.text('未提供'), findsOneWidget);
          final check = find.text('去学校页面核对');
          await tester.ensureVisible(check);
          await tester.pumpAndSettle();
          await tester.tap(check);
        } else {
          await tester.ensureVisible(openOfficial);
          final open = tester.widget<AppActionButton>(openOfficial).onPressed!;
          open();
          open();
        }
        await tester.pumpAndSettle();

        expect(official, findsOneWidget);
        expect(record, findsNothing);
        expect(session.connectCalls, [CampusLoginTarget.teaching]);
        Navigator.of(tester.element(official)).pop();
        await tester.pumpAndSettle();
        expect(session.connectCalls, [
          CampusLoginTarget.teaching,
          CampusLoginTarget.teaching,
        ]);
        expect(session.queryCalls, [term]);
        expect(record, findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('partial exam login discards completion after tab deactivation', (
    tester,
  ) async {
    const term = '2026-2027-1';
    final session = _FakeTeachingExamSession();
    session.onConnect = (target) async => session.emit(
      status: TeachingExamStatus.ready,
      target: target,
      terms: const [term],
      selectedTerm: term,
    );
    session.onQuery = (term) async => session.emit(
      status: TeachingExamStatus.results,
      selectedTerm: term,
      records: [_sampleExams.first],
      sourceStatuses: const {
        TeachingExamCategory.early: TeachingExamStatus.results,
        TeachingExamCategory.finalExam: TeachingExamStatus.login,
      },
    );
    final loginResult = Completer<bool>();
    var loginCalls = 0;
    var active = true;
    late StateSetter setTabState;
    await tester.pumpWidget(
      _wrapPage(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setTabState = setState;
              return TeachingExamPage(
                embedded: true,
                active: active,
                sessionFactory: () => session,
                loginOpener: (_, {required target, required reason}) {
                  expect(target, CampusLoginTarget.teaching);
                  loginCalls++;
                  return loginResult.future;
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('teaching-exam-connect-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('teaching-exam-query-button')));
    await tester.pumpAndSettle();

    final login = find.descendant(
      of: find.byKey(const ValueKey('teaching-exam-partial-failure')),
      matching: find.byKey(const ValueKey('teaching-exam-login-button')),
    );
    final open = tester.widget<AppActionButton>(login).onPressed!;
    open();
    open();
    await tester.pumpAndSettle();
    expect(loginCalls, 1);
    expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);

    setTabState(() => active = false);
    await tester.pumpAndSettle();
    expect(session.disposed, isTrue);
    loginResult.complete(true);
    await tester.pumpAndSettle();
    expect(session.connectCalls, [CampusLoginTarget.teaching]);
    expect(session.queryCalls, [term]);
    expect(find.text('校园账号登录成功，正在准备可选学期'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'switching terms clears stale query unavailable/unsupported errors and exam source notices without auto-querying while preserving login and connect failures',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeTeachingExamSession session;
      var connectStep = 0;
      var queryStep = 0;

      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(
            sessionFactory: () {
              session = _FakeTeachingExamSession()
                ..onConnect = (target) async {
                  connectStep++;
                  if (connectStep == 1) {
                    session.emit(
                      status: TeachingExamStatus.ready,
                      target: target,
                      terms: const ['2026-2027-1', '2025-2026-2'],
                      selectedTerm: '2026-2027-1',
                    );
                  } else {
                    session.emit(
                      status: TeachingExamStatus.unavailable,
                      target: target,
                      terms: const [],
                      clearSelectedTerm: true,
                      sourceStatuses: const {},
                    );
                  }
                }
                ..onQuery = (term) async {
                  queryStep++;
                  if (queryStep == 1) {
                    session.emit(
                      status: TeachingExamStatus.unavailable,
                      selectedTerm: term,
                      records: const [],
                      sourceStatuses: const {
                        TeachingExamCategory.early:
                            TeachingExamStatus.unavailable,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.empty,
                      },
                    );
                  } else if (queryStep == 2) {
                    session.emit(
                      status: TeachingExamStatus.unsupported,
                      selectedTerm: term,
                      records: const [],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.empty,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.unsupported,
                      },
                    );
                  } else {
                    session.emit(
                      status: TeachingExamStatus.login,
                      selectedTerm: term,
                      records: const [],
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.login,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.empty,
                      },
                    );
                  }
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final controlsFinder = find.byKey(
        const ValueKey('teaching-exam-controls'),
      );
      final selectorFinder = find.byKey(
        const ValueKey('teaching-exam-term-selector'),
      );
      final menuFinder = find.byKey(const ValueKey('teaching-exam-term-menu'));
      final queryButtonFinder = find.byKey(
        const ValueKey('teaching-exam-query-button'),
      );
      final readyCardFinder = find.byKey(
        const ValueKey('teaching-exam-ready-card'),
      );
      final unavailableCardFinder = find.byKey(
        const ValueKey('teaching-exam-unavailable-card'),
      );
      final unsupportedCardFinder = find.byKey(
        const ValueKey('teaching-exam-unsupported-card'),
      );
      final loginCardFinder = find.byKey(
        const ValueKey('teaching-exam-login-card'),
      );

      Future<void> pickTerm(String term) async {
        await tester.tap(selectorFinder);
        await tester.pumpAndSettle();
        expect(menuFinder, findsOneWidget);
        await tester.tap(
          find.descendant(of: menuFinder, matching: find.text(term)),
        );
        await tester.pumpAndSettle();
      }

      // 1) Explicit query returns unavailable with exam sourceStatuses.
      await tester.tap(queryButtonFinder);
      await tester.pumpAndSettle();
      expect(unavailableCardFinder, findsOneWidget);
      expect(queryButtonFinder, findsNothing);
      expect(selectorFinder, findsOneWidget);
      expect(
        find.descendant(
          of: unavailableCardFinder,
          matching: find.textContaining('提前考试'),
        ),
        findsOneWidget,
      );
      expect(find.text('本科考试安排'), findsNothing);
      final compactTop = tester.getRect(controlsFinder).top;
      expect(session.queryCalls, ['2026-2027-1']);

      // 2) Switching to another available term clears query error & source notice with zero auto-query.
      await pickTerm('2025-2026-2');
      expect(unavailableCardFinder, findsNothing);
      expect(find.textContaining('提前考试'), findsNothing);
      expect(readyCardFinder, findsOneWidget);
      expect(find.text('已就绪 · 2025-2026-2 学期'), findsOneWidget);
      expect(find.text('本科考试安排'), findsNothing);
      expect(tester.getRect(controlsFinder).top, closeTo(compactTop, 2));
      expect(session.queryCalls, ['2026-2027-1']);

      // 3) Switching back to previously failed term without querying stays ready (no stale error resurrection).
      await pickTerm('2026-2027-1');
      expect(unavailableCardFinder, findsNothing);
      expect(find.textContaining('提前考试'), findsNothing);
      expect(readyCardFinder, findsOneWidget);
      expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);
      expect(session.queryCalls, ['2026-2027-1']);

      // 4) Explicit query on another term returns unsupported with exam sourceStatuses; switching clears it.
      await pickTerm('2025-2026-2');
      await tester.tap(queryButtonFinder);
      await tester.pumpAndSettle();
      expect(unsupportedCardFinder, findsOneWidget);
      expect(queryButtonFinder, findsNothing);
      expect(selectorFinder, findsOneWidget);
      expect(
        find.descendant(
          of: unsupportedCardFinder,
          matching: find.textContaining('期末考试'),
        ),
        findsOneWidget,
      );
      expect(session.queryCalls, ['2026-2027-1', '2025-2026-2']);

      await pickTerm('2026-2027-1');
      expect(unsupportedCardFinder, findsNothing);
      expect(find.textContaining('期末考试'), findsNothing);
      expect(readyCardFinder, findsOneWidget);
      expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);
      expect(find.text('本科考试安排'), findsNothing);
      expect(tester.getRect(controlsFinder).top, closeTo(compactTop, 2));
      expect(session.queryCalls, ['2026-2027-1', '2025-2026-2']);

      // A login requirement cannot be cleared by switching terms.
      await tester.tap(queryButtonFinder);
      await tester.pumpAndSettle();
      expect(loginCardFinder, findsOneWidget);
      final routeMenu = find.byKey(const ValueKey('teaching-exam-route-menu'));
      expect(routeMenu, findsOneWidget);
      expect(
        tester.getRect(routeMenu).bottom,
        lessThan(tester.getRect(controlsFinder).top),
      );
      expect(
        find.descendant(
          of: loginCardFinder,
          matching: find.textContaining('提前考试'),
        ),
        findsOneWidget,
      );
      expect(selectorFinder, findsNothing);
      expect(queryButtonFinder, findsNothing);
      expect(menuFinder, findsNothing);
      expect(loginCardFinder, findsOneWidget);

      // 6) Connection-level failure stays preserved and cannot be cleared by term switching.
      await tester.tap(routeMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('teaching-exam-target-vpn')));
      await tester.pumpAndSettle();
      expect(unavailableCardFinder, findsOneWidget);
      expect(find.text('连接失败'), findsOneWidget);
      expect(selectorFinder, findsNothing);
      expect(queryButtonFinder, findsNothing);
      expect(menuFinder, findsNothing);
      expect(find.text('连接失败'), findsOneWidget);
      expect(find.text('本科考试安排'), findsNothing);
      expect(session.queryCalls, ['2026-2027-1', '2025-2026-2', '2026-2027-1']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final target in [CampusLoginTarget.teaching, CampusLoginTarget.vpn]) {
    testWidgets(
      'campus login reuses openCampusLogin without saved credential recovery and does not auto query: ${target.name}',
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

        late _FakeTeachingExamSession session;
        var loginCount = 0;

        await tester.pumpWidget(
          _wrapPage(
            TeachingExamPage(
              sessionFactory: () {
                session = _FakeTeachingExamSession(target: target)
                  ..onConnect = (requested) async {
                    if (loginCount == 0) {
                      session.emit(
                        status: TeachingExamStatus.login,
                        target: requested,
                      );
                    } else {
                      session.emit(
                        status: TeachingExamStatus.ready,
                        target: requested,
                        terms: const ['2026-2027-1'],
                        selectedTerm: '2026-2027-1',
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
          find.byKey(const ValueKey('teaching-exam-login-card')),
          findsOneWidget,
        );
        expect(session.connectCalls, [target]);
        expect(
          tester
              .widget<AppActionButton>(
                find.byKey(const ValueKey('teaching-exam-login-button')),
              )
              .expand,
          isTrue,
        );
        await tester.tap(find.byType(AppInfoDisclosure));
        await tester.pumpAndSettle();
        expect(find.text('登录说明'), findsOneWidget);
        expect(
          find.textContaining('登录返回后仅重新准备可选学期，不会自动发起考试查询'),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(session.queryCalls, isEmpty);
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-login-button')),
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
        expect(find.text('已取消登录，未发起考试查询'), findsOneWidget);
        expect(session.connectCalls, [target]);
        expect(session.queryCalls, isEmpty);

        loginCount++;
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-login-button')),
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
        expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'official teaching page ignores a load finishing during system back',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      final previous =
          InAppWebViewPlatform.instance ?? CampusLoginTestPlatform();
      final platform = CampusLoginTestPlatform();
      InAppWebViewPlatform.instance = platform;
      addTearDown(() => InAppWebViewPlatform.instance = previous);
      final session = TeachingExamSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(_wrapPage(const Scaffold()));
      final route = MaterialPageRoute<void>(
        builder: (_) => TeachingExamOfficialPage(
          session: session,
          target: CampusLoginTarget.teaching,
        ),
      );
      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator)).push(route),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final view = platform.views.single;
      final url = WebUri(session.officialEntry);
      expect(find.byType(InAppWebView), findsNothing);
      view.params.onLoadStop!(view.web, url);
      await tester.pump();
      expect(find.byType(InAppWebView), findsOneWidget);
      view.params.onLoadStart!(view.web, url);
      await tester.pump();
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump();
      view.params.onLoadStop!(view.web, url);
      await tester.pump(const Duration(milliseconds: 16));
      expect(route.animation!.status, AnimationStatus.reverse);
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(find.byType(InAppWebView, skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView, skipOffstage: false), findsNothing);
    },
  );

  testWidgets(
    'official page fallback enforces origin, blocks windows/permissions/TLS errors and reconnects on return',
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
      const queryUrl =
          'https://webvpn.bucm.edu.cn$vpnPrefix/jsxsd/xsks/xsksap_query';
      late _FakeTeachingExamSession session;

      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(
            sessionFactory: () {
              session = _FakeTeachingExamSession(target: CampusLoginTarget.vpn)
                ..onConnect = (target) async {
                  session.emit(
                    status: TeachingExamStatus.ready,
                    target: target,
                    terms: const ['2026-2027-1'],
                    selectedTerm: '2026-2027-1',
                    officialEntry: queryUrl,
                    vpnPrefix: vpnPrefix,
                  );
                }
                ..onQuery = (term) async {
                  session.emit(
                    status: TeachingExamStatus.results,
                    selectedTerm: term,
                    records: [_sampleExams.last],
                    sourceStatuses: const {
                      TeachingExamCategory.early: TeachingExamStatus.empty,
                      TeachingExamCategory.finalExam:
                          TeachingExamStatus.results,
                    },
                  );
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-card-0')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-open-official')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TeachingExamOfficialPage), findsOneWidget);
      final view = platform.views.single;
      expect(view.params.initialUrlRequest?.url.toString(), queryUrl);
      final settings = view.params.initialSettings!;
      expect(settings.javaScriptCanOpenWindowsAutomatically, isFalse);
      expect(settings.allowFileAccess, isFalse);
      expect(settings.allowContentAccess, isFalse);
      expect(settings.allowFileAccessFromFileURLs, isFalse);
      expect(settings.allowUniversalAccessFromFileURLs, isFalse);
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
            request: URLRequest(url: WebUri(queryUrl)),
            isForMainFrame: true,
            windowId: 1,
          ),
        ),
        isFalse,
      );
      final perm = await view.params.onPermissionRequest!(
        view.web,
        PermissionRequest(
          origin: WebUri(queryUrl),
          resources: [PermissionResourceType.CAMERA],
        ),
      );
      expect(perm?.action, PermissionResponseAction.DENY);

      expect(await view.navigate(queryUrl), NavigationActionPolicy.ALLOW);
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
        find.byKey(const ValueKey('teaching-exam-official-reload')),
      );
      await tester.pump();
      platform.views.last.failLoad(queryUrl);
      await tester.pumpAndSettle();
      expect(find.text('学校页面加载失败，请检查网络连接或返回查询页切换线路。'), findsOneWidget);

      await tester.tap(find.text('返回查询').first);
      await tester.pumpAndSettle();
      expect(find.byType(TeachingExamOfficialPage), findsNothing);
      expect(session.connectCalls, [
        CampusLoginTarget.vpn,
        CampusLoginTarget.vpn,
      ]);
      expect(session.queryCalls, ['2026-2027-1']);
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);
      expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);

      final untrustedSession = _FakeTeachingExamSession(
        target: CampusLoginTarget.teaching,
        officialEntry: 'https://evil.example/untrusted',
      );
      addTearDown(untrustedSession.dispose);
      await tester.pumpWidget(
        _wrapPage(
          TeachingExamOfficialPage(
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
        );
        late _FakeTeachingExamSession session;
        final gate = Completer<void>();
        final queryGate = Completer<void>();

        await tester.pumpWidget(
          _wrapPage(
            TeachingExamPage(
              sessionFactory: () {
                session = _FakeTeachingExamSession()
                  ..onConnect = (_) async {
                    await gate.future;
                  }
                  ..onQuery = (term) async {
                    await queryGate.future;
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      sourceStatuses: const {
                        TeachingExamCategory.early: TeachingExamStatus.results,
                        TeachingExamCategory.finalExam:
                            TeachingExamStatus.unavailable,
                      },
                      records: const [
                        TeachingExam(
                          course: '合成中医内科学长课程名称自动换行检查',
                          time: '2099-01-18 第17周 周一 08:30-10:30（闭卷）',
                          campus: '良乡校区',
                          room: '东院教学楼报告厅',
                          examiner: '示例主考甲',
                          note: '请携带有效证件按学校公布时间入场',
                          category: TeachingExamCategory.early,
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
          status: TeachingExamStatus.ready,
          terms: const ['2026-2027-1', '2025-2026-2'],
          selectedTerm: '2026-2027-1',
        );
        gate.complete();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('teaching-exam-term-selector')),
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
          ValueKey('teaching-exam-route-menu'),
          ValueKey('teaching-exam-term-selector'),
          ValueKey('teaching-exam-query-button'),
          ValueKey('teaching-exam-open-official'),
        ]) {
          final target = find.byKey(key);
          if (key != const ValueKey('teaching-exam-route-menu')) {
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
          find.byKey(const ValueKey('teaching-exam-term-selector')),
          -120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final routeTrigger = find.byKey(
          const ValueKey('teaching-exam-route-menu'),
        );
        final routeDecoration =
            tester
                    .widget<Ink>(
                      find.descendant(
                        of: routeTrigger,
                        matching: find.byType(Ink),
                      ),
                    )
                    .decoration!
                as ShapeDecoration;
        expect(
          (routeDecoration.shape as RoundedRectangleBorder).side,
          isNot(BorderSide.none),
        );
        final termTrigger = find.byKey(
          const ValueKey('teaching-exam-term-selector'),
        );
        final termMaterial = tester
            .element(termTrigger)
            .findAncestorWidgetOfExactType<Material>()!;
        expect(
          (termMaterial.shape as RoundedRectangleBorder).side,
          isNot(BorderSide.none),
        );

        await tester.tap(routeTrigger);
        await tester.pumpAndSettle();
        final routeMenuPopup = find.byKey(
          const ValueKey('teaching-exam-route-menu-popup'),
        );
        expect(routeMenuPopup, findsOneWidget);
        final routeMenuRect = tester.getRect(routeMenuPopup);
        expect(routeMenuRect.left, greaterThanOrEqualTo(0));
        expect(routeMenuRect.right, lessThanOrEqualTo(320));
        expect(routeMenuRect.top, greaterThanOrEqualTo(0));
        expect(routeMenuRect.bottom, lessThanOrEqualTo(720));
        _expectBorderlessAnchoredMenu(
          tester,
          routeMenuPopup,
          selectedItemFinder: find.byKey(
            const ValueKey('teaching-exam-target-teaching'),
          ),
          highContrast: scenario.hc,
        );
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-target-teaching')),
        );
        await tester.pumpAndSettle();
        expect(routeMenuPopup, findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-term-selector')),
        );
        await tester.pumpAndSettle();
        final menu = find.byKey(const ValueKey('teaching-exam-term-menu'));
        expect(menu, findsOneWidget);
        final menuRect = tester.getRect(menu);
        expect(menuRect.left, greaterThanOrEqualTo(0));
        expect(menuRect.right, lessThanOrEqualTo(320));
        expect(menuRect.top, greaterThanOrEqualTo(0));
        expect(menuRect.bottom, lessThanOrEqualTo(720));
        _expectBorderlessAnchoredMenu(
          tester,
          menu,
          selectedItemFinder: find.descendant(
            of: menu,
            matching: find.text('2026-2027-1'),
          ),
          highContrast: scenario.hc,
        );
        await tester.tap(find.text('2025-2026-2').last);
        await tester.pumpAndSettle();

        final queryButton = find.byKey(
          const ValueKey('teaching-exam-query-button'),
        );
        await tester.scrollUntilVisible(
          queryButton,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(queryButton);
        await tester.pump();
        final skeleton = find.byKey(const ValueKey('teaching-exam-skeleton-0'));
        expect(skeleton, findsOneWidget);
        expect(
          find.descendant(of: skeleton, matching: find.byType(ShaderMask)),
          scenario.reduced ? findsNothing : findsWidgets,
        );
        queryGate.complete();
        await tester.pumpAndSettle();
        expect(find.byType(AppSkeletonScope), findsNothing);

        final card = find.byKey(const ValueKey('teaching-exam-card-0'));
        await tester.scrollUntilVisible(
          card,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('teaching-exam-partial-failure')),
          findsOneWidget,
        );
        expect(find.text('提前考试'), findsOneWidget);
        expect(find.text('合成中医内科学长课程名称自动换行检查'), findsOneWidget);
        expect(find.text('2099-01-18 第17周 周一 08:30-10:30（闭卷）'), findsOneWidget);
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
    ScheduleData schedule = const ScheduleData(),
  }) => ProviderScope(
    overrides: [
      ambientMotionEnabledProvider.overrideWithValue(false),
      repositoryProvider.overrideWithValue(MemoryRepository(schedule)),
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
    'pinned exam tab keeps zero auto network/query/auth across restore, pin, pass-through, swipe and selection and supports manual connect/query/route switch',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var factoryCalls = 0;
      var loginCalls = 0;
      final sessions = <_FakeTeachingExamSession>[];
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.none,
        ),
      );

      await tester.pumpWidget(
        wrapPinnedShell(
          AppShell(
            teachingExamSessionFactory: () {
              factoryCalls++;
              final session = _FakeTeachingExamSession()
                ..onConnect = (_) async {}
                ..onQuery = (_) async {};
              sessions.add(session);
              return session;
            },
            teachingLoginOpener:
                (context, {required target, required reason}) async {
                  loginCalls++;
                  return false;
                },
          ),
          appearanceRepo: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('settings-teaching-exam'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pump();
      final standalone = sessions.single;
      standalone.emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpAndSettle();
      final connectsBeforePin = List.of(standalone.connectCalls);
      await tester.tap(find.byKey(const ValueKey('dock-pin-exam')));
      await tester.pumpAndSettle();
      expect(standalone.connectCalls, connectsBeforePin);
      expect(standalone.queryCalls, isEmpty);
      expect(loginCalls, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      sessions.clear();
      factoryCalls = 0;

      expect(appearanceRepo.value.pinnedDockFeature, PinnedDockFeature.exam);
      expect(find.byKey(const ValueKey('dock-tab-exam')), findsOneWidget);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-3')))
            .properties
            .selected,
        isTrue,
      );
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // animateToPage pass-through (tab-3 -> tab-0 -> tab-3) and rapid interruption never activate exam.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump(const Duration(milliseconds: 25));
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // Swiping through to schedule then partial drag into slot 2 and cancel keeps 0 calls.
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(-310, 0),
        900,
      );
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(const Offset(320, 600));
      await drag.moveBy(const Offset(-220, 0));
      await tester.pump();
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // Selecting 考试 tab shows idle state without connecting or querying.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-idle-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-route-menu')),
        findsOneWidget,
      );
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // Restoring preference with exam pinned starts on 今日 with 0 calls.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        wrapPinnedShell(
          AppShell(
            teachingExamSessionFactory: () {
              factoryCalls++;
              final session = _FakeTeachingExamSession()
                ..onConnect = (_) async {}
                ..onQuery = (_) async {};
              sessions.add(session);
              return session;
            },
            teachingLoginOpener:
                (context, {required target, required reason}) async {
                  loginCalls++;
                  return false;
                },
          ),
          appearanceRepo: MemoryAppearanceRepository(
            const AppearanceSettings(pinnedDockFeature: PinnedDockFeature.exam),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(factoryCalls, 0);
      expect(loginCalls, 0);

      // Explicit user connect -> ready (0 auto-query) -> explicit query -> results.
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      expect(factoryCalls, 1);
      final session = sessions.single;
      expect(session.connectCalls, [CampusLoginTarget.teaching]);
      expect(session.queryCalls, isEmpty);

      session.emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1', '2025-2026-2'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpAndSettle();
      expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);
      expect(session.queryCalls, isEmpty);

      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pump();
      expect(session.queryCalls, ['2026-2027-1']);
      session.emit(
        status: TeachingExamStatus.results,
        selectedTerm: '2026-2027-1',
        records: _sampleExams,
        sourceStatuses: const {
          TeachingExamCategory.early: TeachingExamStatus.results,
          TeachingExamCategory.finalExam: TeachingExamStatus.results,
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('合成中医基础理论（提前）'), findsOneWidget);

      // Top-bar route menu switches to WebVPN and clears old results without auto-query.
      await tester.tap(find.byKey(const ValueKey('teaching-exam-route-menu')));
      await tester.pumpAndSettle();
      final routePopup = find.byKey(
        const ValueKey('teaching-exam-route-menu-popup'),
      );
      _expectBorderlessAnchoredMenu(
        tester,
        routePopup,
        selectedItemFinder: find.byKey(
          const ValueKey('teaching-exam-target-teaching'),
        ),
        highContrast: false,
      );
      await tester.tap(find.byKey(const ValueKey('teaching-exam-target-vpn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(session.connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.vpn,
      ]);
      expect(session.queryCalls, ['2026-2027-1']);
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);

      // Standalone entry from 更多 remains available while exam is pinned.
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      final standaloneExam = find.byKey(
        const ValueKey('settings-teaching-exam'),
      );
      await tester.ensureVisible(standaloneExam);
      await tester.pumpAndSettle();
      await tester.tap(standaloneExam);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(TeachingExamPage), findsOneWidget);
      expect(factoryCalls, 2);
      expect(sessions[1].connectCalls, [CampusLoginTarget.teaching]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sessions[1].disposed, isTrue);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'pinned exam tab invalidates session, in-flight query and pending auth on leave, replace and remove and handles lifecycle/demo',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var factoryCalls = 0;
      var loginCalls = 0;
      Completer<void>? queryGate;
      Completer<bool>? loginGate;
      final sessions = <_FakeTeachingExamSession>[];
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(pinnedDockFeature: PinnedDockFeature.exam),
      );

      await tester.pumpWidget(
        wrapPinnedShell(
          AppShell(
            teachingExamSessionFactory: () {
              factoryCalls++;
              final session = _FakeTeachingExamSession()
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

      // 1. Leave tab during in-flight query -> immediate disposal & stale completion ignored.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      sessions[0].emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpAndSettle();
      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pump();
      expect(find.byType(AppSkeletonScope), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(sessions[0].disposed, isTrue);
      expect(find.byType(AppSkeletonScope, skipOffstage: false), findsNothing);

      sessions[0].emit(
        status: TeachingExamStatus.results,
        selectedTerm: '2026-2027-1',
        records: _sampleExams,
      );
      queryGate.complete();
      queryGate = null;
      await tester.pumpAndSettle();

      // Re-entering exam tab shows clean idle state and zero auto-connect.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(factoryCalls, 1);
      expect(
        find.byKey(const ValueKey('teaching-exam-idle-card')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);

      // 2. Leave tab while auth opener is pending -> late true return discarded.
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      sessions[1].emit(status: TeachingExamStatus.login);
      await tester.pumpAndSettle();
      loginGate = Completer<bool>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-login-button')),
      );
      await tester.pump();
      expect(loginCalls, 1);

      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(sessions[1].disposed, isTrue);
      loginGate.complete(true);
      loginGate = null;
      await tester.pumpAndSettle();
      expect(factoryCalls, 2);

      // 3. Same-length replace exam -> grade while exam is active disposes session & drops late completion.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      sessions[2].emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpAndSettle();
      queryGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-query-button')),
      );
      await tester.pump();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change(
            (v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.grade),
          );
      await tester.pumpAndSettle();
      expect(sessions[2].disposed, isTrue);
      expect(find.byKey(const ValueKey('dock-tab-grade')), findsOneWidget);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-3')))
            .properties
            .selected,
        isTrue,
      );
      queryGate.complete();
      queryGate = null;
      await tester.pumpAndSettle();

      // 4. Re-pin exam, enter tab, trigger lifecycle resume and demo toggle, then remove to 3 slots.
      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.exam));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(factoryCalls, 3);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(factoryCalls, 3);

      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-connect-button')),
      );
      await tester.pump();
      sessions[3].emit(status: TeachingExamStatus.login);
      await tester.pumpAndSettle();
      loginGate = Completer<bool>();
      await tester.tap(
        find.byKey(const ValueKey('teaching-exam-login-button')),
      );
      await tester.pump();

      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.none));
      await tester.pumpAndSettle();
      expect(sessions[3].disposed, isTrue);
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      loginGate.complete(true);
      loginGate = null;
      await tester.pumpAndSettle();
      expect(factoryCalls, 4);

      // 5. Demo mode inside pinned exam blocks connection; exiting demo returns to idle (0 calls).
      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.exam));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-demo-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('teaching-exam-route-menu')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('teaching-exam-exit-demo')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-idle-card')),
        findsOneWidget,
      );
      expect(factoryCalls, 4);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    (name: 'light-1.5x', dark: false, scale: 1.5, hc: false, reduce: false),
    (
      name: 'dark-2.0x-hc-reduced',
      dark: true,
      scale: 2.0,
      hc: true,
      reduce: true,
    ),
  ]) {
    testWidgets(
      'pinned exam tab narrow 320dp layout and 48dp targets: ${scenario.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = _FakeTeachingExamSession()
          ..onConnect = (_) async {}
          ..onQuery = (_) async {};
        final repo = MemoryAppearanceRepository(
          AppearanceSettings(
            blur: !scenario.hc,
            glass: !scenario.hc,
            pinnedDockFeature: PinnedDockFeature.exam,
          ),
        );

        await tester.pumpWidget(
          wrapPinnedShell(
            AppShell(teachingExamSessionFactory: () => session),
            appearanceRepo: repo,
            dark: scenario.dark,
            scale: scenario.scale,
            highContrast: scenario.hc,
            reduceMotion: scenario.reduce,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getSize(find.byKey(const ValueKey('tab-2'))).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('tab-2'))).width,
          greaterThanOrEqualTo(48),
        );

        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        final routeMenu = find.byKey(
          const ValueKey('teaching-exam-route-menu'),
        );
        final pin = find.byKey(const ValueKey('dock-pin-exam'));
        expect(tester.getSize(routeMenu).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(pin).height, greaterThanOrEqualTo(48));
        expect(
          tester.getRect(pin).left - tester.getRect(routeMenu).right,
          greaterThanOrEqualTo(8),
        );
        final visual = find.descendant(
          of: routeMenu,
          matching: find.byType(Ink),
        );
        final decoration =
            tester.widget<Ink>(visual).decoration! as ShapeDecoration;
        final shape = decoration.shape as RoundedRectangleBorder;
        expect(shape.side.color.a, scenario.hc ? 1.0 : lessThan(.5));
        expect(decoration.color!.a, scenario.hc ? 1.0 : lessThan(.1));
        final hitRect = tester.getRect(routeMenu);
        final visualRect = tester.getRect(visual);
        expect(hitRect.width, greaterThanOrEqualTo(48));
        expect(visualRect.height, 32);
        expect(visualRect.center, hitRect.center);

        await tester.tapAt(Offset(hitRect.center.dx, hitRect.top + 2));
        await tester.pumpAndSettle();
        final popup = find.byKey(
          const ValueKey('teaching-exam-route-menu-popup'),
        );
        expect(
          tester.getRect(popup).top,
          closeTo(visualRect.bottom + AppSpace.sm, 1),
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        final connectBtn = find.byKey(
          const ValueKey('teaching-exam-connect-button'),
        );
        await tester.ensureVisible(connectBtn);
        await tester.pumpAndSettle();
        expect(tester.getSize(connectBtn).height, greaterThanOrEqualTo(48));

        await tester.tap(connectBtn);
        await tester.pump();
        session.emit(
          status: TeachingExamStatus.ready,
          terms: const ['2026-2027-1'],
          selectedTerm: '2026-2027-1',
        );
        await tester.pumpAndSettle();
        final queryBtn = find.byKey(
          const ValueKey('teaching-exam-query-button'),
        );
        await tester.ensureVisible(queryBtn);
        await tester.pumpAndSettle();
        await tester.tap(queryBtn);
        await tester.pump();
        session.emit(
          status: TeachingExamStatus.results,
          selectedTerm: '2026-2027-1',
          records: [_sampleExams.first],
        );
        await tester.pumpAndSettle();
        expect(find.text('合成中医基础理论（提前）'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
