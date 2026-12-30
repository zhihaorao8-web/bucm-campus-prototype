import 'dart:async';

import 'package:campus_schedule/application/campus_login_recovery.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';

// Test-only form values and routes. The fixture does not drive a real WebView.
const _credentials = (account: 'synthetic-student', password: 'synthetic-pass');
const _code = '101010';
const _cas = 'https://cas.bucm.edu.cn/cas/login';
const _foreign = 'https://untrusted.invalid/login';

typedef _Credentials = ({String account, String password});

enum _Document { password, smsChallenge, unknown, service }

class _SyntheticPage {
  _SyntheticPage(
    this.url,
    this.document, {
    this.topLevel = true,
    this.formAction = _cas,
  });

  final String url;
  final _Document document;
  final bool topLevel;
  final String formAction;
  _Credentials? enteredCredentials;
  String? enteredCode;
}

// Probe the proposed flow without adding a production credential entry point.
class _SyntheticLogin {
  _SyntheticLogin(this.target);

  final CampusLoginTarget target;
  _SyntheticPage? page;
  CampusLoginMethod _method = CampusLoginMethod.password;
  int _revision = 0;
  bool _foreground = true;
  bool _cancelled = false;
  bool _passwordPending = false;
  bool _passwordSubmitted = false;
  bool _submittedChallenge = false;
  bool recovered = false;

  void visit(_SyntheticPage nextPage) {
    page = nextPage;
    _revision++;
    _submittedChallenge = false;
  }

  void select(CampusLoginMethod method) {
    _method = method;
    _revision++;
  }

  void setForeground(bool value) {
    _foreground = value;
    _revision++;
  }

  void cancel() {
    _cancelled = true;
    _revision++;
  }

  bool _accepts(_Document form) {
    final current = page;
    if (_cancelled ||
        !_foreground ||
        recovered ||
        _method != CampusLoginMethod.password ||
        current == null ||
        !current.topLevel ||
        current.document != form ||
        !campusCasForm(current.url) ||
        !campusCasForm(current.formAction)) {
      return false;
    }
    final services = Uri.parse(current.url).queryParametersAll['service'];
    return services?.length == 1 && services!.single == target.entry;
  }

  Future<bool> submitPassword(Future<_Credentials> Function() input) async {
    if (_passwordPending ||
        _passwordSubmitted ||
        !_accepts(_Document.password)) {
      return false;
    }
    final revision = _revision;
    _passwordPending = true;
    try {
      final credentials = await input();
      if (revision != _revision || !_accepts(_Document.password)) return false;
      page!.enteredCredentials = credentials;
      _passwordSubmitted = true;
      return true;
    } finally {
      _passwordPending = false;
    }
  }

  bool submitChallenge(String code) {
    if (!_passwordSubmitted ||
        _submittedChallenge ||
        !_accepts(_Document.smsChallenge)) {
      return false;
    }
    page!.enteredCode = code;
    _submittedChallenge = true;
    return true;
  }

  bool confirmService({required bool ready}) {
    final current = page;
    if (_cancelled ||
        recovered ||
        !_foreground ||
        current == null ||
        !current.topLevel ||
        current.document != _Document.service ||
        !target.isDestination(current.url) ||
        !ready) {
      return false;
    }
    recovered = true;
    return true;
  }
}

String _loginUrl(String service) =>
    '$_cas?service=${Uri.encodeQueryComponent(service)}';

class _RecoveryWeb implements InAppWebViewController {
  int dispatches = 0;
  bool? reply = true;
  Object? error;

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
    ContentWorld? contentWorld,
  }) async {
    dispatches++;
    final failure = error;
    if (failure != null) throw failure;
    return reply == null ? null : CallAsyncJavaScriptResult(value: reply);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('paused credentials stay visible but cannot trigger recovery', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      calls.add(call.method);
      return call.method == 'hasSaved';
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
    );
    expect(await CampusNativeLogin.hasSaved(), isTrue);
    expect(await CampusNativeLogin.hasSavedForRecovery(), isFalse);
    expect(calls, ['hasSaved', 'hasReadySaved']);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('session snapshots invalidate on change and listeners can detach', () {
    final changes = ValueNotifier(12);
    addTearDown(changes.dispose);
    final guard = SessionEpochGuard(changes);
    final initial = guard.capture();
    final seen = <int>[];
    final stop = guard.listen(() => seen.add(guard.capture()));

    expect(guard.isCurrent(initial), isTrue);
    changes.value++;
    expect(guard.isCurrent(initial), isFalse);
    expect(guard.isCurrent(null), isFalse);
    stop();
    changes.value++;
    expect(seen, [13]);
    expect(guard.capture(), 14);
  });

  test('WebView opt-ins retain shared restrictions', () {
    final settings = restrictedWebViewSettings(
      preferredContentMode: UserPreferredContentMode.DESKTOP,
      supportMultipleWindows: true,
      useOnDownloadStart: true,
      cacheEnabled: false,
    );

    expect(settings.preferredContentMode, UserPreferredContentMode.DESKTOP);
    expect(settings.supportMultipleWindows, isTrue);
    expect(settings.useOnDownloadStart, isTrue);
    expect(settings.cacheEnabled, isFalse);
    expect(settings.useShouldOverrideUrlLoading, isTrue);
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
  });
  const classroom = CampusLoginTarget.classroom;
  const library = CampusLoginTarget.library;

  group('shared campus login', () {
    test(
      'claims before open, joins only the same service and never queues',
      () async {
        for (final success in [false, true]) {
          final gate = Completer<bool>();
          late Future<bool> same;
          Future<bool> unexpected() => throw StateError('second route');
          final first = CampusLoginCoordinator.run(classroom, () {
            same = CampusLoginCoordinator.run(classroom, unexpected);
            return gate.future;
          });
          final other = CampusLoginCoordinator.run(library, unexpected);
          expect(identical(same, first), isTrue);
          gate.complete(success);
          expect(await first, success);
          expect(await other, isFalse);
        }
      },
    );

    test('live and manual calls cannot inherit recovery', () async {
      Future<bool> unexpected() => throw StateError('second route');
      for (final live in [true, false]) {
        final gate = Completer<bool>();
        final first = CampusLoginCoordinator.run(
          classroom,
          () => gate.future,
          classroomLive: live,
          recoverSavedCredentials: !live,
        );
        final other = CampusLoginCoordinator.run(
          classroom,
          unexpected,
          classroomLive: !live,
          recoverSavedCredentials: live,
        );
        final manual = CampusLoginCoordinator.run(classroom, unexpected);
        gate.complete(true);
        expect(await first, isTrue);
        expect(await other, isFalse);
        expect(await manual, isFalse);
      }
    });

    test(
      'logout discards late readiness and a failed push releases the route',
      () async {
        final gate = Completer<bool>();
        final first = CampusLoginCoordinator.run(library, () => gate.future);
        invalidateSchoolSession();
        gate.complete(true);
        expect(await first, isFalse);
        await expectLater(
          CampusLoginCoordinator.run(classroom, () => throw StateError('push')),
          throwsStateError,
        );
        expect(
          await CampusLoginCoordinator.run(library, () async => true),
          isTrue,
        );
      },
    );

    test(
      'open errors propagate to same target, return false to other targets and release the slot',
      () async {
        final gate = Completer<bool>();
        Future<bool> unexpected() => throw StateError('second route');
        final first = CampusLoginCoordinator.run(classroom, () => gate.future);
        final same = CampusLoginCoordinator.run(classroom, unexpected);
        final other = CampusLoginCoordinator.run(library, unexpected);
        expect(identical(same, first), isTrue);
        final firstCheck = expectLater(first, throwsStateError);
        final sameCheck = expectLater(same, throwsStateError);
        final otherCheck = expectLater(other, completion(isFalse));
        gate.completeError(StateError('open failed'));
        await Future.wait([firstCheck, sameCheck, otherCheck]);
        expect(
          await CampusLoginCoordinator.run(library, () async => true),
          isTrue,
        );

        late Future<bool> reentrantSame;
        late Future<bool> reentrantOther;
        final syncFirst = CampusLoginCoordinator.run(library, () {
          reentrantSame = CampusLoginCoordinator.run(library, unexpected);
          reentrantOther = CampusLoginCoordinator.run(classroom, unexpected);
          throw StateError('sync push failed');
        });
        expect(identical(reentrantSame, syncFirst), isTrue);
        await Future.wait([
          expectLater(syncFirst, throwsStateError),
          expectLater(reentrantSame, throwsStateError),
          expectLater(reentrantOther, completion(isFalse)),
        ]);
        expect(
          await CampusLoginCoordinator.run(classroom, () async => true),
          isTrue,
        );
      },
    );

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late _RecoveryWeb web;
    late List<String> calls;
    late List<CampusRecoveryPermit> permits;
    late Future<Object?> Function() take;
    Future<bool>? metadata;
    var sequence = 0;
    Map<String, Object> reserved() => {
      'account': _credentials.account,
      'password': _credentials.password,
      'reservation': 'synthetic-${++sequence}',
    };

    Future<CampusRecoverySubmission> submit(
      CampusLoginTarget target, {
      bool Function()? current,
      bool Function()? failedBeforeSubmit,
    }) => CampusNativeLogin.submitSavedRecovery(
      web,
      address: _loginUrl(target.entry),
      target: target,
      isCurrent: current ?? () => true,
      canReleaseUnsubmitted: failedBeforeSubmit,
      onReserved: permits.add,
      beforeSubmit: (_) {},
    );

    setUp(() {
      calls = [];
      web = _RecoveryWeb();
      permits = [];
      take = () async => reserved();
      metadata = null;
      messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'teachingConsent') {
          return {'hasSaved': true, 'enabled': true, 'generation': 4};
        }
        if (call.method == 'setTeachingConsent') return true;
        if (call.method == 'takeForRecovery') return take();
        if (call.method == 'hasSaved') return metadata;
        if (call.method == 'confirmRecovery' ||
            call.method == 'releaseUnsubmitted') {
          return call.arguments['reservation'] == 'synthetic-$sequence';
        }
        return null;
      });
    });
    tearDown(
      () => messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
    );

    test(
      'revoking teaching consent after submit keeps recovery paused',
      () async {
        final consent = await CampusNativeLogin.teachingConsent();
        const target = CampusLoginTarget.teaching;
        final result = await CampusNativeLogin.submitSavedRecovery(
          web,
          address: target.loginEntry,
          target: target,
          teachingQuery: (
            purpose: TeachingQueryPurpose.grade,
            consent: consent,
          ),
          isCurrent: () => true,
          onReserved: permits.add,
          beforeSubmit: (_) {},
        );
        expect(result, CampusRecoverySubmission.submitted);
        expect(
          await CampusNativeLogin.setTeachingConsent(consent, enabled: false),
          isTrue,
        );
        expect(
          await CampusNativeLogin.confirmRecovery(
            permits.single,
            commitExit: () => true,
          ),
          isFalse,
        );
        expect(calls, isNot(contains('confirmRecovery')));
      },
    );

    test(
      'three independent recoveries confirm once each, never bank credits',
      () async {
        for (var i = 0; i < 3; ++i) {
          expect(await submit(classroom), CampusRecoverySubmission.submitted);
          expect(
            await CampusNativeLogin.confirmRecovery(
              permits.last,
              commitExit: () => true,
            ),
            isTrue,
          );
          expect(
            await CampusNativeLogin.confirmRecovery(
              permits.last,
              commitExit: () => true,
            ),
            isFalse,
          );
        }
        expect(web.dispatches, 3);
        expect(calls.where((v) => v == 'confirmRecovery'), hasLength(3));
      },
    );

    test(
      'pre-dispatch loss and concurrent caller never send, null JS stays paused',
      () async {
        final gate = Completer<Object?>();
        var current = true;
        take = () => gate.future;
        final first = submit(
          classroom,
          current: () => current,
          failedBeforeSubmit: () => true,
        );
        expect(await submit(library), CampusRecoverySubmission.unavailable);
        current = false;
        gate.complete(reserved());
        expect(await first, CampusRecoverySubmission.unavailable);
        expect(calls, ['takeForRecovery', 'releaseUnsubmitted']);
        expect(web.dispatches, 0);
        take = () async => reserved();
        web.reply = null;
        expect(await submit(library), CampusRecoverySubmission.unconfirmed);
        expect(web.dispatches, 1);
        expect(calls.last, 'takeForRecovery');
      },
    );

    test('storage failure or missing reservation cannot dispatch', () async {
      take = () async => throw PlatformException(code: 'WRITE_FAILED');
      expect(await submit(library), CampusRecoverySubmission.unavailable);
      take = () async => reserved()..remove('reservation');
      expect(await submit(library), CampusRecoverySubmission.unavailable);
      expect(web.dispatches, 0);
      expect(permits, isEmpty);
    });

    test(
      'perform throwing an exception returns unconfirmed without releasing or confirming',
      () async {
        web.error = PlatformException(code: 'JS_INTERRUPTED');
        expect(
          await submit(library, failedBeforeSubmit: () => true),
          CampusRecoverySubmission.unconfirmed,
        );
        expect(web.dispatches, 1);
        expect(permits, hasLength(1));
        expect(calls, ['takeForRecovery']);
        expect(calls.where((v) => v == 'releaseUnsubmitted'), isEmpty);
        expect(calls.where((v) => v == 'confirmRecovery'), isEmpty);
      },
    );

    test('cancelled pending take never dispatches or writes back', () async {
      final gate = Completer<Object?>();
      var current = true;
      take = () => gate.future;
      final first = submit(classroom, current: () => current);
      await Future<void>.delayed(Duration.zero);
      current = false;
      gate.complete(reserved());
      expect(await first, CampusRecoverySubmission.unavailable);
      expect(calls, ['takeForRecovery']);
      expect(web.dispatches, 0);
    });

    test(
      'replacement queued behind a read blocks the old dispatch immediately',
      () async {
        final gate = Completer<Object?>();
        take = () => gate.future;
        final first = submit(classroom);
        await Future<void>.delayed(Duration.zero);
        final replacement = CampusNativeLogin.save(
          const CampusCredentials(
            account: 'synthetic-next',
            password: 'synthetic-next-value',
          ),
        );
        gate.complete(reserved());
        expect(await first, CampusRecoverySubmission.unavailable);
        expect(await replacement, isTrue);
        expect(calls, ['takeForRecovery', 'save']);
        expect(web.dispatches, 0);
      },
    );

    test(
      'failed clear blocks recovery until a successful explicit mutation',
      () async {
        messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (
          call,
        ) async {
          if (call.method == 'clear') throw PlatformException(code: 'IO');
          return reserved();
        });
        await expectLater(
          CampusNativeLogin.clear(),
          throwsA(isA<PlatformException>()),
        );
        expect(await submit(library), CampusRecoverySubmission.unavailable);
        expect(web.dispatches, 0);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.channel,
          (_) async => null,
        );
        await CampusNativeLogin.clear();
      },
    );

    test(
      'old confirmation cannot cross replacement, clear or session invalidation',
      () async {
        for (final invalidate in <Future<void> Function()>[
          () async {
            await CampusNativeLogin.save(
              const CampusCredentials(
                account: 'synthetic-replacement',
                password: 'synthetic-replacement-password',
              ),
            );
          },
          CampusNativeLogin.clear,
          () async => invalidateSchoolSession(),
        ]) {
          expect(await submit(classroom), CampusRecoverySubmission.submitted);
          await invalidate();
          expect(
            await CampusNativeLogin.confirmRecovery(
              permits.last,
              commitExit: () => true,
            ),
            isFalse,
          );
        }
        expect(calls, isNot(contains('confirmRecovery')));
      },
    );

    for (final invalidate in [false, true]) {
      test(
        'queued confirmation checks session before exit (invalidate: $invalidate)',
        () async {
          expect(await submit(classroom), CampusRecoverySubmission.submitted);
          final gate = Completer<bool>();
          metadata = gate.future;
          final blocker = CampusNativeLogin.hasSaved();
          final permit = permits.last;
          bool exit() {
            calls.add('exit');
            return true;
          }

          final confirmed = CampusNativeLogin.confirmRecovery(
            permit,
            commitExit: exit,
          );
          final duplicate = CampusNativeLogin.confirmRecovery(
            permit,
            commitExit: exit,
          );
          expect(calls, isNot(contains('exit')));
          if (invalidate) invalidateSchoolSession();
          gate.complete(true);
          expect(await blocker, isTrue);
          expect(await confirmed, !invalidate);
          expect(await duplicate, isFalse);
          expect(calls, [
            'takeForRecovery',
            'hasSaved',
            if (!invalidate) ...['exit', 'confirmRecovery'],
          ]);
        },
      );
    }

    test('a synchronous exit observer cannot overtake confirmation', () async {
      expect(await submit(library), CampusRecoverySubmission.submitted);
      metadata = Future.value(true);
      late Future<bool> read;
      final confirmed = await CampusNativeLogin.confirmRecovery(
        permits.last,
        commitExit: () {
          calls.add('exit');
          read = CampusNativeLogin.hasSaved();
          return true;
        },
      );
      expect(confirmed, isTrue);
      expect(await read, isTrue);
      expect(calls, ['takeForRecovery', 'exit', 'confirmRecovery', 'hasSaved']);
    });

    test('invalidation inside exit blocks native confirmation', () async {
      for (final replace in [false, true]) {
        expect(await submit(library), CampusRecoverySubmission.submitted);
        Future<bool>? replacement;
        final result = await CampusNativeLogin.confirmRecovery(
          permits.last,
          commitExit: () {
            calls.add('exit');
            if (replace) {
              replacement = CampusNativeLogin.save(
                const CampusCredentials(
                  account: 'synthetic-replacement',
                  password: 'synthetic-replacement-password',
                ),
              );
            } else {
              invalidateSchoolSession();
            }
            return true;
          },
        );
        expect(result, isFalse);
        if (replace) expect(await replacement!, isTrue);
      }
      expect(calls, [
        'takeForRecovery',
        'exit',
        'takeForRecovery',
        'exit',
        'save',
      ]);
    });

    test('cancelled or throwing exit consumes only its own permit', () async {
      for (final throws in [false, true]) {
        expect(await submit(classroom), CampusRecoverySubmission.submitted);
        final permit = permits.last;
        final result = await CampusNativeLogin.confirmRecovery(
          permit,
          commitExit: () {
            calls.add('exit');
            if (throws) throw StateError('synthetic exit failure');
            return false;
          },
        );
        expect(result, isFalse);
        expect(
          await CampusNativeLogin.confirmRecovery(
            permit,
            commitExit: () {
              calls.add('retried');
              return true;
            },
          ),
          isFalse,
        );
      }
      expect(calls, ['takeForRecovery', 'exit', 'takeForRecovery', 'exit']);
      expect(await submit(library), CampusRecoverySubmission.submitted);
      expect(
        await CampusNativeLogin.confirmRecovery(
          permits.last,
          commitExit: () => true,
        ),
        isTrue,
      );
      expect(calls.last, 'confirmRecovery');
    });
  });

  group('saved login recovery policy', () {
    CampusRecoveryCheck check({
      CampusLoginTarget target = classroom,
      bool requested = true,
      bool currentDocument = true,
      bool foregroundRoute = true,
      CampusLoginMethod? method = CampusLoginMethod.password,
      bool manualWeb = false,
      bool switching = false,
      bool busy = false,
      bool hasForm = false,
      bool hasAttempt = false,
      bool hasError = false,
    }) => CampusRecoveryCheck(
      target: target,
      requested: requested,
      currentDocument: currentDocument,
      foregroundRoute: foregroundRoute,
      method: method,
      manualWeb: manualWeb,
      switching: switching,
      busy: busy,
      hasForm: hasForm,
      hasAttempt: hasAttempt,
      hasError: hasError,
    );

    CampusLoginRecovery probe(
      CampusRecoveryCheck conditions, {
      CampusLoginRecovery state = CampusLoginRecovery.initial,
      bool afterSubmit = false,
      CampusNativeForm form = CampusNativeForm.password,
      CampusNativeErrorKind error = CampusNativeErrorKind.none,
    }) => state.onPasswordForm(
      conditions,
      afterSubmit: afterSubmit,
      form: form,
      error: error,
      credentialRevision: 7,
    );

    test('both gates require the original eligible foreground route', () {
      for (final target in CampusLoginTarget.values) {
        final conditions = check(target: target);
        final state = probe(conditions);
        final allowed = target == classroom || target == library;
        expect(state.reading, allowed);
        if (state.read case final request?) {
          expect(
            state.canSubmit(request, conditions, credentialRevision: 7),
            isTrue,
          );
        }
        expect(probe(check(target: target, requested: false)).reading, isFalse);
      }
      final pending = probe(check());
      final request = pending.read!;
      expect(probe(check(), state: pending).read, same(request));
      expect(
        probe(check()).canSubmit(request, check(), credentialRevision: 7),
        isFalse,
      );
      for (final blocked in [
        check(requested: false),
        check(currentDocument: false),
        check(foregroundRoute: false),
        check(method: null),
        check(method: CampusLoginMethod.mobile),
        check(method: CampusLoginMethod.qr),
        check(manualWeb: true),
        check(switching: true),
        check(busy: true),
        check(hasForm: true),
        check(hasAttempt: true),
        check(hasError: true),
      ]) {
        expect(probe(blocked).reading, isFalse);
        expect(
          pending.canSubmit(request, blocked, credentialRevision: 7),
          isFalse,
        );
      }
      expect(
        pending.canSubmit(
          request,
          check(target: library),
          credentialRevision: 7,
        ),
        isFalse,
      );
      expect(
        pending.canSubmit(request, check(), credentialRevision: 8),
        isFalse,
      );
    });

    test(
      'manual fallback and interrupted reads never rearm the same route',
      () {
        const initial = CampusLoginRecovery.initial;
        final ready = check();
        final pending = probe(ready);
        expect(initial.interrupt(disableFuture: false), same(initial));
        expect(pending.reading, isTrue);
        for (final stopped in [
          initial.interrupt(disableFuture: true),
          pending.interrupt(disableFuture: false),
          pending.interrupt(disableFuture: true),
          probe(ready, afterSubmit: true),
          for (final form in CampusNativeForm.values)
            if (form != CampusNativeForm.password) probe(ready, form: form),
          for (final error in CampusNativeErrorKind.values)
            if (error != CampusNativeErrorKind.none) probe(ready, error: error),
        ]) {
          expect(stopped.reading, isFalse);
          expect(
            stopped.canSubmit(pending.read!, ready, credentialRevision: 7),
            isFalse,
          );
          expect(probe(ready, state: stopped).reading, isFalse);
        }
      },
    );
  });

  for (final target in [classroom, library]) {
    test('${target.name}: existing school session reads no password', () async {
      final login = _SyntheticLogin(target)
        ..visit(_SyntheticPage(target.entry, _Document.service));
      expect(
        await login.submitPassword(() async => fail('unexpected read')),
        isFalse,
      );
      expect(login.confirmService(ready: false), isFalse);
      expect(login.confirmService(ready: true), isTrue);
      expect(login.confirmService(ready: true), isFalse);
    });

    test(
      '${target.name}: password, same-session SMS, service return',
      () async {
        final url = _loginUrl(target.entry);
        final passwordPage = _SyntheticPage(url, _Document.password);
        final login = _SyntheticLogin(target)..visit(passwordPage);
        final input = Completer<_Credentials>();
        final submission = login.submitPassword(() => input.future);
        expect(
          await login.submitPassword(() async => fail('concurrent read')),
          isFalse,
        );
        input.complete(_credentials);
        expect(await submission, isTrue);
        expect(passwordPage.enteredCredentials, _credentials);
        expect(login.confirmService(ready: true), isFalse);

        final challenge = _SyntheticPage(url, _Document.smsChallenge);
        login.visit(challenge);
        expect(
          await login.submitPassword(() async => fail('SMS reads no password')),
          isFalse,
        );
        expect(login.submitChallenge(_code), isTrue);
        expect(challenge.enteredCode, _code);
        expect(login.submitChallenge(_code), isFalse);
        expect(login.confirmService(ready: true), isFalse);

        login.visit(_SyntheticPage(target.entry, _Document.service));
        expect(login.confirmService(ready: false), isFalse);
        expect(login.confirmService(ready: true), isTrue);
        expect(login.confirmService(ready: true), isFalse);
      },
    );
  }

  test('blocked origins, forms and services do not read credentials', () async {
    final url = _loginUrl(classroom.entry);
    final login = _SyntheticLogin(classroom);
    for (final page in [
      _SyntheticPage(_foreign, _Document.password),
      _SyntheticPage(url.replaceFirst('https:', 'http:'), _Document.password),
      _SyntheticPage(url, _Document.password, topLevel: false),
      _SyntheticPage(url, _Document.password, formAction: _foreign),
      _SyntheticPage(_loginUrl(library.entry), _Document.password),
      _SyntheticPage('$url&service=$url', _Document.password),
      _SyntheticPage(url, _Document.unknown),
      _SyntheticPage(url, _Document.smsChallenge),
    ]) {
      login.visit(page);
      expect(
        await login.submitPassword(() async => fail('unexpected read')),
        isFalse,
      );
      expect(login.submitChallenge(_code), isFalse);
      expect(page.enteredCredentials, isNull);
      expect(page.enteredCode, isNull);
      expect(login.confirmService(ready: true), isFalse);
    }
  });

  final interruptions = <String, void Function(_SyntheticLogin)>{
    'same URL navigation': (login) => login.visit(
      _SyntheticPage(_loginUrl(classroom.entry), _Document.password),
    ),
    'method switch': (login) => login.select(CampusLoginMethod.qr),
    'background and return': (login) {
      login.setForeground(false);
      login.setForeground(true);
    },
    'cancellation': (login) => login.cancel(),
  };
  for (final interruption in interruptions.entries) {
    test('${interruption.key} invalidates a pending password read', () async {
      final original = _SyntheticPage(
        _loginUrl(classroom.entry),
        _Document.password,
      );
      final login = _SyntheticLogin(classroom)..visit(original);
      final input = Completer<_Credentials>();
      final submission = login.submitPassword(() => input.future);
      interruption.value(login);
      input.complete(_credentials);
      expect(await submission, isFalse);
      expect(original.enteredCredentials, isNull);
      expect(login.page?.enteredCredentials, isNull);
    });
  }

  test('a repeated password page cannot automatically resubmit', () async {
    final url = _loginUrl(classroom.entry);
    final login = _SyntheticLogin(classroom)
      ..visit(_SyntheticPage(url, _Document.password));
    expect(await login.submitPassword(() async => _credentials), isTrue);
    final secondPage = _SyntheticPage(url, _Document.password);
    login.visit(secondPage);
    expect(
      await login.submitPassword(() async => fail('unexpected retry')),
      isFalse,
    );
    expect(secondPage.enteredCredentials, isNull);
  });
}
