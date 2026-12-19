import 'dart:convert';

import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/domain/blackboard_import.dart';
import 'package:campus_schedule/domain/blackboard_practice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one-based answer numbers feed the same practice engine', () {
    final review = importBlackboardBank(blackboardImportExample);
    expect(review.attempt, isNull);
    final p = BlackboardPractice(review);
    expect(p.total, 2);
    expect(p.current.type, BlackboardQuestionType.singleChoice);
    p
      ..toggle(1)
      ..check()
      ..next();
    expect(p.current.type, BlackboardQuestionType.multipleChoice);
    p
      ..toggle(2)
      ..toggle(0)
      ..check()
      ..next();
    expect(p.correctCount, 2);
    expect(p.finished, isTrue);
  });
  test('accepts inclusive limits and rejects overlong fields', () {
    String bank(int count, int width, int choices) => jsonEncode({
      'version': 1,
      'questions': [
        for (var i = 0; i < count; i++)
          {
            'stem': '$i'.padRight(width, 'x'),
            'options': List.generate(choices, (j) => 'option $j'),
            'answers': [choices],
          },
      ],
    });
    final text = bank(500, 10, 2).padRight(blackboardImportLimit);
    expect(importBlackboardBank(text).questions, hasLength(500));
    final practice = BlackboardPractice(
      importBlackboardBank(bank(1, 4000, 40)),
    );
    expect(practice.current.correct, {39});
    for (final bad in [bank(1, 4001, 2), bank(1, 10, 41)]) {
      expect(() => importBlackboardBank(bad), throwsFormatException);
    }
  });

  test(
    'reject invalid or oversized banks atomically without reflecting data',
    () {
      const example = {
        'stem': 'private demo',
        'options': ['A', 'B'],
        'answers': [2],
      };
      String bank(List<dynamic> rows) =>
          jsonEncode({'version': 1, 'questions': rows});
      for (final raw in [
        'private demo',
        '[]',
        '{"version":2,"questions":[]}',
        bank([]),
        bank([example, example]),
        bank(List.filled(501, example)),
        'x' * (blackboardImportLimit + 1),
        for (final bad in [
          null,
          {},
          'private demo',
          [],
          [0],
          [2, 2],
          [3],
          [1.0],
          ['1'],
        ])
          bank([
            {...example, 'answers': bad},
          ]),
        for (final bad in [
          ['A', ' A '],
          ['A', ''],
          ['A'],
          [true, 'B'],
        ])
          bank([
            {...example, 'options': bad},
          ]),
        bank([
          example,
          {...example, 'stem': ' '},
        ]),
        bank([
          {...example, 'url': 'private demo'},
        ]),
      ]) {
        expect(
          () => importBlackboardBank(raw),
          throwsA(
            isA<FormatException>().having(
              (e) => e.toString(),
              'public message',
              isNot(contains('private demo')),
            ),
          ),
        );
      }
    },
  );
}
