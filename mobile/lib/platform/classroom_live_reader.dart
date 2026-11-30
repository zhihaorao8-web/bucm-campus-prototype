import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../config/network_policy.dart';
import '../config/runtime_config.dart';
import '../domain/classroom_live.dart';
import 'campus_login_navigation.dart';

/// Runs a bounded query inside the HTTPS course center's existing session.
/// No official playback page is opened and no credentials are extracted.
class ClassroomLiveReader {
  static const _unavailable = {'state': 'error'};
  static const _timeout = Duration(seconds: 25);
  static const _pollInterval = Duration(milliseconds: 400);
  static const _maxResponse = 256 * 1024;
  Completer<Map<String, dynamic>>? _pending;

  Future<Map<String, dynamic>> list(String date) =>
      _read({'action': 'list', 'date': date});

  Future<Map<String, dynamic>> prepare(String date, ClassroomLiveSlot slot) =>
      _read({'action': 'prepare', 'date': date, 'slot': slot.identity});

  void cancel() {
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete(_unavailable);
    }
  }

  Future<Map<String, dynamic>> _read(Map<String, Object> command) async {
    cancel();
    final done = Completer<Map<String, dynamic>>();
    _pending = done;
    HeadlessInAppWebView? view;
    int? inspecting;
    var navigation = 0;
    var returnedToCenter = false;
    Timer? poll;

    bool current() => identical(_pending, done) && !done.isCompleted;
    void finish(Map<String, dynamic> value) {
      poll?.cancel();
      if (current()) done.complete(value);
    }

    try {
      final source = await rootBundle.loadString(AppAssets.classroomLive);
      if (!current()) return _unavailable;
      final body = source.replaceFirst(
        '__CLASSROOM_LIVE_COMMAND__',
        jsonEncode(command),
      );

      Future<void> inspect(InAppWebViewController web, int document) async {
        if (!current() || inspecting == document || document != navigation) {
          return;
        }
        inspecting = document;
        try {
          final answer = await web.callAsyncJavaScript(functionBody: body);
          if (!current() || document != navigation) return;
          final value = answer?.value;
          if (answer?.error != null ||
              value is! String ||
              value.length > _maxResponse) {
            finish(_unavailable);
            return;
          }
          final result = Map<String, dynamic>.from(jsonDecode(value) as Map);
          if (result['state'] == 'initializing') {
            poll = Timer(
              _pollInterval,
              () => unawaited(inspect(web, document)),
            );
          } else {
            finish(result);
          }
        } catch (_) {
          if (document == navigation) finish(_unavailable);
        } finally {
          if (inspecting == document) inspecting = null;
        }
      }

      view = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(
          url: WebUri(SchoolEndpoints.classroomCourses),
        ),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          domStorageEnabled: true,
          useShouldOverrideUrlLoading: true,
          supportMultipleWindows: true,
          allowFileAccess: false,
          allowContentAccess: false,
          thirdPartyCookiesEnabled: false,
          cacheEnabled: false,
          saveFormData: false,
          isInspectable: false,
          mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
        ),
        shouldOverrideUrlLoading: (_, action) async {
          if (current() &&
              action.isForMainFrame &&
              _allowed(action.request.url)) {
            return NavigationActionPolicy.ALLOW;
          }
          if (action.isForMainFrame) finish(_unavailable);
          return NavigationActionPolicy.CANCEL;
        },
        onLoadStart: (_, url) {
          navigation++;
          poll?.cancel();
          if (!_allowed(url)) finish(_unavailable);
        },
        onLoadStop: (web, url) async {
          if (!current()) return;
          if (campusCasForm(url?.toString())) {
            finish({'state': 'authentication'});
          } else if (_courseCenter(url)) {
            await inspect(web, navigation);
          } else if (url?.host == SchoolEndpoints.classroomHost &&
              url?.path == '/cc/' &&
              !returnedToCenter) {
            returnedToCenter = true;
            await web.loadUrl(
              urlRequest: URLRequest(
                url: WebUri(SchoolEndpoints.classroomCourses),
              ),
            );
          } else {
            finish(_unavailable);
          }
        },
        onCreateWindow: (_, _) async => false,
        onPermissionRequest: (_, request) async => PermissionResponse(
          resources: request.resources,
          action: PermissionResponseAction.DENY,
        ),
        onReceivedServerTrustAuthRequest: (_, _) async {
          finish(_unavailable);
          return ServerTrustAuthResponse(
            action: ServerTrustAuthResponseAction.CANCEL,
          );
        },
        onReceivedError: (_, request, _) {
          if (request.isForMainFrame == true) finish(_unavailable);
        },
        onReceivedHttpError: (_, request, response) {
          if (request.isForMainFrame != true) return;
          finish(switch (response.statusCode) {
            401 => {'state': 'authentication'},
            403 => {'state': 'forbidden'},
            _ => _unavailable,
          });
        },
      );
      await view.run().timeout(_timeout);
      return await done.future.timeout(_timeout, onTimeout: () => _unavailable);
    } catch (_) {
      return _unavailable;
    } finally {
      poll?.cancel();
      if (identical(_pending, done)) _pending = null;
      // Closing the document stops any late school client requests or callbacks.
      try {
        await view?.dispose();
      } catch (_) {
        // The WebView may already have been torn down by Android.
      }
    }
  }

  static bool _allowed(WebUri? address) {
    if (address == null ||
        address.scheme != 'https' ||
        address.port != 443 ||
        address.userInfo.isNotEmpty) {
      return false;
    }
    if (campusCasForm(address.toString())) return true;
    return address.host == SchoolEndpoints.classroomHost &&
        ((address.path == '/coursePlatform/' &&
                (!address.hasFragment ||
                    address.fragment.split('?').first ==
                        '/courseCenter/index')) ||
            address.path == '/cc/' ||
            address.path == '/bd/auth/authLogin');
  }

  static bool _courseCenter(WebUri? address) =>
      _allowed(address) &&
      address!.host == SchoolEndpoints.classroomHost &&
      address.path == '/coursePlatform/' &&
      address.fragment.split('?').first == '/courseCenter/index';
}
