import 'package:flutter/foundation.dart';

import 'school_adapter.dart';

final schoolSessionEpoch = SessionEpochGuard(SchoolAdapter.sessionChanges);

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
