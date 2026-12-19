import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_reader.dart';
import 'package:flutter_test/flutter_test.dart';

const score = '0 分，满分 2.5 分';
const options = [
  ['甲', false],
  ['乙', true],
  ['丙', false],
];
List<Object?> choice({
  Object? selected = const ['甲'],
  String type = 'unknown',
  Object? values = options,
  int n = 1,
}) => [n, 'choice', '第一行\n第二行', score, type, values, selected];

BlackboardQuestion read(List row) =>
    (decodeBlackboardPage([
              'review',
              [row],
            ])
            as BlackboardReview)
        .questions
        .single;

void main() {
  test(
    'repeated distractors retain independent positions and unique selections',
    () {
      const options = [
        ['相同', false],
        ['B', false],
        ['相同', false],
        ['D', true],
      ];
      final parsed =
          read(choice(values: options, selected: ['B', 'D']))
              as BlackboardChoice;
      expect(parsed.options, ['相同', 'B', '相同', 'D']);
      expect(parsed.correct, {3});
      expect(parsed.selected, {1, 3});
      expect(parsed.selectedMultiple, isTrue);
      expect(parsed.type, BlackboardQuestionType.unknown);
      final ambiguous =
          read(choice(values: options, selected: ['相同'])) as BlackboardChoice;
      expect(ambiguous.selected, isNull);
      expect(ambiguous.selectedMultiple, isFalse);
      expect(
        read(
          choice(
            values: [
              ...options,
              ['相同', true],
            ],
          ),
        ),
        isA<OfficialOnly>(),
      );
      expect(
        read(
          choice(
            values: [
              ...options,
              ['D', false],
            ],
          ),
        ),
        isA<OfficialOnly>(),
      );
    },
  );

  test('a single selection and multiple correct flags cannot set the type', () {
    final q =
        read(
              choice(
                values: [
                  ['甲', true],
                  ['乙', true],
                ],
              ),
            )
            as BlackboardChoice;
    expect(q.selectedMultiple, isFalse);
    expect(q.type, BlackboardQuestionType.unknown);
  });
  test('zero points, line breaks and original wrong answer are preserved', () {
    final q = read(choice()) as BlackboardChoice;
    expect(q.score, score);
    expect(q.stem, '第一行\n第二行');
    expect(q.correct, {1});
    expect(q.selected, {0});
    expect(q.type, BlackboardQuestionType.unknown);
    expect(() => q.options[0] = 'change', throwsUnsupportedError);
    expect(() => q.correct.add(2), throwsUnsupportedError);
    expect(q.toString(), isNot(contains('第一行')));
  });
  test(
    'explicit multiple and original answer sets have independent indices',
    () {
      final q =
          read(
                choice(
                  type: 'multiple',
                  values: [
                    ['甲', true],
                    ['乙', false],
                    ['丙', true],
                  ],
                  selected: ['丙', '乙'],
                ),
              )
              as BlackboardChoice;
      expect(q.correct, {0, 2});
      expect(q.selected, {1, 2});
      expect(q.type, BlackboardQuestionType.multipleChoice);
    },
  );
  test('number of flags never implies type', () {
    expect(
      (read(
                choice(
                  values: [
                    ['甲', true],
                    ['乙', true],
                  ],
                ),
              )
              as BlackboardChoice)
          .type,
      BlackboardQuestionType.unknown,
    );
    expect(
      (read(choice(type: 'single')) as BlackboardChoice).type,
      BlackboardQuestionType.singleChoice,
    );
  });
  test('ambiguous, missing or unmatched original answers remain unknown', () {
    for (final previous in [
      null,
      [],
      [''],
      ['甲', '甲'],
      ['丁'],
      ['甲', '丁'],
      [true],
    ]) {
      final q = read(choice(selected: previous)) as BlackboardChoice;
      expect(q.selected, isNull);
      expect(q.correct, {1});
    }
  });
  test(
    'incomplete or ambiguous options, marks and scores require official page',
    () {
      for (final data in [
        choice(values: []),
        choice(
          values: [
            ['甲', true],
          ],
        ),
        choice(
          values: [
            ['甲', false],
            ['乙', false],
          ],
        ),
        choice(
          values: [
            ['甲', true],
            ['甲 ', false],
          ],
        ),
        choice(
          values: [
            ['甲', true],
            ['', false],
          ],
        ),
        choice(
          type: 'single',
          values: [
            ['甲', true],
            ['乙', true],
          ],
        ),
        choice(
          values: [
            ['甲', 'true'],
            ['乙', false],
          ],
        ),
        choice(type: 'maybe'),
        [1, 'stem', '', score],
        [1, 'stem', 'demo', ''],
        [1, 'stem', 'demo', score, []],
        [1, 'official'],
      ]) {
        expect(read(data), isA<OfficialOnly>());
      }
    },
  );
  test(
    'mixed records preserve order without creating an answer for a stem',
    () {
      final page =
          decodeBlackboardPage([
                'review',
                [
                  choice(),
                  [2, 'stem', '回顾', score],
                  [3, 'official'],
                ],
              ])
              as BlackboardReview;
      expect(page.questions.map((q) => q.number), [1, 2, 3]);
      final q = page.questions[1];
      expect(q, isNot(isA<BlackboardChoice>()));
      expect((q as BlackboardStem).score, score);
      expect(page.questions.last, isA<OfficialOnly>());
    },
  );
  test('empty, duplicated or missing numbers reject the entire document', () {
    for (final rows in [
      [],
      [choice(n: 2)],
      [choice(), choice()],
      [choice(), null],
      [choice(), choice(n: 3)],
    ]) {
      expect(decodeBlackboardPage(['review', rows]), isA<BlackboardFailure>());
    }
  });
}
