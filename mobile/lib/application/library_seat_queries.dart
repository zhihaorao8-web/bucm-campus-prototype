import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/library_seats.dart';
import '../domain/schedule.dart';
import '../platform/library_seat_reader.dart';
import '../platform/session_epoch_guard.dart';

typedef LibraryBookingQuery = ({DateTime begin, DateTime end, int page});

/// Only valid for the controller, query and school session that opened the sheet.
final class LibraryConfirmation<T> {
  LibraryConfirmation._(this.target, this._revision)
    : _session = schoolSessionEpoch.capture();

  final T target;
  final Object _revision;
  final int _session;
}

enum LibrarySubmissionKind {
  confirmed,
  submittedUnverified,
  availabilityChanged,
  rejected,
  webRequired,
  precheckFailed,
  authInterrupted,
  uncertain,
}

class LibrarySubmissionState {
  const LibrarySubmissionState({
    required this.kind,
    required this.request,
    this.booking,
    this.bookingId = '',
    this.message = '',
    this.reason = '',
  });

  final LibrarySubmissionKind kind;
  final LibraryBookingRequest request;
  final LibraryBooking? booking;
  final String bookingId;
  final String message;
  final String reason;
}

class LibraryCancellationState {
  const LibraryCancellationState(
    this.status,
    this.booking, {
    this.removed = false,
  });

  final LibraryWriteStatus status;
  final LibraryBooking booking;
  final bool removed;
}

class LibrarySeatQueries extends ChangeNotifier {
  LibrarySeatQueries(this._reader, {DateTime Function()? now})
    : _now = now ?? schoolNow;

  final LibrarySeatReader _reader;
  final DateTime Function() _now;
  Object _revision = Object();
  LibraryBookingQuery? _loadedQuery;
  LibraryBookingQuery? _verification;

  /// A pending write can only resume as a read of its original booking list.
  LibraryBookingQuery? get pendingVerification => _verification;

  LibraryBookingQuery? get verificationAfterLogin => pendingVerification;

  bool hasBookingsFor(LibraryBookingQuery query) =>
      bookings != null && _loadedQuery == query;

  LibraryConfirmation<T> confirmationFor<T>(T target) =>
      LibraryConfirmation._(target, _revision);

  bool _accepts(LibraryConfirmation<Object> confirmation) =>
      !_disposed &&
      !submitting &&
      !loading &&
      !needsLogin &&
      !sessionCleared &&
      confirmation._revision == _revision &&
      schoolSessionEpoch.isCurrent(confirmation._session);

  /// Only the same failed area/seat read can finish a saved-login probe.
  Object? _failedSeatRead;
  Object? get recoverableRead =>
      needsLogin && _failedSeatRead == _revision ? _revision : null;

  bool _disposed = false;
  bool loading = false,
      submitting = false,
      needsLogin = false,
      failed = false,
      sessionCleared = false;
  List<LibraryArea>? areas;
  List<LibrarySeat>? seats;
  LibraryBookingPage? bookings;
  LibrarySubmissionState? submission;
  LibraryCancellationState? cancellation;
  final _cancelledOrUncertain = <String>{};

  bool canCancelBooking(LibraryBooking booking) =>
      !_disposed &&
      !loading &&
      !submitting &&
      !_cancelledOrUncertain.contains(booking.id) &&
      bookings?.rows.contains(booking) == true &&
      booking.canRequestCancellation(DateTime.now());

  void _handleError(Object error, {bool seatRead = false}) {
    needsLogin = error == LibraryReadFailure.login;
    _failedSeatRead = needsLogin && seatRead ? _revision : null;
    failed = !needsLogin;
    if (needsLogin) {
      areas = null;
      seats = null;
      bookings = null;
    }
  }

  void clearSubmission() {
    if (submission == null || _disposed) return;
    submission = null;
    notifyListeners();
  }

  Future<void> _run<T>(
    Future<T> Function() read,
    void Function(T) accept, {
    bool seatRead = false,
  }) async {
    if (_disposed || submitting) return;
    final revision = _revision = Object();
    sessionCleared = false;
    loading = true;
    failed = false;
    needsLogin = false;
    if (!_disposed) notifyListeners();
    try {
      final result = await read();
      if (revision == _revision) accept(result);
    } catch (error) {
      if (revision != _revision) return;
      _handleError(error, seatRead: seatRead);
    } finally {
      if (revision == _revision) {
        loading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<LibraryArea?> loadAreaSeats({
    String? preferredAreaId,
    required DateTime date,
  }) async {
    if (_disposed || submitting) return null;
    final revision = _revision = Object();
    sessionCleared = false;
    loading = true;
    failed = false;
    needsLogin = false;
    seats = null;
    if (!_disposed) notifyListeners();
    try {
      var areaList = areas;
      if (areaList == null) {
        final loadedAreas = await _reader.areas();
        if (revision != _revision) return null;
        areaList = loadedAreas;
        areas = areaList;
      }
      if (areaList.isEmpty) return null;
      final selectedArea = preferredAreaId == null
          ? areaList.first
          : areaList.firstWhere(
              (a) => a.id == preferredAreaId,
              orElse: () => areaList!.first,
            );
      final loadedSeats = await _reader.seats(selectedArea.id, date);
      if (revision != _revision) return null;
      seats = loadedSeats;
      return selectedArea;
    } catch (error) {
      if (revision != _revision) return null;
      _handleError(error, seatRead: true);
      return null;
    } finally {
      if (revision == _revision) {
        loading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<void> loadAreas() =>
      _run(_reader.areas, (value) => areas = value, seatRead: true);

  Future<void> loadSeats(String area, DateTime date) {
    if (_disposed || submitting) return Future<void>.value();
    seats = null;
    return _run(
      () => _reader.seats(area, date),
      (value) => seats = value,
      seatRead: true,
    );
  }

  Future<void> loadBookings(DateTime begin, DateTime end, int page) {
    if (_disposed || submitting) return Future<void>.value();
    bookings = null;
    final query = (begin: begin, end: end, page: page);
    return _run(() => _reader.bookings(begin, end, page), (value) {
      _acceptBookings(query, value);
      if (_verification != query) return;
      _verification = null;
      submission = null;
      final previous = cancellation;
      if (previous != null && previous.status == LibraryWriteStatus.login) {
        // A new confirmation is possible only for a row seen again.
        if (value.rows.any((row) => row.id == previous.booking.id)) {
          _cancelledOrUncertain.remove(previous.booking.id);
        }
        cancellation = null;
      }
    });
  }

  void _acceptBookings(LibraryBookingQuery query, LibraryBookingPage value) {
    if (value.page != query.page) throw LibraryReadFailure.unavailable;
    _loadedQuery = query;
    bookings = value;
  }

  Future<LibraryBookingPage?> _verifyBookings(
    LibraryBookingQuery query,
    Object revision,
  ) async {
    _verification = query;
    bookings = null;
    try {
      final result = await _reader.bookings(query.begin, query.end, query.page);
      if (revision != _revision) return null;
      _acceptBookings(query, result);
      _verification = null;
      return result;
    } catch (error) {
      if (revision == _revision && error == LibraryReadFailure.login) {
        _handleError(error);
      }
      return null;
    }
  }

  Future<void> _bestEffortRefreshSeats(
    LibraryBookingRequest request,
    Object revision,
  ) async {
    try {
      final refreshed = await _reader.seats(request.areaId, request.date);
      if (revision == _revision && !_disposed) seats = refreshed;
    } catch (_) {}
  }

  bool _startPassed(LibraryBookingRequest request) {
    final now = _now();
    final today = dateOnly(now);
    return request.date.isBefore(today) ||
        (request.date == today &&
            request.startMinutes < now.hour * 60 + now.minute);
  }

  Future<LibrarySubmissionState?> submitReservation(
    LibraryConfirmation<LibraryBookingRequest> confirmation, {
    required bool Function() stillSelected,
  }) async {
    final request = confirmation.target;
    if (!_accepts(confirmation) || !stillSelected() || _startPassed(request)) {
      return null;
    }
    final revision = _revision = Object();
    final query = (begin: request.weekBegin, end: request.weekEnd, page: 1);
    _verification = null;
    sessionCleared = false;
    loading = false;
    submitting = true;
    failed = false;
    needsLogin = false;
    submission = null;
    cancellation = null;
    if (!_disposed) notifyListeners();
    try {
      List<LibrarySeat> latestSeats;
      try {
        latestSeats = await _reader.seats(request.areaId, request.date);
      } catch (error) {
        if (revision != _revision || _disposed) return null;
        if (error == LibraryReadFailure.login) {
          _verification = query;
          _handleError(LibraryReadFailure.login);
          submission = LibrarySubmissionState(
            kind: LibrarySubmissionKind.authInterrupted,
            request: request,
          );
        } else {
          submission = LibrarySubmissionState(
            kind: LibrarySubmissionKind.precheckFailed,
            request: request,
          );
        }
        return submission;
      }
      if (revision != _revision ||
          _disposed ||
          !schoolSessionEpoch.isCurrent(confirmation._session) ||
          !stillSelected() ||
          _startPassed(request)) {
        return null;
      }
      seats = latestSeats;
      final target = latestSeats
          .where((seat) => seat.id == request.seatId)
          .firstOrNull;
      if (target == null ||
          target.label != request.seatLabel ||
          target.rule?.durationViolation(
                request.startMinutes,
                request.endMinutes,
              ) !=
              null ||
          target.statusOn(
                request.date,
                request.startMinutes,
                request.endMinutes,
              ) !=
              LibrarySeatStatus.available) {
        submission = LibrarySubmissionState(
          kind: LibrarySubmissionKind.availabilityChanged,
          request: request,
        );
        return submission;
      }

      LibraryWriteResult write;
      try {
        write = await _reader.reserve(
          seatId: request.seatId,
          date: request.date,
          startMinutes: request.startMinutes,
          endMinutes: request.endMinutes,
        );
      } catch (_) {
        write = const LibraryWriteResult(LibraryWriteStatus.uncertain);
      }
      if (revision != _revision || _disposed) return null;

      switch (write.status) {
        case LibraryWriteStatus.ok:
        case LibraryWriteStatus.uncertain:
          final page = await _verifyBookings(query, revision);
          if (revision != _revision || _disposed) return null;
          if (write.status == LibraryWriteStatus.uncertain) {
            // A similar row alone cannot prove that this write succeeded.
            submission = LibrarySubmissionState(
              kind: LibrarySubmissionKind.uncertain,
              request: request,
            );
            break;
          }
          final matched = page?.rows
              .where(
                (row) =>
                    request.matchesBooking(row, bookingId: write.bookingId),
              )
              .firstOrNull;
          submission = LibrarySubmissionState(
            kind: matched == null
                ? LibrarySubmissionKind.submittedUnverified
                : LibrarySubmissionKind.confirmed,
            request: request,
            booking: matched,
            bookingId: write.bookingId,
            message: write.message,
          );
          if (matched != null) await _bestEffortRefreshSeats(request, revision);
        case LibraryWriteStatus.rejected:
          submission = LibrarySubmissionState(
            kind: LibrarySubmissionKind.rejected,
            request: request,
            message: write.message,
          );
          await _bestEffortRefreshSeats(request, revision);
        case LibraryWriteStatus.webRequired:
          submission = LibrarySubmissionState(
            kind: LibrarySubmissionKind.webRequired,
            request: request,
            reason: write.reason,
          );
        case LibraryWriteStatus.precheckFailed:
        case LibraryWriteStatus.notEligible:
          submission = LibrarySubmissionState(
            kind: LibrarySubmissionKind.precheckFailed,
            request: request,
          );
        case LibraryWriteStatus.login:
          _verification = query;
          _handleError(LibraryReadFailure.login);
          submission = LibrarySubmissionState(
            kind: LibrarySubmissionKind.authInterrupted,
            request: request,
          );
      }
      return revision == _revision ? submission : null;
    } finally {
      if (revision == _revision) {
        submitting = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<void> cancelBooking(
    LibraryConfirmation<LibraryBooking> confirmation,
    LibraryBookingQuery query,
  ) async {
    final booking = confirmation.target;
    if (!_accepts(confirmation) ||
        !canCancelBooking(booking) ||
        !hasBookingsFor(query)) {
      return;
    }
    final revision = _revision = Object();
    _verification = null;
    submitting = true;
    sessionCleared = false;
    needsLogin = failed = false;
    submission = null;
    cancellation = null;
    notifyListeners();

    var status = LibraryWriteStatus.uncertain;
    try {
      try {
        status = (await _reader.cancelBooking(
          booking,
          query.begin,
          query.end,
          query.page,
        )).status;
      } catch (_) {
        // A transport failure may occur after the school received the request.
      }
      if (revision != _revision) return;
      if (status == LibraryWriteStatus.ok ||
          status == LibraryWriteStatus.uncertain ||
          status == LibraryWriteStatus.login) {
        _cancelledOrUncertain.add(booking.id);
      }
      var removed = false;
      if (status == LibraryWriteStatus.login) {
        _verification = query;
        _handleError(LibraryReadFailure.login);
      } else if (status != LibraryWriteStatus.webRequired) {
        final refreshed = await _verifyBookings(query, revision);
        if (revision != _revision) return;
        // The filtered result must fit on one page to verify disappearance.
        removed =
            status == LibraryWriteStatus.ok &&
            refreshed != null &&
            refreshed.page == 1 &&
            !refreshed.hasMore &&
            !refreshed.rows.any((row) => row.id == booking.id);
      }
      cancellation = LibraryCancellationState(
        status,
        booking,
        removed: removed,
      );
    } finally {
      if (revision == _revision) {
        submitting = false;
        notifyListeners();
      }
    }
  }

  Future<LibraryReuseResult> tryReuseCampusSession() async {
    if (_disposed || submitting || loading) return LibraryReuseResult.cancelled;
    final revision = _revision;
    final session = schoolSessionEpoch.capture();
    LibraryReuseResult result;
    try {
      result = await _reader.tryReuseCampusSession();
    } on TimeoutException {
      result = LibraryReuseResult.timeout;
    } catch (_) {
      result = LibraryReuseResult.unavailable;
    }
    return revision == _revision &&
            !_disposed &&
            schoolSessionEpoch.isCurrent(session)
        ? result
        : LibraryReuseResult.cancelled;
  }

  /// Drop the reader's WebView before the visible authentication flow while
  /// preserving the interrupted read or write result for follow-up.
  Future<void> resetReaderForAuthentication() async {
    if (_disposed || submitting || loading) return;
    _revision = Object();
    await _reader.reset();
  }

  Future<void> clearSession() async {
    _revision = Object();
    _failedSeatRead = null;
    _loadedQuery = null;
    _verification = null;
    areas = null;
    seats = null;
    bookings = null;
    submission = null;
    cancellation = null;
    _cancelledOrUncertain.clear();
    loading = false;
    submitting = false;
    failed = false;
    needsLogin = false;
    sessionCleared = true;
    if (!_disposed) notifyListeners();
    await _reader.reset();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(clearSession());
    super.dispose();
  }
}
