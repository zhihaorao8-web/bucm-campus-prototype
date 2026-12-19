import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/blackboard_records.dart';
import '../domain/blackboard.dart';
import '../domain/blackboard_practice.dart';
import '../platform/session_epoch_guard.dart';

/// Opt-in for this material only. Load keys lazily; opening a review performs
/// no file I/O. Unrelated school attempts and personal banks never share keys.
class BlackboardNotebook extends ChangeNotifier {
  BlackboardNotebook({
    required this.review,
    this.independent = false,
    Directory? directory,
  }) : _store = PracticeStore(directory: directory) {
    _unsubscribe = independent ? () {} : schoolSessionEpoch.listen(_reset);
  }

  final BlackboardReview review;
  final bool independent;
  final PracticeStore _store;
  late final VoidCallback _unsubscribe;
  late final _keys = {
    for (final q in review.questions.whereType<BlackboardChoice>().where(
      BlackboardPractice.isEligible,
    ))
      q: questionKey(q, independent ? 'import' : 'school/${review.attempt}'),
  };
  final _marks = <String, PracticeMark>{};
  int _revision = 0;
  bool _disposed = false;
  bool _busy = false;
  bool _failed = false;
  int? _generation;

  bool get busy => _busy;
  bool get failed => _failed;
  bool get enabled => !_disposed && _generation == _store.generation;
  PracticeMark _mark(BlackboardChoice q) =>
      enabled ? _marks[_keys[q]] ?? emptyMark : emptyMark;
  bool favorite(BlackboardChoice q) => _mark(q).favorite;
  int attempts(BlackboardChoice q) => _mark(q).attempts;
  int successes(BlackboardChoice q) => _mark(q).successes;
  BlackboardReview get favorites => _filter(favorite);
  BlackboardReview get mistakes => _filter((q) => _mark(q).missed);
  BlackboardReview _filter(bool Function(BlackboardChoice) include) =>
      BlackboardReview(
        enabled ? _keys.keys.where(include).toList() : const [],
        attempt: review.attempt,
      );

  void _reset() {
    ++_revision;
    _generation = null;
    _marks.clear();
    _failed = _busy = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _run(Future<void> Function(int revision) operation) async {
    if (_busy || _disposed) return;
    final revision = ++_revision;
    _busy = true;
    _failed = false;
    notifyListeners();
    try {
      if (revision == _revision) await operation(revision);
    } catch (_) {
      if (revision == _revision) _failed = true;
    } finally {
      if (revision == _revision) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> load() => _run((revision) async {
    if (!independent && review.attempt == null) {
      throw StateError('无法区分此记录');
    }
    final token = _store.generation;
    final rows = await _store.read();
    if (revision != _revision || token != _store.generation) return;
    _marks.clear();
    for (final key in _keys.values) {
      if (rows[key] case final mark?) _marks[key] = mark;
    }
    _generation = token;
  });

  Future<void> _update(
    BlackboardChoice q,
    PracticeMark Function(PracticeMark) change,
  ) => _run((revision) async {
    if (!enabled) return;
    final key = _keys[q];
    if (key == null) return;
    final epoch = schoolSessionEpoch.capture();
    final result = await _store.update(
      key,
      change,
      _generation!,
      canCommit: () => independent || schoolSessionEpoch.isCurrent(epoch),
    );
    if (revision == _revision && enabled) _marks[key] = result;
  });

  Future<void> toggleFavorite(BlackboardChoice q) => _update(
    q,
    (m) => (
      favorite: !m.favorite,
      attempts: m.attempts,
      successes: m.successes,
      missed: m.missed,
    ),
  );

  Future<void> record(BlackboardChoice q, bool correct) => _update(
    q,
    (m) => (
      favorite: m.favorite,
      attempts: m.attempts + 1,
      successes: m.successes + (correct ? 1 : 0),
      missed: !correct,
    ),
  );

  Future<void> clear() => _run((revision) async {
    await _store.clear();
    if (revision == _revision) _reset();
  });

  static Future<void> clearAll() => PracticeStore().clear();

  @override
  void dispose() {
    _unsubscribe();
    _disposed = true;
    _reset();
    super.dispose();
  }
}
