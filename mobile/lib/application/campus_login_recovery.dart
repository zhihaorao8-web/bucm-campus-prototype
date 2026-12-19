import '../platform/campus_login_navigation.dart';
import '../platform/campus_native_login.dart';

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
