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
  HeadlessInAppWebView? _startingReuseView;
  Completer<LibraryReuseResult>? _reuseDone;
  VoidCallback? _cancelReuse;
  Timer? _idleTimer;
  VoidCallback? _stopSessionListener;
  final Set<Object> _lifecycleOwners = {};
  int _generation = 0;
  int _activeRequests = 0;
  bool _releaseWhenIdle = false;
  static const _document = '$_origin$_path';
  static const _origin = LibrarySeatPolicy.origin;
  static const _path = LibrarySeatPolicy.document;

  bool _isBackground(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden || state == AppLifecycleState.paused;

  void _retainLifecycle(Object owner) {
    if (!_lifecycleOwners.add(owner)) return;
    if (_lifecycleOwners.length == 1) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  void _releaseLifecycle(Object owner) {
    if (!_lifecycleOwners.remove(owner)) return;
    if (_lifecycleOwners.isEmpty) {
      WidgetsBinding.instance.removeObserver(this);
    }
  }

  void _clearLifecycle() {
    if (_lifecycleOwners.isEmpty) return;
    _lifecycleOwners.clear();
    WidgetsBinding.instance.removeObserver(this);
  }

  Future<T> _useReader<T>(Future<T> Function() request) async {
    _idleTimer?.cancel();
    _idleTimer = null;
    if (_stopSessionListener == null) {
      final binding = WidgetsBinding.instance;
      _retainLifecycle(Object());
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
    if (_isBackground(state)) {
      _cancelReuse?.call();
      _requestReclaim();
    }
  }

  @override
  void didHaveMemoryPressure() {
    _cancelReuse?.call();
    _requestReclaim();
  }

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
      // reset() already detached and disposed this view.
      return null;
    }
    final web = await ready.future.timeout(LibrarySeatPolicy.timeout);
    return identical(_view, view) ? web : null;
  }

  Future<void> _disposeReuse(HeadlessInAppWebView view) async {
    try {
      await view.dispose().timeout(CampusLoginPolicy.asyncReadinessTimeout);
    } catch (_) {
      // Already detached. Never retry disposal against a replacement view.
    }
  }

  Future<void> _startReuse(HeadlessInAppWebView view) async {
    // Android ignores dispose() until run() returns. If reset or timeout
    // detaches this instance meanwhile, its startup owns the sole release.
    _startingReuseView = view;
    try {
      await view.run();
    } finally {
      if (identical(_startingReuseView, view)) _startingReuseView = null;
      if (!identical(_reuseView, view)) await _disposeReuse(view);
    }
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
    if (generation != _generation ||
        !schoolSessionEpoch.isCurrent(revision) ||
        _isBackground(WidgetsBinding.instance.lifecycleState)) {
      return LibraryReuseResult.cancelled;
    }
    final done = Completer<LibraryReuseResult>();
    Timer? poll;
    Timer? deadline;
    Timer? probeTimeout;
    VoidCallback? abortProbe;
    var document = 0;
    var probing = 0;
    String? documentAddress;
    HeadlessInAppWebView? view;

    void abortActiveProbe() {
      probeTimeout?.cancel();
      probeTimeout = null;
      final abort = abortProbe;
      abortProbe = null;
      abort?.call();
    }

    void finish(LibraryReuseResult value) {
      poll?.cancel();
      poll = null;
      deadline?.cancel();
      deadline = null;
      abortActiveProbe();
      if (!done.isCompleted) done.complete(value);
    }

    void cancelReuse() {
      if (identical(_reuseDone, done)) finish(LibraryReuseResult.cancelled);
    }

    final stopListening = schoolSessionEpoch.listen(cancelReuse);
    _reuseDone = done;
    _cancelReuse = cancelReuse;
    final lifecycleOwner = Object();
    _retainLifecycle(lifecycleOwner);

    try {
      deadline = Timer(LibrarySeatPolicy.sessionReuseTimeout, () {
        deadline = null;
        finish(LibraryReuseResult.timeout);
      });
      await Future.any<void>([
        done.future.then<void>((_) {}),
        ensureWebViewDebuggingDisabled(),
      ]);
      if (done.isCompleted) return await done.future;
      if (generation != _generation ||
          !identical(_reuseDone, done) ||
          !schoolSessionEpoch.isCurrent(revision) ||
          _isBackground(WidgetsBinding.instance.lifecycleState)) {
        finish(LibraryReuseResult.cancelled);
        return await done.future;
      }

      Future<void> inspectSeatMenu(
        InAppWebViewController web,
        HeadlessInAppWebView owner,
        int doc,
      ) async {
        if (!identical(_reuseView, owner) ||
            done.isCompleted ||
            doc != document ||
            probing != doc ||
            !schoolSessionEpoch.isCurrent(revision)) {
          return;
        }
        final pending = Completer<LibraryReuseResult?>();
        late final Timer timeout;
        void settleCall(LibraryReuseResult? value) {
          if (pending.isCompleted) return;
          timeout.cancel();
          if (identical(probeTimeout, timeout)) probeTimeout = null;
          pending.complete(value);
        }

        void settleResult(LibraryReuseResult? value) {
          if (pending.isCompleted) return;
          if (value != null &&
              value != LibraryReuseResult.timeout &&
              identical(_reuseView, owner) &&
              !done.isCompleted &&
              doc == document &&
              probing == doc &&
              schoolSessionEpoch.isCurrent(revision)) {
            finish(value);
            return;
          }
          settleCall(value);
        }

        timeout = Timer(CampusLoginPolicy.asyncReadinessTimeout, () {
          settleCall(LibraryReuseResult.timeout);
        });
        probeTimeout = timeout;
        void abort() {
          settleCall(LibraryReuseResult.timeout);
        }

        final VoidCallback abortProbeCallback = abort;
        abortProbe = abortProbeCallback;
        try {
          unawaited(
            web
                .callAsyncJavaScript(
                  functionBody: librarySeatReadinessScript(detailed: true),
                )
                .then<void>(
                  (response) {
                    settleResult(
                      response?.error == null
                          ? LibraryReuseResult.fromSeatMenu(response?.value)
                          : LibraryReuseResult.unknown,
                    );
                  },
                  onError: (Object error, StackTrace stack) {
                    settleResult(
                      error is TimeoutException
                          ? LibraryReuseResult.timeout
                          : LibraryReuseResult.unavailable,
                    );
                  },
                ),
          );
        } catch (error) {
          settleResult(
            error is TimeoutException
                ? LibraryReuseResult.timeout
                : LibraryReuseResult.unavailable,
          );
        }
        final result = await pending.future;
        if (identical(abortProbe, abortProbeCallback)) abortProbe = null;
        if (!identical(_reuseView, owner) ||
            done.isCompleted ||
            doc != document ||
            probing != doc ||
            !schoolSessionEpoch.isCurrent(revision)) {
          return;
        }
        if (result != null && result != LibraryReuseResult.timeout) {
          finish(result);
          return;
        }
        poll?.cancel();
        poll = null;
        poll = Timer(const Duration(milliseconds: 500), () {
          poll = null;
          unawaited(inspectSeatMenu(web, owner, doc));
        });
      }

      void handleLoaded(
        InAppWebViewController web,
        WebUri? url,
        HeadlessInAppWebView owner,
      ) {
        if (!identical(_reuseView, owner) ||
            done.isCompleted ||
            !schoolSessionEpoch.isCurrent(revision)) {
          return;
        }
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
          if (document == 0) document = 1;
          if (probing == document && address == documentAddress) return;
          if (probing == document) {
            // A new document arrived without a preceding onLoadStart callback.
            document++;
            probing = 0;
            poll?.cancel();
            poll = null;
            abortActiveProbe();
          }
          documentAddress = address;
          final doc = document;
          probing = doc;
          unawaited(inspectSeatMenu(web, owner, doc));
        } else {
          finish(LibraryReuseResult.unknown);
        }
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
          probing = 0;
          documentAddress = url?.toString();
          poll?.cancel();
          poll = null;
          abortActiveProbe();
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
      if (done.isCompleted ||
          generation != _generation ||
          !identical(_reuseView, view) ||
          !schoolSessionEpoch.isCurrent(revision) ||
          _isBackground(WidgetsBinding.instance.lifecycleState)) {
        finish(LibraryReuseResult.cancelled);
        return await done.future;
      }
      final running = _startReuse(view);
      unawaited(
        running.then<void>(
          (_) {},
          onError: (Object error, StackTrace stack) {
            finish(
              error is TimeoutException
                  ? LibraryReuseResult.timeout
                  : LibraryReuseResult.unavailable,
            );
          },
        ),
      );
      return await done.future;
    } on TimeoutException {
      finish(LibraryReuseResult.timeout);
      return await done.future;
    } catch (_) {
      finish(LibraryReuseResult.unavailable);
      return await done.future;
    } finally {
      stopListening();
      poll?.cancel();
      poll = null;
      deadline?.cancel();
      deadline = null;
      abortActiveProbe();
      if (identical(_reuseDone, done)) {
        _reuseDone = null;
        _cancelReuse = null;
      }
      if (!done.isCompleted) done.complete(LibraryReuseResult.cancelled);
      _releaseLifecycle(lifecycleOwner);
      if (view != null && identical(_reuseView, view)) {
        _reuseView = null;
        if (!identical(_startingReuseView, view)) await _disposeReuse(view);
      }
    }
  }

  Future<void> reset() async {
    _generation++;
    _activeRequests = 0;
    _idleTimer?.cancel();
    _idleTimer = null;
    _releaseWhenIdle = false;
    final stopListening = _stopSessionListener;
    _stopSessionListener = null;
    stopListening?.call();
    final cancelReuse = _cancelReuse;
    _cancelReuse = null;
    if (cancelReuse != null) {
      try {
        cancelReuse();
      } catch (_) {}
    }
    final view = _view;
    final reuseView = _reuseView;
    final reuseDone = _reuseDone;
    _view = null;
    _opening = null;
    _reuseView = null;
    _reuseDone = null;
    _clearLifecycle();
    if (reuseDone != null && !reuseDone.isCompleted) {
      reuseDone.complete(LibraryReuseResult.cancelled);
    }
    await Future.wait<void>([
      if (view != null) view.dispose(),
      if (reuseView != null && !identical(_startingReuseView, reuseView))
        _disposeReuse(reuseView),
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
