import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/network_policy.dart';
import '../domain/blackboard.dart';
import '../platform/blackboard_reader.dart';
import '../platform/blackboard_session.dart';
import '../platform/session_epoch_guard.dart';

/// Owns just the current document. Neither history nor school credentials are
/// retained here. Only explicit user actions may inspect a page or follow a row.
class BlackboardController extends ChangeNotifier {
  BlackboardController() {
    _unsubscribe = schoolSessionEpoch.listen(disconnect);
  }

  late final VoidCallback _unsubscribe;
  BlackboardSession? _session;
  Future<void> Function(Uri)? _navigate;
  Timer? _deadline;
  BlackboardPage? _page;
  int _revision = 0;
  bool _connected = false;
  bool _foreground = true;
  bool _loaded = false;
  bool _reading = false;
  bool _disposed = false;

  bool get connected => _connected;
  bool get busy => _reading || _deadline != null;
  bool get ready => _foreground && _loaded && _session != null;
  BlackboardPage? get page => _page;

  void connect() {
    if (_connected || _disposed || !_foreground) return;
    _connected = true;
    _beginLoad();
  }

  void attach(BlackboardSession session, Future<void> Function(Uri) navigate) {
    if (!_connected || _session != null) return;
    _session = session;
    _navigate = navigate;
  }

  // Callbacks belonging to a removed WebView cannot affect a new connection.
  bool owns(BlackboardSession session) => identical(_session, session);

  void _cancel() {
    _revision++;
    _reading = false;
    _deadline?.cancel();
    _deadline = null;
    _session?.invalidate();
  }

  int _beginLoad() {
    _cancel();
    final revision = _revision;
    _loaded = false;
    _page = null;
    _deadline = Timer(CampusLoginPolicy.pageTimeout, () {
      _failLoad(BlackboardIssue.timeout);
    });
    notifyListeners();
    return revision;
  }

  void loading(BlackboardSession session) {
    if (owns(session)) _beginLoad();
  }

  void loaded(BlackboardSession session) {
    if (!owns(session) || _deadline == null) return;
    _cancel();
    _loaded = true;
    notifyListeners();
  }

  // History API changes may replace the visible content without a load pair.
  void historyChanged(BlackboardSession session) {
    if (!owns(session) || !_loaded) return;
    _cancel();
    _page = null;
    notifyListeners();
  }

  void failed(BlackboardSession session, BlackboardIssue issue) {
    if (owns(session)) _failLoad(issue);
  }

  void _failLoad(BlackboardIssue issue) {
    _cancel();
    _loaded = false;
    _page = BlackboardFailure(issue);
    notifyListeners();
  }

  void foreground(bool value) {
    if (!_connected || _foreground == value) return;
    _foreground = value;
    if (!value && _reading) _cancel();
    notifyListeners();
  }

  void showOfficial() {
    if (!_connected || busy || _page == null) return;
    _page = null;
    notifyListeners();
  }

  Future<void> read() async {
    if (!ready || busy || _page != null) return;
    final revision = ++_revision;
    _reading = true;
    notifyListeners();
    if (_revision != revision) return;
    final result = await _session!.read();
    if (_revision != revision) return;
    _reading = false;
    _page = result;
    notifyListeners();
  }

  Future<void> open(BlackboardItem item) async {
    final list = _page;
    if (!ready ||
        busy ||
        list is! BlackboardList ||
        !list.items.contains(item)) {
      return;
    }
    final destination = blackboardDestination(
      list.kind,
      item.destination?.toString(),
    );
    if (destination == null) return;
    final navigate = _navigate!;
    final revision = _beginLoad();
    if (_revision != revision || !_foreground) return;
    try {
      await navigate(destination);
    } catch (_) {
      if (_revision == revision) _failLoad(BlackboardIssue.network);
    }
  }

  void _clear() {
    _cancel();
    _session = null;
    _navigate = null;
    _page = null;
    _connected = false;
    _loaded = false;
    _foreground = true;
  }

  void disconnect() {
    if (!_connected) return;
    _clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _unsubscribe();
    _clear();
    super.dispose();
  }
}
