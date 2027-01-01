import 'dart:async';

import '../platform/campus_login_navigation.dart';
import '../platform/campus_native_login.dart';
import '../platform/session_epoch_guard.dart';

/// A concurrent request never schedules a second route, even after cancellation.
/// A service-ready result is meaningful only for callers of the same service.
abstract final class CampusLoginCoordinator {
  // Display-only notice. Never persist service access or replay a past login.
  static final _confirmed = StreamController<void>.broadcast(sync: true);
  static Stream<void> get confirmed => _confirmed.stream;

  static ({CampusLoginTarget? target, bool recovery, Future<bool> result})?
  _active;

  static Future<bool> run(
    CampusLoginTarget target,
    Future<bool> Function() open, {
    bool recoverSavedCredentials = false,
    bool classroomLive = false,
  }) {
    // Teaching, timetable and generic login share one CAS target. A live
    // classroom route is manual even when a recording is being recovered.
    final shareable =
        !classroomLive &&
        (target == CampusLoginTarget.classroom ||
            target == CampusLoginTarget.library);
    final active = _active;
    if (active != null) {
      return shareable &&
              active.target == target &&
              active.recovery == recoverSavedCredentials
          ? active.result
          : active.result.then(
              (_) => false,
              onError: (Object _, StackTrace _) => false,
            );
    }
    final epoch = schoolSessionEpoch.capture();
    final completion = Completer<bool>();
    // Claim before invoking open, which may synchronously re-enter run.
    _active = (
      target: shareable ? target : null,
      recovery: recoverSavedCredentials,
      result: completion.future,
    );
    Future<bool>.sync(open).then(
      (ready) {
        _active = null;
        final success = ready && schoolSessionEpoch.isCurrent(epoch);
        if (success) _confirmed.add(null);
        completion.complete(success);
      },
      onError: (Object error, StackTrace trace) {
        _active = null;
        completion.completeError(error, trace);
      },
    );
    return completion.future;
  }
}

/// Rebuilt before reading and again before submitting. Form values, service
/// URLs and the WebView stay with the login page and the platform adapter.
final class CampusRecoveryCheck {
  const CampusRecoveryCheck({
    required this.target,
    this.teachingQuery,
    required this.requested,
    required this.currentDocument,
    required this.foregroundRoute,
    required this.method,
    required this.manualWeb,
    required this.switching,
    required this.busy,
    required this.hasForm,
    required this.hasAttempt,
    required this.hasError,
  });

  final CampusLoginTarget target;
  final TeachingQueryRecovery? teachingQuery;
  final CampusLoginMethod? method;
  final bool requested, currentDocument, foregroundRoute;
  final bool manualWeb, switching, busy, hasForm, hasAttempt, hasError;

  bool get _allowed =>
      requested &&
      (teachingQuery == null
          ? target == CampusLoginTarget.classroom ||
                target == CampusLoginTarget.library
          : target == CampusLoginTarget.teaching &&
                teachingQuery!.consent.authorized);

  bool get _ready =>
      _allowed &&
      currentDocument &&
      foregroundRoute &&
      method == CampusLoginMethod.password &&
      !manualWeb &&
      !switching &&
      !busy &&
      !hasForm &&
      !hasAttempt &&
      !hasError;
}

/// Identity distinguishes reads even when the target and revision match.
final class CampusRecoveryRead {
  CampusRecoveryRead._(
    this.target,
    this.credentialRevision,
    this.teachingQuery,
  );

  final CampusLoginTarget target;
  final int credentialRevision;
  final TeachingQueryRecovery? teachingQuery;
}

/// Immutable state for one login route. Only the first eligible password
/// probe can start a read. Navigation before that probe is normal CAS entry.
final class CampusLoginRecovery {
  const CampusLoginRecovery._({this.read, this.available = false});

  static const initial = CampusLoginRecovery._(available: true);
  static const consumed = CampusLoginRecovery._();

  final bool available;
  final CampusRecoveryRead? read;
  bool get reading => read != null;

  CampusLoginRecovery onPasswordForm(
    CampusRecoveryCheck check, {
    required bool afterSubmit,
    required CampusNativeForm form,
    required CampusNativeErrorKind error,
    required int credentialRevision,
  }) {
    if (!available || !check._allowed) return this;
    if (!check._ready ||
        afterSubmit ||
        form != CampusNativeForm.password ||
        error != CampusNativeErrorKind.none) {
      return consumed;
    }
    return CampusLoginRecovery._(
      read: CampusRecoveryRead._(
        check.target,
        credentialRevision,
        check.teachingQuery,
      ),
    );
  }

  bool canSubmit(
    CampusRecoveryRead request,
    CampusRecoveryCheck check, {
    required int credentialRevision,
  }) =>
      identical(read, request) &&
      request.target == check.target &&
      request.teachingQuery == check.teachingQuery &&
      request.credentialRevision == credentialRevision &&
      check._ready;

  CampusLoginRecovery interrupt({required bool disableFuture}) =>
      disableFuture || reading ? consumed : this;
}
