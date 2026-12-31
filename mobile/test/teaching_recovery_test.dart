import 'dart:async';

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/domain/teaching_exam.dart';
import 'package:campus_schedule/domain/teaching_fitness_result.dart';
import 'package:campus_schedule/domain/teaching_grade.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/platform/teaching_exam_session.dart';
import 'package:campus_schedule/platform/teaching_fitness_session.dart';
import 'package:campus_schedule/platform/teaching_grade_session.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/schedule/import_page.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/teaching/teaching_exam_page.dart';
import 'package:campus_schedule/ui/teaching/teaching_fitness_page.dart';
import 'package:campus_schedule/ui/teaching/teaching_grade_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/campus_login_webview.dart';
import 'support/memory_appearance.dart';
import 'support/memory_schedule_repository.dart';

const _teachingCas = SchoolEndpoints.teachingCasLogin;
const _teachingReturn = 'https://jw.bucm.edu.cn/?ticket=ST-synthetic-p2';
const _syntheticAccount = 'synthetic-student';
const _syntheticPassword = 'synthetic-password';
const _syntheticSmsCode = '123456';
const _syntheticMaskedPhone = '138****0000';

class _FakeTeachingSessionBase<T> extends ChangeNotifier {
  _FakeTeachingSessionBase({
    CampusLoginTarget target = CampusLoginTarget.teaching,
  }) : _currentTarget = target {
    _stopSessionListener = schoolSessionEpoch.listen(_onSchoolSessionChanged);
  }

  late final VoidCallback _stopSessionListener;
  TeachingQueryStatus _currentStatus = TeachingQueryStatus.idle;
  CampusLoginTarget _currentTarget;
  List<String> _currentTerms = const [];
  String? _currentSelectedTerm;
  List<T> _currentRecords = const [];
  Object? requestId;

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
    _currentStatus = TeachingQueryStatus.idle;
    notifyListeners();
  }

  TeachingQueryStatus get status => _currentStatus;
  CampusLoginTarget get target => _currentTarget;
  List<String> get terms => _currentTerms;
  String? get selectedTerm => _currentSelectedTerm;
  List<T> get records => _currentRecords;
  Map<String, Object?> get queryMetadata => const {};
  String get officialEntry => _currentTarget.entry;

  void emit({
    TeachingQueryStatus? status,
    CampusLoginTarget? target,
    List<String>? terms,
    String? selectedTerm,
    List<T>? records,
  }) {
    if (disposed) return;
    if (status != null) _currentStatus = status;
    if (target != null) _currentTarget = target;
    if (terms != null) _currentTerms = List.unmodifiable(terms);
    if (selectedTerm != null) _currentSelectedTerm = selectedTerm;
    if (records != null) _currentRecords = List.unmodifiable(records);
    notifyListeners();
  }

  bool allowsNavigation(String? address) => _currentTarget.allows(address);

  Future<void> connect(CampusLoginTarget target, {Object? requestId}) async {
    if (disposed) return;
    this.requestId = requestId ?? Object();
    connectCalls.add(target);
    _currentTarget = target;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
    _currentStatus = TeachingQueryStatus.loading;
    notifyListeners();
    if (onConnect != null) {
      await onConnect!(target);
    }
  }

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

  void cancel() {
    if (disposed) return;
    requestId = null;
    cancelCalls++;
    _currentTerms = const [];
    _currentSelectedTerm = null;
    _currentRecords = const [];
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

class _FakeExamSession extends _FakeTeachingSessionBase<TeachingExam>
    implements TeachingExamSession {
  _FakeExamSession({super.target});

  @override
  Map<TeachingExamCategory, TeachingExamStatus> get sourceStatuses => const {};
}

class _FakeGradeSession extends _FakeTeachingSessionBase<TeachingGrade>
    implements TeachingGradeSession {
  _FakeGradeSession();

  @override
  Map<Enum, TeachingQueryStatus> get sourceStatuses => const {};
}

class _FakeFitnessSession
    extends _FakeTeachingSessionBase<TeachingFitnessResult>
    implements TeachingFitnessSession {
  _FakeFitnessSession();

  @override
  Map<Enum, TeachingQueryStatus> get sourceStatuses => const {};
}

class _RecordedChannelCall {
  const _RecordedChannelCall(this.method, this.arguments);

  final String method;
  final Object? arguments;
}

class _CredentialChannelMocks {
  final calls = <_RecordedChannelCall>[];
  FutureOr<Object?> Function(MethodCall call)? _handler;

  void setHandler(FutureOr<Object?> Function(MethodCall call) handler) {
    _handler = handler;
  }

  void allowTeachingRecovery({required int generation}) {
    setHandler((call) {
      if (call.method == 'teachingConsent') {
        return {'hasSaved': true, 'enabled': true, 'generation': generation};
      }
      if (call.method == 'takeForRecovery') {
        return {
          'account': _syntheticAccount,
          'password': _syntheticPassword,
          'reservation': 'synthetic-teaching-$generation',
        };
      }
      if (call.method == 'confirmRecovery') {
        return call.arguments['reservation'] ==
            'synthetic-teaching-$generation';
      }
      return null;
    });
  }

  void expectConfirmedOnce(int generation) {
    final confirmations = ofMethod('confirmRecovery');
    expect(confirmations, hasLength(1));
    expect(confirmations.single.arguments, {
      'reservation': 'synthetic-teaching-$generation',
    });
  }

  Iterable<_RecordedChannelCall> ofMethod(String method) =>
      calls.where((call) => call.method == method);
}

_CredentialChannelMocks _installCredentialMocks() {
  final mocks = _CredentialChannelMocks();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
    mocks.calls.add(_RecordedChannelCall(call.method, call.arguments));
    return mocks._handler?.call(call);
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
  });
  return mocks;
}

CampusLoginTestPlatform _installWebPlatform() {
  final previous = InAppWebViewPlatform.instance;
  final platform = CampusLoginTestPlatform();
  InAppWebViewPlatform.instance = platform;
  if (previous != null) {
    addTearDown(() => InAppWebViewPlatform.instance = previous);
  }
  return platform;
}

Widget _wrapApp(
  Widget home, {
  MemoryAppearanceRepository? appearanceRepo,
  MemoryRepository? scheduleRepo,
}) {
  final settings = appearanceRepo?.value ?? const AppearanceSettings();
  return ProviderScope(
    overrides: [
      ambientMotionEnabledProvider.overrideWithValue(false),
      appearanceRepositoryProvider.overrideWithValue(
        appearanceRepo ?? MemoryAppearanceRepository(settings),
      ),
      currentAppearanceProvider.overrideWithValue(settings),
      repositoryProvider.overrideWithValue(
        scheduleRepo ?? MemoryRepository(const ScheduleData(courses: [])),
      ),
    ],
    child: MaterialApp(
      theme: appTheme(Brightness.light, settings: settings),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MiuixThemeBridge(child: child!),
      home: home,
    ),
  );
}

void _configureViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'valid session reuse prepares terms across exam, grade, and fitness with zero consent or recovery calls',
    (tester) async {
      _configureViewport(tester);
      final mocks = _installCredentialMocks();
      mocks.setHandler((call) async {
        if (call.method == 'teachingConsent') {
          return {'hasSaved': true, 'enabled': true, 'generation': 7};
        }
        return null;
      });

      final exam = _FakeExamSession();
      exam.onConnect = (target) async => exam.emit(
        status: TeachingQueryStatus.ready,
        target: target,
        terms: const ['2026-2027-1'],
        selectedTerm: '2026-2027-1',
      );
      await tester.pumpWidget(
        _wrapApp(TeachingExamPage(sessionFactory: () => exam)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-exam-ready-card')),
        findsOneWidget,
      );
      expect(exam.connectCalls, [CampusLoginTarget.teaching]);
      expect(exam.queryCalls, isEmpty);

      final grade = _FakeGradeSession();
      grade.onConnect = (target) async => grade.emit(
        status: TeachingQueryStatus.ready,
        target: target,
        terms: const ['', '2026-2027-1'],
        selectedTerm: '',
      );
      await tester.pumpWidget(
        _wrapApp(TeachingGradePage(sessionFactory: () => grade)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-grade-ready-card')),
        findsOneWidget,
      );
      expect(grade.connectCalls, [CampusLoginTarget.teaching]);
      expect(grade.queryCalls, isEmpty);

      final fitness = _FakeFitnessSession();
      fitness.onConnect = (target) async => fitness.emit(
        status: TeachingQueryStatus.ready,
        target: target,
        terms: const ['2025-2026-1'],
        selectedTerm: '2025-2026-1',
      );
      await tester.pumpWidget(
        _wrapApp(TeachingFitnessPage(sessionFactory: () => fitness)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('teaching-fitness-ready-card')),
        findsOneWidget,
      );
      expect(fitness.connectCalls, [CampusLoginTarget.teaching]);
      expect(fitness.queryCalls, isEmpty);

      expect(find.byType(CampusLoginPage), findsNothing);
      expect(mocks.ofMethod('teachingConsent'), isEmpty);
      expect(mocks.ofMethod('takeForRecovery'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'disabled, unsaved, or failing teaching consent blocks auto-recovery and keeps manual login non-recovering',
    (tester) async {
      _configureViewport(tester);
      final platform = _installWebPlatform();
      final mocks = _installCredentialMocks();

      for (final mode in ['disabled', 'unsaved', 'error']) {
        mocks.calls.clear();
        platform.views.clear();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') {
            return switch (mode) {
              'disabled' => {
                'hasSaved': true,
                'enabled': false,
                'generation': 3,
              },
              'unsaved' => {
                'hasSaved': false,
                'enabled': false,
                'generation': 0,
              },
              _ => throw MissingPluginException('unavailable'),
            };
          }
          return null;
        });

        final exam = _FakeExamSession();
        exam.onConnect = (target) async =>
            exam.emit(status: TeachingQueryStatus.login, target: target);
        await tester.pumpWidget(
          _wrapApp(TeachingExamPage(sessionFactory: () => exam)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('teaching-exam-login-card')),
          findsOneWidget,
        );
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('teachingConsent'), hasLength(1));
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);

        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-login-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final loginPage = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(loginPage.target, CampusLoginTarget.teaching);
        expect(loginPage.recoverSavedCredentials, isFalse);
        expect(loginPage.teachingQuery, isNull);

        platform.views.single.controller.executeAsync = (_, _) => {
          'form': 'password',
          'error': 'none',
        };
        platform.views.single.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'authorized foreground connect recovers once across exam, grade (embedded + SMS), and fitness and only prepares terms',
    (tester) async {
      _configureViewport(tester);
      final platform = _installWebPlatform();
      final mocks = _installCredentialMocks();
      mocks.allowTeachingRecovery(generation: 7);

      Future<void> runScenario({
        required TeachingQueryPurpose purpose,
        required Widget page,
        required _FakeTeachingSessionBase<Object?> session,
        required String prefix,
        required bool embedded,
        required bool requireSms,
      }) async {
        mocks.calls.clear();
        platform.views.clear();
        var connectStep = 0;
        session.onConnect = (target) async {
          connectStep++;
          if (connectStep == 1) {
            session.emit(status: TeachingQueryStatus.login, target: target);
          } else {
            session.emit(
              status: TeachingQueryStatus.ready,
              target: target,
              terms: purpose == TeachingQueryPurpose.grade
                  ? const ['', '2026-2027-1']
                  : const ['2026-2027-1'],
              selectedTerm: purpose == TeachingQueryPurpose.grade
                  ? ''
                  : '2026-2027-1',
            );
          }
        };

        await tester.pumpWidget(_wrapApp(page));
        if (embedded) {
          await tester.pumpAndSettle();
          expect(session.connectCalls, isEmpty);
          expect(mocks.ofMethod('teachingConsent'), isEmpty);
          expect(find.byType(CampusLoginPage), findsNothing);
          await tester.tap(find.byKey(ValueKey('$prefix-connect-button')));
        }
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(CampusLoginPage), findsOneWidget);
        final loginPage = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(loginPage.target, CampusLoginTarget.teaching);
        expect(loginPage.recoverSavedCredentials, isTrue);
        expect(loginPage.teachingQuery?.purpose, purpose);

        final view = platform.views.single;
        var passwordSubmits = 0;
        var smsSubmits = 0;
        var phase = 'password';
        view.controller.executeAsync = (_, args) {
          if (args['account'] != null) {
            passwordSubmits++;
            if (requireSms) phase = 'sms';
            return true;
          }
          if (args['code'] != null) {
            smsSubmits++;
            return true;
          }
          if (phase == 'sms') {
            return {
              'form': 'sms',
              'error': 'none',
              'maskedPhone': _syntheticMaskedPhone,
              'smsSent': true,
            };
          }
          return {'form': 'password', 'error': 'none'};
        };

        view.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        await tester.pump();

        expect(passwordSubmits, 1);
        expect(mocks.ofMethod('confirmRecovery'), isEmpty);
        final recoveryCalls = mocks.ofMethod('takeForRecovery').toList();
        expect(recoveryCalls, hasLength(1));
        expect(recoveryCalls.single.arguments, {
          'address': _teachingCas,
          'target': 'teachingQuery',
          'purpose': purpose.name,
          'generation': 7,
        });

        if (requireSms) {
          view.visit('https://cas.bucm.edu.cn/cas/login');
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('campus-login-sms-form-0')),
            findsOneWidget,
          );
          await tester.enterText(
            find.byKey(const ValueKey('campus-sms-code-field')),
            _syntheticSmsCode,
          );
          await tester.tap(find.byKey(const ValueKey('campus-sms-submit')));
          await tester.pump();
          expect(smsSubmits, 1);
        }

        view.controller.ready = true;
        view.visit(_teachingReturn);
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(find.text('校园账号登录成功，正在准备可选学期'), findsOneWidget);
        expect(find.byKey(ValueKey('$prefix-ready-card')), findsOneWidget);
        expect(session.connectCalls, [
          CampusLoginTarget.teaching,
          CampusLoginTarget.teaching,
        ]);
        expect(session.queryCalls, isEmpty);
        expect(mocks.ofMethod('takeForRecovery'), hasLength(1));
        mocks.expectConfirmedOnce(7);
        expect(mocks.ofMethod('save'), isEmpty);

        await tester.pumpWidget(const SizedBox());
      }

      final exam = _FakeExamSession();
      await runScenario(
        purpose: TeachingQueryPurpose.exam,
        page: TeachingExamPage(sessionFactory: () => exam),
        session: exam,
        prefix: 'teaching-exam',
        embedded: false,
        requireSms: false,
      );

      final grade = _FakeGradeSession();
      await runScenario(
        purpose: TeachingQueryPurpose.grade,
        page: Scaffold(
          body: TeachingGradePage(
            embedded: true,
            active: true,
            sessionFactory: () => grade,
          ),
        ),
        session: grade,
        prefix: 'teaching-grade',
        embedded: true,
        requireSms: true,
      );

      final fitness = _FakeFitnessSession();
      await runScenario(
        purpose: TeachingQueryPurpose.fitness,
        page: TeachingFitnessPage(sessionFactory: () => fitness),
        session: fitness,
        prefix: 'teaching-fitness',
        embedded: false,
        requireSms: false,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'single-shot recovery never loops when post-login reconnect still needs login and never retries on cancel',
    (tester) async {
      _configureViewport(tester);
      final platform = _installWebPlatform();
      final mocks = _installCredentialMocks();
      mocks.allowTeachingRecovery(generation: 5);

      // 1. Reconnect after successful login still returning login must NOT loop.
      final loopSession = _FakeExamSession();
      loopSession.onConnect = (target) async =>
          loopSession.emit(status: TeachingQueryStatus.login, target: target);
      await tester.pumpWidget(
        _wrapApp(TeachingExamPage(sessionFactory: () => loopSession)),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(CampusLoginPage), findsOneWidget);
      final view = platform.views.single;
      view.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      view.visit(_teachingCas);
      await tester.pump();
      await tester.pump();
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(find.byType(CampusLoginPage), findsNothing);
      expect(
        find.byKey(const ValueKey('teaching-exam-login-card')),
        findsOneWidget,
      );
      expect(loopSession.connectCalls, [
        CampusLoginTarget.teaching,
        CampusLoginTarget.teaching,
      ]);
      expect(mocks.ofMethod('takeForRecovery'), hasLength(1));
      mocks.expectConfirmedOnce(5);
      await tester.pumpWidget(const SizedBox());

      // 2. Cancelling login shows cancel notice and does not retry.
      mocks.calls.clear();
      platform.views.clear();
      final cancelSession = _FakeExamSession();
      cancelSession.onConnect = (target) async =>
          cancelSession.emit(status: TeachingQueryStatus.login, target: target);
      await tester.pumpWidget(
        _wrapApp(TeachingExamPage(sessionFactory: () => cancelSession)),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(CampusLoginPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('已取消登录，未发起考试查询'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('teaching-exam-login-card')),
        findsOneWidget,
      );
      expect(cancelSession.connectCalls, [CampusLoginTarget.teaching]);
      expect(cancelSession.queryCalls, isEmpty);
      expect(mocks.ofMethod('confirmRecovery'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'revocation, cancel, tab deactivation, background, route cover, session clear, and official-page return block auto-recovery',
    (tester) async {
      _configureViewport(tester);
      _installWebPlatform();
      final mocks = _installCredentialMocks();
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );

      // (a) Revoking consent while teachingConsent is pending aborts recovery.
      {
        mocks.calls.clear();
        final consentGate = Completer<Map<String, Object>>();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') return consentGate.future;
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async =>
            session.emit(status: TeachingQueryStatus.login, target: target);
        await tester.pumpWidget(
          _wrapApp(TeachingExamPage(sessionFactory: () => session)),
        );
        await tester.pump();
        await tester.pump();

        // Advance credential/teaching epoch before the pending consent returns.
        final clearFuture = CampusNativeLogin.clear();
        consentGate.complete({
          'hasSaved': true,
          'enabled': true,
          'generation': 8,
        });
        await clearFuture;
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }

      // (b) Cancelling connect aborts any later recovery.
      {
        mocks.calls.clear();
        final connectGate = Completer<void>();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') {
            return {'hasSaved': true, 'enabled': true, 'generation': 8};
          }
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async {
          await connectGate.future;
          session.emit(status: TeachingQueryStatus.login, target: target);
        };
        await tester.pumpWidget(
          _wrapApp(TeachingExamPage(sessionFactory: () => session)),
        );
        await tester.pump();
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('teaching-exam-cancel')));
        await tester.pump();
        connectGate.complete();
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('teachingConsent'), isEmpty);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }

      // (c) Embedded tab deactivated while teachingConsent is pending aborts recovery.
      {
        mocks.calls.clear();
        final consentGate = Completer<Map<String, Object>>();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') return consentGate.future;
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async =>
            session.emit(status: TeachingQueryStatus.login, target: target);
        var active = true;
        late StateSetter setHostState;
        await tester.pumpWidget(
          _wrapApp(
            Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHostState = setState;
                  return TeachingExamPage(
                    embedded: true,
                    active: active,
                    sessionFactory: () => session,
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
        await tester.pump();

        setHostState(() => active = false);
        await tester.pump();
        expect(session.disposed, isTrue);
        consentGate.complete({
          'hasSaved': true,
          'enabled': true,
          'generation': 8,
        });
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }

      // (d) App backgrounded while teachingConsent is pending aborts recovery.
      {
        mocks.calls.clear();
        final consentGate = Completer<Map<String, Object>>();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') return consentGate.future;
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async =>
            session.emit(status: TeachingQueryStatus.login, target: target);
        await tester.pumpWidget(
          _wrapApp(TeachingExamPage(sessionFactory: () => session)),
        );
        await tester.pump();
        await tester.pump();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        consentGate.complete({
          'hasSaved': true,
          'enabled': true,
          'generation': 8,
        });
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(const SizedBox());
      }

      // (e) Covering route pushed while teachingConsent is pending aborts recovery.
      {
        mocks.calls.clear();
        final consentGate = Completer<Map<String, Object>>();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') return consentGate.future;
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async =>
            session.emit(status: TeachingQueryStatus.login, target: target);
        final navKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ambientMotionEnabledProvider.overrideWithValue(false),
              appearanceRepositoryProvider.overrideWithValue(
                MemoryAppearanceRepository(const AppearanceSettings()),
              ),
              currentAppearanceProvider.overrideWithValue(
                const AppearanceSettings(),
              ),
              repositoryProvider.overrideWithValue(
                MemoryRepository(const ScheduleData(courses: [])),
              ),
            ],
            child: MaterialApp(
              navigatorKey: navKey,
              theme: appTheme(Brightness.light),
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MiuixThemeBridge(child: child!),
              home: TeachingExamPage(sessionFactory: () => session),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        unawaited(
          navKey.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('covering-route')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        consentGate.complete({
          'hasSaved': true,
          'enabled': true,
          'generation': 8,
        });
        await tester.pumpAndSettle();

        expect(find.text('covering-route'), findsOneWidget);
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }

      // (f) School session clear while teachingConsent is pending aborts recovery.
      {
        mocks.calls.clear();
        final consentGate = Completer<Map<String, Object>>();
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') return consentGate.future;
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async =>
            session.emit(status: TeachingQueryStatus.login, target: target);
        await tester.pumpWidget(
          _wrapApp(TeachingExamPage(sessionFactory: () => session)),
        );
        await tester.pump();
        await tester.pump();

        invalidateSchoolSession();
        consentGate.complete({
          'hasSaved': true,
          'enabled': true,
          'generation': 8,
        });
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }

      // (g) Returning from official page reconnects with allowAutoRecovery: false.
      {
        mocks.calls.clear();
        var consentEnabled = false;
        mocks.setHandler((call) async {
          if (call.method == 'teachingConsent') {
            return {
              'hasSaved': true,
              'enabled': consentEnabled,
              'generation': 9,
            };
          }
          return null;
        });
        final session = _FakeExamSession();
        session.onConnect = (target) async =>
            session.emit(status: TeachingQueryStatus.login, target: target);
        await tester.pumpWidget(
          _wrapApp(
            TeachingExamPage(
              sessionFactory: () => session,
              officialPageBuilder: (_, _, _) => const Scaffold(
                body: Center(child: Text('official-fallback')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('teaching-exam-login-card')),
          findsOneWidget,
        );

        // Enable consent before popping back from the official page.
        consentEnabled = true;
        mocks.calls.clear();
        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-open-official')),
        );
        await tester.pumpAndSettle();
        expect(find.text('official-fallback'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('teaching-exam-login-card')),
          findsOneWidget,
        );
        expect(session.connectCalls, [
          CampusLoginTarget.teaching,
          CampusLoginTarget.teaching,
        ]);
        expect(mocks.ofMethod('teachingConsent'), isEmpty);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'pinned tab prebuild, WebVPN, query-time login, standalone campus login, and schedule import never trigger teaching recovery',
    (tester) async {
      _configureViewport(tester);
      final platform = _installWebPlatform();
      final mocks = _installCredentialMocks();
      mocks.allowTeachingRecovery(generation: 11);

      // 1. Embedded pinned tabs in AppShell keep zero session/consent/recovery across build, switch, and resume.
      {
        var examFactoryCalls = 0;
        final appearanceRepo = MemoryAppearanceRepository(
          const AppearanceSettings(
            swipePages: true,
            pinnedDockFeature: PinnedDockFeature.exam,
          ),
        );
        await tester.pumpWidget(
          _wrapApp(
            AppShell(
              teachingExamSessionFactory: () {
                examFactoryCalls++;
                return _FakeExamSession();
              },
            ),
            appearanceRepo: appearanceRepo,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(examFactoryCalls, 0);
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(mocks.ofMethod('teachingConsent'), isEmpty);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);

        // 2. Standalone "更多 -> 校园账号登录" never borrows teaching consent.
        await tester.tap(find.byKey(const ValueKey('tab-3')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('more-campus-login')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final moreLogin = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(moreLogin.target, CampusLoginTarget.teaching);
        expect(moreLogin.recoverSavedCredentials, isFalse);
        expect(moreLogin.teachingQuery, isNull);
        platform.views.last.controller.executeAsync = (_, _) => {
          'form': 'password',
          'error': 'none',
        };
        platform.views.last.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }

      // 3. WebVPN connect never calls teachingConsent or passes teachingQuery.
      {
        mocks.calls.clear();
        platform.views.clear();
        final vpnSession = _FakeExamSession(target: CampusLoginTarget.vpn);
        vpnSession.onConnect = (target) async =>
            vpnSession.emit(status: TeachingQueryStatus.login, target: target);
        await tester.pumpWidget(
          _wrapApp(TeachingExamPage(sessionFactory: () => vpnSession)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('teaching-exam-login-card')),
          findsOneWidget,
        );
        expect(mocks.ofMethod('teachingConsent'), isEmpty);

        await tester.tap(
          find.byKey(const ValueKey('teaching-exam-login-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final vpnLogin = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(vpnLogin.target, CampusLoginTarget.vpn);
        expect(vpnLogin.recoverSavedCredentials, isFalse);
        expect(vpnLogin.teachingQuery, isNull);
        expect(mocks.ofMethod('teachingConsent'), isEmpty);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }

      // 4. Query-time login expiry does not auto-open login or auto-re-query;
      //    tapping login recovers once and only prepares terms.
      {
        mocks.calls.clear();
        platform.views.clear();
        final querySession = _FakeFitnessSession();
        querySession.onConnect = (target) async => querySession.emit(
          status: TeachingQueryStatus.ready,
          target: target,
          terms: const ['2025-2026-1'],
          selectedTerm: '2025-2026-1',
        );
        querySession.onQuery = (_) async =>
            querySession.emit(status: TeachingQueryStatus.login);
        await tester.pumpWidget(
          _wrapApp(TeachingFitnessPage(sessionFactory: () => querySession)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('teaching-fitness-query-button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('teaching-fitness-login-card')),
          findsOneWidget,
        );
        expect(querySession.queryCalls, ['2025-2026-1']);
        expect(mocks.ofMethod('teachingConsent'), isEmpty);
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);

        await tester.tap(
          find.byKey(const ValueKey('teaching-fitness-login-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final queryLogin = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(queryLogin.recoverSavedCredentials, isTrue);
        expect(queryLogin.teachingQuery?.purpose, TeachingQueryPurpose.fitness);

        final view = platform.views.single;
        view.controller.executeAsync = (_, args) => args['account'] != null
            ? true
            : {'form': 'password', 'error': 'none'};
        view.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        view.controller.ready = true;
        view.visit(_teachingReturn);
        await tester.pumpAndSettle();

        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('teaching-fitness-ready-card')),
          findsOneWidget,
        );
        expect(querySession.connectCalls, [
          CampusLoginTarget.teaching,
          CampusLoginTarget.teaching,
        ]);
        expect(querySession.queryCalls, ['2025-2026-1']);
        expect(mocks.ofMethod('takeForRecovery'), hasLength(1));
        mocks.expectConfirmedOnce(11);
        await tester.pumpWidget(const SizedBox());
      }

      // 5. Schedule ImportPage on direct teaching entry never borrows teaching consent.
      {
        mocks.calls.clear();
        platform.views.clear();
        await tester.pumpWidget(_wrapApp(const ImportPage()));
        await tester.pump();
        await tester.pump();

        expect(platform.views, isNotEmpty);
        await tester.tap(find.byKey(const ValueKey('import-route')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('教务系统（校内）'));
        await tester.pump();
        await tester.pump();

        platform.views.first.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        expect(find.text('登录校园账号'), findsOneWidget);
        await tester.tap(find.text('登录校园账号'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(CampusLoginPage), findsOneWidget);
        final importLogin = tester.widget<CampusLoginPage>(
          find.byType(CampusLoginPage),
        );
        expect(importLogin.target, CampusLoginTarget.teaching);
        expect(importLogin.recoverSavedCredentials, isFalse);
        expect(importLogin.teachingQuery, isNull);
        platform.views.last.controller.executeAsync = (_, _) => {
          'form': 'password',
          'error': 'none',
        };
        platform.views.last.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        expect(mocks.ofMethod('takeForRecovery'), isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
