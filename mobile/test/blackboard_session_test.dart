import 'dart:async';

import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_navigation.dart' as bb;
import 'package:campus_schedule/platform/blackboard_reader.dart';
import 'package:campus_schedule/platform/blackboard_session.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter_test/flutter_test.dart';

const base = 'https://bb.bucm.edu.cn/webapps/';
const current = '${base}gradebook/do/student/viewAttempts';
const target = '${base}assessment/review/review.jsp?attempt_id=_1_1';
const sample = [
  'attempts',
  [
    ['date', '0', target],
    ['date', '1', '${target}1'],
  ],
];

void main() {
  test('catalog titles cannot become a navigation or a practice source', () {
    final page =
        decodeBlackboardPage([
              'catalog',
              [
                ['demo', null, null],
              ],
            ])
            as BlackboardList;
    expect(page.kind, BlackboardListKind.catalog);
    expect(page.items.single.destination, isNull);
    for (final url in [
      target,
      '${base}blackboard/content/launchAssessment.jsp',
    ]) {
      expect(blackboardDestination(page.kind, url), isNull);
      expect(
        decodeBlackboardPage([
          'catalog',
          [
            ['demo', null, url],
          ],
        ]),
        isA<BlackboardFailure>(),
      );
    }
  });
  test('school notes require a single unambiguous review attempt', () async {
    for (final (url, id) in [
      (target, '_1_1'),
      ('$target&attemptId=second', null),
      ('$target&attempt_id=other', null),
      (target.replaceFirst('_1_1', 'a%20b'), null),
      (current, null),
    ]) {
      final session = BlackboardSession(
        address: () async => url,
        evaluate: () async => [
          'review',
          [
            [1, 'stem', 'demo', '0 分，满分 1 分'],
          ],
        ],
      );
      expect((await session.read() as BlackboardReview).attempt, id);
    }
  });
  test(
    'empty launcher placeholder and list method are scoped to their own paths',
    () {
      const course =
          '${base}blackboard/execute/launcher?type=Course&id=_2_1&url=';
      const grades =
          '$current?course_id=_2_1&outcome_id=_3_1&outcome_definition_id=_4_1&method=list';
      Uri? address(String kind, String url) =>
          (decodeBlackboardPage([
                    kind,
                    [
                      ['demo', null, url],
                    ],
                  ])
                  as BlackboardList)
              .items
              .single
              .destination;
      expect(address('courses', course), Uri.parse(course));
      expect(address('graded', grades), Uri.parse(grades));
      for (final url in [
        '$course/other',
        '$course%2Fother',
        '$course&url=',
        course.replaceFirst('Course', 'Other'),
        course.replaceFirst('id=_2_1', 'id='),
        '$course&method=list',
      ]) {
        expect(address('courses', url), isNull);
      }
      for (final url in [
        '$grades&method=list',
        grades.replaceFirst('list', 'save'),
        grades.replaceFirst('list', 'start'),
        '$grades&url=',
        '$current?method=list',
        '$grades&source=demo',
      ]) {
        expect(address('graded', url), isNull);
      }
      expect(address('attempts', '$target&method=list'), isNull);
    },
  );
  test(
    'attempt rows preserve order, original zero and distinct destinations',
    () {
      final data = decodeBlackboardPage(sample) as BlackboardList;
      expect(data.items.first.detail, '0');
      expect(data.items.last.destination.toString(), '${target}1');
      expect(() => data.items.clear(), throwsUnsupportedError);
      expect(data.toString(), isNot(contains('date')));
    },
  );
  test('course and grade rows have different destination policies', () {
    for (final (kind, url) in [
      ('courses', '${base}blackboard/execute/launcher?type=Course&id=_2_1'),
      ('graded', '$current?course_id=_3_1'),
    ]) {
      final data =
          decodeBlackboardPage([
                kind,
                [
                  ['title', null, url],
                  ['other', null, target],
                ],
              ])
              as BlackboardList;
      expect(data.items.first.destination, Uri.parse(url));
      expect(data.items.last.destination, isNull);
    }
  });
  test(
    'invalid or sensitive destinations are not available to native callers',
    () {
      for (final url in [
        null,
        'javascript:void(0)',
        target.replaceFirst('https', 'http'),
        target.replaceFirst('bb.bucm.edu.cn', 'other.invalid'),
        '$target&ticket=demo',
        '$target&attempt_id=other',
        '$target#demo',
        '$target&action=submit',
        bb.entry,
        '${base}blackboard/content/launchAssessment.jsp',
      ]) {
        final data =
            decodeBlackboardPage([
                  'attempts',
                  [
                    ['date', null, url],
                  ],
                ])
                as BlackboardList;
        expect(data.items.single.destination, isNull);
      }
      expect(bb.permitted('$target&action=start'), isFalse);
    },
  );
  test(
    'only explicit empty messages for known directories yield zero rows',
    () {
      for (final kind in BlackboardListKind.values) {
        final page =
            decodeBlackboardPage(['empty', kind.name]) as BlackboardList;
        expect(page.kind, kind);
        expect(page.items, isEmpty);
      }
      expect(
        decodeBlackboardPage(['empty', 'review']),
        isA<BlackboardFailure>(),
      );
    },
  );
  test('empty, malformed or ambiguous pages never become a partial list', () {
    for (final v in [
      null,
      ['attempts', []],
      ['unknown'],
      [
        'graded',
        [
          ['a', null, null],
          ['', null, null],
        ],
      ],
      [
        'courses',
        [
          ['a', true, null],
        ],
      ],
    ]) {
      expect(decodeBlackboardPage(v), isA<BlackboardFailure>());
    }
  });
  test(
    'ordinary review never reads catalog launch, rules or attempt pages',
    () async {
      const rules = '${base}assessment/take/launchAssessment.jsp';
      var address = current;
      var calls = 0;
      final session = BlackboardSession(
        address: () async => address,
        evaluate: () async {
          calls++;
          return sample;
        },
      );
      for (final path in [
        '${base}blackboard/content/launchAssessment.jsp',
        rules,
        '${base}assessment/take/launch.jsp',
      ]) {
        address = '$path?course_id=demo&content_id=sample';
        expect(bb.blocksAssessment(Uri.parse(address)), isTrue);
        expect(bb.permitted(address), isFalse);
        expect(bb.permitsInspection(address), isFalse);
        final result = await session.read() as BlackboardFailure;
        expect(result.issue, BlackboardIssue.restricted);
      }
      expect(calls, 0);

      // A late result from a previously allowed page must also be discarded
      // if the WebView reaches the rules page before the navigation callback.
      address = current;
      final redirected = BlackboardSession(
        address: () async => address,
        evaluate: () async {
          address = rules;
          return sample;
        },
      );
      expect(await redirected.read(), isNull);
      expect(
        (await redirected.read() as BlackboardFailure).issue,
        BlackboardIssue.restricted,
      );
    },
  );
  test('authentication and gateway failures never read DOM', () async {
    var url =
        'https://cas.bucm.edu.cn/cas/login?service=${Uri.encodeComponent(bb.entry)}';
    var calls = 0;
    final s = BlackboardSession(
      address: () async => url,
      evaluate: () async => calls++,
    );
    Future<BlackboardIssue> result() async =>
        (await s.read() as BlackboardFailure).issue;
    expect(await result(), BlackboardIssue.authentication);
    url = 'https://example.invalid/';
    expect(await result(), BlackboardIssue.restricted);
    s.invalidate(problem: BlackboardIssue.gateway);
    expect(await result(), BlackboardIssue.gateway);
    expect(calls, 0);
  });
  test('delayed grades retry and time out without empty success', () async {
    var calls = 0;
    final s = BlackboardSession(
      address: () async => current,
      evaluate: () async => calls++ == 0 ? ['pending'] : sample,
    );
    expect(await s.read(), isA<BlackboardList>());
    expect(calls, 2);
    final stalled = BlackboardSession(
      address: () async => current,
      evaluate: () async => ['pending'],
      timeout: const Duration(milliseconds: 15),
    );
    expect(
      (await stalled.read() as BlackboardFailure).issue,
      BlackboardIssue.timeout,
    );
  });
  test(
    'duplicate, late after navigation, logout, and changed URLs are dropped',
    () async {
      for (final event in ['navigation', 'logout', 'url']) {
        final delayed = Completer<Object?>();
        var url = current;
        final s = BlackboardSession(
          address: () async => url,
          evaluate: () => delayed.future,
        );
        final operation = s.read();
        await Future<void>.delayed(Duration.zero);
        expect(await s.read(), isNull);
        if (event == 'navigation') s.invalidate();
        if (event == 'logout') invalidateSchoolSession();
        if (event == 'url') url = '$current?course_id=_2_1';
        delayed.complete(sample);
        expect(await operation, isNull);
        expect(await s.read(), isA<BlackboardList>());
      }
    },
  );
}
