import 'dart:async';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/teaching_exam.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/teaching_exam_session.dart';
import 'package:campus_schedule/ui/app_controls.dart';
import 'package:campus_schedule/ui/app_icon_controls.dart';
import 'package:campus_schedule/ui/app_shell.dart';
import 'package:campus_schedule/ui/app_theme.dart';
import 'package:campus_schedule/ui/campus_login_page.dart';
import 'package:campus_schedule/ui/course_surface.dart';
import 'package:campus_schedule/ui/quiet_backdrop.dart';
import 'package:campus_schedule/ui/school_loading_view.dart';
import 'package:campus_schedule/ui/teaching_exam_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'schedule_test.dart' show MemoryRepository;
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
    String? officialEntry,
  }) : _currentStatus = status,
       _currentTarget = target,
       _currentTerms = terms,
       _currentSelectedTerm = selectedTerm,
       _currentRecords = records,
       _currentOfficialEntry = officialEntry;

  TeachingExamStatus _currentStatus;
  CampusLoginTarget _currentTarget;
  List<String> _currentTerms;
  String? _currentSelectedTerm;
  List<TeachingExam> _currentRecords;
  String? _currentOfficialEntry;
  String _vpnPrefix = '';

  final List<CampusLoginTarget> connectCalls = <CampusLoginTarget>[];
  final List<String> queryCalls = <String>[];
  int cancelCalls = 0;
  bool disposed = false;

  Future<void> Function(CampusLoginTarget target)? onConnect;
  Future<void> Function(String term)? onQuery;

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
  String get officialEntry => _currentOfficialEntry ?? _currentTarget.entry;

  void emit({
    TeachingExamStatus? status,
    CampusLoginTarget? target,
    List<String>? terms,
    String? selectedTerm,
    bool clearSelectedTerm = false,
    List<TeachingExam>? records,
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
  Future<void> connect(CampusLoginTarget target) async {
    if (disposed) return;
    connectCalls.add(target);
    _currentTarget = target;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingExamStatus.loading;
    notifyListeners();
    if (onConnect != null) {
      await onConnect!(target);
    }
  }

  @override
  Future<void> query(String term) async {
    if (disposed) return;
    queryCalls.add(term);
    _currentSelectedTerm = term;
    _currentRecords = const [];
    _currentStatus = TeachingExamStatus.loading;
    notifyListeners();
    if (onQuery != null) {
      await onQuery!(term);
    }
  }

  @override
  void cancel() {
    if (disposed) return;
    cancelCalls++;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
    _currentOfficialEntry = null;
    _vpnPrefix = '';
    _currentStatus = TeachingExamStatus.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    disposed = true;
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
    theme: appTheme(dark ? Brightness.dark : Brightness.light, settings: settings),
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
    course: '合成中医基础理论',
    time: '2099-01-12 第16周 周一 09:00-11:00（学校原文）',
    campus: '良乡校区',
    room: '教学楼A201',
    examiner: '示例主考',
    note: '闭卷笔试',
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

void main() {
  testWidgets(
    'settings entry reaches exam page, prepares terms with zero auto query, disposes on pop and blocks demo mode',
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

      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();

      final entry = find.byKey(const ValueKey('settings-teaching-exam'));
      expect(entry, findsOneWidget);
      expect(tester.widget<AppArrowPreference>(entry).enabled, isTrue);

      await tester.tap(entry);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(TeachingExamPage), findsOneWidget);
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

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TeachingExamPage), findsNothing);
      expect(session.disposed, isTrue);

      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('先体验合成示例'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();

      expect(tester.widget<AppArrowPreference>(entry).enabled, isFalse);
      expect(find.text('退出示例后可查询本人期末考试安排'), findsOneWidget);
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
      expect(find.byKey(const ValueKey('teaching-exam-demo-card')), findsOneWidget);
      expect(find.text('合成示例模式'), findsOneWidget);
      expect(demoFactoryCalls, 0);
      await tester.tap(find.byKey(const ValueKey('teaching-exam-exit-demo')));
      await tester.pump();
      expect(exitedDemo, 1);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'idle guide, cancel during loading and explicit query with busy guard, raw time and term switching',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Completer<void>? connectGate;
      Completer<void>? queryGate;
      late _FakeTeachingExamSession session;

      await tester.pumpWidget(
        _wrapPage(
          TeachingExamPage(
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
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('teaching-exam-idle-card')), findsOneWidget);
      expect(find.text('准备期末考试查询'), findsOneWidget);
      expect(session.connectCalls, isEmpty);
      expect(session.queryCalls, isEmpty);

      connectGate = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('teaching-exam-connect-button')));
      await tester.pump();
      expect(find.byKey(const ValueKey('teaching-exam-loading-card')), findsOneWidget);
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
      expect(find.byKey(const ValueKey('teaching-exam-open-official')), findsOneWidget);
      expect(find.byKey(const ValueKey('teaching-exam-cancel')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-cancel')));
      await tester.pump();
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(session.cancelCalls, 1);
      expect(find.byKey(const ValueKey('teaching-exam-idle-card')), findsOneWidget);

      connectGate = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('teaching-exam-connect-button')));
      await tester.pump();
      session.emit(
        status: TeachingExamStatus.ready,
        terms: const ['2026-2027-1', '2025-2026-2'],
        selectedTerm: '2026-2027-1',
      );
      connectGate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('teaching-exam-ready-card')), findsOneWidget);
      expect(session.queryCalls, isEmpty);

      queryGate = Completer<void>();
      final queryButton = find.byKey(const ValueKey('teaching-exam-query-button'));
      await tester.tap(queryButton);
      await tester.pump();

      expect(session.queryCalls, ['2026-2027-1']);
      expect(find.text('正在查询 2026-2027-1 期末考试'), findsOneWidget);
      expect(tester.widget<AppActionButton>(queryButton).onPressed, isNull);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('teaching-exam-target-vpn')),
            )
            .onSelected,
        isNull,
      );

      await tester.tap(queryButton, warnIfMissed: false);
      await tester.tap(find.byKey(const ValueKey('teaching-exam-term-selector')));
      await tester.pump();
      expect(find.text('选择学年学期'), findsNothing);
      expect(session.queryCalls, ['2026-2027-1']);

      session.emit(
        status: TeachingExamStatus.results,
        selectedTerm: '2026-2027-1',
        records: _sampleExams,
      );
      queryGate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('teaching-exam-card-1')), findsOneWidget);
      expect(find.text('2026-2027-1 期末考试'), findsOneWidget);
      expect(find.text('共 2 条安排'), findsOneWidget);
      expect(find.text('合成中医基础理论'), findsOneWidget);
      expect(find.text('2099-01-12 第16周 周一 09:00-11:00（学校原文）'), findsOneWidget);
      expect(find.text('良乡校区'), findsOneWidget);
      expect(find.text('教学楼A201'), findsOneWidget);
      expect(find.text('示例主考'), findsOneWidget);
      expect(find.text('闭卷笔试'), findsOneWidget);
      expect(find.text('合成中药学'), findsOneWidget);
      expect(find.text('2099-01-14 下午场'), findsOneWidget);
      expect(find.text('校区'), findsOneWidget);
      expect(find.text('考场'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-term-selector')));
      await tester.pumpAndSettle();
      expect(find.text('选择学年学期'), findsOneWidget);
      await tester.tap(find.text('2025-2026-2').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);
      expect(find.text('合成中医基础理论'), findsNothing);
      expect(find.text('已就绪 · 2025-2026-2 学期'), findsOneWidget);
      expect(session.queryCalls, ['2026-2027-1']);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-term-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2026-2027-1').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);
      expect(find.text('已就绪 · 2026-2027-1 学期'), findsOneWidget);
      expect(session.queryCalls, ['2026-2027-1']);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'empty state avoids unpublished wording, target switch clears old results and failures distinguish causes',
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
                    );
                  } else if (queryStep == 2) {
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      records: [_sampleExams.first],
                    );
                  } else if (queryStep == 3) {
                    session.emit(
                      status: TeachingExamStatus.unavailable,
                      selectedTerm: term,
                      records: const [],
                    );
                  } else {
                    session.emit(
                      status: TeachingExamStatus.unsupported,
                      selectedTerm: term,
                      records: const [],
                    );
                  }
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('teaching-exam-query-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('teaching-exam-empty-card')), findsOneWidget);
      expect(find.text('未查询到期末考试安排'), findsOneWidget);
      expect(find.textContaining('未发布'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-requery-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-target-vpn')));
      await tester.pumpAndSettle();
      expect(
        session.connectCalls,
        [CampusLoginTarget.teaching, CampusLoginTarget.vpn],
      );
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsNothing);
      expect(find.text('已就绪 · 2026-2027-2 学期'), findsOneWidget);
      expect(session.queryCalls, ['2026-2027-1', '2026-2027-1']);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-query-button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-unavailable-card')),
        findsOneWidget,
      );
      expect(find.text('暂时无法连接学校服务'), findsOneWidget);
      expect(find.byKey(const ValueKey('teaching-exam-retry-query')), findsOneWidget);
      expect(find.byKey(const ValueKey('teaching-exam-reconnect')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-retry-query')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-unsupported-card')),
        findsOneWidget,
      );
      expect(find.text('暂时无法读取该学校页面'), findsOneWidget);
      expect(
        tester
            .widget<AppActionButton>(
              find.byKey(const ValueKey('teaching-exam-open-official')),
            )
            .outlined,
        isFalse,
      );

      session.emit(
        status: TeachingExamStatus.unavailable,
        terms: const [],
        clearSelectedTerm: true,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('teaching-exam-retry-query')), findsNothing);
      expect(find.byKey(const ValueKey('teaching-exam-reconnect')), findsOneWidget);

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

        expect(find.byKey(const ValueKey('teaching-exam-login-card')), findsOneWidget);
        expect(session.connectCalls, [target]);

        await tester.tap(find.byKey(const ValueKey('teaching-exam-login-button')));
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
        await tester.tap(find.byKey(const ValueKey('teaching-exam-login-button')));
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
                    records: [_sampleExams.first],
                  );
                };
              return session;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('teaching-exam-query-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('teaching-exam-card-0')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('teaching-exam-open-official')));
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
      expect(settings.mixedContentMode, MixedContentMode.MIXED_CONTENT_NEVER_ALLOW);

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

      await tester.tap(find.byKey(const ValueKey('teaching-exam-official-reload')));
      await tester.pump();
      platform.views.last.failLoad(queryUrl);
      await tester.pumpAndSettle();
      expect(find.text('学校页面加载失败，请检查网络连接或返回查询页切换线路。'), findsOneWidget);

      await tester.tap(find.text('返回查询').first);
      await tester.pumpAndSettle();
      expect(find.byType(TeachingExamOfficialPage), findsNothing);
      expect(session.connectCalls, [CampusLoginTarget.vpn, CampusLoginTarget.vpn]);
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
          contrast: scenario.hc ? 1 : 0,
        );
        late _FakeTeachingExamSession session;
        final gate = Completer<void>();

        await tester.pumpWidget(
          _wrapPage(
            TeachingExamPage(
              sessionFactory: () {
                session = _FakeTeachingExamSession()
                  ..onConnect = (_) async {
                    await gate.future;
                  }
                  ..onQuery = (term) async {
                    session.emit(
                      status: TeachingExamStatus.results,
                      selectedTerm: term,
                      records: const [
                        TeachingExam(
                          course: '合成中医内科学长课程名称自动换行检查',
                          time: '2099-01-18 第17周 周一 08:30-10:30（闭卷）',
                          campus: '良乡校区',
                          room: '东院教学楼报告厅',
                          examiner: '示例主考甲',
                          note: '请携带有效证件按学校公布时间入场',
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
        final topBar = tester.widget<MiuixTopAppBar>(
          find.byType(MiuixTopAppBar),
        );
        expect(topBar.blurred, expectedTranslucent);

        final surface = find.byType(CourseSurface).first;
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
                as BoxDecoration;
        expect(box.gradient != null, expectedTranslucent);
        expect(box.color != null, !expectedTranslucent);

        for (final key in const [
          ValueKey('teaching-exam-term-selector'),
          ValueKey('teaching-exam-query-button'),
          ValueKey('teaching-exam-open-official'),
        ]) {
          final target = find.byKey(key);
          await tester.scrollUntilVisible(
            target,
            100,
            scrollable: find.byType(Scrollable).first,
          );
          final size = tester.getSize(target);
          expect(size.height, greaterThanOrEqualTo(48));
        }

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('teaching-exam-term-selector')),
          -120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('teaching-exam-term-selector')));
        await tester.pumpAndSettle();
        expect(find.text('选择学年学期'), findsOneWidget);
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
        await tester.pumpAndSettle();

        final card = find.byKey(const ValueKey('teaching-exam-card-0'));
        await tester.scrollUntilVisible(
          card,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('合成中医内科学长课程名称自动换行检查'), findsOneWidget);
        expect(find.text('2099-01-18 第17周 周一 08:30-10:30（闭卷）'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
