import 'dart:async';

import 'package:campus_schedule/application/campus_login_recovery.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter/foundation.dart';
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

void main() {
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
