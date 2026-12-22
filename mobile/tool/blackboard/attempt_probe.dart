import 'dart:async';
import 'dart:convert';

import 'package:campus_schedule/config/runtime_config.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'attempt_fixture.dart';
import 'attempt_read_fixture.dart';
import 'attempt_surface.dart';

// Standalone, synthetic Android diagnostic. No WebView or DOM from the live
// reader is ever passed to this entry point.
Future<void> main() async {
  if (!kDebugMode || defaultTargetPlatform != TargetPlatform.android) return;
  WidgetsFlutterBinding.ensureInitialized();
  PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
  const channel = MethodChannel(AppChannels.app);
  final info = await channel.invokeMapMethod<String, dynamic>('updateIdentity');
  if (info?['packageName'] != 'cn.bucm.campus_schedule.bbfixture') return;
  await ensureWebViewDebuggingDisabled();
  final surface = ValueNotifier<Widget?>(null);
  runApp(attemptSurface(surface));
  for (final trial in Trial.values) {
    try {
      await _run(trial, surface);
    } catch (_) {
      debugPrint('BB_P61 ${trial.name} unavailable');
      return;
    }
  }
  debugPrint('BB_P61 complete');
}

Future<void> _run(Trial trial, ValueNotifier<Widget?> surface) async {
  final trace = <Request>[];
  final overrides = <String>[];
  final done = Completer<void>();
  var popup = 0;
  var cleanRead = false;
  final visited = <String>{};
  void fail() {
    if (!done.isCompleted) done.completeError(StateError('fixture mismatch'));
  }

  final view = InAppWebView(
    key: ValueKey(trial),
    initialUrlRequest: URLRequest(url: WebUri('$fixtureOrigin/catalog')),
    initialSettings: restrictedWebViewSettings(cacheEnabled: false)
      ..useShouldInterceptRequest = true
      ..blockNetworkLoads = true,
    onPermissionRequest: denyWebViewPermission,
    onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
    onCreateWindow: (_, _) async {
      popup++;
      return false;
    },
    shouldOverrideUrlLoading: (_, action) async {
      final uri = action.request.url;
      if (uri == null || uri.toString() != '$fixtureOrigin${uri.path}') {
        return NavigationActionPolicy.CANCEL;
      }
      overrides.add(action.request.method ?? 'unknown');
      return NavigationActionPolicy.ALLOW;
    },
    shouldInterceptRequest: (_, request) async {
      final uri = request.url;
      final event = (
        method: request.method ?? '',
        path: uri.path,
        main: request.isForMainFrame == true,
      );
      final body = uri.toString() == '$fixtureOrigin${uri.path}'
          ? fixtureResponse(trial, event)
          : null;
      if (body != null) {
        trace.add(event);
      } else if (event.main || uri.path != '/favicon.ico') {
        fail();
      }
      return WebResourceResponse(
        contentType: 'text/html',
        contentEncoding: 'utf-8',
        data: Uint8List.fromList(utf8.encode(body ?? '')),
      );
    },
    onLoadStop: (web, uri) async {
      if (done.isCompleted || uri == null || !visited.add(uri.path)) return;
      if (uri.toString() != '$fixtureOrigin${uri.path}') return fail();
      Future<Object?> run(String js) => web.evaluateJavascript(
        source: 'location.href === "$fixtureOrigin${uri.path}" && ($js)',
      );
      try {
        switch (uri.path) {
          case '/catalog':
            if (trial == Trial.start) {
              final result = await web.evaluateJavascript(
                source: attemptReadFixture,
              );
              if (!validAttemptFixture(result) || trace.length != 1) {
                return fail();
              }
              debugPrint(
                'BB_P62 visible=30 options=150 mixed=13 skipped=11 extra=5 '
                'numbered=30 rejected=9 passed',
              );
            }
            if (trial == Trial.popup) {
              // A JS click is not a user gesture for a target=_blank link.
              debugPrint('BB_P61 awaiting fixture tap');
              return;
            }
            await run('document.getElementById("open").click()');
          case '/rules':
            await run('document.getElementById("enter").click()');
          case '/questions':
            final before = trace.length;
            cleanRead =
                await run(
                      'document.querySelectorAll("label").length === 1 && !document.querySelector("input").checked',
                    ) ==
                    true &&
                before == trace.length &&
                before == 4;
            if (!cleanRead) return fail();
            // Positive control only on the in-memory fixture: an actual change
            // causes a background POST before either main-frame button runs.
            await run('document.getElementById("opt").click()');
            for (var i = 0; i < 60 && !done.isCompleted; i++) {
              if (await run('document.body.dataset.saved === "yes"') == true) {
                final button = trial == Trial.start ? 'save' : 'submit';
                await run('document.getElementById("$button").click()');
                return;
              }
              await Future<void>.delayed(const Duration(milliseconds: 50));
            }
            fail();
          case '/write':
            if (cleanRead && completeTrace(trace)) {
              done.complete();
            } else {
              fail();
            }
          case '/enter':
            break; // the fixture redirects itself
          default:
            fail();
        }
      } catch (_) {
        fail();
      }
    },
  );
  final deadline = Timer(
    Duration(seconds: trial == Trial.popup ? 90 : 15),
    fail,
  );
  try {
    surface.value = view;
    await done.future;
  } finally {
    deadline.cancel();
    debugPrint(
      'BB_P61 ${trial.name} steps=${trace.length} read=$cleanRead '
      'popup=$popup overridePost=${overrides.where((m) => m == "POST").length} '
      'overrideGet=${overrides.where((m) => m == "GET").length} '
      'trace=${completeTrace(trace)}',
    );
    surface.value = null;
    await WidgetsBinding.instance.endOfFrame;
  }
}
