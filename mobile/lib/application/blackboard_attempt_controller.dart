import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/network_policy.dart';
import '../config/runtime_config.dart';
import '../platform/blackboard_attempt_session.dart';
import '../platform/blackboard_rules_source.dart';
import '../platform/session_epoch_guard.dart';

enum AttemptStage {
  loading,
  auth,
  school,
  catalog,
  rules,
  checking,
  restricted,
  failed,
  closed,
  unconfirmed,
}

/// One consent, one foreground AndroidView, one inspection. No automatic retry.
class BlackboardAttemptController extends ChangeNotifier {
  BlackboardAttemptController() {
    _unsubscribe = schoolSessionEpoch.listen(close);
    _watchLoad();
  }

  static const viewType = AppChannels.blackboardAttempt;
  late final VoidCallback _unsubscribe;
  BlackboardRulesBridge? _bridge;
  BlackboardRulesSource? _source;
  BlackboardAttemptSession? _session;
  Timer? _timer;
  int _generation = -1;
  bool _disposed = false;
  bool _ended = false;
  bool _resume = false;
  bool _multiple = false;
  AttemptStage _stage = AttemptStage.loading;

  AttemptStage get stage => _stage;
  bool get resumeAllowed => _resume;
  bool get multipleAllowed => _multiple;
  bool get showWeb => !_ended;
  bool get canInspect => !_ended && _stage == AttemptStage.rules;

  Future<void> attach(int id) async {
    if (_ended || _bridge != null) return;
    final bridge = _bridge = BlackboardRulesBridge(id);
    try {
      await bridge.start(_event);
    } catch (_) {
      _end(AttemptStage.failed);
    }
  }

  void _watchLoad() {
    _timer?.cancel();
    _timer = Timer(
      CampusLoginPolicy.pageTimeout,
      () => _end(AttemptStage.failed),
    );
  }

  void _event(String method, Object? args) {
    if (_ended) return;
    if (method == 'cancelled' || method == 'backgrounded') {
      final reason = method == 'backgrounded'
          ? AttemptStage.closed
          : AttemptStage.failed;
      _end(
        args == true ? reason : AttemptStage.unconfirmed,
        nativeClosed: true,
      );
      return;
    }
    if (_stage == AttemptStage.checking || _stage == AttemptStage.rules) {
      _end(AttemptStage.failed);
      return;
    }
    if (method == 'loading') {
      if (_stage != AttemptStage.loading) _watchLoad();
      _stage = AttemptStage.loading;
      notifyListeners();
      return;
    }
    if (method == 'ready' && args is Map && args['generation'] is int) {
      final revision = args['generation'] as int;
      if (revision <= _generation || _stage != AttemptStage.loading) {
        _end(AttemptStage.failed);
        return;
      }
      _generation = revision;
      final next = switch (args['kind']) {
        'AUTH' => AttemptStage.auth,
        'SCHOOL' => AttemptStage.school,
        'CATALOG' => AttemptStage.catalog,
        'RULES' => AttemptStage.rules,
        _ => null,
      };
      if (next != null) {
        _timer?.cancel();
        _stage = next;
        notifyListeners();
        return;
      }
    }
    _end(AttemptStage.failed);
  }

  Future<void> inspect() async {
    if (!canInspect) return;
    final source = _source = _bridge!.document(_generation);
    final session = _session = BlackboardAttemptSession(
      source: source,
      isForeground: () => !_ended,
    );
    _stage = AttemptStage.checking;
    notifyListeners();
    try {
      await source.verify();
      if (_ended) return;
      await session.read();
      // A rejected session initiates teardown but doesn't wait for its receipt.
      final valid = await source.destroy();
      if (_ended) return;
      if (!source.destroyed) {
        _end(AttemptStage.unconfirmed);
      } else if (!valid ||
          !source.rulesObserved ||
          session.failure != AttemptFailure.restricted) {
        _end(AttemptStage.failed);
      } else {
        _resume = source.resume;
        _multiple = source.multiple;
        _end(AttemptStage.restricted);
      }
    } catch (_) {
      if (_ended) return;
      await source.destroy();
      _end(source.destroyed ? AttemptStage.failed : AttemptStage.unconfirmed);
    }
  }

  void close() => _end(AttemptStage.closed);

  void _end(AttemptStage terminal, {bool nativeClosed = false}) {
    if (_ended) return;
    _ended = true;
    _stage = terminal;
    _timer?.cancel();
    _unsubscribe();
    final bridge = _bridge;
    _bridge = null;
    bridge?.detach();
    _session?.invalidate();
    _session = null;
    if (bridge != null && !nativeClosed) {
      unawaited((_source ?? bridge.document(_generation)).destroy());
    }
    _source = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    close();
    super.dispose();
  }
}
