import 'dart:async';

import '../config/network_policy.dart';
import '../domain/blackboard_attempt.dart';
import 'blackboard_attempt_reader.dart';
import 'session_epoch_guard.dart';

/// Only positive evidence from the current self-test can satisfy these
/// conditions. Absence of a warning is not evidence of an unrestricted test.
enum AttemptRequirement {
  userConfirmed,
  selfTest,
  unlimitedAttempts,
  resumeAllowed,
  noForcedCompletion,
  untimed,
  noDeadline,
  backtrackingAllowed,
  available,
}

/// A single already open document. The owner must invalidate the session on
/// navigation (including same-URL changes), background, writes or disconnect.
/// There is deliberately no open, retry, history or form action here.
abstract interface class AttemptSource {
  /// Fresh opaque identity for each document, even on a same-URL reload.
  Object get document;

  /// Null unless the active document still matches the authorized origin,
  /// rules and user-confirmed attempt. Never infer these from a GET alone.
  Set<AttemptRequirement>? get confirmed;
  Future<Object?> readVisible();

  /// True only after the same writable document is destroyed and no write
  /// or intervening navigation was observed. Removing a widget isn't enough.
  /// Called once even on cancellation, timeout or a failed read.
  Future<bool> destroy();
}

enum AttemptFailure {
  restricted,
  unavailable,
  timeout,
  unsafeExit,
  invalidated,
}

/// One owner per document. Only a fresh explicit action may create a new
/// session. No controller or response is cached after handoff.
final class BlackboardAttemptSession {
  BlackboardAttemptSession({
    required AttemptSource source,
    required bool Function() isForeground,
    this.timeout = CampusLoginPolicy.asyncReadinessTimeout,
  }) : _source = source,
       _document = source.document,
       _foreground = isForeground,
       _epoch = schoolSessionEpoch.capture() {
    _unsubscribe = schoolSessionEpoch.listen(invalidate);
  }

  AttemptSource? _source;
  final Object _document;
  bool Function()? _foreground;
  BlackboardAttempt? _candidate;
  final int _epoch;
  final Duration timeout;
  late final void Function() _unsubscribe;
  Completer<BlackboardAttempt?>? _pending;
  Timer? _deadline;
  bool _closed = false;
  AttemptFailure? _failure;
  AttemptFailure? get failure => _failure;

  bool get _current =>
      !_closed && schoolSessionEpoch.isCurrent(_epoch) && _foreground!();

  bool _eligible(AttemptSource source) =>
      identical(_document, source.document) &&
      source.confirmed?.containsAll(AttemptRequirement.values) == true;

  Future<BlackboardAttempt?> read() {
    if (_closed || _pending != null) return Future.value();
    final pending = _pending = Completer<BlackboardAttempt?>();
    _deadline = Timer(timeout, () => _finish(null, AttemptFailure.timeout));
    unawaited(_copy());
    return pending.future;
  }

  Future<void> _copy() async {
    try {
      if (!_current) return invalidate();
      final source = _source!;
      if (!_eligible(source)) {
        return _finish(null, AttemptFailure.restricted);
      }
      final raw = await source.readVisible();
      if (!_current) return invalidate();
      if (!_eligible(source)) {
        return _finish(null, AttemptFailure.restricted);
      }
      // Detach from the mutable bridge result. Keep the candidate private
      // until the source confirms destruction. Cancellation drops it at once.
      _candidate = decodeBlackboardAttempt(raw);
      if (_candidate == null) return _finish(null, AttemptFailure.unavailable);
      final safe = await _destroy();
      if (!_current) return invalidate();
      if (!safe) return _finish(null, AttemptFailure.unsafeExit);
      _finish(_candidate, null);
    } catch (_) {
      _finish(null, AttemptFailure.unavailable);
    }
  }

  Future<bool> _destroy() async {
    final source = _source;
    _source = null;
    if (source == null) return false;
    try {
      return await source.destroy();
    } catch (_) {
      return false;
    }
  }

  void invalidate() => _finish(null, AttemptFailure.invalidated);

  void _finish(BlackboardAttempt? page, AttemptFailure? failure) {
    if (_closed) return;
    _closed = true;
    _failure = failure;
    _candidate = null;
    _foreground = null;
    _deadline?.cancel();
    _unsubscribe();
    if (_source != null) unawaited(_destroy());
    _pending?.complete(page);
    _pending = null;
  }
}
