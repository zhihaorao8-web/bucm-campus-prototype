import 'dart:async';

import 'package:campus_schedule/domain/blackboard_attempt.dart';
import 'package:campus_schedule/platform/blackboard_attempt_reader.dart';
import 'package:campus_schedule/platform/blackboard_attempt_script.dart';
import 'package:campus_schedule/platform/blackboard_attempt_session.dart';
import 'package:campus_schedule/platform/blackboard_navigation.dart' as bb;
import 'package:campus_schedule/platform/blackboard_script.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter_test/flutter_test.dart';

List<Object?> choice(
  Object? n, {
  Object? stem = '题干',
  Object? options = const ['甲', '乙'],
}) => [n, 'radio', stem, options];

BlackboardAttempt read(List rows) =>
    decodeBlackboardAttempt(['attempt', rows])!;

void main() {
  group('one-shot attempt handoff', _sessionTests);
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

final class _Source implements AttemptSource {
  @override
  Object document = Object();
  @override
  Set<AttemptRequirement>? confirmed = AttemptRequirement.values.toSet();
  bool foreground = true;
  int reads = 0;
  int destroys = 0;
  final response = Completer<Object?>();
  final destroying = Completer<void>();
  final receipt = Completer<bool>();

  @override
  Future<Object?> readVisible() {
    reads++;
    return response.future;
  }

  @override
  Future<bool> destroy() {
    destroys++;
    destroying.complete();
    return receipt.future;
  }

  BlackboardAttemptSession session({
    Duration timeout = const Duration(seconds: 2),
  }) => BlackboardAttemptSession(
    source: this,
    isForeground: () => foreground,
    timeout: timeout,
  );
}

void _sessionTests() {
  final sample = [
    'attempt',
    [choice(9)],
  ];

  test('single read waits for destruction and never replays', () async {
    final source = _Source();
    final session = source.session();
    var delivered = false;
    final result = session.read().whenComplete(() => delivered = true);
    expect(await session.read(), isNull);
    final labels = ['A', 'B'];
    source.response.complete([
      'attempt',
      [choice(9, options: labels)],
    ]);
    await source.destroying.future;
    labels.clear();
    expect(await session.read(), isNull);
    expect(delivered, isFalse);
    source.receipt.complete(true);
    expect((await result)!.playable.single.options, ['A', 'B']);
    expect(session.failure, isNull);
    expect(await session.read(), isNull);
    session.invalidate();
    expect(source.reads, 1);
    expect(source.destroys, 1);
  });

  test(
    'a resume prompt cannot authorize or revive a restricted session',
    () async {
      const rules =
          'https://bb.bucm.edu.cn/webapps/blackboard/content/launchAssessment.jsp'
          '?course_id=demo&content_id=sample';
      expect(bb.permitted(rules), isFalse);
      expect(bb.permitsInspection(rules), isFalse);

      // A user-confirmed, resumable self-test can still have a time or attempt
      // limit. Even a later change in evidence must require a fresh session.
      final source = _Source()
        ..confirmed = {
          AttemptRequirement.userConfirmed,
          AttemptRequirement.selfTest,
          AttemptRequirement.resumeAllowed,
          AttemptRequirement.noForcedCompletion,
          AttemptRequirement.available,
        };
      final session = source.session();
      expect(await session.read(), isNull);
      expect(session.failure, AttemptFailure.restricted);
      source.confirmed = AttemptRequirement.values.toSet();
      source.receipt.complete(true);
      expect(await session.read(), isNull);
      expect(source.reads, 0);
      expect(source.destroys, 1);
    },
  );

  test(
    'missing permission or any unconfirmed rule stops before reading',
    () async {
      for (final missing in [null, ...AttemptRequirement.values]) {
        final source = _Source();
        source.confirmed = missing == null
            ? null
            : (AttemptRequirement.values.toSet()..remove(missing));
        final session = source.session();
        expect(await session.read(), isNull);
        expect(session.failure, AttemptFailure.restricted);
        expect(source.reads, 0);
        expect(source.destroys, 1);
        source.receipt.complete(true);
      }
    },
  );

  test(
    'changed document, changed rules or inactive owner veto a copy',
    () async {
      for (final change in [
        'before',
        'during',
        'rules',
        'background',
        'after',
      ]) {
        final source = _Source();
        final session = source.session();
        if (change == 'before') source.document = Object();
        if (change == 'background') source.foreground = false;
        final result = session.read();
        if (change == 'during') source.document = Object();
        if (change == 'rules') source.confirmed = null;
        source.response.complete(sample);
        await source.destroying.future;
        if (change == 'after') source.foreground = false;
        source.receipt.complete(true);
        expect(await result, isNull);
        expect(
          source.reads,
          change == 'before' || change == 'background' ? 0 : 1,
        );
        expect(source.destroys, 1);
      }
    },
  );

  for (final phase in ['before', 'reading', 'destroying']) {
    for (final event in ['logout', 'invalidate']) {
      test('$event during $phase drops delayed results immediately', () async {
        final source = _Source();
        final session = source.session();
        final started = phase == 'before' ? null : session.read();
        if (phase == 'destroying') {
          source.response.complete(sample);
          await source.destroying.future;
        }
        if (event == 'logout') {
          invalidateSchoolSession();
        } else {
          session.invalidate();
        }
        expect(await (started ?? session.read()), isNull);
        expect(session.failure, AttemptFailure.invalidated);
        if (!source.response.isCompleted) source.response.complete(sample);
        source.receipt.complete(true);
        await Future<void>.delayed(Duration.zero);
        expect(await session.read(), isNull);
        expect(source.destroys, 1);
        expect(source.reads, phase == 'before' ? 0 : 1);
      });
    }
  }

  test(
    'reject writes, failed destruction, invalid payload and reader errors',
    () async {
      for (final error in ['write', 'destroy', 'payload', 'read']) {
        final source = _Source();
        final session = source.session();
        final result = session.read();
        if (error == 'read') {
          source.response.completeError(StateError('fixture'));
        } else {
          source.response.complete(error == 'payload' ? null : sample);
        }
        await source.destroying.future;
        if (error == 'destroy') {
          source.receipt.completeError(StateError('fixture'));
        } else {
          source.receipt.complete(error != 'write');
        }
        expect(await result, isNull);
        expect(
          session.failure,
          error == 'write' || error == 'destroy'
              ? AttemptFailure.unsafeExit
              : AttemptFailure.unavailable,
        );
        expect(source.destroys, 1);
      }
    },
  );

  test('one timeout covers both reading and destruction', () async {
    for (final stalledRead in [true, false]) {
      final source = _Source();
      final session = source.session(timeout: Duration.zero);
      final result = session.read();
      if (!stalledRead) source.response.complete(sample);
      expect(await result, isNull);
      expect(session.failure, AttemptFailure.timeout);
      if (stalledRead) source.response.complete(sample);
      source.receipt.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(session.failure, AttemptFailure.timeout);
      expect(source.destroys, 1);
    }
  });
}
