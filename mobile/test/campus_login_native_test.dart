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
    return switch (call.method) {
      'hasSaved' => false,
      'confirmRecovery' => true,
      'releaseUnsubmitted' => true,
      _ => null,
    };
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
  addTearDown(() async {
    if (find.byType(CampusLoginPage).evaluate().isEmpty) return;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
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
  final submit = find.byKey(const ValueKey('campus-password-submit'));
  await tester.ensureVisible(submit);
  await tester.pump();
  await tester.tap(submit);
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

Future<
  ({
    CampusLoginTestView view,
    List<bool> outcomes,
    Completer<Map<Object?, Object?>?> gate,
    int Function() submits,
  })
>
_startPendingSavedRecovery(
  WidgetTester tester,
  CampusLoginTestPlatform platform, {
  required List<_RecordedChannelCall> credentialCalls,
  required void Function(Future<Object?> Function(MethodCall call)? handler)
  setHandler,
  CampusLoginTarget target = CampusLoginTarget.library,
  String? casUrl,
}) async {
  credentialCalls.clear();
  final gate = Completer<Map<Object?, Object?>?>();
  setHandler((call) async {
    if (call.method == 'takeForRecovery') return gate.future;
    if (call.method == 'releaseUnsubmitted' ||
        call.method == 'confirmRecovery') {
      return true;
    }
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
  view.controller.execute = (source) => _recoveryExecute(view, source);
  view.controller.executeAsync = (body, args) {
    if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
    if (args['account'] != null) {
      submits++;
      return true;
    }
    return {'form': 'password', 'error': 'none'};
  };
  view.visit(
    casUrl ??
        (target == CampusLoginTarget.classroom ? _classroomCas : _libraryCas),
  );
  await tester.pump();
  await tester.pump();
  expect(
    credentialCalls.where((c) => c.method == 'takeForRecovery'),
    hasLength(1),
  );
  return (view: view, outcomes: outcomes, gate: gate, submits: () => submits);
}

void _expectWebHidden() {
  expect(find.byType(InAppWebView, skipOffstage: false), findsOneWidget);
  expect(find.byType(InAppWebView), findsNothing);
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

  for (final reduced in [false, true]) {
    testWidgets(
      '3B native SMS handoff keeps WebView hidden, reduced $reduced',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final platform = _installWebPlatform();
        _installChannelMocks();
        final view = await _openPage(tester, platform, <bool>[]);
        var challenge = false;
        view.controller.executeAsync = (body, args) {
          if (args['account'] != null) {
            challenge = true;
            return true;
          }
          return {'form': challenge ? 'sms' : 'password', 'error': 'none'};
        };
        view.visit(_teachingCas);
        await tester.pumpAndSettle();
        _expectWebHidden();
        await _submitPassword(tester);
        view.visit('https://cas.bucm.edu.cn/cas/login');
        await tester.pump();
        _expectWebHidden();
        await tester.pump();
        _expectWebHidden();
        final switcher = find.byKey(
          const ValueKey('campus-login-form-switcher'),
        );
        final sms = find.byKey(const ValueKey('campus-login-sms-form-0'));
        const password = ValueKey('campus-login-password-form');
        expect(sms, findsOneWidget);
        expect(find.byKey(password, skipOffstage: false), findsNothing);
        final fade = find.descendant(
          of: switcher,
          matching: find.ancestor(
            of: sms,
            matching: find.byType(FadeTransition),
          ),
        );
        if (reduced) {
          expect(
            tester.widget<AnimatedSwitcher>(switcher).duration,
            Duration.zero,
          );
          expect(fade, findsNothing);
        } else {
          await tester.pump(const Duration(milliseconds: 60));
          _expectWebHidden();
          expect(
            tester.widget<FadeTransition>(fade).opacity.value,
            inExclusiveRange(0, 1),
          );
        }
        await tester.pumpAndSettle();
        expect(find.byKey(password, skipOffstage: false), findsNothing);
        _expectWebHidden();
      },
    );
  }

  testWidgets('3B delayed QR probe never exposes the web layer', (
    tester,
  ) async {
    final platform = _installWebPlatform();
    _installChannelMocks();
    final view = await _openPage(tester, platform, <bool>[]);
    final qr = Completer<Object?>();
    var scanning = false;
    view.controller.execute = (source) {
      if (source.contains("querySelector('a#qrcode_login').click()")) {
        scanning = true;
        return true;
      }
      return source.contains("querySelector('a#password_login').click()");
    };
    view.controller.executeAsync = (_, _) =>
        scanning ? qr.future : {'form': 'password', 'error': 'none'};
    view.visit(_teachingCas);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '企业微信扫码'));
    await tester.pump();
    await tester.pump();
    _expectWebHidden();
    expect(
      find.byKey(
        const ValueKey('campus-login-password-form'),
        skipOffstage: false,
      ),
      findsNothing,
    );
    qr.complete({'form': 'qr', 'qrState': 'expired'});
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    _expectWebHidden();
    final form = find.byKey(const ValueKey('campus-login-qr-form'));
    final opacity = find.ancestor(
      of: form,
      matching: find.byWidgetPredicate(
        (w) => w is Opacity && w.alwaysIncludeSemantics,
      ),
    );
    expect(tester.widget<Opacity>(opacity).opacity, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(opacity).opacity, 1);
    _expectWebHidden();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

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
    _expectWebHidden();
    expect(view.controller.scripts, isNotEmpty);
    expect(view.controller.loads, isEmpty);
    view.controller.ready = true;
    view.visit(SchoolEndpoints.classroom);
    await tester.pump();
    _expectWebHidden();
    expect(outcomes, isEmpty);
    expect(view.controller.loads, [SchoolEndpoints.classroomCourses]);
    view.params.onLoadStop?.call(view.web, WebUri(SchoolEndpoints.classroom));
    // Let the previous document's pending poll wake after navigation.
    await tester.pump(CampusLoginPolicy.readinessPoll);
    _expectWebHidden();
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

  testWidgets('live landing still allows explicit official page access', (
    tester,
  ) async {
    final platform = _installWebPlatform();
    _installChannelMocks();
    final outcomes = <bool>[];
    final view = await _openPage(
      tester,
      platform,
      outcomes,
      target: CampusLoginTarget.classroom,
      classroomLive: true,
    );
    await tester.pump(const Duration(milliseconds: 550));
    view.visit(SchoolEndpoints.classroom, loaded: false);
    await tester.pump();
    _expectWebHidden();
    await tester.tap(find.byKey(const ValueKey('campus-login-open-official')));
    await tester.pump(CampusLoginPolicy.readinessPoll);
    expect(find.byType(InAppWebView), findsOneWidget);
    expect(platform.views.single, same(view));
    expect(outcomes, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(outcomes, [false]);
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
      final submit = find.byKey(const ValueKey('campus-password-submit'));
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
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
      final submit = find.byKey(const ValueKey('campus-password-submit'));
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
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

  testWidgets('live CAS stays manual even if recovery is requested', (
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
      recoverSavedCredentials: true,
    );
    view.controller.executeAsync = (_, args) => {
      'form': 'password',
      'error': 'none',
    };
    view.visit(SchoolEndpoints.classroomLiveCas);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('campus-password-account-field')),
      findsOneWidget,
    );
    expect(mocks.credentialCalls, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(outcomes, [false]);
  });

  testWidgets('paused teaching grant stays visible only in settings', (
    tester,
  ) async {
    final mocks = _installChannelMocks();
    mocks.setHandler((call) async {
      if (call.method != 'teachingConsent') return null;
      final args = call.arguments;
      final readyOnly = args is Map && args['requireReady'] == true;
      return {'hasSaved': !readyOnly, 'enabled': !readyOnly, 'generation': 1};
    });
    expect((await CampusNativeLogin.teachingConsent()).enabled, isTrue);
    expect(await CampusNativeLogin.teachingConsentForRecovery(), isNull);
    expect(mocks.credentialCalls.map((c) => c.method), [
      'teachingConsent',
      'teachingConsent',
    ]);
  });

  testWidgets(
    'generic and authorized teaching requests never share readiness',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'teachingConsent') {
          return {'hasSaved': true, 'enabled': true, 'generation': 2};
        }
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-query',
          };
        }
        return call.method == 'confirmRecovery';
      });
      final grant = await CampusNativeLogin.teachingConsentForRecovery();
      final query = (purpose: TeachingQueryPurpose.exam, consent: grant!);
      for (final authorized in [false, true]) {
        mocks.credentialCalls.clear();
        final outcomes = <bool>[];
        final before = platform.views.length;
        final view = await _openPage(
          tester,
          platform,
          outcomes,
          recoverSavedCredentials: authorized,
          teachingQuery: authorized ? query : null,
        );
        await tester.pump(const Duration(milliseconds: 350));
        final other = openCampusLogin(
          tester.element(find.byType(CampusLoginPage)),
          target: CampusLoginTarget.teaching,
          reason: '并发登录',
          recoverSavedCredentials: !authorized,
          teachingQuery: authorized ? null : query,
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
        view.visit(_teachingCas);
        await tester.pump();
        await tester.pump();
        expect(submits, authorized ? 1 : 0);
        view.controller.ready = true;
        await _visitDestinationAndSettle(tester, view, _teachingReturn);
        expect(outcomes, [true]);
        expect(await other, isFalse);
        expect(platform.views, hasLength(before + 1));
        expect(
          mocks.credentialCalls.map((call) => call.method),
          authorized ? ['takeForRecovery', 'confirmRecovery'] : <String>[],
        );
        if (authorized) {
          expect(mocks.credentialCalls.last.arguments, {
            'reservation': 'synthetic-query',
          });
        }
      }
    },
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
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-teaching',
          };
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
      'reservation': 'synthetic-revoked',
    });
    await tester.pump();
    expect(await revoked, isTrue);
    expect(submits, 0);
    expect(mocks.credentialCalls.map((call) => call.method), [
      'teachingConsent',
      'takeForRecovery',
      'setTeachingConsent',
    ]);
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
        final reservation = 'synthetic-res-${scenario.target.name}';
        mocks.setHandler((call) async {
          if (call.method == 'takeForRecovery') {
            return {
              'account': _syntheticAccount,
              'password': _syntheticPassword,
              'reservation': reservation,
            };
          }
          if (call.method == 'confirmRecovery') {
            return true;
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
        final confirmCalls = mocks.credentialCalls
            .where((c) => c.method == 'confirmRecovery')
            .toList();
        expect(confirmCalls, hasLength(1));
        expect(confirmCalls.single.arguments, {'reservation': reservation});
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
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-unconfirmed',
          };
        }
        if (call.method == 'confirmRecovery') return true;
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
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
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
        'reservation': 'synthetic-res-pending',
      };

      // 1. Cancel while takeForRecovery is pending.
      final cancelRun = await startPendingRecovery();
      await tester.pump(const Duration(milliseconds: 550));
      _expectWebHidden();
      await tester.binding.handlePopRoute();
      await tester.pump();
      cancelRun.view.params.onLoadStop?.call(
        cancelRun.view.web,
        WebUri(_classroomCas),
      );
      await tester.pump(const Duration(milliseconds: 16));
      _expectWebHidden();
      await tester.pump(const Duration(milliseconds: 48));
      _expectWebHidden();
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
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-wrong-pass',
          };
        }
        if (call.method == 'confirmRecovery') return true;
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
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // Manual update with remember checked saves updated pair once on ST return.
      final revisionBeforeSave = CampusNativeLogin.revision;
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
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      final saves = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(saves, hasLength(1));
      expect(saves.single.arguments, {
        'account': _syntheticAccount,
        'password': _syntheticNewPassword,
      });
      expect(CampusNativeLogin.revision, revisionBeforeSave + 1);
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
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-sms',
          };
        }
        if (call.method == 'confirmRecovery') return true;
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
        final confirmCalls = mocks.credentialCalls
            .where((c) => c.method == 'confirmRecovery')
            .toList();
        expect(confirmCalls, hasLength(1));
        expect(confirmCalls.single.arguments, {
          'reservation': 'synthetic-res-sms',
        });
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
      final libConfirmCalls = mocks.credentialCalls
          .where((c) => c.method == 'confirmRecovery')
          .toList();
      expect(libConfirmCalls, hasLength(1));
      expect(libConfirmCalls.single.arguments, {
        'reservation': 'synthetic-res-sms',
      });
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
      _expectWebHidden();
      final initialIgnore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byType(InAppWebView, skipOffstage: false),
              matching: find.byType(IgnorePointer, skipOffstage: false),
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
      _expectWebHidden();
      final redirectIgnore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byType(InAppWebView, skipOffstage: false),
              matching: find.byType(IgnorePointer, skipOffstage: false),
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

  testWidgets(
    'openCampusLogin coordinates concurrent same-target and cross-target requests, blocks background/covered opens, and never re-pops on cancel',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      _registerLifecycleTearDown(tester);
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-concurrent',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });

      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Concurrent same-target + cross-target requests open only 1 route and submit once.
      final sameA = openCampusLogin(
        hostContext,
        target: CampusLoginTarget.library,
        reason: '图书馆并发请求 A',
        recoverSavedCredentials: true,
      );
      final sameB = openCampusLogin(
        hostContext,
        target: CampusLoginTarget.library,
        reason: '图书馆并发请求 B',
        recoverSavedCredentials: true,
      );
      final crossClassroom = openCampusLogin(
        hostContext,
        target: CampusLoginTarget.classroom,
        reason: '录播并发请求',
        recoverSavedCredentials: true,
      );
      var crossDone = false;
      unawaited(crossClassroom.then((_) => crossDone = true));
      await tester.pump();
      await tester.pump();

      expect(platform.views, hasLength(1));
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(crossDone, isFalse);

      final view = platform.views.single;
      var submits = 0;
      view.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
        if (args['account'] != null) {
          submits++;
          return true;
        }
        return {'form': 'password', 'error': 'none'};
      };
      view.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(submits, 1);

      view.controller.ready = true;
      view.visit(_libraryReturn);
      await tester.pumpAndSettle();

      expect(await sameA, isTrue);
      expect(await sameB, isTrue);
      expect(await crossClassroom, isFalse);
      expect(platform.views, hasLength(1));
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        hasLength(1),
      );

      // 2. Cancelling active login settles all waiters with false and never re-pops.
      mocks.credentialCalls.clear();
      final cancelPrimary = openCampusLogin(
        hostContext,
        target: CampusLoginTarget.classroom,
        reason: '录播主请求',
      );
      final cancelSame = openCampusLogin(
        hostContext,
        target: CampusLoginTarget.classroom,
        reason: '录播同目标等待者',
      );
      final cancelCross = openCampusLogin(
        hostContext,
        target: CampusLoginTarget.library,
        reason: '图书馆异目标等待者',
      );
      await tester.pump();
      await tester.pump();
      expect(platform.views, hasLength(2));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(await cancelPrimary, isFalse);
      expect(await cancelSame, isFalse);
      expect(await cancelCross, isFalse);
      expect(platform.views, hasLength(2));
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(mocks.credentialCalls, isEmpty);

      // 3. Backgrounded app and covered route cannot open CampusLoginPage.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(
        await openCampusLogin(
          hostContext,
          target: CampusLoginTarget.library,
          reason: '后台调用',
          recoverSavedCredentials: true,
        ),
        isFalse,
      );
      expect(platform.views, hasLength(2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      Navigator.of(hostContext).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('前景遮挡页')),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        await openCampusLogin(
          hostContext,
          target: CampusLoginTarget.library,
          reason: '被遮挡路由调用',
          recoverSavedCredentials: true,
        ),
        isFalse,
      );
      expect(platform.views, hasLength(2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'fast ST return before JS perform reply confirms recovery only after ready exit, never when not ready or cancelled',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Matching ST return does not confirm recovery while destination is not ready or after failure/cancel.
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-auth-first',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });
      final authFirstOutcomes = <bool>[];
      final authFirstView = await _openPage(
        tester,
        platform,
        authFirstOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      authFirstView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) return false;
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      authFirstView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      authFirstView.visit(_libraryReturn);
      await tester.pump();
      await tester.pump();
      expect(authFirstOutcomes, isEmpty);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      authFirstView.failLoad(_libraryReturn);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(authFirstOutcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );

      // 2. Fast ST return arrives before JS perform resolves true (even with ready=true).
      mocks.credentialCalls.clear();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-fast-ok',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });
      final fastOkOutcomes = <bool>[];
      final fastOkView = await _openPage(
        tester,
        platform,
        fastOkOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      final fastOkGate = Completer<bool>();
      fastOkView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return fastOkView.controller.ready;
        }
        if (args['account'] != null) return fastOkGate.future;
        return {'form': 'password', 'error': 'none'};
      };
      fastOkView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      fastOkView.controller.ready = true;
      fastOkView.visit(_libraryReturn);
      await tester.pump();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(fastOkOutcomes, isEmpty);

      fastOkGate.complete(true);
      await tester.pumpAndSettle();
      expect(fastOkOutcomes, [true]);
      final fastOkConfirms = mocks.credentialCalls
          .where((c) => c.method == 'confirmRecovery')
          .toList();
      expect(fastOkConfirms, hasLength(1));
      expect(fastOkConfirms.single.arguments, {
        'reservation': 'synthetic-res-fast-ok',
      });

      // 3. Fast ST return arrives before JS perform reply is lost to navigation.
      mocks.credentialCalls.clear();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-fast-nav',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });
      await tester.runAsync(() async {
        rootBundle.evict('assets/classroom.js');
        await rootBundle.loadString('assets/classroom.js');
      });
      final fastNavOutcomes = <bool>[];
      final fastNavView = await _openPage(
        tester,
        platform,
        fastNavOutcomes,
        target: CampusLoginTarget.classroom,
        recoverSavedCredentials: true,
      );
      final fastNavGate = Completer<bool>();
      final firstSnapshot = Completer<void>.sync();
      fastNavView.controller.execute = (source) {
        final value = _recoveryExecute(fastNavView, source);
        if (source.contains('"action":"snapshot"') &&
            !firstSnapshot.isCompleted) {
          firstSnapshot.complete();
        }
        return value;
      };
      fastNavView.controller.executeAsync = (_, args) {
        if (args['account'] != null) return fastNavGate.future;
        return {'form': 'password', 'error': 'none'};
      };
      fastNavView.visit(_classroomCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      fastNavView.visit(_classroomReturn);
      await tester.runAsync(
        () => firstSnapshot.future.timeout(const Duration(seconds: 2)),
      );
      await tester.pump();
      fastNavGate.completeError(PlatformException(code: 'NAV'));
      await tester.pump();
      await tester.pump();

      expect(fastNavOutcomes, isEmpty);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(find.text('正在确认学校登录状态'), findsOneWidget);

      fastNavView.controller.ready = true;
      await tester.pump(CampusLoginPolicy.readinessPoll);
      await tester.pumpAndSettle();
      expect(fastNavOutcomes, [true]);
      final fastNavConfirms = mocks.credentialCalls
          .where((c) => c.method == 'confirmRecovery')
          .toList();
      expect(fastNavConfirms, hasLength(1));
      expect(fastNavConfirms.single.arguments, {
        'reservation': 'synthetic-res-fast-nav',
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'SMS wait, cancel, and expiry during saved recovery perform zero confirmRecovery and ignore late ST returns',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-sms-stop',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });

      // 1. SMS wait then cancel + late ST return -> zero confirmRecovery.
      final cancelOutcomes = <bool>[];
      final cancelView = await _openPage(
        tester,
        platform,
        cancelOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var phase = 'password';
      cancelView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return cancelView.controller.ready;
        }
        if (args['account'] != null) {
          phase = 'sms';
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
      cancelView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      cancelView.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('campus-login-sms-form-0')),
        findsOneWidget,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      await tester.tap(find.byKey(const ValueKey('campus-sms-cancel')));
      await tester.pump();
      cancelView.controller.ready = true;
      cancelView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(cancelOutcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // 2. SMS expired discards attempt so late ST return performs zero confirmRecovery.
      mocks.credentialCalls.clear();
      final expiredOutcomes = <bool>[];
      final expiredView = await _openPage(
        tester,
        platform,
        expiredOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var expiredPhase = 'password';
      expiredView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return expiredView.controller.ready;
        }
        if (args['account'] != null) {
          expiredPhase = 'sms';
          return true;
        }
        if (expiredPhase == 'sms') {
          return {
            'form': 'sms',
            'error': 'smsExpired',
            'maskedPhone': _syntheticMaskedPhone,
            'smsSent': false,
          };
        }
        return {'form': 'password', 'error': 'none'};
      };
      expiredView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expiredView.visit('https://cas.bucm.edu.cn/cas/login');
      await tester.pumpAndSettle();
      expect(find.text('短信验证码或本次验证已过期，请取消后重新登录。'), findsOneWidget);

      expiredView.controller.ready = true;
      expiredView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(expiredOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'backgrounding during native probe or pending perform blocks auto-recovery, late confirmRecovery, late save, and background pop',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      _registerLifecycleTearDown(tester);
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-bg',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });

      // 1. Background while initial native probe is pending blocks takeForRecovery and leaves manual form usable.
      final probeOutcomes = <bool>[];
      final probeView = await _openPage(
        tester,
        platform,
        probeOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      final probeGate = Completer<Object?>();
      var probeSubmits = 0;
      probeView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return probeView.controller.ready;
        }
        if (args['account'] != null) {
          probeSubmits++;
          return true;
        }
        return probeGate.isCompleted
            ? {'form': 'password', 'error': 'none'}
            : probeGate.future;
      };
      probeView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      probeGate.complete({'form': 'password', 'error': 'none'});
      await tester.pump();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        isEmpty,
      );
      expect(probeSubmits, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        isEmpty,
      );
      expect(probeSubmits, 0);
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 2. Background while automatic recovery perform is pending blocks confirmRecovery and background pop.
      mocks.credentialCalls.clear();
      final autoOutcomes = <bool>[];
      final autoView = await _openPage(
        tester,
        platform,
        autoOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      final autoPerformGate = Completer<bool>();
      autoView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) return autoView.controller.ready;
        if (args['account'] != null) return autoPerformGate.future;
        return {'form': 'password', 'error': 'none'};
      };
      autoView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      autoPerformGate.complete(true);
      autoView.controller.ready = true;
      autoView.visit(_libraryReturn);
      await tester.pump();
      await tester.pump();

      expect(autoOutcomes, isEmpty);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(autoOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // 3. Background while manual remember-checked perform is pending blocks late save.
      mocks.credentialCalls.clear();
      final manualOutcomes = <bool>[];
      final manualView = await _openPage(
        tester,
        platform,
        manualOutcomes,
        target: CampusLoginTarget.teaching,
      );
      final manualPerformGate = Completer<bool>();
      manualView.controller.executeAsync = (_, args) {
        if (args['account'] != null) return manualPerformGate.future;
        return {'form': 'password', 'error': 'none'};
      };
      manualView.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      manualPerformGate.complete(true);
      manualView.controller.ready = true;
      manualView.visit(_teachingReturn);
      await tester.pump();
      expect(manualOutcomes, isEmpty);
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(manualOutcomes, [true]);
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'credential clear, account switch, and session logout discard active attempts while distinguishing clear from logout and preserving manual login',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-revoke',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });

      // 1. Independent credential clear preserves schoolSessionEpoch, discards recovery attempt, and keeps manual login usable.
      final clearOutcomes = <bool>[];
      final clearView = await _openPage(
        tester,
        platform,
        clearOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      clearView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return clearView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      clearView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final epochBeforeClear = schoolSessionEpoch.capture();
      final revBeforeClear = CampusNativeLogin.revision;
      await CampusNativeLogin.clear();
      await tester.pump();
      expect(schoolSessionEpoch.isCurrent(epochBeforeClear), isTrue);
      expect(CampusNativeLogin.revision, revBeforeClear + 1);

      clearView.controller.ready = true;
      clearView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(clearOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // 2. Account switch (external save incrementing revision) discards in-flight recovery attempt.
      mocks.credentialCalls.clear();
      final switchOutcomes = <bool>[];
      final switchView = await _openPage(
        tester,
        platform,
        switchOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      switchView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return switchView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      switchView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final revBeforeSwitch = CampusNativeLogin.revision;
      expect(
        await CampusNativeLogin.save(
          const CampusCredentials(
            account: _syntheticAltAccount,
            password: _syntheticNewPassword,
          ),
        ),
        isTrue,
      );
      expect(CampusNativeLogin.revision, revBeforeSwitch + 1);
      await tester.pump();

      switchView.controller.ready = true;
      switchView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(switchOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'save'),
        hasLength(1),
      );

      // 3. Full session logout invalidates both epoch and revision and blocks late completion/confirmation.
      mocks.credentialCalls.clear();
      final logoutOutcomes = <bool>[];
      final logoutView = await _openPage(
        tester,
        platform,
        logoutOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      logoutView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return logoutView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      logoutView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final epochBeforeLogout = schoolSessionEpoch.capture();
      final revBeforeLogout = CampusNativeLogin.revision;
      await tester.runAsync(
        () => ProviderContainer.test()
            .read(schoolSessionControllerProvider)
            .clearSession(),
      );
      await tester.pumpAndSettle();
      expect(schoolSessionEpoch.isCurrent(epochBeforeLogout), isFalse);
      expect(CampusNativeLogin.revision, greaterThan(revBeforeLogout));
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);

      logoutView.controller.ready = true;
      logoutView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(logoutOutcomes, isEmpty);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(logoutOutcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'valid session/SSO, QR scan, mobile login, and manual password without remember never unlock paused recovery; manual re-authorization saves and increments revision',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        // Paused saved credentials: takeForRecovery returns null.
        if (call.method == 'takeForRecovery') return null;
        if (call.method == 'confirmRecovery') return true;
        return null;
      });

      // 1. Valid session / SSO directly reaches destination: zero reads, zero confirmRecovery, zero save.
      final ssoOutcomes = <bool>[];
      final ssoView = await _openPage(
        tester,
        platform,
        ssoOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      ssoView.controller.ready = true;
      ssoView.controller.executeAsync = (body, _) =>
          body.contains('/ic-web/seatMenu') ? ssoView.controller.ready : null;
      ssoView.visit(CampusLoginTarget.library.entry);
      await tester.pumpAndSettle();
      expect(ssoOutcomes, [true]);
      expect(mocks.credentialCalls, isEmpty);

      // 2. QR scan login does not unlock paused password recovery.
      mocks.credentialCalls.clear();
      final qrOutcomes = <bool>[];
      final qrView = await _openPage(
        tester,
        platform,
        qrOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var qrTab = 'password';
      qrView.controller.execute = (source) {
        if (source.contains("querySelector('a#qrcode_login').click()")) {
          qrTab = 'qr';
          return true;
        }
        return source.contains('.click()') ? true : qrView.controller.ready;
      };
      qrView.controller.executeAsync = (body, _) {
        if (body.contains('/ic-web/seatMenu')) return qrView.controller.ready;
        if (qrTab == 'qr') {
          return {
            'form': 'qr',
            'qrState': 'ready',
            'qrDataUrl': _syntheticPngDataUrl(),
          };
        }
        return {'form': 'password', 'error': 'none'};
      };
      qrView.visit(_libraryCas);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '企业微信扫码'));
      await tester.pumpAndSettle();
      qrView.controller.ready = true;
      qrView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(qrOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // 3. Mobile login does not unlock paused password recovery.
      mocks.credentialCalls.clear();
      final mobileOutcomes = <bool>[];
      final mobileView = await _openPage(
        tester,
        platform,
        mobileOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var mobileTab = 'password';
      mobileView.controller.execute = (source) {
        if (source.contains("querySelector('a#loginByMobile').click()")) {
          mobileTab = 'mobile';
          return true;
        }
        return source.contains('.click()') ? true : mobileView.controller.ready;
      };
      mobileView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return mobileView.controller.ready;
        }
        if (mobileTab == 'mobile') {
          if (args['action'] == 'submitMobile') return true;
          return {
            'form': 'mobile',
            'error': 'none',
            'smsSent': true,
            'cooldownSeconds': 0,
            'canSendSms': true,
            'captchaDataUrl': _syntheticPngDataUrl(),
            'requiresAccountChoice': false,
          };
        }
        return {'form': 'password', 'error': 'none'};
      };
      mobileView.visit(_libraryCas);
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
      mobileView.controller.ready = true;
      mobileView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(mobileOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // 4. Manual password without remember does not save or confirmRecovery.
      mocks.credentialCalls.clear();
      final manualNoSaveOutcomes = <bool>[];
      final manualNoSaveView = await _openPage(
        tester,
        platform,
        manualNoSaveOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      manualNoSaveView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return manualNoSaveView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      manualNoSaveView.visit(_libraryCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: false);
      manualNoSaveView.controller.ready = true;
      manualNoSaveView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(manualNoSaveOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // 5. Manual password with remember saves updated pair and increments revision.
      mocks.credentialCalls.clear();
      final revBeforeSave = CampusNativeLogin.revision;
      final manualSaveOutcomes = <bool>[];
      final manualSaveView = await _openPage(
        tester,
        platform,
        manualSaveOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      manualSaveView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return manualSaveView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      manualSaveView.visit(_libraryCas);
      await tester.pumpAndSettle();
      await _submitPassword(
        tester,
        account: _syntheticAccount,
        password: _syntheticNewPassword,
        remember: true,
      );
      manualSaveView.controller.ready = true;
      manualSaveView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(manualSaveOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'save'),
        hasLength(1),
      );
      expect(CampusNativeLogin.revision, revBeforeSave + 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'main-frame load or HTTP error while takeForRecovery is pending releases unsubmitted reservation once without submit or confirm',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. onReceivedError while takeForRecovery is pending on active foreground route.
      final netRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
        target: CampusLoginTarget.library,
      );
      netRun.view.failLoad(_libraryCas);
      await tester.pump();
      expect(find.text('学校页面无法加载，请检查网络后重试。'), findsOneWidget);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      netRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-net-fail',
      });
      await tester.pumpAndSettle();
      final netReleases = mocks.credentialCalls
          .where((c) => c.method == 'releaseUnsubmitted')
          .toList();
      expect(netReleases, hasLength(1));
      expect(netReleases.single.arguments, {
        'reservation': 'synthetic-res-net-fail',
      });
      expect(netRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(netRun.outcomes, [false]);

      // 2. onReceivedHttpError while takeForRecovery is pending on active foreground route.
      final httpRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
        target: CampusLoginTarget.classroom,
      );
      httpRun.view.params.onReceivedHttpError?.call(
        httpRun.view.web,
        WebResourceRequest(url: WebUri(_classroomCas), isForMainFrame: true),
        WebResourceResponse(
          statusCode: 503,
          reasonPhrase: 'Service Unavailable',
        ),
      );
      await tester.pump();
      expect(find.text('学校服务暂时无法打开，请稍后重试。'), findsOneWidget);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      httpRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-http-fail',
      });
      await tester.pumpAndSettle();
      final httpReleases = mocks.credentialCalls
          .where((c) => c.method == 'releaseUnsubmitted')
          .toList();
      expect(httpReleases, hasLength(1));
      expect(httpReleases.single.arguments, {
        'reservation': 'synthetic-res-http-fail',
      });
      expect(httpRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(httpRun.outcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'cancel, backgrounding, or covering route while takeForRecovery is pending never releases, submits, or confirms even after prior load error',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      _registerLifecycleTearDown(tester);

      // 1. Direct cancel before takeForRecovery returns.
      final cancelRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      cancelRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-cancel',
      });
      await tester.pumpAndSettle();
      expect(cancelRun.outcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(cancelRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      // 2. Load error followed by cancel before takeForRecovery returns.
      final failCancelRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
      );
      failCancelRun.view.failLoad(_libraryCas);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      failCancelRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-fail-cancel',
      });
      await tester.pumpAndSettle();
      expect(failCancelRun.outcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(failCancelRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      // 3. Direct backgrounding before takeForRecovery returns.
      final bgRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      bgRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-bg',
      });
      await tester.pump();
      await tester.pump();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(bgRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(bgRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(bgRun.outcomes, [false]);

      // 4. Load error followed by backgrounding before takeForRecovery returns.
      final failBgRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
      );
      failBgRun.view.failLoad(_libraryCas);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      failBgRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-fail-bg',
      });
      await tester.pump();
      await tester.pump();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(failBgRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(failBgRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(failBgRun.outcomes, [false]);

      // 5. Load error followed by covering route before takeForRecovery returns.
      final failCoverRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
      );
      failCoverRun.view.failLoad(_libraryCas);
      await tester.pump();
      Navigator.of(tester.element(find.byType(CampusLoginPage))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('遮挡页面')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('遮挡页面'), findsOneWidget);
      failCoverRun.gate.complete(const {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
        'reservation': 'synthetic-res-fail-cover',
      });
      await tester.pump();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(failCoverRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(failCoverRun.outcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'clearSession while takeForRecovery is pending never releases, submits, or confirms',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      final sessionRun = await _startPendingSavedRecovery(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
        target: CampusLoginTarget.classroom,
      );
      final epochBefore = schoolSessionEpoch.capture();
      final revBefore = CampusNativeLogin.revision;
      await tester.runAsync(() async {
        final clearSessionFuture = ProviderContainer.test()
            .read(schoolSessionControllerProvider)
            .clearSession();
        // Complete takeForRecovery before awaiting clearSession because
        // clearWithSession queues behind takeForRecovery in the native queue.
        sessionRun.gate.complete(const {
          'account': _syntheticAccount,
          'password': _syntheticPassword,
          'reservation': 'synthetic-res-clear-session',
        });
        await clearSessionFuture;
      });
      await tester.pumpAndSettle();
      expect(schoolSessionEpoch.isCurrent(epochBefore), isFalse);
      expect(CampusNativeLogin.revision, greaterThan(revBefore));
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
      expect(mocks.schoolCalls, contains('clearSession'));
      expect(
        mocks.credentialCalls.where((c) => c.method == 'releaseUnsubmitted'),
        isEmpty,
      );
      expect(sessionRun.submits(), 0);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sessionRun.outcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'P4.1-N back cancel during queued save skips native write and during pop animation leaks no notice',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Queued save cancelled via back before its turn arrives skips native save.
      final queueBlocker = Completer<bool>();
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return queueBlocker.future;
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

      final blockedRead = CampusNativeLogin.hasSaved();
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pump();
      expect(find.text('正在确认学校登录状态'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(find.byType(CampusLoginPage), findsNothing);

      queueBlocker.complete(false);
      expect(await blockedRead, isFalse);
      await tester.pumpAndSettle();
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);
      expect(outcomes, [false]);

      // Coordinator is free and a subsequent login can still save cleanly.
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
      expect(outcomes, [false, true]);
      final savedCalls = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(savedCalls, hasLength(1));
      expect(savedCalls.single.arguments, {
        'account': _syntheticAltAccount,
        'password': _syntheticNewPassword,
      });

      // 2. In-flight save throwing during pop animation after back cancel leaks no notice.
      mocks.credentialCalls.clear();
      final saveStarted = Completer<void>();
      final saveGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!saveStarted.isCompleted) saveStarted.complete();
          await saveGate.future;
          throw PlatformException(code: 'KEYSTORE');
        }
        return null;
      });
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final third = platform.views.last;
      third.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      third.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      third.controller.ready = true;
      third.visit(_teachingReturn);
      await tester.pump();
      await saveStarted.future;

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 50));
      saveGate.complete();
      await tester.pumpAndSettle();

      expect(outcomes, [false, true, false]);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
      mocks.setHandler(null);
      await CampusNativeLogin.clear();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'P4.1-N opening official page during finish immediately abandons queued save and queued confirm',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Tap open-official while save is queued -> native save skipped and route stays open.
      final queueBlocker = Completer<bool>();
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return queueBlocker.future;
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

      final blockedRead = CampusNativeLogin.hasSaved();
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('campus-login-open-official')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('campus-login-open-official')),
        findsNothing,
      );

      queueBlocker.complete(false);
      expect(await blockedRead, isFalse);
      await tester.pumpAndSettle();

      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      expect(outcomes, isEmpty);
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(outcomes, [false]);

      // 2. Tap open-official while confirmRecovery is queued -> releasing queue skips confirm and never pops official page.
      mocks.credentialCalls.clear();
      final confirmQueueBlocker = Completer<bool>();
      addTearDown(() {
        if (!confirmQueueBlocker.isCompleted) {
          confirmQueueBlocker.complete(false);
        }
      });
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return confirmQueueBlocker.future;
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-official',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });
      final recoveryOutcomes = <bool>[];
      final recoveryView = await _openPage(
        tester,
        platform,
        recoveryOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      recoveryView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return recoveryView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      recoveryView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final confirmQueueRead = CampusNativeLogin.hasSaved();
      recoveryView.controller.ready = true;
      recoveryView.visit(_libraryReturn);
      await tester.pump();
      expect(find.text('正在确认学校登录状态'), findsOneWidget);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      await tester.tap(
        find.byKey(const ValueKey('campus-login-open-official')),
      );
      await tester.pump();
      confirmQueueBlocker.complete(false);
      expect(await confirmQueueRead, isFalse);
      await tester.pumpAndSettle();

      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(recoveryOutcomes, isEmpty);
      expect(find.byType(CampusLoginPage), findsOneWidget);

      // Completing a fresh navigation on the official page still converges cleanly without confirmation.
      recoveryView.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(recoveryOutcomes, [true]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'P4.1-N background or covering route blocks queued save and notices and converges after cover+background',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Background while save is queued skips native save and defers notice+pop to resume.
      final queueBlocker = Completer<bool>();
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return queueBlocker.future;
        return null;
      });
      final bgOutcomes = <bool>[];
      final bgView = await _openPage(tester, platform, bgOutcomes);
      _registerLifecycleTearDown(tester);
      bgView.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      bgView.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);

      final blockedRead = CampusNativeLogin.hasSaved();
      bgView.controller.ready = true;
      bgView.visit(_teachingReturn);
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      queueBlocker.complete(false);
      expect(await blockedRead, isFalse);
      await tester.pump();
      await tester.pump();

      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      expect(bgOutcomes, isEmpty);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(bgOutcomes, [true]);
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      expect(find.text('已登录，校园账号密码未保存。'), findsOneWidget);

      // 2. In-flight save throwing in background hides notice/pop until resumed.
      mocks.credentialCalls.clear();
      final staleStarted = Completer<void>();
      final staleGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!staleStarted.isCompleted) staleStarted.complete();
          await staleGate.future;
          throw PlatformException(code: 'CREDENTIAL_STALE');
        }
        return null;
      });
      final staleOutcomes = <bool>[];
      final staleView = await _openPage(tester, platform, staleOutcomes);
      staleView.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      staleView.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      staleView.controller.ready = true;
      staleView.visit(_teachingReturn);
      await tester.pump();
      await staleStarted.future;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      staleGate.complete();
      await tester.pump();
      await tester.pump();
      expect(staleOutcomes, isEmpty);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(staleOutcomes, [true]);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsOneWidget);
      mocks.setHandler(null);
      await CampusNativeLogin.clear();

      // 3. Cover + background -> resume while still covered -> close cover converges cleanly.
      mocks.credentialCalls.clear();
      final coverStarted = Completer<void>();
      final coverGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!coverStarted.isCompleted) coverStarted.complete();
          await coverGate.future;
        }
        return null;
      });
      final coverOutcomes = <bool>[];
      final coverView = await _openPage(tester, platform, coverOutcomes);
      coverView.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      coverView.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      coverView.controller.ready = true;
      coverView.visit(_teachingReturn);
      await tester.pump();
      await coverStarted.future;

      Navigator.of(tester.element(find.byType(CampusLoginPage))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('遮挡页面')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('遮挡页面'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      coverGate.complete();
      await tester.pump();
      await tester.pump();
      expect(coverOutcomes, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(coverOutcomes, isEmpty);
      expect(find.text('遮挡页面'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(coverOutcomes, [true]);
      expect(find.byType(CampusLoginPage), findsNothing);

      // 4. Switching to official page during post-frame pending-pop invalidates pending pop via _finishSeq.
      mocks.credentialCalls.clear();
      final postFrameStarted = Completer<void>();
      final postFrameGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!postFrameStarted.isCompleted) postFrameStarted.complete();
          await postFrameGate.future;
        }
        return null;
      });
      final postFrameOutcomes = <bool>[];
      final postFrameView = await _openPage(
        tester,
        platform,
        postFrameOutcomes,
      );
      postFrameView.controller.executeAsync = (_, args) =>
          args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      postFrameView.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      postFrameView.controller.ready = true;
      postFrameView.visit(_teachingReturn);
      await tester.pump();
      await postFrameStarted.future;

      Navigator.of(tester.element(find.byType(CampusLoginPage))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('遮挡页面')),
        ),
      );
      await tester.pumpAndSettle();
      postFrameGate.complete();
      await tester.pump();
      await tester.pump();
      expect(postFrameOutcomes, isEmpty);

      // Pop cover route (schedules postFrame finishPop) and invalidate session before post-frame runs.
      Navigator.of(tester.element(find.text('遮挡页面'))).pop();
      invalidateSchoolSession();
      await tester.pumpAndSettle();
      expect(postFrameOutcomes, isEmpty);
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('campus-login-return-relogin')),
      );
      await tester.pumpAndSettle();
      expect(postFrameOutcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'P4.1-N background pause before readiness on WebVPN and manual official page converges on resume',
    (tester) async {
      final platform = _installWebPlatform();
      _installChannelMocks();

      // 1. WebVPN pauses polling in background and converges on resume.
      final vpnOutcomes = <bool>[];
      final vpnView = await _openPage(
        tester,
        platform,
        vpnOutcomes,
        target: CampusLoginTarget.vpn,
      );
      _registerLifecycleTearDown(tester);
      vpnView.controller.execute = (source) {
        if (source.contains('统一认证扫码')) return !vpnView.controller.ready;
        return vpnView.controller.ready;
      };
      vpnView.visit(SchoolEndpoints.vpn);
      await tester.pump();
      await tester.pump();
      expect(vpnOutcomes, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      vpnView.controller.ready = true;
      await tester.pump(CampusLoginPolicy.readinessPoll);
      expect(vpnOutcomes, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(vpnOutcomes, [true]);

      // 2. Manual official WebView pauses polling in background and converges on resume.
      final manualOutcomes = <bool>[];
      final manualView = await _openPage(
        tester,
        platform,
        manualOutcomes,
        target: CampusLoginTarget.teaching,
      );
      await tester.pump(const Duration(milliseconds: 350));
      manualView.controller.execute = (_) => manualView.controller.ready;
      await tester.tap(
        find.byKey(const ValueKey('campus-login-open-official')),
      );
      await tester.pump();
      manualView.visit(_teachingReturn);
      await tester.pump();
      expect(manualOutcomes, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      manualView.controller.ready = true;
      await tester.pump(CampusLoginPolicy.readinessPoll);
      expect(manualOutcomes, isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(manualOutcomes, [true]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'P4.1-N clearSession immediately unmounts WebView, blocks stale in-page retry, exits cleanly, and allows fresh coordinator login',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. clearSession while save is still hung immediately unmounts WebView and allows exit.
      final saveStarted = Completer<void>();
      final saveGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!saveStarted.isCompleted) saveStarted.complete();
          await saveGate.future;
        }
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
      await tester.pump();
      await saveStarted.future;
      _expectWebHidden();

      late final Future<void> clearFuture;
      await tester.runAsync(() async {
        clearFuture = ProviderContainer.test()
            .read(schoolSessionControllerProvider)
            .clearSession();
      });
      await tester.pump();

      // Even before the hung save returns, WebView is unmounted and stale retry is disallowed.
      expect(find.byType(InAppWebView, skipOffstage: false), findsNothing);
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      expect(
        find.byKey(const ValueKey('campus-login-return-relogin')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('campus-login-return-relogin')),
      );
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(find.byType(CampusLoginPage), findsNothing);

      await tester.runAsync(() async {
        saveGate.complete();
        await clearFuture;
      });
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);

      // Re-opening login starts a fresh coordinator epoch and succeeds cleanly.
      mocks.setHandler(null);
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final freshView = platform.views.last;
      freshView.controller.ready = true;
      freshView.visit(_teachingService);
      await tester.pumpAndSettle();
      expect(outcomes, [false, true]);

      // 2. clearSession during background pending-pop shows session-cleared UI on resume.
      final bgSaveStarted = Completer<void>();
      final bgSaveGate = Completer<void>();
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!bgSaveStarted.isCompleted) bgSaveStarted.complete();
          await bgSaveGate.future;
        }
        return null;
      });
      final bgOutcomes = <bool>[];
      final bgView = await _openPage(tester, platform, bgOutcomes);
      _registerLifecycleTearDown(tester);
      bgView.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      bgView.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      bgView.controller.ready = true;
      bgView.visit(_teachingReturn);
      await tester.pump();
      await bgSaveStarted.future;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      bgSaveGate.complete();
      await tester.pump();
      await tester.pump();
      expect(bgOutcomes, isEmpty);

      invalidateSchoolSession();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(bgOutcomes, isEmpty);
      expect(find.byType(InAppWebView, skipOffstage: false), findsNothing);
      expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('campus-login-return-relogin')),
      );
      await tester.pumpAndSettle();
      expect(bgOutcomes, [false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'P4.1-N hung queued confirm and save time out cleanly, abandon queued work, and late completions never affect new flow',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();

      // 1. Queued save times out -> abandons queued native save -> new flow saves cleanly.
      final queueBlocker = Completer<bool>();
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return queueBlocker.future;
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

      final blockedRead = CampusNativeLogin.hasSaved();
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(outcomes, isEmpty);

      await tester.pump(CampusLoginPolicy.asyncReadinessTimeout);
      await tester.pumpAndSettle();
      expect(outcomes, [true]);
      expect(find.text('已登录，校园账号密码未保存。'), findsOneWidget);

      // Releasing the earlier queue blocker must not dispatch the timed-out save.
      queueBlocker.complete(false);
      expect(await blockedRead, isFalse);
      await tester.pumpAndSettle();
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      // Subsequent login saves cleanly without interference.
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
      final savedCalls = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(savedCalls, hasLength(1));
      expect(savedCalls.single.arguments, {
        'account': _syntheticAltAccount,
        'password': _syntheticNewPassword,
      });

      // 2. In-flight save timing out and throwing late does not affect a newly opened login page.
      mocks.credentialCalls.clear();
      final hungSaveStarted = Completer<void>();
      final hungSaveGate = Completer<void>();
      var saveAttempt = 0;
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          saveAttempt++;
          if (saveAttempt == 1) {
            if (!hungSaveStarted.isCompleted) hungSaveStarted.complete();
            await hungSaveGate.future;
            throw PlatformException(code: 'LATE_SAVE_FAIL');
          }
        }
        return null;
      });
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final third = platform.views.last;
      third.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      third.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      third.controller.ready = true;
      third.visit(_teachingReturn);
      await tester.pump();
      await hungSaveStarted.future;

      await tester.pump(CampusLoginPolicy.asyncReadinessTimeout);
      await tester.pumpAndSettle();
      expect(outcomes, [true, true, true]);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(find.text('已登录，暂无法确认校园账号密码是否已保存。'), findsOneWidget);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);

      // Open a brand-new login flow while the old in-flight save is still pending.
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final fourth = platform.views.last;
      fourth.controller.executeAsync = (_, args) => args['account'] != null
          ? true
          : {'form': 'password', 'error': 'none'};
      fourth.visit(_teachingCas);
      await tester.pumpAndSettle();

      // Late failure from the old save must not throw unhandled or disturb the new page.
      hungSaveGate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('campus-login-password-form')),
        findsOneWidget,
      );
      expect(outcomes, [true, true, true]);

      fourth.controller.ready = true;
      fourth.visit(_teachingService);
      await tester.pumpAndSettle();
      expect(outcomes, [true, true, true, true]);
      mocks.setHandler(null);
      await CampusNativeLogin.clear();

      // 3. Queued confirmRecovery behind a hung read times out cleanly and skips native confirm after release.
      mocks.credentialCalls.clear();
      final confirmBlocker = Completer<bool>();
      addTearDown(() {
        if (!confirmBlocker.isCompleted) confirmBlocker.complete(false);
      });
      mocks.setHandler((call) async {
        if (call.method == 'hasSaved') return confirmBlocker.future;
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-res-timeout',
          };
        }
        if (call.method == 'confirmRecovery') return true;
        return null;
      });
      final confirmOutcomes = <bool>[];
      final confirmView = await _openPage(
        tester,
        platform,
        confirmOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      confirmView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return confirmView.controller.ready;
        }
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      confirmView.visit(_libraryCas);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final confirmQueueRead = CampusNativeLogin.hasSaved();
      confirmView.controller.ready = true;
      confirmView.visit(_libraryReturn);
      await tester.pump();
      expect(find.text('正在确认学校登录状态'), findsOneWidget);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      await tester.pump(CampusLoginPolicy.asyncReadinessTimeout);
      await tester.pumpAndSettle();
      expect(confirmOutcomes, [true]);
      expect(find.byType(CampusLoginPage), findsNothing);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      // Releasing the late blocker must not dispatch confirmRecovery or affect new flows.
      confirmBlocker.complete(false);
      expect(await confirmQueueRead, isFalse);
      await tester.pumpAndSettle();
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      mocks.setHandler(null);
      await tester.tap(find.text('打开登录'));
      await tester.pump();
      final afterConfirm = platform.views.last;
      afterConfirm.controller.ready = true;
      afterConfirm.visit(_libraryReturn);
      await tester.pumpAndSettle();
      expect(confirmOutcomes, [true, true]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final scenario
      in <
        ({
          String name,
          String? details,
          String reservation,
          bool initialNativeSaved,
          bool marksNativeSaved,
          int expectedChangesDelta,
          String? expectedResumeNotice,
          bool allowsNextRecovery,
        })
      >[
        (
          name:
              'T9b verified CREDENTIAL_STALE on background save defers pop without failure notice and allows next foreground recovery',
          details: 'verified',
          reservation: 'synthetic-t9b-verified',
          initialNativeSaved: false,
          marksNativeSaved: true,
          expectedChangesDelta: 1,
          expectedResumeNotice: null,
          allowsNextRecovery: true,
        ),
        (
          name:
              'T9b notStarted CREDENTIAL_STALE on background save shows unsaved notice on resume without locking next foreground recovery',
          details: 'notStarted',
          reservation: 'synthetic-t9b-not-started',
          initialNativeSaved: true,
          marksNativeSaved: false,
          expectedChangesDelta: 0,
          expectedResumeNotice: '已登录，校园账号密码未保存。',
          allowsNextRecovery: true,
        ),
        (
          name:
              'T9b CREDENTIAL_STALE without details on background save stays conservative and blocks next foreground recovery',
          details: null,
          reservation: 'synthetic-t9b-unknown',
          initialNativeSaved: true,
          marksNativeSaved: false,
          expectedChangesDelta: 0,
          expectedResumeNotice: '已登录，未能在本机保存校园账号密码。',
          allowsNextRecovery: false,
        ),
      ]) {
    testWidgets(scenario.name, (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      _registerLifecycleTearDown(tester);
      final saveStarted = Completer<void>();
      final saveGate = Completer<void>();
      addTearDown(() async {
        mocks.setHandler(null);
        await CampusNativeLogin.clear();
      });
      addTearDown(() {
        if (!saveGate.isCompleted) saveGate.complete();
      });

      await CampusNativeLogin.clear();
      mocks.credentialCalls.clear();

      var nativeSaved = scenario.initialNativeSaved;
      var staleThrows = 0;
      AppLifecycleState? saveReplyLifecycle;
      mocks.setHandler((call) async {
        if (call.method == 'save') {
          if (!saveStarted.isCompleted) saveStarted.complete();
          await saveGate.future;
          saveReplyLifecycle = WidgetsBinding.instance.lifecycleState;
          if (scenario.marksNativeSaved) nativeSaved = true;
          staleThrows++;
          throw PlatformException(
            code: 'CREDENTIAL_STALE',
            message: '登录状态已变更',
            details: scenario.details,
          );
        }
        if (nativeSaved && call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': scenario.reservation,
          };
        }
        if (call.method == 'hasSaved' || call.method == 'hasReadySaved') {
          return nativeSaved;
        }
        if (call.method == 'confirmRecovery' ||
            call.method == 'releaseUnsubmitted') {
          return true;
        }
        return null;
      });

      final changesBeforeSave = CampusNativeLogin.changes.value;
      final outcomes = <bool>[];
      final view = await _openPage(tester, platform, outcomes);
      var initialSubmits = 0;
      view.controller.executeAsync = (_, args) {
        if (args['account'] != null) {
          initialSubmits++;
          return true;
        }
        return {'form': 'password', 'error': 'none'};
      };

      view.visit(_teachingCas);
      await tester.pumpAndSettle();
      await _submitPassword(tester, remember: true);
      expect(initialSubmits, 1);

      // Foreground service return issues native save; background before reply.
      view.controller.ready = true;
      view.visit(_teachingReturn);
      await tester.pump();
      await saveStarted.future;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      saveGate.complete();
      await tester.pump();
      await tester.pump();

      // In background: simulated save threw CREDENTIAL_STALE with expected
      // receipt, with no pop, no notice, no credential read, and no submit.
      final saveCalls = mocks.credentialCalls
          .where((c) => c.method == 'save')
          .toList();
      expect(saveCalls, hasLength(1));
      expect(saveCalls.single.arguments, {
        'account': _syntheticAccount,
        'password': _syntheticPassword,
      });
      expect(staleThrows, 1);
      expect(saveReplyLifecycle, AppLifecycleState.paused);
      expect(
        CampusNativeLogin.changes.value,
        changesBeforeSave + scenario.expectedChangesDelta,
      );
      expect(outcomes, isEmpty);
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(find.textContaining('已登录'), findsNothing);
      expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);
      expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
      expect(find.text('已登录，暂无法确认校园账号密码是否已保存。'), findsNothing);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        isEmpty,
      );
      expect(initialSubmits, 1);

      // Resuming to foreground finishes once with the expected notice state.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(outcomes, [true]);
      expect(find.byType(CampusLoginPage), findsNothing);
      if (scenario.expectedResumeNotice case final notice?) {
        expect(find.text(notice), findsOneWidget);
        for (final other in const [
          '已登录，未能在本机保存校园账号密码。',
          '已登录，校园账号密码未保存。',
          '已登录，暂无法确认校园账号密码是否已保存。',
        ]) {
          if (other != notice) expect(find.text(other), findsNothing);
        }
      } else {
        expect(find.textContaining('已登录'), findsNothing);
        expect(find.text('已登录，未能在本机保存校园账号密码。'), findsNothing);
        expect(find.text('已登录，校园账号密码未保存。'), findsNothing);
        expect(find.text('已登录，暂无法确认校园账号密码是否已保存。'), findsNothing);
      }
      expect(
        CampusNativeLogin.changes.value,
        changesBeforeSave + scenario.expectedChangesDelta,
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'save'),
        hasLength(1),
      );
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        isEmpty,
      );

      if (!scenario.allowsNextRecovery) {
        // Reading hasSaved must not unlock unconfirmed mutation protection.
        expect(await CampusNativeLogin.hasSaved(), isTrue);
      }

      // Next independent foreground library login verifies recovery unlock vs
      // conservative lock and single-submit contract.
      mocks.credentialCalls.clear();
      final recoveryOutcomes = <bool>[];
      final recoveryView = await _openPage(
        tester,
        platform,
        recoveryOutcomes,
        target: CampusLoginTarget.library,
        recoverSavedCredentials: true,
      );
      var recoverySubmits = 0;
      ({String? account, String? password})? submittedPair;
      recoveryView.controller.execute = (source) =>
          _recoveryExecute(recoveryView, source);
      recoveryView.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) {
          return recoveryView.controller.ready;
        }
        if (args['account'] != null) {
          recoverySubmits++;
          submittedPair = (
            account: args['account'] as String?,
            password: args['password'] as String?,
          );
          return true;
        }
        return {'form': 'password', 'error': 'none'};
      };

      recoveryView.visit(_libraryCas);
      if (scenario.allowsNextRecovery) {
        await tester.pump();
        await tester.pump();
        await tester.pump();

        final takeCalls = mocks.credentialCalls
            .where((c) => c.method == 'takeForRecovery')
            .toList();
        expect(takeCalls, hasLength(1));
        expect(takeCalls.single.arguments, {
          'address': _libraryCas,
          'target': CampusLoginTarget.library.name,
        });
        expect(recoverySubmits, 1);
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

        recoveryView.controller.ready = true;
        await _visitDestinationAndSettle(tester, recoveryView, _libraryReturn);

        expect(recoveryOutcomes, [true]);
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(
          mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
          hasLength(1),
        );
        expect(recoverySubmits, 1);
        final confirmCalls = mocks.credentialCalls
            .where((c) => c.method == 'confirmRecovery')
            .toList();
        expect(confirmCalls, hasLength(1));
        expect(confirmCalls.single.arguments, {
          'reservation': scenario.reservation,
        });
        expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
      } else {
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('campus-login-password-form')),
          findsOneWidget,
        );
        expect(
          mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
          isEmpty,
        );
        expect(recoverySubmits, 0);
        expect(submittedPair, isNull);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(recoveryOutcomes, [false]);
        expect(find.byType(CampusLoginPage), findsNothing);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  Future<
    ({
      CampusLoginTestView view,
      List<bool> outcomes,
      Completer<bool> queueBlocker,
      Future<bool> blockedRead,
    })
  >
  startQueuedRecoveryConfirm(
    WidgetTester tester,
    CampusLoginTestPlatform platform, {
    required List<_RecordedChannelCall> credentialCalls,
    required void Function(Future<Object?> Function(MethodCall call)? handler)
    setHandler,
    required String reservation,
    bool loaded = false,
  }) async {
    credentialCalls.clear();
    final queueBlocker = Completer<bool>();
    addTearDown(() {
      if (!queueBlocker.isCompleted) queueBlocker.complete(false);
    });
    setHandler((call) async {
      return switch (call.method) {
        'hasSaved' => queueBlocker.future,
        'takeForRecovery' => {
          'account': _syntheticAccount,
          'password': _syntheticPassword,
          'reservation': reservation,
        },
        'confirmRecovery' => true,
        _ => null,
      };
    });
    final outcomes = <bool>[];
    final view = await _openPage(
      tester,
      platform,
      outcomes,
      target: CampusLoginTarget.library,
      recoverSavedCredentials: true,
    );
    view.controller.executeAsync = (body, args) {
      if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
      if (args['account'] != null) return true;
      return {'form': 'password', 'error': 'none'};
    };
    view.visit(_libraryCas);
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(
      credentialCalls.where((c) => c.method == 'takeForRecovery'),
      hasLength(1),
    );

    final blockedRead = CampusNativeLogin.hasSaved();
    view.controller.ready = true;
    view.visit(_libraryReturn, loaded: loaded);
    await tester.pump();
    await tester.pump();
    expect(outcomes, isEmpty);
    expect(find.byType(CampusLoginPage), findsOneWidget);
    expect(find.text('正在确认学校登录状态'), findsOneWidget);
    expect(
      credentialCalls.where((c) => c.method == 'confirmRecovery'),
      isEmpty,
    );
    return (
      view: view,
      outcomes: outcomes,
      queueBlocker: queueBlocker,
      blockedRead: blockedRead,
    );
  }

  testWidgets(
    'T5b back cancel while recovery confirmation is queued skips confirmRecovery and save after queue release',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final run = await startQueuedRecoveryConfirm(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
        reservation: 'synthetic-t5b-back-cancel',
      );

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(run.outcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );

      run.queueBlocker.complete(false);
      expect(await run.blockedRead, isFalse);
      await tester.pumpAndSettle();

      expect(run.outcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'T5b hung native confirmRecovery does not block successful pop and late error does not disturb next login',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      final confirmStarted = Completer<void>();
      final confirmGate = Completer<void>();
      try {
        mocks.setHandler((call) async {
          if (call.method == 'takeForRecovery') {
            return {
              'account': _syntheticAccount,
              'password': _syntheticPassword,
              'reservation': 'synthetic-t5b-hung-native',
            };
          }
          if (call.method == 'confirmRecovery') {
            if (!confirmStarted.isCompleted) confirmStarted.complete();
            await confirmGate.future;
            throw StateError('late native confirm error');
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
        view.controller.executeAsync = (body, args) {
          if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
          if (args['account'] != null) return true;
          return {'form': 'password', 'error': 'none'};
        };
        view.visit(_libraryCas);
        for (var i = 0; i < 4; i++) {
          await tester.pump();
        }

        view.controller.ready = true;
        view.visit(_libraryReturn);
        await tester.pumpAndSettle();

        // Exits immediately after synchronous pop(true) without waiting for native confirm reply.
        expect(outcomes, [true]);
        expect(find.byType(CampusLoginPage), findsNothing);
        expect(confirmStarted.isCompleted, isTrue);
        final confirmCalls = mocks.credentialCalls
            .where((c) => c.method == 'confirmRecovery')
            .toList();
        expect(confirmCalls, hasLength(1));
        expect(confirmCalls.single.arguments, {
          'reservation': 'synthetic-t5b-hung-native',
        });
        expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

        // Open a brand-new login flow while the previous native confirmRecovery is still hung.
        mocks.setHandler(null);
        final viewsBeforeNext = platform.views.length;
        await tester.tap(find.text('打开登录'));
        await tester.pump();
        expect(platform.views, hasLength(viewsBeforeNext + 1));
        final nextView = platform.views.last;
        nextView.controller.executeAsync = (body, args) {
          if (body.contains('/ic-web/seatMenu')) {
            return nextView.controller.ready;
          }
          if (args['account'] != null) return true;
          return {'form': 'password', 'error': 'none'};
        };
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(CampusLoginPage), findsOneWidget);

        // Late error from the hung native confirmRecovery must not disturb the new page.
        confirmGate.complete();
        nextView.visit(_libraryCas);
        await tester.pumpAndSettle();
        expect(find.byType(CampusLoginPage), findsOneWidget);
        expect(
          find.byKey(const ValueKey('campus-login-password-form')),
          findsOneWidget,
        );
        expect(outcomes, [true]);

        nextView.controller.ready = true;
        nextView.visit(_libraryReturn);
        await tester.pumpAndSettle();
        expect(outcomes, [true, true]);
        expect(find.byType(CampusLoginPage), findsNothing);
      } finally {
        if (!confirmGate.isCompleted) confirmGate.complete();
        mocks.setHandler(null);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'T5b rejected pop via local history skips confirmRecovery and does not fallback-pop a second time',
    (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      mocks.setHandler((call) async {
        if (call.method == 'takeForRecovery') {
          return {
            'account': _syntheticAccount,
            'password': _syntheticPassword,
            'reservation': 'synthetic-t5b-local-history',
          };
        }
        if (call.method == 'confirmRecovery') return true;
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
      view.controller.executeAsync = (body, args) {
        if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
        if (args['account'] != null) return true;
        return {'form': 'password', 'error': 'none'};
      };
      view.visit(_libraryCas);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(
        mocks.credentialCalls.where((c) => c.method == 'takeForRecovery'),
        hasLength(1),
      );

      var localHistoryRemoved = false;
      final route = ModalRoute.of(
        tester.element(find.byType(CampusLoginPage)),
      )!;
      route.addLocalHistoryEntry(
        LocalHistoryEntry(onRemove: () => localHistoryRemoved = true),
      );

      view.controller.ready = true;
      view.visit(_libraryReturn);
      await tester.pumpAndSettle();

      expect(localHistoryRemoved, isTrue);
      expect(outcomes, isEmpty);
      expect(find.byType(CampusLoginPage), findsOneWidget);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(outcomes, [false]);
      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  for (final scenario
      in <
        ({
          String name,
          String interruption,
          bool restoreBeforeRelease,
          String reservation,
        })
      >[
        (
          name:
              'T5b background during queued confirmation skips confirmRecovery after release and defers pop to resume',
          interruption: 'background',
          restoreBeforeRelease: false,
          reservation: 'synthetic-t5b-bg-release',
        ),
        (
          name:
              'T5b background then foreground resume before queue release still skips confirmRecovery',
          interruption: 'background',
          restoreBeforeRelease: true,
          reservation: 'synthetic-t5b-bg-resume-first',
        ),
        (
          name:
              'T5b covering route during queued confirmation skips confirmRecovery after release and defers pop to uncover',
          interruption: 'cover',
          restoreBeforeRelease: false,
          reservation: 'synthetic-t5b-cover-release',
        ),
        (
          name:
              'T5b covering route uncovered before queue release still skips confirmRecovery',
          interruption: 'cover',
          restoreBeforeRelease: true,
          reservation: 'synthetic-t5b-cover-uncover-first',
        ),
        (
          name:
              'T5b credential clear during queued confirmation skips confirmRecovery and completes exit cleanly',
          interruption: 'clear',
          restoreBeforeRelease: false,
          reservation: 'synthetic-t5b-clear',
        ),
        (
          name:
              'T5b session clear during queued confirmation skips confirmRecovery and requires return relogin',
          interruption: 'clearSession',
          restoreBeforeRelease: false,
          reservation: 'synthetic-t5b-clear-session',
        ),
        (
          name:
              'T5b unmount during queued confirmation skips confirmRecovery after queue release',
          interruption: 'unmount',
          restoreBeforeRelease: false,
          reservation: 'synthetic-t5b-unmount',
        ),
      ]) {
    testWidgets(scenario.name, (tester) async {
      final platform = _installWebPlatform();
      final mocks = _installChannelMocks();
      _registerLifecycleTearDown(tester);
      final run = await startQueuedRecoveryConfirm(
        tester,
        platform,
        credentialCalls: mocks.credentialCalls,
        setHandler: mocks.setHandler,
        reservation: scenario.reservation,
      );

      Future<void> releaseQueue() async {
        run.queueBlocker.complete(false);
        expect(await run.blockedRead, isFalse);
      }

      switch (scenario.interruption) {
        case 'background':
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          await tester.pump();
          if (scenario.restoreBeforeRelease) {
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.hidden,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.inactive,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await tester.pump();
            expect(run.outcomes, isEmpty);
            await releaseQueue();
            await tester.pumpAndSettle();
          } else {
            await releaseQueue();
            await tester.pump();
            await tester.pump();
            expect(run.outcomes, isEmpty);
            expect(
              mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
              isEmpty,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.hidden,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.inactive,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await tester.pumpAndSettle();
          }
          expect(run.outcomes, [true]);
          expect(find.byType(CampusLoginPage), findsNothing);
        case 'cover':
          Navigator.of(tester.element(find.byType(CampusLoginPage))).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('遮挡页面')),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('遮挡页面'), findsOneWidget);
          if (scenario.restoreBeforeRelease) {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.text('遮挡页面'), findsNothing);
            expect(run.outcomes, isEmpty);
            await releaseQueue();
            await tester.pumpAndSettle();
          } else {
            await releaseQueue();
            await tester.pump();
            await tester.pump();
            expect(run.outcomes, isEmpty);
            expect(
              mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
              isEmpty,
            );
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          }
          expect(run.outcomes, [true]);
          expect(find.byType(CampusLoginPage), findsNothing);
        case 'clear':
          final clearing = CampusNativeLogin.clear();
          await tester.pump();
          await releaseQueue();
          await clearing;
          await tester.pumpAndSettle();
          expect(run.outcomes, [true]);
          expect(find.byType(CampusLoginPage), findsNothing);
        case 'clearSession':
          invalidateSchoolSession();
          await tester.pump();
          expect(find.byType(InAppWebView, skipOffstage: false), findsNothing);
          expect(find.text('学校会话已清除，请重新登录。'), findsOneWidget);
          await releaseQueue();
          await tester.pumpAndSettle();
          expect(run.outcomes, isEmpty);
          await tester.tap(
            find.byKey(const ValueKey('campus-login-return-relogin')),
          );
          await tester.pumpAndSettle();
          expect(run.outcomes, [false]);
        case 'unmount':
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await releaseQueue();
          await tester.pump();
          expect(run.outcomes, [false]);
      }

      expect(
        mocks.credentialCalls.where((c) => c.method == 'confirmRecovery'),
        isEmpty,
      );
      expect(mocks.credentialCalls.where((c) => c.method == 'save'), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
