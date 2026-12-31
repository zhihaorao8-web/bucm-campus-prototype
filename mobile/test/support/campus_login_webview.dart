import 'dart:async';
import 'dart:convert';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class CampusLoginTestPlatform extends InAppWebViewPlatform {
  final views = <CampusLoginTestView>[];

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => CampusLoginTestView(params, this);
}

class CampusLoginTestView extends PlatformInAppWebViewWidget {
  CampusLoginTestView(super.params, this.platform) : super.implementation();

  final CampusLoginTestPlatform platform;
  final controller = CampusLoginTestController();
  late final InAppWebViewController web;

  @override
  Widget build(BuildContext context) => _CampusLoginSurface(view: this);

  void visit(String address, {bool loaded = true}) {
    final url = WebUri(address);
    controller.address = url;
    params.onLoadStart?.call(web, url);
    if (loaded) {
      params.onLoadStop?.call(web, url);
    } else {
      params.onPageCommitVisible?.call(web, url);
    }
  }

  void failLoad(String address, {bool mainFrame = true}) {
    params.onReceivedError?.call(
      web,
      WebResourceRequest(url: WebUri(address), isForMainFrame: mainFrame),
      WebResourceError(
        type: WebResourceErrorType.TIMEOUT,
        description: 'timeout',
      ),
    );
  }

  Future<NavigationActionPolicy?> navigate(
    String address, {
    bool mainFrame = true,
    bool hasGesture = false,
  }) async {
    final callback = params.shouldOverrideUrlLoading;
    if (callback == null) return null;
    return callback(
      web,
      NavigationAction(
        request: URLRequest(url: WebUri(address)),
        isForMainFrame: mainFrame,
        hasGesture: hasGesture,
      ),
    );
  }

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;

  @override
  void dispose() {}
}

class _CampusLoginSurface extends StatefulWidget {
  const _CampusLoginSurface({required this.view});

  final CampusLoginTestView view;

  @override
  State<_CampusLoginSurface> createState() => _CampusLoginSurfaceState();
}

class _CampusLoginSurfaceState extends State<_CampusLoginSurface> {
  @override
  void initState() {
    super.initState();
    final view = widget.view;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      view.web = view.controllerFromPlatform<InAppWebViewController>(
        view.controller,
      );
      view.platform.views.add(view);
      // Mirror flutter_inappwebview_android, which creates a separate wrapper
      // for onWebViewCreated than for subsequent callbacks.
      view.params.onWebViewCreated?.call(
        view.controllerFromPlatform<InAppWebViewController>(view.controller),
      );
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class CampusLoginTestController extends PlatformInAppWebViewController {
  CampusLoginTestController()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 'campus-test'),
      );

  bool hasTabs = true;
  bool ready = false;
  WebUri? address;
  Object? Function(String source)? execute;
  FutureOr<Object?> Function(String source, Map<String, dynamic> arguments)?
  executeAsync;
  final scripts = <String>[];
  final asyncCalls = <({String body, Map<String, dynamic> arguments})>[];
  final loads = <String>[];

  @override
  Future<WebHistory?> getCopyBackForwardList() async => null;

  @override
  Future<void> setSettings({required InAppWebViewSettings settings}) async {}

  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    loads.add(urlRequest.url.toString());
  }

  @override
  Future<WebUri?> getUrl() async => address;

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    scripts.add(source);
    return execute?.call(source) ??
        (source.contains('.click()') ? hasTabs : ready);
  }

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
    ContentWorld? contentWorld,
  }) async {
    if (functionBody.contains('visualViewport')) return null;
    scripts.add(functionBody);
    asyncCalls.add((
      body: functionBody,
      arguments: Map<String, dynamic>.from(arguments),
    ));
    final value = executeAsync != null
        ? await executeAsync!(functionBody, arguments)
        : (execute?.call(functionBody) ?? ready);
    return CallAsyncJavaScriptResult(value: value);
  }
}

class SyntheticRecovery {
  final calls = <String>[];
  bool _matchedReservation = false;
  bool ready = true;
  int submits = 0;
  SyntheticRecovery(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'hasReadySaved':
          return ready;
        case 'takeForRecovery':
          if (!ready) return null;
          ready = false;
          _matchedReservation = false;
          return {
            'account': 'synthetic-user',
            'password': 'synthetic-pass',
            'reservation': 'synthetic-$submits',
          };
        case 'confirmRecovery':
          // Confirmation can arrive during a route transition. Assert after
          // pump completes, outside the binding's guarded async callback.
          _matchedReservation =
              call.arguments['reservation'] == 'synthetic-${submits - 1}';
          ready = _matchedReservation;
          return ready;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
    );
  }

  Future<void> authenticate(
    WidgetTester tester,
    CampusLoginTestView view, {
    bool library = false,
    bool sms = false,
    bool interrupt = false,
  }) async {
    final target = library
        ? CampusLoginTarget.library
        : CampusLoginTarget.classroom;
    final before = submits;
    var challenge = false;
    var codes = 0;
    view.controller.execute = (source) => source.contains('"action":"snapshot"')
        ? jsonEncode({'state': view.controller.ready ? 'catalog' : 'loading'})
        : source.contains('.click()') || view.controller.ready;
    view.controller.executeAsync = (body, args) {
      if (body.contains('/ic-web/seatMenu')) return view.controller.ready;
      if (args['account'] != null) {
        submits++;
        if (sms) {
          challenge = true;
          view.visit('https://cas.bucm.edu.cn/cas/login');
        }
        return true;
      }
      if (args['code'] != null) {
        codes++;
        return true;
      }
      if (challenge) {
        return {
          'form': 'sms',
          'error': 'none',
          'maskedPhone': '138****0000',
          'smsSent': true,
        };
      }
      return {'form': 'password', 'error': 'none'};
    };
    view.visit(
      'https://cas.bucm.edu.cn/cas/login?service=${Uri.encodeQueryComponent(target.entry)}',
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(submits, before + 1);
    expect(ready, isFalse);
    if (interrupt) return;
    if (sms) {
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(
        find.byKey(const ValueKey('campus-sms-code-field')),
        '101010',
      );
      await tester.tap(find.byKey(const ValueKey('campus-sms-submit')));
      await tester.pump();
      expect(codes, 1);
      expect(ready, isFalse);
    }
    view.controller.ready = true;
    if (library) {
      view.visit('https://kjyy.bucm.edu.cn/?ticket=ST-synthetic-lib#/ic/home');
    } else {
      await tester.runAsync(() async {
        final snapshot = Completer<void>();
        final execute = view.controller.execute!;
        view.controller.execute = (source) {
          if (source.contains('"action":"snapshot"') && !snapshot.isCompleted) {
            snapshot.complete();
          }
          return execute(source);
        };
        view.visit(
          'https://qhz.bucm.edu.cn/coursePlatform/?ticket=ST-synthetic-cls#/courseCenter/index?firstMenuId=11',
        );
        await snapshot.future.timeout(const Duration(seconds: 2));
      });
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls.where((m) => m == 'takeForRecovery'), hasLength(before + 1));
    expect(calls.where((m) => m == 'confirmRecovery'), hasLength(before + 1));
    expect(_matchedReservation, isTrue, reason: 'wrong recovery reservation');
    expect(ready, isTrue);
  }
}
