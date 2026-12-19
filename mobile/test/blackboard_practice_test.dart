import 'dart:math';

import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/domain/blackboard_practice.dart';
import 'package:flutter_test/flutter_test.dart';

BlackboardChoice choice(
  int n,
  Set<int> key, [
  BlackboardQuestionType type = BlackboardQuestionType.unknown,
]) => BlackboardChoice(n, 'demo', '0', type, ['A', 'B', 'C'], key, {2});

void main() {
  test('skip missing and inconsistent answers and protect an empty round', () {
    final p = BlackboardPractice(
      BlackboardReview([
        const OfficialOnly(1),
        const BlackboardStem(2, 'demo', '0'),
        choice(3, {}),
        choice(4, {-1}),
        choice(5, {0, 1}, BlackboardQuestionType.singleChoice),
      ]),
    );
    p
      ..toggle(1)
      ..check()
      ..next()
      ..retryWrong();
    expect(p.finished, isTrue);
    expect(p.skipped, 5);
    expect(p.correctCount, 0);
  });

  test(
    'unknown type accepts many, single replaces, lock after check, retry only misses',
    () {
      final first = choice(1, {0, 1});
      final p = BlackboardPractice(
        BlackboardReview([
          first,
          choice(2, {0}, BlackboardQuestionType.singleChoice),
        ]),
      );
      p
        ..check()
        ..next()
        ..toggle(-1)
        ..toggle(3);
      expect(p.index, 0);
      expect(p.selection, isEmpty);
      p
        ..toggle(0)
        ..check()
        ..check()
        ..toggle(1);
      expect(p.isCorrect, isFalse);
      expect(p.wrongCount, 1);
      expect(p.selection, {0});
      expect(() => p.selection.add(2), throwsUnsupportedError);
      p
        ..retryWrong()
        ..next()
        ..next()
        ..toggle(2)
        ..toggle(0)
        ..check();
      expect(p.selection, {0});
      expect(p.isCorrect, isTrue);
      p.next();
      expect(p.finished, isTrue);
      expect(p.correctCount, 1);
      p.retryWrong();
      expect(p.total, 1);
      expect(p.current, same(first));
      expect(p.correctCount, 0);
      p
        ..toggle(1)
        ..toggle(0)
        ..check();
      expect(p.isCorrect, isTrue);
      p
        ..next()
        ..retryWrong();
      expect(p.finished, isTrue);
      expect(first.selected, {2});
    },
  );

  test(
    'extra options are incorrect even with all correct answers selected',
    () {
      final p = BlackboardPractice(
        BlackboardReview([
          choice(1, {0, 2}, BlackboardQuestionType.multipleChoice),
        ]),
      );
      p
        ..toggle(1)
        ..toggle(0)
        ..toggle(2)
        ..check();
      expect(p.isCorrect, isFalse);
    },
  );

  test(
    'randomization is a permutation and preserves the original order and keys',
    () {
      final review = BlackboardReview(
        List.generate(12, (i) => choice(i + 1, {0})),
      );
      final p = BlackboardPractice(review, randomize: true, random: Random(12));
      final seen = <int>[];
      while (!p.finished) {
        seen.add(p.current.number);
        p
          ..toggle(0)
          ..check()
          ..next();
      }
      final numbers = List.generate(12, (i) => i + 1);
      expect(seen, unorderedEquals(numbers));
      expect(seen, isNot(numbers));
      expect(review.questions.map((e) => e.number), numbers);
      expect(p.correctCount, 12);
    },
  );
}
