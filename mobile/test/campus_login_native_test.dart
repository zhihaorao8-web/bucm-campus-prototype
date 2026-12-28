import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/campus_login_webview.dart';

// Synthetic-only values for end-to-end native campus login verification.
const _syntheticAccount = '20260001';
const _syntheticAltAccount = '20260002';
const _syntheticPassword = 'synthetic-pass';
const _syntheticNewPassword = 'synthetic-new-pass';
const _syntheticSmsCode = '101010';
const _syntheticAltSmsCode = '654321';
const _syntheticPhone = '13800000000';
const _syntheticCaptcha = 'AB12';
const _syntheticCaptchaRetry = 'CD34';
const _syntheticMaskedPhone = '138****0000';
const _teachingService = 'https://jw.bucm.edu.cn/';
const _teachingCas =
    'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F';
const _teachingReturn = 'https://jw.bucm.edu.cn/?ticket=ST-synthetic-123';
final _classroomCas =
    'https://cas.bucm.edu.cn/cas/login?service=${Uri.encodeQueryComponent(CampusLoginTarget.classroom.entry)}';
const _classroomReturn =
    'https://qhz.bucm.edu.cn/coursePlatform/?ticket=ST-synthetic-cls#/courseCenter/index?firstMenuId=11';
final _libraryCas =
    'https://cas.bucm.edu.cn/cas/login?service=${Uri.encodeQueryComponent(CampusLoginTarget.library.entry)}';
const _libraryReturn =
    'https://kjyy.bucm.edu.cn/?ticket=ST-synthetic-lib#/ic/home';
final _portalCas =
    'https://cas.bucm.edu.cn/cas/login?service=${Uri.encodeQueryComponent(CampusLoginTarget.portal.entry)}';

Uint8List _syntheticPngBytes({int red = 12, int green = 34, int blue = 56}) {
  const size = 64;
  final scanlines = <int>[];
  for (var y = 0; y < size; y++) {
    scanlines.add(0);
    for (var x = 0; x < size; x++) {
      scanlines.add(red);
      scanlines.add(green);
      scanlines.add(blue);
    }
  }
  final ihdr = <int>[0, 0, 0, size, 0, 0, 0, size, 8, 2, 0, 0, 0];
  final idat = zlib.encode(scanlines);
  int crc32(List<int> bytes) {
    var crc = 0xFFFFFFFF;
    for (final byte in bytes) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        crc = (crc & 1) != 0 ? (crc >>> 1) ^ 0xEDB88320 : (crc >>> 1);
      }
    }
    return crc ^ 0xFFFFFFFF;
  }

  List<int> u32(int v) => [
    (v >> 24) & 0xFF,
    (v >> 16) & 0xFF,
    (v >> 8) & 0xFF,
    v & 0xFF,
  ];

  List<int> chunk(String type, List<int> data) {
    final typeBytes = type.codeUnits;
    return [
      ...u32(data.length),
      ...typeBytes,
      ...data,
      ...u32(crc32([...typeBytes, ...data])),
    ];
  }

  return Uint8List.fromList([
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
    ...chunk('IHDR', ihdr),
    ...chunk('IDAT', idat),
    ...chunk('IEND', const []),
  ]);
}

String _syntheticPngDataUrl({int red = 12, int green = 34, int blue = 56}) =>
    'data:image/png;base64,${base64Encode(_syntheticPngBytes(red: red, green: green, blue: blue))}';

CampusLoginTestPlatform _installWebPlatform() {
  final platform = CampusLoginTestPlatform();
  final previous = InAppWebViewPlatform.instance;
  InAppWebViewPlatform.instance = platform;
  if (previous != null) {
    addTearDown(() => InAppWebViewPlatform.instance = previous);
  }
  return platform;
}

class _RecordedChannelCall {
  _RecordedChannelCall(this.method, this.arguments);

  final String method;
  final Object? arguments;
}

({
  List<_RecordedChannelCall> credentialCalls,
  List<_RecordedChannelCall> actionCalls,
  List<String> schoolCalls,
  void Function(Future<Object?> Function(MethodCall call)? handler) setHandler,
  void Function(Future<Object?> Function(MethodCall call)? handler)
  setActionsHandler,
})
_installChannelMocks() {
  final credentialCalls = <_RecordedChannelCall>[];
  final actionCalls = <_RecordedChannelCall>[];
  final schoolCalls = <String>[];
  Future<Object?> Function(MethodCall call)? customCredentialHandler;
  Future<Object?> Function(MethodCall call)? customActionsHandler;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final folder = Directory.systemTemp.createTempSync('campus-native-login-');
  const paths = MethodChannel('plugins.flutter.io/path_provider');

  messenger.setMockMethodCallHandler(paths, (_) async => folder.path);
  messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
    credentialCalls.add(_RecordedChannelCall(call.method, call.arguments));
    if (customCredentialHandler != null) {
      return customCredentialHandler!(call);
    }
    return call.method == 'hasSaved' ? false : null;
  });
  messenger.setMockMethodCallHandler(CampusNativeLogin.actionsChannel, (
    call,
  ) async {
    actionCalls.add(_RecordedChannelCall(call.method, call.arguments));
    if (customActionsHandler != null) {
      return customActionsHandler!(call);
    }
    return switch (call.method) {
      'availableScanClients' => const {'wework': true, 'wechat': true},
      'saveQrImage' => true,
      'launchScanClient' => 'launched',
      _ => null,
    };
  });
  messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
    call,
  ) async {
    schoolCalls.add(call.method);
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
    messenger.setMockMethodCallHandler(CampusNativeLogin.actionsChannel, null);
    messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, null);
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });

  return (
    credentialCalls: credentialCalls,
    actionCalls: actionCalls,
    schoolCalls: schoolCalls,
    setHandler: (handler) => customCredentialHandler = handler,
    setActionsHandler: (handler) => customActionsHandler = handler,
  );
}

Widget _hostApp(
  List<bool> outcomes, {
  bool classroomLive = false,
  CampusLoginTarget target = CampusLoginTarget.teaching,
  bool recoverSavedCredentials = false,
  TeachingQueryRecovery? teachingQuery,
}) => MaterialApp(
  key: UniqueKey(),
  locale: const Locale('zh', 'CN'),
  supportedLocales: const [Locale('zh', 'CN')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () async => outcomes.add(
            await openCampusLogin(
              context,
              target: target,
              reason: '登录后继续课表操作',
              classroomLive: classroomLive,
              recoverSavedCredentials: recoverSavedCredentials,
              teachingQuery: teachingQuery,
            ),
          ),
          child: const Text('打开登录'),
        ),
      ),
    ),
  ),
);

Future<CampusLoginTestView> _openPage(
  WidgetTester tester,
  CampusLoginTestPlatform platform,
  List<bool> outcomes, {
  bool classroomLive = false,
  CampusLoginTarget target = CampusLoginTarget.teaching,
  bool recoverSavedCredentials = false,
  TeachingQueryRecovery? teachingQuery,
}) async {
  final before = platform.views.length;
  await tester.pumpWidget(
    _hostApp(
      outcomes,
      classroomLive: classroomLive,
      target: target,
      recoverSavedCredentials: recoverSavedCredentials,
      teachingQuery: teachingQuery,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('打开登录'));
  await tester.pump();
  expect(platform.views, hasLength(before + 1));
  return platform.views.last;
}

Object? _recoveryExecute(
  CampusLoginTestView view,
  String source, {
  Object? Function(String source)? onSelect,
}) {
  if (source.contains('__CLASSROOM_COMMAND__') ||
      source.contains('"action":"snapshot"')) {
    return jsonEncode({'state': view.controller.ready ? 'catalog' : 'loading'});
  }
  if (onSelect != null) return onSelect(source);
  return source.contains('.click()')
      ? view.controller.hasTabs
      : view.controller.ready;
}

void _registerLifecycleTearDown(WidgetTester tester) {
  addTearDown(() {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    }
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
  });
}

Future<void> _visitDestinationAndSettle(
  WidgetTester tester,
  CampusLoginTestView view,
  String address,
) async {
  if (CampusLoginTarget.classroom.isDestination(address)) {
    await tester.runAsync(() async {
      const classroomAsset = 'assets/classroom.js';
      rootBundle.evict(classroomAsset);
      await rootBundle.loadString(classroomAsset);
      final snapshot = Completer<void>();
      final execute = view.controller.execute!;
      view.controller.execute = (source) {
        final value = execute(source);
        if (source.contains('"action":"snapshot"') && !snapshot.isCompleted) {
          snapshot.complete();
        }
        return value;
      };
      view.visit(address);
      await snapshot.future.timeout(const Duration(seconds: 2));
    });
  } else {
    view.visit(address);
  }
  await tester.pumpAndSettle();
}

Future<void> _submitPassword(
  WidgetTester tester, {
  String account = _syntheticAccount,
  String password = _syntheticPassword,
  bool remember = false,
}) async {
  await tester.enterText(
    find.byKey(const ValueKey('campus-password-account-field')),
    ' $account ',
  );
  await tester.enterText(
    find.byKey(const ValueKey('campus-password-password-field')),
    password,
  );
  if (remember) {
    await tester.tap(
      find.byKey(const ValueKey('campus-password-remember-checkbox')),
    );
    await tester.pump();
  }
  await tester.tap(find.byKey(const ValueKey('campus-password-submit')));
  await tester.pump();
}

Future<void> _submitSms(
  WidgetTester tester, {
  String code = _syntheticSmsCode,
}) async {
  await tester.enterText(
    find.byKey(const ValueKey('campus-sms-code-field')),
    code,
  );
  await tester.tap(find.byKey(const ValueKey('campus-sms-submit')));
  await tester.pump();
}

void main() {
  // Shared queues must be initialized outside each widget test's FakeAsync zone.
  setUpAll(() {
    expect(ClassroomLibrary.shared.revision, greaterThanOrEqualTo(0));
    expect(
      ClassroomPlaybackProgressStore.shared.revision,
      greaterThanOrEqualTo(0),
    );
  });

  testWidgets('live CAS landing requires a ready catalog before returning', (
    tester,
  ) async {
    final platform = _installWebPlatform();
    final mocks = _installChannelMocks();
    final outcomes = <bool>[];
    final view = await _openPage(
      tester,
      platform,
      outcomes,
      target: CampusLoginTarget.classroom,
      classroomLive: true,
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      view.params.initialUrlRequest?.url.toString(),
      SchoolEndpoints.classroomLiveCas,
    );
    expect(
      CampusNativeLogin.serviceFor(
        SchoolEndpoints.classroomLiveCas,
        CampusLoginTarget.classroom,
      ),
      'https://qhz.bucm.edu.cn/bd/auth/authLogin',
    );
    view.controller.execute = (source) => _recoveryExecute(view, source);
    // Android can emit an early stop for the old document before the
    // landing page actually commits. It must not consume the one handoff.
    view.controller.address = WebUri(SchoolEndpoints.classroom);
    view.params.onLoadStop?.call(view.web, WebUri(SchoolEndpoints.classroom));
    await tester.pump();
    expect(view.controller.scripts, isNotEmpty);
    expect(view.controller.loads, isEmpty);
    view.controller.ready = true;
    view.visit(SchoolEndpoints.classroom);
    await tester.pump();
    expect(outcomes, isEmpty);
    expect(view.controller.loads, [SchoolEndpoints.classroomCourses]);
    view.params.onLoadStop?.call(view.web, WebUri(SchoolEndpoints.classroom));
    // Let the previous document's pending poll wake after navigation.
    await tester.pump(CampusLoginPolicy.readinessPoll);
    expect(view.controller.loads, hasLength(1));
    await _visitDestinationAndSettle(
      tester,
      view,
      SchoolEndpoints.classroomCourses,
    );
    expect(outcomes, [true]);
    expect(
      mocks.credentialCalls.where((call) => call.method == 'takeForRecovery'),
      isEmpty,
    );
  });

  test('CampusCredentials redacts values and validates CAS/service contracts', () {
    const credentials = CampusCredentials(
      account: _syntheticAccount,
      password: _syntheticPassword,
    );
    expect(credentials.toString(), 'CampusCredentials(redacted)');
    expect(credentials.toString(), isNot(contains(_syntheticAccount)));
    expect(credentials.toString(), isNot(contains(_syntheticPassword)));

    expect(
      CampusNativeLogin.serviceFor(_teachingCas, CampusLoginTarget.teaching),
      _teachingService,
    );
    expect(
      CampusNativeLogin.serviceFor(
        'https://cas.bucm.edu.cn/cas//login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F',
        CampusLoginTarget.teaching,
      ),
      _teachingService,
    );
    for (final blocked in [
      'https://cas.bucm.edu.cn/cas/login',
      'https://cas.bucm.edu.cn/cas/logout?service=https%3A%2F%2Fjw.bucm.edu.cn%2F',
      'http://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F',
      'https://@cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fjw.bucm.edu.cn%2F',
      'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fkjyy.bucm.edu.cn%2F',
      '$_teachingCas&service=https%3A%2F%2Fjw.bucm.edu.cn%2F',
    ]) {
      expect(
        CampusNativeLogin.serviceFor(blocked, CampusLoginTarget.teaching),
        isNull,
        reason: blocked,
      );
    }
    expect(
      CampusNativeLogin.serviceFor(_teachingCas, CampusLoginTarget.vpn),
      isNull,
    );

    expect(
      CampusNativeLogin.smsServiceFor(
        'https://cas.bucm.edu.cn/cas/login',
        CampusLoginTarget.teaching,
        _teachingService,
      ),
      _teachingService,
    );
    expect(
      CampusNativeLogin.smsServiceFor(
        _teachingCas,
        CampusLoginTarget.teaching,
        _teachingService,
      ),
      _teachingService,
    );
    expect(
      CampusNativeLogin.smsServiceFor(
        'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fkjyy.bucm.edu.cn%2F',
        CampusLoginTarget.teaching,
        _teachingService,
      ),
      isNull,
    );

    expect(
      CampusNativeLogin.isServiceReturn(_teachingReturn, _teachingService),
      isTrue,
    );
    expect(
      CampusNativeLogin.isServiceReturn(
        'https://jw.bucm.edu.cn?ticket=ST-1',
        _teachingService,
      ),
      isTrue,
    );
    expect(
      CampusNativeLogin.isServiceReturn(
        'https://qhz.bucm.edu.cn/coursePlatform/?ticket=ST-1#/courseCenter/index?firstMenuId=11',
        SchoolEndpoints.classroomCourses,
      ),
      isTrue,
    );
    for (final invalidReturn in [
      null,
      _teachingService,
      'https://jw.bucm.edu.cn/?ticket=LT-1',
      'https://jw.bucm.edu.cn/?ticket=ST-',
      'https://jw.bucm.edu.cn/?ticket=ST-%20bad',
      'http://jw.bucm.edu.cn/?ticket=ST-1',
      'https://@jw.bucm.edu.cn/?ticket=ST-1',
      'https://jw.bucm.edu.cn:444/?ticket=ST-1',
      'https://i.bucm.edu.cn/?ticket=ST-1',
      'https://jw.bucm.edu.cn/?ticket=ST-1&extra=1',
    ]) {
      expect(
        CampusNativeLogin.isServiceReturn(invalidReturn, _teachingService),
        isFalse,
        reason: '$invalidReturn',
      );
    }

    expect(
      CampusNativeLogin.sanitizeMaskedPhone(' 138****0000 '),
      _syntheticMaskedPhone,
    );
    expect(CampusNativeLogin.sanitizeMaskedPhone('139*****123'), '139*****123');
    expect(CampusNativeLogin.sanitizeMaskedPhone('13812345678'), isNull);
    expect(CampusNativeLogin.sanitizeMaskedPhone('138****00'), isNull);
    expect(CampusNativeLogin.sanitizeMaskedPhone(13800000000), isNull);

    final smsProbe = CampusNativeLogin.parseProbe({
      'form': 'sms',
      'error': 'smsRateLimited',
      'maskedPhone': _syntheticMaskedPhone,
      'smsSent': true,
    });
    expect(smsProbe, isNotNull);
    expect(smsProbe!.form, CampusNativeForm.sms);
    expect(smsProbe.errorKind, CampusNativeErrorKind.smsRateLimited);
    expect(smsProbe.maskedPhone, _syntheticMaskedPhone);
    expect(smsProbe.smsSent, isTrue);

    final passwordProbe = CampusNativeLogin.parseProbe({
      'form': 'password',
      'error': 'invalidPassword',
      'maskedPhone': _syntheticMaskedPhone,
      'smsSent': true,
    });
    expect(passwordProbe, isNotNull);
    expect(passwordProbe!.form, CampusNativeForm.password);
    expect(passwordProbe.errorKind, CampusNativeErrorKind.invalidPassword);
    expect(passwordProbe.maskedPhone, isNull);
    expect(passwordProbe.smsSent, isFalse);

    expect(
      CampusNativeLogin.parseProbe('password')?.form,
      CampusNativeForm.password,
    );
    expect(CampusNativeLogin.parseProbe('sms')?.form, CampusNativeForm.sms);
    expect(CampusNativeLogin.parseProbe({'form': 'other'}), isNull);
    expect(CampusNativeLogin.parseProbe(null), isNull);
  });

  test('logout observers read credentials after the native clear', () async {
    final mocks = _installChannelMocks();
    var saved = true;
    final events = <String>[];
    mocks.setHandler((call) async {
      events.add(call.method);
      return saved;
    });
    late Future<bool> refreshed;
    void refresh() => refreshed = CampusNativeLogin.hasSaved();
    CampusNativeLogin.changes.addListener(refresh);
    addTearDown(() => CampusNativeLogin.changes.removeListener(refresh));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
          call,
        ) async {
          expect(call.method, 'clearSession');
          events.add('clearSession');
          saved = false;
          return null;
        });
    await CampusNativeLogin.clearWithSession();
    expect(await refreshed, isFalse);
    expect(events, ['clearSession', 'hasSaved']);
  });

  test(
    'logout reports only acknowledged native steps and accepts retry',
    () async {
      final mocks = _installChannelMocks();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var attempts = 0;
      String? failure;
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
        call,
      ) async {
        attempts++;
        if (failure != null) {
          throw PlatformException(code: failure, message: 'synthetic-detail');
        }
        return null;
      });
      final session = ProviderContainer.test().read(
        schoolSessionControllerProvider,
      );
      final epoch = schoolSessionEpoch.capture();
      final revision = CampusNativeLogin.revision;
      const errors = {
        'CREDENTIAL_CLEAR': NativeSessionClear.credentialsFailed,
        'WEBVIEW_PREPARE': NativeSessionClear.webViewFailed,
        'WEBVIEW_CLEAR': NativeSessionClear.webViewFailed,
        'OTHER': NativeSessionClear.unknown,
      };
      for (final entry in errors.entries) {
        failure = entry.key;
        final next = attempts + 1;
        final clearing = session.clearSession();
        expect(schoolSessionEpoch.capture(), epoch + next);
        expect(CampusNativeLogin.revision, revision + next);
        await expectLater(
          clearing,
          throwsA(
            isA<SessionClearFailure>()
                .having((e) => e.native, 'native', entry.value)
                .having((e) => e.libraryCleared, 'directory', isTrue)
                .having((e) => e.progressCleared, 'progress', isTrue)
                .having(
                  (e) => e.toString(),
                  'message',
                  isNot(contains('synthetic-detail')),
                ),
          ),
        );
      }
      failure = null;
      await session.clearSession();
      expect(attempts, errors.length + 1);
      expect(
        await CampusNativeLogin.save(
          const CampusCredentials(
            account: _syntheticAccount,
            password: _syntheticPassword,
          ),
          revision: revision,
        ),
        isFalse,
      );
      expect(mocks.credentialCalls, isEmpty);
    },
  );

  test(
    'credential serial queue blocks stale revisions and isolates errors',
    () async {
      final mocks = _installChannelMocks();
      final events = <String>[];
      final gate = Completer<void>();
      var failFirstClear = true;
      var changeEvents = 0;
      void countChange() => changeEvents++;
      CampusNativeLogin.changes.addListener(countChange);
      addTearDown(() => CampusNativeLogin.changes.removeListener(countChange));

      mocks.setHandler((call) async {
        events.add('start:${call.method}');
        if (call.method == 'save') {
          await gate.future;
        } else if (call.method == 'clear' && failFirstClear) {
          failFirstClear = false;
          throw PlatformException(code: 'IO');
        } else if (call.method == 'hasSaved') {
          events.add('end:${call.method}');
          return true;
        }
        events.add('end:${call.method}');
        return null;
      });

      final staleRevision = CampusNativeLogin.revision;
      final inFlightSave = CampusNativeLogin.save(
        const CampusCredentials(
          account: _syntheticAccount,
          password: _syntheticPassword,
        ),
        revision: staleRevision,
      );
      final firstClear = CampusNativeLogin.clear();
      final supersededHasSaved = CampusNativeLogin.hasSaved();
      final secondClear = CampusNativeLogin.clear();
      final currentHasSaved = CampusNativeLogin.hasSaved();

      // Wait for save call to begin, then unblock it.
      await Future<void>.delayed(Duration.zero);
      expect(events, ['start:save']);
      gate.complete();

      expect(await inFlightSave, isFalse);
      await expectLater(firstClear, throwsA(isA<PlatformException>()));
      expect(await supersededHasSaved, isFalse);
      await secondClear;
      expect(await currentHasSaved, isTrue);

      expect(events, [
        'start:save',
        'end:save',
        'start:clear',
        'start:clear',
        'end:clear',
        'start:hasSaved',
        'end:hasSaved',
      ]);
      expect(changeEvents, greaterThanOrEqualTo(2));

      expect(
        await CampusNativeLogin.save(
          const CampusCredentials(
            account: _syntheticAccount,
            password: _syntheticPassword,
          ),
          revision: staleRevision,
        ),
        isFalse,
      );
      // Skipped stale revision did not dispatch a second save call.
      expect(
        mocks.credentialCalls.where((c) => c.method == 'save'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'remember unchecked performs zero saves even after full verification',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      view.controller.executeAsync = (body, args) {
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );

      await _submitPassword(tester, remember: false);
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'remember checked saves normalized pair once after ST return and service ready',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      view.controller.executeAsync = (body, args) {
        if (args['account'] != null) {
          expect(args['account'], _syntheticAccount);
          expect(args['password'], _syntheticPassword);
          return true;
        }
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('campus-password-account-field')),
        '  $_syntheticAccount  ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('campus-password-password-field')),
        _syntheticPassword,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('campus-password-password-field')),
            )
            .obscureText,
        isTrue,
      );
      expect(
        tester.element(find.byType(CampusLoginPage)).toStringDeep(),
        isNot(contains(_syntheticPassword)),
      );
      await tester.tap(
        find.byKey(const ValueKey('campus-password-remember-checkbox')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('campus-password-submit')));
      await tester.pump();

      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      final saves = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(saves, hasLength(1));
      expect(saves.single.arguments, {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'SMS challenge hides tabs, omits resend, saves only after SMS + ST return',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      var phase = 'password';
      view.controller.executeAsync = (body, args) {
        if (args['account'] != null) {
          phase = 'sms';
          return true;
        }
        if (args['code'] != null) {
          expect(args['code'], _syntheticSmsCode);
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
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);

      // Even if destination briefly loads without ST- before SMS, never save yet.
      view.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('campus-login-sms-form-0')),
        findsOneWidget,
      );
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('验证码已发送至 $_syntheticMaskedPhone'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('campus-sms-request-code')),
        findsNothing,
      );
      expect(mocks.credentialCalls, isEmpty);

      await _submitSms(tester, code: _syntheticSmsCode);
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'save'),
        hasLength(1),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'wrong password preserves account, clears password, and saves after retry',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      var passwordError = 'none';
      view.controller.executeAsync = (body, args) {
        if (args['account'] != null) {
          passwordError = args['password'] == _syntheticNewPassword
              ? 'none'
              : 'invalidPassword';
          return true;
        }
        return {'form': 'password', 'error': passwordError};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);

      view.visit(_teachingCas);
      await tester.pumpAndSettle();

      expect(find.text('账号或密码错误，请修改密码后重试。'), findsOneWidget);
      expect(mocks.credentialCalls, isEmpty);
      final accountField = tester.widget<TextField>(
        find.byKey(const ValueKey('campus-password-account-field')),
      );
      final passwordField = tester.widget<TextField>(
        find.byKey(const ValueKey('campus-password-password-field')),
      );
      expect(accountField.controller!.text.trim(), _syntheticAccount);
      expect(passwordField.controller!.text, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('campus-password-password-field')),
        _syntheticNewPassword,
      );
      await tester.tap(find.byKey(const ValueKey('campus-password-submit')));
      await tester.pump();
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      final saves = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(saves, hasLength(1));
      expect(saves.single.arguments, {
        'account': _syntheticAccount,
        'password': _syntheticNewPassword,
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'SMS errors (invalid, rate limit, send fail, expired) and cancel perform zero saves',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      var phase = 'password';
      var smsError = 'none';
      var smsDispatches = 0;
      view.controller.executeAsync = (body, args) {
        if (args['account'] != null) {
          phase = 'sms';
          return true;
        }
        if (args['code'] != null) {
          smsDispatches++;
          return true;
        }
        if (phase == 'sms') {
          return {
            'form': 'sms',
            'error': smsError,
            'maskedPhone': _syntheticMaskedPhone,
            'smsSent': false,
          };
        }
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(find.text('验证手机号：$_syntheticMaskedPhone'), findsOneWidget);

      // 1. Invalid SMS code clears field and allows retry.
      smsError = 'invalidSmsCode';
      await _submitSms(tester, code: _syntheticSmsCode);
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(find.text('短信验证码错误，请核对后重试。'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('campus-sms-code-field')),
            )
            .controller!
            .text,
        isEmpty,
      );

      // 2. Rate limited (in-place DOM update).
      smsError = 'smsRateLimited';
      await _submitSms(tester, code: _syntheticAltSmsCode);
      await tester.pump(CampusLoginPolicy.readinessPoll);
      await tester.pumpAndSettle();
      expect(find.text('短信验证次数受限或操作过于频繁，请稍后再试。'), findsOneWidget);

      // 3. Send failed.
      smsError = 'smsSendFailed';
      await _submitSms(tester, code: _syntheticAltSmsCode);
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(find.text('学校未能发送短信验证码，请稍后重试或打开学校官方页面。'), findsOneWidget);

      // 4. Expired SMS challenge blocks subsequent dispatch.
      smsError = 'smsExpired';
      await _submitSms(tester, code: _syntheticAltSmsCode);
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(find.text('短信验证码或本次验证已过期，请取消后重新登录。'), findsOneWidget);
      final dispatchesBeforeBlockedSubmit = smsDispatches;
      await _submitSms(tester, code: _syntheticAltSmsCode);
      expect(smsDispatches, dispatchesBeforeBlockedSubmit);

      // 5. Cancel closes route with false and zero saves.
      await tester.tap(find.byKey(const ValueKey('campus-sms-cancel')));
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'initial SMS generic notice guides to official page without error, while post-submit generic keeps fallback error with zero auto-submit or save',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      var phase = 'password';
      String? maskedPhone = _syntheticMaskedPhone;
      var smsDispatches = 0;
      view.controller.executeAsync = (_, args) {
        if (args['account'] != null) {
          phase = 'sms';
          return true;
        }
        if (args['code'] != null) {
          smsDispatches++;
          return true;
        }
        if (phase == 'sms') {
          return {
            'form': 'sms',
            'error': 'generic',
            'maskedPhone': maskedPhone,
            'smsSent': false,
          };
        }
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      view.visit(_teachingCas);
      await tester.pumpAndSettle();

      // 1. Initial SMS generic challenge shows neutral guidance with no error banner.
      expect(smsDispatches, 0);
      expect(mocks.credentialCalls, isEmpty);
      expect(find.byKey(const ValueKey('campus-sms-error')), findsNothing);
      expect(find.text('学校未通过短信验证，请核对验证码后重试。'), findsNothing);
      expect(find.textContaining('验证码错误'), findsNothing);
      expect(find.byKey(const ValueKey('campus-sms-notice')), findsOneWidget);
      expect(
        find.text('验证手机号：$_syntheticMaskedPhone\n学校页面有额外提示，如需查看详情可打开学校官方页面。'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsOneWidget,
      );

      // Re-probing before any SMS submit without masked phone keeps neutral guidance.
      maskedPhone = null;
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(smsDispatches, 0);
      expect(mocks.credentialCalls, isEmpty);
      expect(find.byKey(const ValueKey('campus-sms-error')), findsNothing);
      expect(find.text('学校页面有额外提示，如需查看详情可打开学校官方页面。'), findsOneWidget);

      // 2. Post-submit generic keeps the original fallback error and clears input.
      maskedPhone = _syntheticMaskedPhone;
      await _submitSms(tester, code: _syntheticSmsCode);
      view.visit(_teachingCas);
      await tester.pumpAndSettle();

      expect(smsDispatches, 1);
      expect(mocks.credentialCalls, isEmpty);
      expect(find.byKey(const ValueKey('campus-sms-error')), findsOneWidget);
      expect(find.text('学校未通过短信验证，请核对验证码后重试。'), findsOneWidget);
      expect(find.text('验证手机号：$_syntheticMaskedPhone'), findsOneWidget);
      expect(find.textContaining('学校页面有额外提示'), findsNothing);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('campus-sms-code-field')),
            )
            .controller!
            .text,
        isEmpty,
      );

      // Duplicate load after a submitted SMS error preserves the fallback error.
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(smsDispatches, 1);
      expect(find.byKey(const ValueKey('campus-sms-error')), findsOneWidget);
      expect(find.text('学校未通过短信验证，请核对验证码后重试。'), findsOneWidget);
      expect(find.textContaining('学校页面有额外提示'), findsNothing);

      // Cancel exits cleanly with zero saves and no extra SMS dispatch.
      await tester.tap(find.byKey(const ValueKey('campus-sms-cancel')));
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(smsDispatches, 1);
      expect(mocks.credentialCalls, isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'existing session without ST return and destination without ticket save nothing',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      view.controller.executeAsync = (_, _) => {
        'form': 'password',
        'error': 'none',
      };

      // Already logged in directly at destination.
      view.controller.ready = true;
      view.visit(_teachingService);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(mocks.credentialCalls, isEmpty);

      // Returning to destination without ST- after opening CAS also does not save.
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final view2 = platform.views.last;
      view2.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      view2.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      view2.controller.ready = true;
      view2.visit(_teachingService);
      await tester.pumpAndSettle();

      expect(outcomes, [true, true]);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'save failure still finishes login with notice and account switch overwrites saved pair',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'save') throw PlatformException(code: 'KEYSTORE');
        return null;
      });
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      view.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsOneWidget);

      // Account switch succeeds cleanly on subsequent login.
      mocks.setHandler(null);
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final second = platform.views.last;
      second.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      second.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(
        tester,
        account: _syntheticAltAccount,
        password: _syntheticNewPassword,
        remember: true,
      );
      second.controller.ready = true;
      second.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true, true]);
      expect(mocks.credentialCalls.last.method, 'save');
      expect(mocks.credentialCalls.last.arguments, {
        'account': _syntheticAltAccount,
        'password': _syntheticNewPassword,
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'clearing credentials or school session mid-login/mid-save prevents stale completion',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      view.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);

      // Clear saved credentials independently before destination returns.
      await CampusNativeLogin.clear();
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(find.text('已登录，校园账号密码未保存。'), findsOneWidget);
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // Mid-save clearSession prevents popping true and marks session cleared.
      final saveGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') await saveGate.future;
        return null;
      });
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final second = platform.views.last;
      second.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      second.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      second.controller.ready = true;
      second.visit(_teachingReturn);
      await tester.pump();

      await tester.runAsync(() async {
        final clearFuture = ProviderContainer.test()
            .read(schoolSessionControllerProvider)
            .clearSession();
        saveGate.complete();
        await clearFuture;
      });
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
      expect(mocks.schoolCalls, contains('clearSession'));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'official fallback, method switch, unknown probe, and background pause perform zero saves',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      Object? probeResult = {'form': 'password', 'error': 'none'};
      var dispatches = 0;
      view.controller.executeAsync = (_, args) {
        if (args['account'] != null) {
          dispatches++;
          return true;
        }
        return probeResult;
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();

      // Backgrounding blocks native submit and resuming does not auto-submit.
      addTearDown(() {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.paused) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
        }
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await _submitPassword(tester, remember: true);
      expect(dispatches, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(dispatches, 0);

      // Switching to QR uncovers the official WebView.
      await tester.tap(find.widgetWithText(ChoiceChip, '企业微信扫码'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsNothing,
      );
      expect(find.text('用另一台设备的企业微信扫描官方页面二维码。'), findsOneWidget);

      // Switching back to password with unknown probe falls back without form.
      probeResult = null;
      await tester.tap(find.widgetWithText(ChoiceChip, '账号密码'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsNothing,
      );

      // Explicit open-official button removes native form cleanly.
      probeResult = {'form': 'password', 'error': 'none'};
      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('campus-login-open-official')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsNothing,
      );

      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  test(
    'parseProbe and decodePngDataUrl validate Stage 3 QR/mobile contracts',
    () {
      final qrDataUrl = _syntheticPngDataUrl(red: 10, green: 20, blue: 30);
      final captchaDataUrl = _syntheticPngDataUrl(red: 70, green: 80, blue: 90);

      expect(CampusNativeLogin.decodePngDataUrl(qrDataUrl), isNotNull);
      expect(
        CampusNativeLogin.decodePngDataUrl('data:image/jpeg;base64,/9j/4AAQ'),
        isNull,
      );
      expect(
        CampusNativeLogin.decodePngDataUrl(
          'data:image/png;base64,${base64Encode(List<int>.filled(80, 1))}',
        ),
        isNull,
      );

      final readyQr = CampusNativeLogin.parseProbe({
        'form': 'qr',
        'qrState': 'ready',
        'qrDataUrl': qrDataUrl,
      });
      expect(readyQr, isNotNull);
      expect(readyQr!.form, CampusNativeForm.qr);
      expect(readyQr.qrState, CampusQrState.ready);
      expect(readyQr.qrBytes, isNotNull);
      expect(readyQr.toString(), isNot(contains(qrDataUrl)));

      final invalidReadyQr = CampusNativeLogin.parseProbe({
        'form': 'qr',
        'qrState': 'ready',
        'qrDataUrl': 'not-a-png',
      });
      expect(invalidReadyQr!.qrState, CampusQrState.loading);
      expect(invalidReadyQr.qrBytes, isNull);

      final expiredQr = CampusNativeLogin.parseProbe({
        'form': 'qr',
        'qrState': 'expired',
        'qrDataUrl': qrDataUrl,
      });
      expect(expiredQr!.qrState, CampusQrState.expired);
      expect(expiredQr.qrBytes, isNull);

      final mobileProbe = CampusNativeLogin.parseProbe({
        'form': 'mobile',
        'error': 'invalidCaptcha',
        'smsSent': false,
        'cooldownSeconds': 999,
        'canSendSms': false,
        'captchaDataUrl': captchaDataUrl,
        'requiresAccountChoice': true,
      });
      expect(mobileProbe, isNotNull);
      expect(mobileProbe!.form, CampusNativeForm.mobile);
      expect(mobileProbe.errorKind, CampusNativeErrorKind.invalidCaptcha);
      expect(mobileProbe.smsCooldownSeconds, 300);
      expect(mobileProbe.canSendSms, isFalse);
      expect(mobileProbe.captchaBytes, isNotNull);
      expect(mobileProbe.requiresAccountChoice, isTrue);
    },
  );

  testWidgets(
    'QR login displays image, saves only on explicit tap, keeps WebView alive on launch, and clears on completion',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      final qrDataUrl = _syntheticPngDataUrl(red: 15, green: 25, blue: 35);
      final expectedBytes = CampusNativeLogin.decodePngDataUrl(qrDataUrl)!;
      var activeTab = 'password';

      view.controller.execute = (source) {
        if (source.contains("querySelector('a#qrcode_login').click()")) {
          activeTab = 'qr';
          return true;
        }
        if (source.contains("querySelector('a#password_login').click()")) {
          activeTab = 'password';
          return true;
        }
        return view.controller.ready;
      };
      view.controller.executeAsync = (_, args) {
        if (activeTab == 'qr') {
          return {'form': 'qr', 'qrState': 'ready', 'qrDataUrl': qrDataUrl};
        }
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '企业微信扫码'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('campus-qr-image')), findsOneWidget);
      expect(
        mocks.actionCalls.where((call) => call.method == 'saveQrImage'),
        isEmpty,
      );
      expect(platform.views, hasLength(1));

      await tester.ensureVisible(find.byKey(const ValueKey('campus-qr-save')));
      await tester.tap(find.byKey(const ValueKey('campus-qr-save')));
      await tester.pumpAndSettle();
      final saves = mocks.actionCalls
          .where((call) => call.method == 'saveQrImage')
          .toList();
      expect(saves, hasLength(1));
      expect((saves.single.arguments as Map)['bytes'], expectedBytes);
      expect(find.text('二维码已保存到系统相册，请在企业微信或微信扫一扫中从相册选择。'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-qr-launch-wework')),
      );
      await tester.tap(find.byKey(const ValueKey('campus-qr-launch-wework')));
      await tester.pumpAndSettle();
      expect(
        mocks.actionCalls
            .where((call) => call.method == 'launchScanClient')
            .map((call) => (call.arguments as Map)['client']),
        ['wework'],
      );
      expect(find.textContaining('已打开企业微信'), findsOneWidget);

      addTearDown(() {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.paused) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
        }
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
      });

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(platform.views, hasLength(1));

      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'QR login handles save failures, missing clients, expiry refresh, and clearing on switch/cancel',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setActionsHandler((call) async {
        return switch (call.method) {
          'availableScanClients' => const {'wework': false, 'wechat': true},
          'saveQrImage' => throw PlatformException(code: 'QR_SAVE_FAILED'),
          'launchScanClient' => 'not_installed',
          _ => null,
        };
      });
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      final qrDataUrlA = _syntheticPngDataUrl(red: 11, green: 22, blue: 33);
      final qrDataUrlB = _syntheticPngDataUrl(red: 44, green: 55, blue: 66);
      final expectedBytesB = CampusNativeLogin.decodePngDataUrl(qrDataUrlB)!;
      var activeTab = 'password';
      var qrState = 'ready';
      var currentUrl = qrDataUrlA;

      view.controller.execute = (source) {
        if (source.contains("querySelector('a#qrcode_login').click()")) {
          activeTab = 'qr';
          return true;
        }
        if (source.contains("querySelector('a#password_login').click()")) {
          activeTab = 'password';
          return true;
        }
        return view.controller.ready;
      };
      view.controller.executeAsync = (_, args) {
        if (activeTab == 'qr') {
          if (args['action'] == 'refreshQr') {
            qrState = 'ready';
            currentUrl = qrDataUrlB;
          }
          return {
            'form': 'qr',
            'qrState': qrState,
            if (qrState == 'ready') 'qrDataUrl': currentUrl,
          };
        }
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '企业微信扫码'));
      await tester.pumpAndSettle();

      // Unavailable WeCom button omitted; WeChat launch reports not installed.
      expect(
        find.byKey(const ValueKey('campus-qr-launch-wework')),
        findsNothing,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-qr-launch-wechat')),
      );
      await tester.tap(find.byKey(const ValueKey('campus-qr-launch-wechat')));
      await tester.pumpAndSettle();
      expect(find.textContaining('当前设备未安装微信'), findsOneWidget);

      // Save failure shows error banner cleanly.
      await tester.ensureVisible(find.byKey(const ValueKey('campus-qr-save')));
      await tester.tap(find.byKey(const ValueKey('campus-qr-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campus-qr-error')), findsOneWidget);
      expect(find.textContaining('无法保存二维码到系统相册'), findsOneWidget);

      // Expiry poll hides image, disables save, and refresh replaces with new QR.
      qrState = 'expired';
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campus-qr-image')), findsNothing);
      expect(find.byKey(const ValueKey('campus-qr-expired')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-qr-expired-refresh')),
      );
      await tester.tap(find.byKey(const ValueKey('campus-qr-expired-refresh')));
      await tester.pumpAndSettle();
      final refreshedImage = tester.widget<Image>(
        find.byKey(const ValueKey('campus-qr-image')),
      );
      expect((refreshedImage.image as MemoryImage).bytes, expectedBytesB);

      // Switching away to password clears QR form cleanly and cancel leaves zero pending timers.
      await tester.tap(find.widgetWithText(ChoiceChip, '账号密码'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campus-login-qr-form')), findsNothing);
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'mobile login refreshes captcha, reports errors, blocks auto-resend on resume, and completes with zero saves',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      final captchaUrlA = _syntheticPngDataUrl(red: 25, green: 45, blue: 65);
      final captchaUrlB = _syntheticPngDataUrl(red: 95, green: 35, blue: 15);
      final expectedBytesB = CampusNativeLogin.decodePngDataUrl(captchaUrlB)!;
      var activeTab = 'password';
      var currentCaptcha = captchaUrlA;
      var mobileError = 'none';
      var smsSent = false;
      var cooldownSeconds = 0;
      var canSendSms = true;
      var smsSendCalls = 0;
      var submitCalls = 0;

      view.controller.execute = (source) {
        if (source.contains("querySelector('a#loginByMobile').click()")) {
          activeTab = 'mobile';
          return true;
        }
        if (source.contains("querySelector('a#password_login').click()")) {
          activeTab = 'password';
          return true;
        }
        return view.controller.ready;
      };
      view.controller.executeAsync = (_, args) {
        if (activeTab != 'mobile') {
          return {'form': 'password', 'error': 'none'};
        }
        final action = args['action'];
        if (action == 'refreshCaptcha') {
          currentCaptcha = captchaUrlB;
          mobileError = 'none';
        } else if (action == 'sendMobileSms') {
          smsSendCalls++;
          if (args['captcha'] == _syntheticCaptcha) {
            mobileError = 'invalidCaptcha';
            currentCaptcha = captchaUrlB;
          } else {
            expect(args['phone'], _syntheticPhone);
            expect(args['captcha'], _syntheticCaptchaRetry);
            mobileError = 'none';
            smsSent = true;
            cooldownSeconds = 60;
            canSendSms = false;
          }
          return true;
        } else if (action == 'submitMobile') {
          submitCalls++;
          expect(args['phone'], _syntheticPhone);
          expect(args['mobileCode'], _syntheticSmsCode);
          mobileError = 'none';
          return true;
        }
        return {
          'form': 'mobile',
          'error': mobileError,
          'smsSent': smsSent,
          'cooldownSeconds': cooldownSeconds,
          'canSendSms': canSendSms,
          'captchaDataUrl': currentCaptcha,
          'requiresAccountChoice': false,
        };
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '手机号'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-mobile-form')),
        findsOneWidget,
      );
      expect(find.text('保存账号密码'), findsNothing);
      expect(smsSendCalls, 0);

      // Explicit captcha refresh updates displayed captcha bytes.
      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-mobile-captcha-refresh')),
      );
      await tester.tap(
        find.byKey(const ValueKey('campus-mobile-captcha-refresh')),
      );
      await tester.pumpAndSettle();
      final refreshedCaptcha = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('campus-mobile-captcha-image')),
          matching: find.byType(Image),
        ),
      );
      expect((refreshedCaptcha.image as MemoryImage).bytes, expectedBytesB);

      // Graphic captcha error preserves phone, clears captcha, and shows error.
      await tester.enterText(
        find.byKey(const ValueKey('campus-mobile-phone-field')),
        _syntheticPhone,
      );
      await tester.enterText(
        find.byKey(const ValueKey('campus-mobile-captcha-field')),
        _syntheticCaptcha,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-mobile-send-sms')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('campus-mobile-send-sms')));
      await tester.pump();
      await tester.pump(CampusLoginPolicy.readinessPoll);
      await tester.pumpAndSettle();
      expect(smsSendCalls, 1);
      expect(find.text('图形验证码错误，请重新输入。'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('campus-mobile-phone-field')),
            )
            .controller!
            .text,
        _syntheticPhone,
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('campus-mobile-captcha-field')),
            )
            .controller!
            .text,
        isEmpty,
      );

      // Valid SMS send enters cooldown and resume from background never auto-resends.
      await tester.enterText(
        find.byKey(const ValueKey('campus-mobile-captcha-field')),
        _syntheticCaptchaRetry,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-mobile-send-sms')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('campus-mobile-send-sms')));
      await tester.pump();
      await tester.pump(CampusLoginPolicy.readinessPoll);
      await tester.pumpAndSettle();
      expect(smsSendCalls, 2);
      expect(find.text('短信验证码已发送，请注意查收。'), findsOneWidget);
      expect(find.text('60秒后重新获取'), findsOneWidget);

      addTearDown(() {
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.paused) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
        }
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(smsSendCalls, 2);

      // Submit 6-digit SMS code and finish cleanly with zero credential saves.
      await tester.enterText(
        find.byKey(const ValueKey('campus-mobile-sms-field')),
        _syntheticSmsCode,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-mobile-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('campus-mobile-submit')));
      await tester.pump();
      expect(submitCalls, 1);

      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(mocks.credentialCalls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'mobile multi-account chooser uncovers official WebView and password SMS remains independent',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      var activeTab = 'password';
      var phase = 'password';
      var requiresChoice = false;

      view.controller.execute = (source) {
        if (source.contains("querySelector('a#loginByMobile').click()")) {
          activeTab = 'mobile';
          return true;
        }
        if (source.contains("querySelector('a#password_login').click()")) {
          activeTab = 'password';
          return true;
        }
        return view.controller.ready;
      };
      view.controller.executeAsync = (_, args) {
        if (activeTab == 'mobile') {
          if (args['action'] == 'submitMobile') {
            requiresChoice = true;
            return true;
          }
          return {
            'form': 'mobile',
            'error': 'none',
            'smsSent': false,
            'cooldownSeconds': 0,
            'canSendSms': true,
            'captchaDataUrl': _syntheticPngDataUrl(),
            'requiresAccountChoice': requiresChoice,
          };
        }
        if (args['account'] != null) {
          phase = 'sms';
          return true;
        }
        if (args['code'] != null) {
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
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '手机号'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('campus-mobile-phone-field')),
        _syntheticPhone,
      );
      await tester.enterText(
        find.byKey(const ValueKey('campus-mobile-sms-field')),
        _syntheticSmsCode,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('campus-mobile-submit')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('campus-mobile-submit')));
      await tester.pump();
      await tester.pump(CampusLoginPolicy.readinessPoll);
      await tester.pumpAndSettle();

      // Official WebView uncovered for multi-account selection.
      expect(
        find.byKey(const ValueKey('campus-login-mobile-form')),
        findsNothing,
      );
      expect(find.text('该手机号绑定了多个校园账号，请在官方页面选择账号完成登录。'), findsOneWidget);

      // Re-opening retains completely independent password + #PM1 secondary SMS flow.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final second = platform.views.last;
      activeTab = 'password';
      phase = 'password';
      second.controller.execute = (source) {
        if (source.contains("querySelector('a#loginByMobile').click()")) {
          activeTab = 'mobile';
          return true;
        }
        if (source.contains("querySelector('a#password_login').click()")) {
          activeTab = 'password';
          return true;
        }
        return second.controller.ready;
      };
      second.controller.executeAsync = view.controller.executeAsync;

      second.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      second.visit(_teachingCas);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-sms-form-0')),
        findsOneWidget,
      );
      await _submitSms(tester, code: _syntheticSmsCode);
      second.controller.ready = true;
      second.visit(_teachingReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [false, true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'save'),
        hasLength(1),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'teaching recovery needs current consent and an exact query purpose',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      var enabled = false;
      mocks.setHandler((call) async {
        if (call.method == 'teachingConsent') {
          return {'hasSaved': true, 'enabled': enabled, 'generation': 9};
        }
        if (call.method == 'takeForRecovery') {
          return {'account': _syntheticAccount, 'password': _syntheticPassword};
        }
        return null;
      });
      final old = await CampusNativeLogin.teachingConsent();
      enabled = true;
      final grant = await CampusNativeLogin.teachingConsent();
      for (final (consent, purpose, url, allowed) in [
        (old, TeachingQueryPurpose.exam, _teachingCas, false),
        (grant, TeachingQueryPurpose.exam, '${_teachingCas}other', false),
        (grant, TeachingQueryPurpose.grade, '$_teachingCas&service=x', false),
        for (final purpose in TeachingQueryPurpose.values)
          (grant, purpose, _teachingCas, true),
      ]) {
        mocks.credentialCalls.clear();
        final view = await _openPage(
          tester,
          platform,
          [],
          recoverSavedCredentials: true,
          teachingQuery: (purpose: purpose, consent: consent),
        );
        var submits = 0;
        view.controller.execute = (source) => _recoveryExecute(view, source);
        view.controller.executeAsync = (_, args) {
          if (args['account'] != null) {
            submits++;
            return true;
          }
          return {'form': 'password', 'error': 'none'};
        };
        view.visit(url);
        await tester.pump();
        await tester.pump();
        view.visit(url);
        await tester.pump();
        expect(submits, allowed ? 1 : 0);
        expect(mocks.credentialCalls.length, allowed ? 1 : 0);
        if (allowed) {
          expect(mocks.credentialCalls.single.method, 'takeForRecovery');
          expect(mocks.credentialCalls.single.arguments, {
            'target': 'teachingQuery',
            'purpose': purpose.name,
            'generation': 9,
            'address': _teachingCas,
          });
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('revocation during a teaching read drops its delayed reply', (
    tester,
  ) async {
    final platform = _installWebPlatform();
    final mocks = _installChannelMocks();
    final pending = Completer<Object?>();
    mocks.setHandler((call) async {
      if (call.method == 'teachingConsent') {
        return {'hasSaved': true, 'enabled': true, 'generation': 4};
      }
      if (call.method == 'takeForRecovery') return pending.future;
      if (call.method == 'setTeachingConsent') return true;
      return null;
    });
    final grant = await CampusNativeLogin.teachingConsent();
    final view = await _openPage(
      tester,
      platform,
      [],
      recoverSavedCredentials: true,
      teachingQuery: (purpose: TeachingQueryPurpose.grade, consent: grant),
    );
    var submits = 0;
    view.controller.execute = (source) => _recoveryExecute(view, source);
    view.controller.executeAsync = (_, args) {
      if (args['account'] != null) submits++;
      return {'form': 'password', 'error': 'none'};
    };
    view.visit(_teachingCas);
    await tester.pump();
    expect(mocks.credentialCalls.last.method, 'takeForRecovery');
    final revoked = CampusNativeLogin.setTeachingConsent(grant, enabled: false);
    expect(grant.authorized, isFalse);
    pending.complete({
      'account': _syntheticAccount,
      'password': _syntheticPassword,
    });
    await tester.pump();
    expect(await revoked, isTrue);
    expect(submits, 0);
    expect(mocks.credentialCalls.last.arguments, {
      'enabled': false,
      'generation': 4,
    });
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'stale teaching authorization cannot be reused across storage changes',
    (tester) async {
      final mocks = _installChannelMocks();
      mocks.setHandler(
        (call) async => call.method == 'teachingConsent'
            ? {'hasSaved': true, 'enabled': true, 'generation': 5}
            : null,
      );
      for (final change in [
        () async {
          await CampusNativeLogin.save(
            const CampusCredentials(
              account: _syntheticAltAccount,
              password: _syntheticNewPassword,
            ),
          );
        },
        CampusNativeLogin.clear,
        CampusNativeLogin.clearWithSession,
      ]) {
        final grant = await CampusNativeLogin.teachingConsent();
        expect(grant.authorized, isTrue);
        await change();
        expect(grant.authorized, isFalse);
        expect(
          await CampusNativeLogin.setTeachingConsent(grant, enabled: true),
          isFalse,
        );
      }
      expect(
        mocks.credentialCalls.where((c) => c.method == 'setTeachingConsent'),
        isEmpty,
      );
      mocks.setHandler(
        (_) async => {'hasSaved': false, 'enabled': true, 'generation': 6},
      );
      await expectLater(
        CampusNativeLogin.teachingConsent(),
        throwsFormatException,
      );
    },
  );

  testWidgets('queued teaching metadata cannot survive a credential clear', (
    tester,
  ) async {
    final mocks = _installChannelMocks();
    final gate = Completer<bool>();
    mocks.setHandler((call) async {
      if (call.method == 'hasSaved') return gate.future;
      if (call.method == 'teachingConsent') {
        return {'hasSaved': true, 'enabled': true, 'generation': 1};
      }
      return null;
    });
    final first = CampusNativeLogin.hasSaved();
    final metadata = expectLater(
      CampusNativeLogin.teachingConsent(),
      throwsFormatException,
    );
    final clearing = CampusNativeLogin.clear();
    gate.complete(true);
    expect(await first, isFalse);
    await metadata;
    await clearing;
    expect(mocks.credentialCalls.map((c) => c.method), ['hasSaved', 'clear']);
  });

  testWidgets(
    'saved recovery submits once for approved classroom and library entries, handles unavailable and unconfirmed',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Approved targets (classroom, library) submit saved credentials once.
      for (final scenario in [
        (
          target: CampusLoginTarget.classroom,
          casUrl: _classroomCas,
          returnUrl: _classroomReturn,
        ),
        (
          target: CampusLoginTarget.library,
          casUrl: _libraryCas,
          returnUrl: _libraryReturn,
        ),
      ]) {
        mocks.credentialCalls.clear();
        mocks.setHandler((call) async {
          if (call.method == 'takeForRecovery') {
            return {
              'account': _syntheticAccount,
              'password': _syntheticPassword,
            };
          }
          return null;
        });
        final outcomes = <bool>[];
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          target: scenario.target,
          recoverSavedCredentials: true,
        );
        var submits = 0;
        ({String? account, String? password})? submittedPair;
        view.controller.execute = (source) => _recoveryExecute(view, source);
        view.controller.executeAsync = (body, args) {
          if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
          if (args['account'] != null) {
            submits++;
            submittedPair = (
              account: args['account'] as String?,
              password: args['password'] as String?,
            );
            return true;
          }
          return {'form': 'password', 'error': 'none'};
        };

        view.visit(scenario.casUrl);
        await tester.pump();
        await tester.pump();
        await tester.pump();

        final takeCalls = mocks.credentialCalls
            .where((c) => c.method == 'takeForRecovery')
            .toList();
        expect(takeCalls, hasLength(1));
        expect(takeCalls.single.arguments, {
          'address': scenario.casUrl,
          'target': scenario.target.name,
        });
        expect(submits, 1);
        expect(submittedPair, (
          account: _syntheticAccount,
          password: _syntheticPassword,
        ));
        expect(
          find.byKey(const ValueKey('campus-login-password-form')),
          findsNothing,
        );
        final tree = tester
            .element(find.byType(CampusLoginPage))
            .toStringDeep();
        expect(tree, isNot(contains(_syntheticAccount)));
        expect(tree, isNot(contains(_syntheticPassword)));

        view.controller.ready = true;
        await _visitDestinationAndSettle(tester, view, scenario.returnUrl);

        expect(outcomes, [true]);
        expect(
          mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
          hasLength(1),
        );
        expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      }

      // 2. Unavailable (null) falls back to manual form without re-reading.
      mocks.credentialCalls.clear();
      mocks.setHandler((call) async => null);
      final unavailableOutcomes = <bool>[];
      final unavailableView = await _openPage(
        tester,
        platform,
        unavailableOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var unavailableSubmits = 0;
      unavailableView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return unavailableView.controller.ready;
        }
        if (args['account'] != null) {
          unavailableSubmits++;
          return true;
        }
        return {'form': 'password', 'error': 'none'};
      };
      unavailableView.visit(_libraryCas, loaded: false);
      await tester.pumpAndSettle();
      unavailableView.visit(_libraryCas, loaded: true);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      expect(unavailableSubmits, 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(unavailableOutcomes, [false]);

      // 3. Unconfirmed submission falls back safely to official page with zero auto-retry.
      mocks.credentialCalls.clear();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {'account': _syntheticAccount, 'password': _syntheticPassword};
        }
        return null;
      });
      final unconfirmedOutcomes = <bool>[];
      final unconfirmedView = await _openPage(
        tester,
        platform,
        unconfirmedOutcomes,
        target: CampusLoginTarget.classroom,
        recoverSavedCredentials: true,
      );
      var unconfirmedSubmits = 0;
      unconfirmedView.controller.execute = (source) =>
          _recoveryExecute(unconfirmedView, source);
      unconfirmedView.controller.executeAsync = (_, args) {
        if (args['account'] != null) {
          unconfirmedSubmits++;
          return false;
        }
        return {'form': 'password', 'error': 'none'};
      };

      unconfirmedView.visit(_classroomCas);
      await tester.pumpAndSettle();

      expect(unconfirmedSubmits, 1);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsNothing,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(unconfirmedOutcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'existing session, unapproved entries, and pre-existing CAS error perform zero takeForRecovery calls',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Existing session on approved targets pops true with zero reads.
      for (final target in [
        CampusLoginTarget.classroom,
        CampusLoginTarget.library,
      ]) {
        mocks.credentialCalls.clear();
        final outcomes = <bool>[];
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          target: target,
          recoverSavedCredentials: true,
        );
        view.controller.ready = true;
        view.controller.execute = (source) => _recoveryExecute(view, source);
        view.controller.executeAsync = (body, _) =>
            body.contains('/ic-web/seatMenu') ? view.controller.ready : null;
        await _visitDestinationAndSettle(tester, view, target.entry);

        expect(outcomes, [true]);
        expect(mocks.credentialCalls, isEmpty);
      }

      // 2. Default recoverSavedCredentials=false on classroom/library performs zero reads.
      for (final scenario in [
        (target: CampusLoginTarget.classroom, casUrl: _classroomCas),
        (target: CampusLoginTarget.library, casUrl: _libraryCas),
      ]) {
        mocks.credentialCalls.clear();
        final outcomes = <bool>[];
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          target: scenario.target,
        );
        view.controller.executeAsync = (_, _) => {
          'form': 'password',
          'error': 'none',
        };
        view.visit(scenario.casUrl);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('campus-login-password-form')),
          findsOneWidget,
        );
        expect(mocks.credentialCalls, isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      // 3. Unapproved targets (teaching, portal, vpn) never read credentials.
      for (final scenario in [
        (target: CampusLoginTarget.teaching, url: _teachingCas),
        (target: CampusLoginTarget.portal, url: _portalCas),
        (target: CampusLoginTarget.vpn, url: CampusLoginTarget.vpn.entry),
      ]) {
        mocks.credentialCalls.clear();
        final outcomes = <bool>[];
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          target: scenario.target,
          recoverSavedCredentials: true,
        );
        view.controller.execute = (source) {
          if (scenario.target == CampusLoginTarget.vpn) {
            return source.contains('统一认证扫码');
          }
          return source.contains('.click()') ? true : false;
        };
        view.controller.executeAsync = (_, _) => {
          'form': 'password',
          'error': 'none',
        };
        view.visit(scenario.url);
        await tester.pumpAndSettle();

        expect(mocks.credentialCalls, isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      // 4. Pre-existing CAS password error blocks auto-recovery.
      mocks.credentialCalls.clear();
      final errorOutcomes = <bool>[];
      final errorView = await _openPage(
        tester,
        platform,
        errorOutcomes,
        target: CampusLoginTarget.classroom,
        recoverSavedCredentials: true,
      );
      errorView.controller.executeAsync = (_, _) => {
        'form': 'password',
        'error': 'invalidPassword',
      };
      errorView.visit(_classroomCas);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      expect(find.text('账号或密码错误，请修改密码后重试。'), findsOneWidget);
      expect(mocks.credentialCalls, isEmpty);
      // A later clean document on this route must not override manual fallback.
      errorView.controller.executeAsync = (_, _) => {
        'form': 'password',
        'error': 'none',
      };
      errorView.visit(_classroomCas);
      await tester.pumpAndSettle();
      expect(mocks.credentialCalls, isEmpty);
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'recovery expiring in the credential queue cannot read or retry later',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final gate = Completer<bool>();
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return gate.future;
        return null;
      });
      final view = await _openPage(
        tester,
        platform,
        <bool>[],
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      final blockingRead = CampusNativeLogin.hasSaved();
      var submissions = 0;
      view.controller.executeAsync = (_, args) {
        if (args['account'] != null) submissions++;
        return {'form': 'password', 'error': 'none'};
      };
      view.visit(_libraryCas, loaded: false);
      await tester.pump();
      await tester.pump();
      expect(find.text('正在读取并自动登录'), findsOneWidget);
      await tester.pump(CampusLoginPolicy.asyncReadinessTimeout);
      await tester.pump();
      final password = find.byKey(const ValueKey('campus-login-password-form'));
      expect(password, findsOneWidget);
      gate.complete(true);
      await tester.pump();
      expect(await blockingRead, isTrue);
      view.visit(_libraryCas);
      await tester.pumpAndSettle();
      expect(mocks.credentialCalls.map((call) => call.method), ['hasSaved']);
      expect(submissions, 0);
      expect(password, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'late takeForRecovery after cancel, route cover, navigation, method switch, clear, or background performs zero submit and resume never retries',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      Future<
        ({
          CampusLoginTestView view,
          List<bool> outcomes,
          Completer<Map<Object?, Object?>?> gate,
          int Function() submits,
        })
      >
      startPendingRecovery({
        CampusLoginTarget target = CampusLoginTarget.classroom,
        String? casUrl,
      }) async {
        mocks.credentialCalls.clear();
        final gate = Completer<Map<Object?, Object?>?>();
        mocks.setHandler((call) async {
          if (call.method == 'takeForRecovery') return gate.future;
          return null;
        });
        final outcomes = <bool>[];
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          target: target,
          recoverSavedCredentials: true,
        );
        var submits = 0;
        var activeTab = 'password';
        view.controller.execute = (source) => _recoveryExecute(
          view,
          source,
          onSelect: (s) {
            if (s.contains("querySelector('a#qrcode_login').click()")) {
              activeTab = 'qr';
              return true;
            }
            if (s.contains("querySelector('a#password_login').click()")) {
              activeTab = 'password';
              return true;
            }
            return s.contains('.click()')
                ? view.controller.hasTabs
                : view.controller.ready;
          },
        );
        view.controller.executeAsync = (body, args) {
          if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
          if (activeTab == 'qr') {
            return {
              'form': 'qr',
              'qrState': 'ready',
              'qrDataUrl': _syntheticPngDataUrl(),
            };
          }
          if (args['account'] != null) {
            submits++;
            return true;
          }
          return {'form': 'password', 'error': 'none'};
        };
        view.visit(casUrl ?? _classroomCas);
        await tester.pump();
        await tester.pump();
        expect(
          mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
          hasLength(1),
        );
        return (
          view: view,
          outcomes: outcomes,
          gate: gate,
          submits: () => submits,
        );
      }

      const syntheticPair = {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
      };

      // 1. Cancel while takeForRecovery is pending.
      final cancelRun = await startPendingRecovery();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      cancelRun.gate.complete(syntheticPair);
      await tester.pumpAndSettle();
      expect(cancelRun.outcomes, [false]);
      expect(cancelRun.submits(), 0);

      // 2. Covering route pushed and popped while takeForRecovery is pending.
      final routeRun = await startPendingRecovery();
      Navigator.of(tester.element(find.byType(CampusLoginPage))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('遮挡页面')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('遮挡页面'), findsOneWidget);
      routeRun.gate.complete(syntheticPair);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(routeRun.submits(), 0);
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 3. Navigation to a new document while takeForRecovery is pending.
      final navRun = await startPendingRecovery();
      navRun.view.visit(_classroomCas);
      await tester.pump();
      navRun.gate.complete(syntheticPair);
      await tester.pumpAndSettle();
      expect(navRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 4. Switching login method while takeForRecovery is pending and back.
      final switchRun = await startPendingRecovery();
      await tester.tap(find.widgetWithText(ChoiceChip, '企业微信扫码'));
      await tester.pumpAndSettle();
      switchRun.gate.complete(syntheticPair);
      await tester.pumpAndSettle();
      expect(switchRun.submits(), 0);
      expect(
        find.byKey(const ValueKey('campus-login-qr-form')),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, '账号密码'));
      await tester.pumpAndSettle();
      expect(switchRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 5. Independent credential clear while takeForRecovery is pending.
      final clearRun = await startPendingRecovery(
        target: CampusLoginTarget.library,
        casUrl: _libraryCas,
      );
      final clearFuture = CampusNativeLogin.clear();
      await tester.pump();
      clearRun.gate.complete(syntheticPair);
      await tester.pump();
      await clearFuture;
      await tester.pumpAndSettle();
      expect(clearRun.submits(), 0);
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 6. School session clear while takeForRecovery is pending.
      final sessionRun = await startPendingRecovery();
      await tester.runAsync(() async {
        final clearSessionFuture = ProviderContainer.test()
            .read(schoolSessionControllerProvider)
            .clearSession();
        sessionRun.gate.complete(syntheticPair);
        await clearSessionFuture;
      });
      await tester.pumpAndSettle();
      expect(sessionRun.submits(), 0);
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 7. Backgrounding blocks late recovery and resume never retries.
      _registerLifecycleTearDown(tester);
      final lifecycleRun = await startPendingRecovery();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      lifecycleRun.gate.complete(syntheticPair);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(lifecycleRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'saved recovery wrong password shows manual feedback without prefill or auto-retry and supports manual update',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {'account': _syntheticAccount, 'password': _syntheticPassword};
        }
        return null;
      });
      final outcomes = <bool>[];
      final view = await _openPage(
        tester,
        platform,
        outcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var passwordError = 'none';
      var submits = 0;
      view.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
        if (args['account'] != null) {
          submits++;
          passwordError = args['password'] == _syntheticNewPassword
              ? 'none'
              : 'invalidPassword';
          return true;
        }
        return {'form': 'password', 'error': passwordError};
      };

      view.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(submits, 1);

      // CAS reloads with password error: show empty manual form with error notice.
      view.visit(_libraryCas);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      expect(find.text('账号或密码错误，请修改密码后重试。'), findsOneWidget);
      final accountField = tester.widget<TextField>(
        find.byKey(const ValueKey('campus-password-account-field')),
      );
      final passwordField = tester.widget<TextField>(
        find.byKey(const ValueKey('campus-password-password-field')),
      );
      expect(accountField.controller!.text, isEmpty);
      expect(passwordField.controller!.text, isEmpty);
      final tree = tester.element(find.byType(CampusLoginPage)).toStringDeep();
      expect(tree, isNot(contains(_syntheticAccount)));
      expect(tree, isNot(contains(_syntheticPassword)));
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(submits, 1);
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // Manual update with remember checked saves updated pair once on ST return.
      await _submitPassword(
        tester,
        account: _syntheticAccount,
        password: _syntheticNewPassword,
        remember: true,
      );
      view.controller.ready = true;
      view.visit(_libraryReturn);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(submits, 2);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      final saves = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(saves, hasLength(1));
      expect(saves.single.arguments, {
        'account': _syntheticAccount,
        'password': _syntheticNewPassword,
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'saved recovery continues into same-attempt SMS challenge (including fast redirect) with zero re-save',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {'account': _syntheticAccount, 'password': _syntheticPassword};
        }
        return null;
      });

      // 1. Fast redirect into SMS challenge before perform reply completes
      // (both confirmed and lost-reply unconfirmed automatic attempts).
      for (final lostReply in [false, true]) {
        mocks.credentialCalls.clear();
        final outcomes = <bool>[];
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          target: CampusLoginTarget.classroom,
          recoverSavedCredentials: true,
        );
        var phase = 'password';
        var smsError = 'none';
        var smsSubmits = 0;
        final submittedCodes = <String?>[];
        final performGate = Completer<bool>();
        view.controller.execute = (source) => _recoveryExecute(view, source);
        view.controller.executeAsync = (_, args) {
          if (args['account'] != null) {
            phase = 'sms';
            view.visit('https://cas.bucm.edu.cn/cas/login');
            return performGate.future;
          }
          if (args['code'] != null) {
            smsSubmits++;
            final code = args['code'] as String?;
            submittedCodes.add(code);
            if (code == _syntheticAltSmsCode) {
              smsError = 'invalidSmsCode';
            } else {
              smsError = 'none';
            }
            return true;
          }
          if (phase == 'sms') {
            return {
              'form': 'sms',
              'error': smsError,
              'maskedPhone': _syntheticMaskedPhone,
              'smsSent': true,
            };
          }
          return {'form': 'password', 'error': 'none'};
        };

        view.visit(_classroomCas);
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const ValueKey('campus-login-sms-form-0')),
          findsOneWidget,
        );
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.text('验证码已发送至 $_syntheticMaskedPhone'), findsOneWidget);

        if (lostReply) {
          performGate.completeError(PlatformException(code: 'NAV'));
        } else {
          performGate.complete(true);
        }
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('campus-login-sms-form-0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('campus-login-open-official')),
          findsOneWidget,
        );
        expect(find.byType(ChoiceChip), findsNothing);

        if (lostReply) {
          await _submitSms(tester, code: _syntheticAltSmsCode);
          await tester.pump(CampusLoginPolicy.readinessPoll);
          await tester.pumpAndSettle();
          expect(find.text('短信验证码错误，请核对后重试。'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('campus-login-sms-form-1')),
            findsOneWidget,
          );
        }

        await _submitSms(tester, code: _syntheticSmsCode);
        view.controller.ready = true;
        await _visitDestinationAndSettle(tester, view, _classroomReturn);

        expect(outcomes, [true]);
        expect(smsSubmits, lostReply ? 2 : 1);
        expect(
          submittedCodes,
          lostReply
              ? [_syntheticAltSmsCode, _syntheticSmsCode]
              : [_syntheticSmsCode],
        );
        expect(
          mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
          hasLength(1),
        );
        expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      }

      // 2. Standard post-submit SMS challenge on library with zero re-save.
      mocks.credentialCalls.clear();
      final libOutcomes = <bool>[];
      final libView = await _openPage(
        tester,
        platform,
        libOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var libPhase = 'password';
      var libSmsSubmits = 0;
      final libSubmittedCodes = <String?>[];
      libView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) return libView.controller.ready;
        if (args['account'] != null) {
          libPhase = 'sms';
          return true;
        }
        if (args['code'] != null) {
          libSmsSubmits++;
          libSubmittedCodes.add(args['code'] as String?);
          return true;
        }
        if (libPhase == 'sms') {
          return {
            'form': 'sms',
            'error': 'none',
            'maskedPhone': _syntheticMaskedPhone,
            'smsSent': true,
          };
        }
        return {'form': 'password', 'error': 'none'};
      };

      libView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      libView.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('campus-login-sms-form-0')),
        findsOneWidget,
      );
      await _submitSms(tester, code: _syntheticSmsCode);
      libView.controller.ready = true;
      libView.visit(_libraryReturn);
      await tester.pumpAndSettle();

      expect(libOutcomes, [true]);
      expect(libSmsSubmits, 1);
      expect(libSubmittedCodes, [_syntheticSmsCode]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'CampusLoginPage hides WebView behind SchoolPageLoadingView on initial load and post-login inspection until opened manually',
    (tester) async {
      final platform = _installWebPlatform();
      _installChannelMocks();
      final outcomes = <bool>[];
      final view = await _openPage(
        tester,
        platform,
        outcomes,
        target: CampusLoginTarget.teaching,
      );
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('正在连接学校统一身份认证…'), findsOneWidget);
      final initialIgnore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byType(InAppWebView),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(initialIgnore.ignoring, isTrue);
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsOneWidget,
      );

      view.controller.executeAsync = (_, _) => null;
      view.visit(_teachingReturn);
      await tester.pump();
      expect(find.text('正在确认学校登录状态'), findsOneWidget);
      final redirectIgnore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byType(InAppWebView),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(redirectIgnore.ignoring, isTrue);

      await tester.tap(
        find.byKey(const ValueKey('campus-login-open-official')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsNothing,
      );
      final manualIgnore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byType(InAppWebView),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(manualIgnore.ignoring, isFalse);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
