import 'package:flutter/foundation.dart';

final _schoolSessionChanges = ValueNotifier(0);
final schoolSessionEpoch = SessionEpochGuard(_schoolSessionChanges);

/// Only full logout invalidates the school session, before any asynchronous work.
void invalidateSchoolSession() => _schoolSessionChanges.value++;

/// Tracks the session revision without owning or changing the session.
class SessionEpochGuard {
  const SessionEpochGuard(this._changes);

  final ValueListenable<int> _changes;

  int capture() => _changes.value;

  bool isCurrent(int? epoch) => epoch == _changes.value;

  /// Register a listener and return its cleanup for the caller's lifecycle.
  VoidCallback listen(VoidCallback onChanged) {
    _changes.addListener(onChanged);
    return () => _changes.removeListener(onChanged);
  }
}
