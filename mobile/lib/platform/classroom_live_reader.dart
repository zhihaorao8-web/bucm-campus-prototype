import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../config/classroom_limits.dart';
import '../config/network_policy.dart';
import '../config/runtime_config.dart';
import '../domain/classroom_live.dart';
import 'campus_login_navigation.dart';
import 'restricted_webview.dart';

/// One foreground course owns this reader. Only a successful list may leave
/// a document for the next prepare. No permissions or media are cached.
class ClassroomLiveReader {
  _LiveCenter? _center;
  Timer? _idle;

  Future<Map<String, dynamic>> list(String date) => _read(date, null);

  Future<Map<String, dynamic>> prepare(String date, ClassroomLiveSlot slot) =>
      _read(date, slot);

  void cancel() {
    _idle?.cancel();
    _idle = null;
    final center = _center;
    _center = null;
    center?.close({'state': 'error'});
  }

  Future<Map<String, dynamic>> _read(
    String date,
    ClassroomLiveSlot? slot,
  ) async {
    final previous = _center;
    final reuse =
        slot != null &&
        _idle != null &&
        previous != null &&
        previous.date == date &&
        !previous.closed;
    if (!reuse) cancel();
    _idle?.cancel();
    _idle = null;
    final center = _center = reuse ? previous : _LiveCenter(date);
    final result = await center.read(slot);
    if (!identical(_center, center)) return {'state': 'error'};
    if (slot == null && result['state'] == 'slots' && !center.closed) {
      _idle = Timer(ClassroomLimits.liveCenterIdle, cancel);
    } else {
      cancel();
    }
    return result;
  }
}

/// Never follow a new document after accepting the course center. The script
/// independently checks the current top-level location around every request.
class _LiveCenter {
  _LiveCenter(this.date);

  static const _failure = {'state': 'center'};
  static const _timeout = Duration(seconds: 25);
  static const _pollInterval = Duration(milliseconds: 400);
  static const _maxResponse = 256 * 1024;

  final String date;
  final _loaded = Completer<InAppWebViewController?>();
  final _stopped = Completer<Map<String, dynamic>>();
  bool _returnedToCenter = false;
  HeadlessInAppWebView? _view;
  bool get closed => _stopped.isCompleted;

  void close([Map<String, dynamic> reason = _failure]) {
    if (closed) return;
    _stopped.complete(reason);
    if (!_loaded.isCompleted) _loaded.complete(null);
    final view = _view;
    _view = null;
    if (view != null) unawaited(_dispose(view));
  }

  Future<void> _dispose(HeadlessInAppWebView view) async {
    try {
      await view.dispose();
    } catch (_) {
      // Android may have already destroyed the document.
    }
  }

  Future<Map<String, dynamic>> read(ClassroomLiveSlot? slot) async {
    try {
      return await Future.any([
        _stopped.future,
        _execute(slot),
      ]).timeout(_timeout);
    } catch (_) {
      close();
      return _failure;
    }
  }

  Future<Map<String, dynamic>> _execute(ClassroomLiveSlot? slot) async {
    final source = await rootBundle.loadString(AppAssets.classroomLive);
    if (closed) return _stopped.future;
    if (!_loaded.isCompleted) await _open();
    final web = await _loaded.future;
    if (web == null || closed) return _stopped.future;
    final body = source.replaceFirst(
      '__CLASSROOM_LIVE_COMMAND__',
      jsonEncode({
        'action': slot == null ? 'list' : 'prepare',
        'date': date,
        if (slot != null) 'slot': slot.identity,
      }),
    );
    while (!closed) {
      // A hash-only route change need not fire onLoadStart. Check before
      // sending the selected slot to the page, including on a warm prepare.
      if (slot != null) {
        final url = await web.getUrl();
        if (closed) break;
        if (!_courseCenter(url)) {
          _rejectNavigation(url);
          break;
        }
      }
      final answer = await web.callAsyncJavaScript(functionBody: body);
      if (closed) break;
      final value = answer?.value;
      if (answer?.error != null ||
          value is! String ||
          value.length > _maxResponse) {
        return _failure;
      }
      final result = Map<String, dynamic>.from(jsonDecode(value) as Map);
      // The official client can reject its request just before it navigates
      // to the login shell. Let an explicit navigation win that race.
      if (result['state'] == 'permission') {
        return _stopped.future.timeout(
          ClassroomLimits.dataPoll,
          onTimeout: () => result,
        );
      }
      if (result['state'] != 'initializing') return result;
      await Future<void>.delayed(_pollInterval);
    }
    return _stopped.future;
  }

  Future<void> _open() async {
    await ensureWebViewDebuggingDisabled();
    if (closed) return;
    final view = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(
        url: WebUri(SchoolEndpoints.classroomCourses),
      ),
      initialSettings: restrictedWebViewSettings(
        supportMultipleWindows: true,
        cacheEnabled: false,
        saveFormData: false,
      ),
      shouldOverrideUrlLoading: (_, action) async {
        if (!closed &&
            !_loaded.isCompleted &&
            action.isForMainFrame &&
            _allowed(action.request.url)) {
          return NavigationActionPolicy.ALLOW;
        }
        if (action.isForMainFrame) {
          final url = action.request.url;
          // A signal only. Never follow or rewrite the cleartext URL.
          if (_loaded.isCompleted &&
              classroomLiveLoginRedirect(url?.rawValue)) {
            close({'state': 'authentication'});
          } else {
            _rejectNavigation(url);
          }
        }
        return NavigationActionPolicy.CANCEL;
      },
      onLoadStart: (_, url) {
        if (_loaded.isCompleted || !_allowed(url)) _rejectNavigation(url);
      },
      onLoadStop: (web, url) async {
        if (closed) return;
        if (_courseCenter(url)) {
          if (!_loaded.isCompleted) _loaded.complete(web);
        } else if (!_loaded.isCompleted &&
            _allowed(url) &&
            url?.host == SchoolEndpoints.classroomHost &&
            url?.path == '/cc/' &&
            !_returnedToCenter) {
          _returnedToCenter = true;
          try {
            await web.loadUrl(
              urlRequest: URLRequest(
                url: WebUri(SchoolEndpoints.classroomCourses),
              ),
            );
          } catch (_) {
            close();
          }
        } else {
          _rejectNavigation(url);
        }
      },
      onCreateWindow: (_, _) async => false,
      onPermissionRequest: denyWebViewPermission,
      onReceivedServerTrustAuthRequest: (_, _) async {
        close();
        return ServerTrustAuthResponse(
          action: ServerTrustAuthResponseAction.CANCEL,
        );
      },
      onReceivedError: (_, request, _) {
        if (request.isForMainFrame == true) close();
      },
      onReceivedHttpError: (_, request, response) {
        if (request.isForMainFrame != true) return;
        close(switch (response.statusCode) {
          401 => {'state': 'authentication'},
          403 => {'state': 'forbidden'},
          _ => _failure,
        });
      },
    );
    // Android's headless dispose is a no-op until run finishes.
    try {
      await view.run();
      if (!closed) _view = view;
    } finally {
      if (_view == null) await _dispose(view);
    }
  }

  void _rejectNavigation(WebUri? url) {
    close(
      _allowed(url) && campusCasForm(url.toString())
          ? {'state': 'authentication'}
          : _failure,
    );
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
