import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../config/network_policy.dart';
import '../domain/library_seats.dart';
import '../domain/schedule.dart';
import 'campus_login_navigation.dart';
import 'library_seat_navigation.dart';
import 'restricted_webview.dart';
import 'session_epoch_guard.dart';

enum LibraryReadFailure { login, forbidden, unavailable }

enum LibraryReuseResult {
  ready,
  authentication,
  network,
  timeout,
  unavailable,
  forbidden,
  unknown,
  cancelled;

  /// A false probe is still waiting for the school page to initialize.
  static LibraryReuseResult? fromSeatMenu(Object? value) => switch (value) {
    true => ready,
    false => null,
    'authentication' => authentication,
    'forbidden' => forbidden,
    'network' => network,
    'timeout' => timeout,
    'unavailable' => unavailable,
    _ => unknown,
  };
}

enum LibraryWriteStatus {
  ok,
  rejected,
  login,
  webRequired,
  notEligible,
  precheckFailed,
  uncertain,
}

class LibraryWriteResult {
  const LibraryWriteResult(
    this.status, {
    this.bookingId = '',
    this.message = '',
    this.reason = '',
  });

  final LibraryWriteStatus status;
  final String bookingId;
  final String message;
  final String reason;
}

class LibrarySeatReader with WidgetsBindingObserver {
  HeadlessInAppWebView? _view;
  Future<InAppWebViewController?>? _opening;
  HeadlessInAppWebView? _reuseView;
  Completer<LibraryReuseResult>? _reuseDone;
  Timer? _idleTimer;
  VoidCallback? _stopSessionListener;
  int _generation = 0;
  int _activeRequests = 0;
  bool _releaseWhenIdle = false;
  static const _document = '$_origin$_path';
  static const _origin = LibrarySeatPolicy.origin;
  static const _path = LibrarySeatPolicy.document;

  bool _isBackground(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden || state == AppLifecycleState.paused;

  Future<T> _useReader<T>(Future<T> Function() request) async {
    _idleTimer?.cancel();
    _idleTimer = null;
    if (_stopSessionListener == null) {
      final binding = WidgetsBinding.instance;
      binding.addObserver(this);
      _releaseWhenIdle = _isBackground(binding.lifecycleState);
      _stopSessionListener = schoolSessionEpoch.listen(() {
        // Session invalidation intentionally supersedes even in-flight work.
        unawaited(_reclaim());
      });
    }
    final generation = _generation;
    _activeRequests++;
    try {
      return await request();
    } finally {
      _finishRequest(generation);
    }
  }

  void _finishRequest(int generation) {
    if (generation != _generation) return;
    _activeRequests--;
    if (_activeRequests != 0 || _opening == null) return;
    if (_releaseWhenIdle) {
      unawaited(_reclaim());
    } else {
      _idleTimer = Timer(LibrarySeatPolicy.idleViewTimeout, _requestReclaim);
    }
  }

  void _requestReclaim() {
    _idleTimer?.cancel();
    _idleTimer = null;
    _releaseWhenIdle = true;
    if (_activeRequests == 0) unawaited(_reclaim());
  }

  Future<void> _reclaim() async {
    try {
      await reset();
    } catch (_) {
      // Detachment is synchronous. A native disposal failure must not prevent
      // the next user action from opening a new reader.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isBackground(state)) _requestReclaim();
  }

  @override
  void didHaveMemoryPressure() => _requestReclaim();

  Future<InAppWebViewController?> _open(int generation) async {
    await ensureWebViewDebuggingDisabled();
    if (generation != _generation) return null;
    final ready = Completer<InAppWebViewController?>();
    final view = HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_document)),
      initialSettings: restrictedWebViewSettings(
        supportMultipleWindows: true,
        // This inline document has no forms. Preserve the plugin default.
        saveFormData: true,
      ),
      shouldOverrideUrlLoading: (_, request) async =>
          request.request.url?.toString() == _document
          ? NavigationActionPolicy.ALLOW
          : NavigationActionPolicy.CANCEL,
      onCreateWindow: (_, _) async => false,
      onLoadStop: (web, url) {
        if (!ready.isCompleted) {
          ready.complete(url?.toString() == _document ? web : null);
        }
      },
      onReceivedError: (_, request, _) {
        if (request.isForMainFrame == true && !ready.isCompleted) {
          ready.complete(null);
        }
      },
      onReceivedHttpError: (_, request, _) {
        if (request.isForMainFrame == true && !ready.isCompleted) {
          ready.complete(null);
        }
      },
      onReceivedServerTrustAuthRequest: cancelWebViewServerTrust,
    );
    _view = view;
    await view.run();
    if (!identical(_view, view)) {
      await view.dispose();
      return null;
    }
    final web = await ready.future.timeout(LibrarySeatPolicy.timeout);
    return identical(_view, view) ? web : null;
  }

  Future<LibraryReuseResult> tryReuseCampusSession() async {
    final revision = schoolSessionEpoch.capture();
    final resetDone = reset();
    final generation = _generation;
    try {
      await resetDone;
    } catch (_) {
      return LibraryReuseResult.unavailable;
    }
    if (generation != _generation || !schoolSessionEpoch.isCurrent(revision)) {
      return LibraryReuseResult.cancelled;
    }
    final done = Completer<LibraryReuseResult>();
    Timer? poll;
    var document = 0;
    HeadlessInAppWebView? view;

    void finish(LibraryReuseResult value) {
      poll?.cancel();
      if (!done.isCompleted) done.complete(value);
    }

    void sessionChanged() {
      if (identical(_reuseDone, done)) finish(LibraryReuseResult.cancelled);
    }

    Future<void> inspectSeatMenu(
      InAppWebViewController web,
      HeadlessInAppWebView owner,
      int doc,
    ) async {
      if (!identical(_reuseView, owner) ||
          done.isCompleted ||
          doc != document ||
          !schoolSessionEpoch.isCurrent(revision)) {
        return;
      }
      LibraryReuseResult? result;
      try {
        final response = await web
            .callAsyncJavaScript(
              functionBody: librarySeatReadinessScript(detailed: true),
            )
            .timeout(CampusLoginPolicy.asyncReadinessTimeout);
        result = response?.error == null
            ? LibraryReuseResult.fromSeatMenu(response?.value)
            : LibraryReuseResult.unknown;
      } on TimeoutException {
        result = LibraryReuseResult.timeout;
      } catch (_) {
        result = LibraryReuseResult.unavailable;
      }
      if (!identical(_reuseView, owner) ||
          done.isCompleted ||
          doc != document ||
          !schoolSessionEpoch.isCurrent(revision)) {
        return;
      }
      if (result != null && result != LibraryReuseResult.timeout) {
        finish(result);
        return;
      }
      poll?.cancel();
      poll = Timer(
        const Duration(milliseconds: 500),
        () => unawaited(inspectSeatMenu(web, owner, doc)),
      );
    }

    void handleLoaded(
      InAppWebViewController web,
      WebUri? url,
      HeadlessInAppWebView owner,
    ) {
      if (!identical(_reuseView, owner) || done.isCompleted) return;
      final address = url?.toString();
      // Only treat committed CAS form documents as unauthenticated, never 302 redirects.
      if (campusCasForm(address)) {
        final targets = Uri.parse(address!).queryParametersAll['service'];
        finish(
          targets == null ||
                  targets.length == 1 && librarySeatPage(targets.single)
              ? LibraryReuseResult.authentication
              : LibraryReuseResult.unknown,
        );
        return;
      }
      if (librarySeatPage(address)) {
        final doc = ++document;
        unawaited(inspectSeatMenu(web, owner, doc));
      } else {
        finish(LibraryReuseResult.unknown);
      }
    }

    final stopListening = schoolSessionEpoch.listen(sessionChanged);
    _reuseDone = done;
    try {
      await ensureWebViewDebuggingDisabled();
      if (!identical(_reuseDone, done) ||
          done.isCompleted ||
          !schoolSessionEpoch.isCurrent(revision)) {
        return LibraryReuseResult.cancelled;
      }
      view = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(
          url: WebUri(SchoolEndpoints.librarySeatHome),
        ),
        initialSettings: restrictedWebViewSettings(
          supportMultipleWindows: true,
          cacheEnabled: false,
        ),
        shouldOverrideUrlLoading: (_, action) async {
          if (librarySeatNavigation(action.request.url?.toString())) {
            return NavigationActionPolicy.ALLOW;
          }
          if (action.isForMainFrame) finish(LibraryReuseResult.unknown);
          return NavigationActionPolicy.CANCEL;
        },
        onCreateWindow: (_, _) async => false,
        onReceivedServerTrustAuthRequest: (web, challenge) async {
          finish(LibraryReuseResult.network);
          return cancelWebViewServerTrust(web, challenge);
        },
        onPermissionRequest: denyWebViewPermission,
        onLoadStart: (_, url) {
          if (!librarySeatNavigation(url?.toString())) {
            finish(LibraryReuseResult.unknown);
            return;
          }
          document++;
          poll?.cancel();
        },
        onPageCommitVisible: (web, url) => handleLoaded(web, url, view!),
        onLoadStop: (web, url) => handleLoaded(web, url, view!),
        onReceivedError: (_, request, error) {
          if (request.isForMainFrame != true) return;
          finish(
            error.type == WebResourceErrorType.TIMEOUT
                ? LibraryReuseResult.timeout
                : LibraryReuseResult.network,
          );
        },
        onReceivedHttpError: (_, request, response) {
          if (request.isForMainFrame != true) return;
          finish(switch (response.statusCode ?? 0) {
            401 when librarySeatNavigation(request.url.toString()) =>
              LibraryReuseResult.authentication,
            403 => LibraryReuseResult.forbidden,
            408 || 504 => LibraryReuseResult.timeout,
            429 || >= 500 => LibraryReuseResult.unavailable,
            _ => LibraryReuseResult.unknown,
          });
        },
      );
      _reuseView = view;
      if (!schoolSessionEpoch.isCurrent(revision)) {
        return LibraryReuseResult.cancelled;
      }
      await view.run();
      if (!identical(_reuseView, view) ||
          !schoolSessionEpoch.isCurrent(revision)) {
        return LibraryReuseResult.cancelled;
      }
      return await done.future.timeout(
        LibrarySeatPolicy.sessionReuseTimeout,
        onTimeout: () => LibraryReuseResult.timeout,
      );
    } on TimeoutException {
      return LibraryReuseResult.timeout;
    } catch (_) {
      return LibraryReuseResult.unavailable;
    } finally {
      stopListening();
      poll?.cancel();
      if (!done.isCompleted) done.complete(LibraryReuseResult.cancelled);
      if (identical(_reuseDone, done)) _reuseDone = null;
      if (identical(_reuseView, view)) _reuseView = null;
      try {
        await view?.dispose();
      } catch (_) {}
    }
  }

  Future<void> reset() async {
    _generation++;
    _activeRequests = 0;
    _idleTimer?.cancel();
    _idleTimer = null;
    _releaseWhenIdle = false;
    final stopListening = _stopSessionListener;
    if (stopListening != null) {
      _stopSessionListener = null;
      stopListening();
      WidgetsBinding.instance.removeObserver(this);
    }
    final view = _view;
    final reuseView = _reuseView;
    final reuseDone = _reuseDone;
    _view = null;
    _opening = null;
    _reuseView = null;
    _reuseDone = null;
    if (reuseDone != null && !reuseDone.isCompleted) {
      reuseDone.complete(LibraryReuseResult.cancelled);
    }
    await Future.wait<void>([
      if (view != null) view.dispose(),
      if (reuseView != null) reuseView.dispose(),
    ]);
  }

  Future<Map<String, dynamic>> _read(Map<String, Object> job) =>
      _useReader(() => _readCommand(job));

  Future<Map<String, dynamic>> _readCommand(Map<String, Object> job) async {
    final opening = _opening ??= _open(_generation);
    final web = await opening.catchError((Object _) => null);
    if (web == null || !identical(_opening, opening)) {
      if (identical(_opening, opening)) await reset();
      throw LibraryReadFailure.unavailable;
    }
    try {
      final src = await rootBundle.loadString(LibrarySeatPolicy.readAsset);
      if (!identical(_opening, opening)) throw LibraryReadFailure.unavailable;
      final response = await web
          .callAsyncJavaScript(functionBody: _scriptWithCommand(src, job))
          .timeout(LibrarySeatPolicy.timeout + const Duration(seconds: 2));
      final value = response?.value;
      if (!identical(_opening, opening) ||
          response?.error != null ||
          value is! String ||
          value.length > LibrarySeatPolicy.maxBodyBytes) {
        throw LibraryReadFailure.unavailable;
      }
      final payload = jsonDecode(value) as Map<String, dynamic>;
      switch (payload['status']) {
        case 'ok':
          return payload;
        case 'login':
          throw LibraryReadFailure.login;
        case 'forbidden':
          throw LibraryReadFailure.forbidden;
        default:
          throw LibraryReadFailure.unavailable;
      }
    } on LibraryReadFailure catch (failure) {
      if (failure != LibraryReadFailure.login && identical(_opening, opening)) {
        await reset();
      }
      rethrow;
    } catch (_) {
      if (identical(_opening, opening)) await reset();
      throw LibraryReadFailure.unavailable;
    }
  }

  String _scriptWithCommand(String src, Map<String, Object> job) => src
      .replaceFirst('__LIBRARY_SEAT_COMMAND__', jsonEncode(job))
      .replaceFirst(
        '__LIBRARY_SEAT_CONFIG__',
        jsonEncode({
          'origin': _origin,
          'document': _path,
          'bookingPageSize': LibrarySeatPolicy.bookingPageSize,
          'bookingStatusFilter': LibrarySeatPolicy.bookingStatusFilter,
          'timeout': LibrarySeatPolicy.timeout.inMilliseconds,
          'maxRows': LibrarySeatPolicy.maxRows,
          'maxBodyBytes': LibrarySeatPolicy.maxBodyBytes,
        }),
      );

  Future<LibraryWriteResult> reserve({
    required String seatId,
    required DateTime date,
    required int startMinutes,
    required int endMinutes,
  }) => _write({
    'action': 'reserve',
    'seat': seatId,
    'date': isoDate(date),
    'start': formatClockMinutes(startMinutes),
    'end': formatClockMinutes(endMinutes),
  });

  Future<LibraryWriteResult> cancelBooking(
    LibraryBooking booking,
    DateTime begin,
    DateTime end,
    int page,
  ) => _write({
    'action': 'cancel',
    'bookingId': booking.id,
    'seatLabel': booking.seat,
    'beginAt': booking.begin,
    'endAt': booking.end,
    'begin': isoDate(begin),
    'end': isoDate(end),
    'page': page,
  });

  Future<LibraryWriteResult> _write(Map<String, Object> command) =>
      _useReader(() => _writeCommand(command));

  Future<LibraryWriteResult> _writeCommand(Map<String, Object> command) async {
    final opening = _opening ??= _open(_generation);
    final web = await opening.catchError((Object _) => null);
    if (web == null || !identical(_opening, opening)) {
      if (identical(_opening, opening)) await reset();
      return const LibraryWriteResult(LibraryWriteStatus.precheckFailed);
    }
    var invoked = false;
    try {
      final src = await rootBundle.loadString(LibrarySeatPolicy.writeAsset);
      if (!identical(_opening, opening)) {
        return const LibraryWriteResult(LibraryWriteStatus.precheckFailed);
      }
      final body = _scriptWithCommand(src, command);
      invoked = true;
      final response = await web
          .callAsyncJavaScript(functionBody: body)
          .timeout(LibrarySeatPolicy.timeout + const Duration(seconds: 2));
      final value = response?.value;
      if (!identical(_opening, opening) ||
          response?.error != null ||
          value is! String ||
          value.length > LibrarySeatPolicy.maxBodyBytes) {
        if (identical(_opening, opening)) await reset();
        return const LibraryWriteResult(LibraryWriteStatus.uncertain);
      }
      final payload = jsonDecode(value) as Map<String, dynamic>;
      String field(String key) =>
          payload[key] is String ? payload[key] as String : '';
      switch (payload['status']) {
        case 'ok':
          return LibraryWriteResult(
            LibraryWriteStatus.ok,
            bookingId: field('bookingId'),
            message: field('message'),
          );
        case 'rejected':
          return LibraryWriteResult(
            LibraryWriteStatus.rejected,
            message: field('message'),
          );
        case 'login':
          return const LibraryWriteResult(LibraryWriteStatus.login);
        case 'web_required':
          return LibraryWriteResult(
            LibraryWriteStatus.webRequired,
            reason: field('reason'),
          );
        case 'precheck_error':
          return const LibraryWriteResult(LibraryWriteStatus.precheckFailed);
        case 'not_eligible':
          return const LibraryWriteResult(LibraryWriteStatus.notEligible);
        default:
          if (identical(_opening, opening)) await reset();
          return const LibraryWriteResult(LibraryWriteStatus.uncertain);
      }
    } catch (_) {
      if (identical(_opening, opening)) await reset();
      return LibraryWriteResult(
        invoked
            ? LibraryWriteStatus.uncertain
            : LibraryWriteStatus.precheckFailed,
      );
    }
  }

  Future<List<LibraryArea>> areas() async => _rows(
    await _read({'action': 'areas'}),
    LibraryArea.fromJson,
    (area) => area.id,
  );

  Future<List<LibrarySeat>> seats(String area, DateTime date) async => _rows(
    await _read({'action': 'seats', 'area': area, 'date': isoDate(date)}),
    LibrarySeat.fromJson,
    (seat) => seat.id,
  );

  Future<LibraryBookingPage> bookings(
    DateTime begin,
    DateTime end,
    int page,
  ) async {
    final payload = await _read({
      'action': 'bookings',
      'begin': isoDate(begin),
      'end': isoDate(end),
      'page': page,
    });
    final count = payload['count'];
    if (count is! int) throw LibraryReadFailure.unavailable;
    return LibraryBookingPage(
      _rows(payload, LibraryBooking.fromJson, (booking) => booking.id),
      count > page * LibrarySeatPolicy.bookingPageSize,
      page: page,
      totalCount: count,
    );
  }

  List<T> _rows<T>(
    Map<String, dynamic> payload,
    T Function(Map<String, dynamic>) parse,
    String Function(T) id,
  ) {
    try {
      final rows = (payload['rows'] as List)
          .cast<Map<String, dynamic>>()
          .map(parse)
          .toList();
      if (rows.length > LibrarySeatPolicy.maxRows ||
          rows.map(id).toSet().length != rows.length) {
        throw LibraryReadFailure.unavailable;
      }
      return List.unmodifiable(rows);
    } catch (_) {
      throw LibraryReadFailure.unavailable;
    }
  }
}
