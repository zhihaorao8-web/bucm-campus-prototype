import 'package:campus_schedule/domain/blackboard_attempt.dart';
import 'package:campus_schedule/platform/blackboard_attempt_reader.dart';
import 'package:campus_schedule/platform/blackboard_attempt_script.dart';
import 'package:campus_schedule/platform/blackboard_navigation.dart' as bb;
import 'package:campus_schedule/platform/blackboard_script.dart';
import 'package:flutter_test/flutter_test.dart';

List<Object?> choice(
  Object? n, {
  Object? stem = '题干',
  Object? options = const ['甲', '乙'],
}) => [n, 'radio', stem, options];

BlackboardAttempt read(List rows) =>
    decodeBlackboardAttempt(['attempt', rows])!;

void main() {
  test('30 stems and 150 labels retain exact positions and line breaks', () {
    final page = read([
      for (var n = 1; n <= 30; n++)
        choice(
          n,
          stem: ' 第$n题\n第二行 ',
          options: [for (var i = 1; i <= 5; i++) ' 题$n 选项$i '],
        ),
    ]);
    expect(page.canPractice, isTrue);
    expect(page.playable, hasLength(30));
    for (final item in page.playable) {
      final n = item.number;
      expect(page.items[n - 1], same(item));
      expect(item.stem, '第$n题\n第二行');
      expect(item.options, [for (var i = 1; i <= 5; i++) '题$n 选项$i']);
    }
  });

  test('immutable page with noninitial numbering and gaps', () {
    final labels = ['甲', '乙'];
    final rows = [choice(15, options: labels), choice(19)];
    final page = read(rows);
    labels.clear();
    rows.clear();
    expect(page.items.map((item) => item.number), [15, 19]);
    expect(page.playable.first.options, ['甲', '乙']);
    expect(() => page.items.clear(), throwsUnsupportedError);
    expect(() => page.playable.first.options.clear(), throwsUnsupportedError);
  });

  test('number conflicts invalidate both sides without shifting neighbors', () {
    final page = read([
      choice(3),
      choice(4),
      choice(4),
      choice(6),
      choice(5),
      choice(7),
      choice(null),
      choice('9'),
      choice(10.0),
      choice(0),
      choice(-1),
      choice(1000000),
      null,
      [],
      choice(15),
    ]);
    expect(page.items, hasLength(15));
    expect(page.playable.map((q) => q.number), [3, 7, 15]);
    expect(
      page.items.whereType<AttemptSkipped>().every(
        (q) => q.reason == AttemptSkip.numbering,
      ),
      isTrue,
    );
    expect(page.items[6].number, isNull);
  });

  test(
    'extra fields, scores, selections and non-radio data cannot become questions',
    () {
      final page = read([
        [...choice(1), false],
        [
          2,
          'choice',
          '题干',
          '1 分',
          'single',
          ['A', 'B'],
          [1],
        ],
        [
          3,
          'checkbox',
          '题干',
          ['A', 'B'],
        ],
        choice(
          4,
          options: [
            ['A', true],
            ['B', false],
          ],
        ),
        choice(5, options: ['A', null]),
        choice(6, stem: null),
        [7, 'media'],
        [8, 'ambiguous'],
        [9, 'incomplete'],
        [10, 'untrusted message'],
      ]);
      expect(page.canPractice, isFalse);
      expect(page.items, everyElement(isA<AttemptSkipped>()));
      expect(page.items.skip(6).cast<AttemptSkipped>().map((q) => q.reason), [
        AttemptSkip.media,
        AttemptSkip.ambiguous,
        AttemptSkip.incomplete,
        AttemptSkip.unsupported,
      ]);
    },
  );

  test(
    'reject missing or ambiguous text and unreasonable option counts per item',
    () {
      final page = read([
        choice(1, stem: ' '),
        choice(2, stem: 'a\x00b'),
        choice(3, stem: 'x' * (attemptFieldLimit + 1)),
        choice(4, options: []),
        choice(5, options: ['A']),
        choice(6, options: ['A', ' ']),
        choice(7, options: ['A B', ' A\nB  ']),
        choice(8, options: ['a', 'b\x01']),
        choice(9, options: List.generate(attemptOptionLimit + 1, (i) => '$i')),
        choice(
          10,
          stem: 'x' * attemptFieldLimit,
          options: List.generate(attemptOptionLimit, (i) => '$i'),
        ),
      ]);
      expect(page.playable.single.number, 10);
      expect((page.items[6] as AttemptSkipped).reason, AttemptSkip.ambiguous);
    },
  );

  test('malformed, empty and oversized pages fail as a unit', () {
    for (final input in [
      null,
      {},
      'attempt',
      ['attempt'],
      ['attempt', []],
      [
        'review',
        [choice(1)],
      ],
      [
        'attempt',
        [choice(1)],
        'extra',
      ],
      ['attempt', List.generate(attemptRowLimit + 1, (i) => choice(i + 1))],
      [
        'attempt',
        List.generate(64, (i) => choice(i + 1, stem: 'x' * attemptFieldLimit)),
      ],
    ]) {
      expect(decodeBlackboardAttempt(input), isNull);
    }
    expect(
      read(List.generate(attemptRowLimit, (i) => choice(i + 1))).items,
      hasLength(attemptRowLimit),
    );
  });

  test('ordinary reader and navigation do not opt into active assessments', () {
    const url = 'https://bb.bucm.edu.cn/webapps/assessment/take/launch.jsp';
    expect(bb.permitted(url), isFalse);
    expect(bb.permitsInspection(url), isFalse);
    expect(blackboardScript, isNot(contains('takeQuestionDiv')));
    for (final token in [
      '.checked',
      '.value',
      '.click(',
      '.submit(',
      '.requestSubmit(',
      'fetch(',
      'XMLHttpRequest',
      'innerHTML',
      'outerHTML',
      'location.',
      'console.',
      'localStorage',
      'sessionStorage',
    ]) {
      expect(attemptReader, isNot(contains(token)), reason: token);
    }
  });
}
