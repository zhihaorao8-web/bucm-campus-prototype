import 'dart:async';
import 'dart:convert';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _observeOsBackground = bool.fromEnvironment(
  'CAMPUS_WEBVIEW_OS_BACKGROUND',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android Headless WebView releases and transparently reopens', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    final original = InAppWebViewPlatform.instance!;
    final platform = _SyntheticLibraryPlatform(original);
    InAppWebViewPlatform.instance = platform;
    PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
    final reader = LibrarySeatReader();
    try {
      Future<_TrackedHeadlessView> open() async {
        expect((await reader.areas()).single.name, 'Synthetic area');
        final view = platform.views.last;
        expect(view.native.isRunning(), isTrue);
        return view;
      }

      final first = await open();
      expect(await open(), same(first));
      final idle = Stopwatch()..start();
      await first.disposed.future.timeout(
        LibrarySeatPolicy.idleViewTimeout + const Duration(seconds: 15),
      );
      expect(idle.elapsed, greaterThanOrEqualTo(const Duration(seconds: 119)));
      expect(first.native.isRunning(), isFalse);

      final second = await open();
      expect(second, isNot(same(first)));
      final blocked = Completer<void>();
      final arrived = Completer<void>();
      platform.beforeReply = () async {
        arrived.complete();
        await blocked.future;
      };
      final request = reader.areas();
      try {
        await arrived.future.timeout(const Duration(seconds: 5));
        binding.handleMemoryPressure();
        expect(second.native.isRunning(), isTrue);
        expect(second.disposed.isCompleted, isFalse);
      } finally {
        blocked.complete();
        platform.beforeReply = null;
      }
      expect((await request).single.name, 'Synthetic area');
      await second.disposed.future.timeout(const Duration(seconds: 5));
      expect(second.native.isRunning(), isFalse);

      final third = await open();
      if (_observeOsBackground) {
        final resumed = Completer<void>();
        final lifecycle = AppLifecycleListener(
          onResume: () {
            if (!resumed.isCompleted) resumed.complete();
          },
        );
        try {
          debugPrint('CAMPUS_WEBVIEW_BACKGROUND_READY');
          await third.disposed.future.timeout(const Duration(seconds: 45));
          debugPrint('CAMPUS_WEBVIEW_BACKGROUND_RELEASED');
          await resumed.future.timeout(const Duration(seconds: 45));
        } finally {
          lifecycle.dispose();
        }
      } else {
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await third.disposed.future.timeout(const Duration(seconds: 5));
        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      }
      expect(third.native.isRunning(), isFalse);
      final reopened = await open();
      expect(platform.views, hasLength(4));
      expect(platform.replies, 6);
      await reader.reset();
      expect(reopened.native.isRunning(), isFalse);
      debugPrint('CAMPUS_WEBVIEW_NATIVE_LIFECYCLE_PASSED');
    } finally {
      await reader.reset();
      InAppWebViewPlatform.instance = original;
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Keep the actual Android WebView, but provide local responses for every URL.
class _SyntheticLibraryPlatform extends InAppWebViewPlatform {
  _SyntheticLibraryPlatform(this.android);

  final InAppWebViewPlatform android;
  final views = <_TrackedHeadlessView>[];
  Future<void> Function()? beforeReply;
  int replies = 0;

  @override
  PlatformHeadlessInAppWebView createPlatformHeadlessInAppWebView(
    PlatformHeadlessInAppWebViewCreationParams params,
  ) {
    final native = android.createPlatformHeadlessInAppWebView(
      PlatformHeadlessInAppWebViewCreationParams(
        controllerFromPlatform: params.controllerFromPlatform,
        initialUrlRequest: params.initialUrlRequest,
        initialSettings: params.initialSettings!
          ..useShouldInterceptRequest = true,
        shouldOverrideUrlLoading: params.shouldOverrideUrlLoading,
        onLoadStop: params.onLoadStop,
        onCreateWindow: params.onCreateWindow,
        onReceivedError: params.onReceivedError,
        onReceivedHttpError: params.onReceivedHttpError,
        onReceivedServerTrustAuthRequest:
            params.onReceivedServerTrustAuthRequest,
        shouldInterceptRequest: (_, request) async {
          final url = request.url.toString();
          if (url ==
              '${LibrarySeatPolicy.origin}${LibrarySeatPolicy.document}') {
            return _reply(
              'text/html',
              '<!doctype html><title>Synthetic</title>',
            );
          }
          if (url == '${LibrarySeatPolicy.origin}/ic-web/seatMenu') {
            replies++;
            await beforeReply?.call();
            return _reply(
              'application/json',
              '{"code":0,"data":[{"id":42,"name":"Synthetic area"}]}',
            );
          }
          return _reply('text/plain', '', status: 404);
        },
      ),
    );
    final view = _TrackedHeadlessView(params, native);
    views.add(view);
    return view;
  }

  WebResourceResponse _reply(String type, String content, {int status = 200}) =>
      WebResourceResponse(
        contentType: type,
        contentEncoding: 'utf-8',
        statusCode: status,
        reasonPhrase: status == 200 ? 'OK' : 'Not Found',
        headers: {'Content-Type': type, 'Cache-Control': 'no-store'},
        data: utf8.encode(content),
      );
}

class _TrackedHeadlessView extends PlatformHeadlessInAppWebView {
  _TrackedHeadlessView(super.params, this.native) : super.implementation();

  final PlatformHeadlessInAppWebView native;
  final disposed = Completer<void>();

  @override
  Future<void> run() => native.run();

  @override
  Future<void> dispose() async {
    await native.dispose();
    if (!disposed.isCompleted) disposed.complete();
  }
}
