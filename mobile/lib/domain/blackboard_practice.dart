import 'dart:collection';
import 'dart:math';

import 'blackboard.dart';

/// Local self-check only. Never uses the old selection or the school score.
class BlackboardPractice {
  BlackboardPractice(
    BlackboardReview review, {
    bool randomize = false,
    Random? random,
  }) : _questions = review.questions
           .whereType<BlackboardChoice>()
           .where(isEligible)
           .toList() {
    skipped = review.questions.length - total;
    if (randomize) _questions.shuffle(random);
  }

  static bool isEligible(BlackboardChoice q) =>
      q.options.length >= 2 &&
      q.correct.isNotEmpty &&
      q.correct.every((i) => i >= 0 && i < q.options.length) &&
      (q.type != BlackboardQuestionType.singleChoice || q.correct.length == 1);

  final List<BlackboardChoice> _questions;
  final _wrong = <BlackboardChoice>[];
  final _selection = <int>{};
  int _index = 0;
  bool _checked = false;
  late final int skipped;

  int get total => _questions.length;
  int get index => _index;
  int get wrongCount => _wrong.length;
  int get correctCount => index + (checked ? 1 : 0) - wrongCount;
  bool get finished => index == total;
  bool get checked => _checked;
  BlackboardChoice get current => _questions[index];
  late final Set<int> selection = UnmodifiableSetView(_selection);
  bool get isCorrect =>
      checked &&
      _selection.length == current.correct.length &&
      _selection.containsAll(current.correct);

  void toggle(int i) {
    if (finished || checked || i < 0 || i >= current.options.length) return;
    if (_selection.remove(i)) return;
    if (current.type == BlackboardQuestionType.singleChoice) _selection.clear();
    _selection.add(i);
  }

  void check() {
    if (finished || checked || _selection.isEmpty) return;
    _checked = true;
    if (!isCorrect) _wrong.add(current);
  }

  void next() {
    if (!checked) return;
    _checked = false;
    _selection.clear();
    _index++;
  }

  void retryWrong() {
    if (!finished || _wrong.isEmpty) return;
    _questions
      ..clear()
      ..addAll(_wrong);
    _wrong.clear();
    _index = 0;
  }
}
