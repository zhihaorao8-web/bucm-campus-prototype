import 'dart:async';

import 'package:campus_schedule/config/runtime_config.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'probe.dart';
import 'probe_frame.dart';
import 'reader.dart';
import 'synthetic.dart';

Future<void> main() async {
  if (!kDebugMode) return;
  WidgetsFlutterBinding.ensureInitialized();
  PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
  const channel = MethodChannel(AppChannels.app);
  final info = await channel.invokeMapMethod<String, dynamic>('updateIdentity');
  if (info?['packageName'] != 'cn.bucm.campus_schedule.bbprobe') {
    debugPrint('BB_P1 package rejected');
    return;
  }
  await ensureWebViewDebuggingDisabled();
  try {
    if (!await syntheticCheck()) {
      debugPrint('BB_P1 synthetic mismatch');
      return;
    }
  } catch (_) {
    debugPrint('BB_P1 synthetic unavailable');
    return;
  }
  debugPrint('BB_P1 synthetic passed');
  final observation = Observation();
  final status = ValueNotifier('正在连接');
  InAppWebViewController? controller;
  bool closed = false;
  bool blocked = false;

  // Never send page strings, addresses or exception details to the console.
  void reset(String message) {
    observation.cancel();
    if (!closed) {
      status.value = message;
      debugPrint('BB_P1 $message');
    }
  }

  final lifecycle = AppLifecycleListener(onInactive: () => reset('请重新读取'));
  Future<void> close() async {
    if (closed) return;
    closed = true;
    lifecycle.dispose();
    observation.cancel();
    final web = controller;
    controller = null;
    try {
      await web?.stopLoading();
      await CookieManager.instance().deleteAllCookies();
      await WebStorageManager.instance().deleteAllData();
    } finally {
      await SystemNavigator.pop();
    }
  }

  Future<void> inspect() async {
    final web = controller;
    if (web == null ||
        closed ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final result = await observation.inspect(() async {
      final url = (await web.getUrl())?.toString();
      if (!permitted(url) || campusCasForm(url)) return null;
      final value = await web.evaluateJavascript(source: inspectPage);
      if ((await web.getUrl())?.toString() != url) return null;
      return value;
    });
    if (result != null && !closed) reset(result);
  }

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(close());
        },
        child: ProbeFrame(
          status: status,
          onInspect: inspect,
          onExit: close,
          child: InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(entry)),
            initialSettings:
                restrictedWebViewSettings(
                    cacheEnabled: false,
                    supportMultipleWindows: true,
                  )
                  ..incognito = true
                  ..useShouldInterceptRequest = true,
            onWebViewCreated: (web) => controller = web,
            onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
            onPermissionRequest: denyWebViewPermission,
            onCreateWindow: (_, _) async => false,
            shouldInterceptRequest: (_, req) async {
              final u = req.url;
              if ((req.isForMainFrame == true && !permitted(u.toString())) ||
                  (u.host == host &&
                      (u.path.contains('/assessment/') &&
                              u.path !=
                                  '/webapps/assessment/review/review.jsp' ||
                          u.path.endsWith('/launchAssessment.jsp')))) {
                if (req.isForMainFrame == true) {
                  debugPrint(
                    'BB_P1 request-denied ${navigationKind(u.toString())}',
                  );
                  blocked = true;
                  reset('已阻止非复查导航');
                }
                return WebResourceResponse(
                  contentType: 'text/plain',
                  data: Uint8List(0),
                );
              }
              return null;
            },
            shouldOverrideUrlLoading: (_, action) async {
              if (!action.isForMainFrame ||
                  permitted(action.request.url?.toString())) {
                return NavigationActionPolicy.ALLOW;
              }
              debugPrint(
                'BB_P1 denied ${navigationKind(action.request.url?.toString())}',
              );
              blocked = true;
              reset('已阻止非复查导航');
              return NavigationActionPolicy.CANCEL;
            },
            onLoadStart: (_, url) {
              if (permitted(url?.toString())) blocked = false;
              debugPrint('BB_P1 start ${navigationKind(url?.toString())}');
              reset('加载中');
            },
            onReceivedHttpError: (_, request, response) {
              if (request.isForMainFrame == true) {
                debugPrint('BB_P1 http ${response.statusCode}');
                reset('主页面加载失败');
              }
            },
            onLoadStop: (web, url) async {
              debugPrint('BB_P1 stop ${navigationKind(url?.toString())}');
              if (blocked) return;
              if (!permitted(url?.toString())) {
                reset('地址未确认');
                return;
              }
              reset(campusCasForm(url.toString()) ? '请本人认证' : '已加载，按需读取');
            },
            onReceivedError: (_, request, _) {
              if (request.isForMainFrame == true) reset('主页面加载失败');
            },
          ),
        ),
      ),
    ),
  );
}
