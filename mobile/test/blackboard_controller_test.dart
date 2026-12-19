import 'dart:async';

import 'package:campus_schedule/application/blackboard_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/domain/blackboard.dart';
import 'package:campus_schedule/platform/blackboard_session.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter_test/flutter_test.dart';

const _base = 'https://bb.bucm.edu.cn/webapps/';
const _courses = '${_base}portal/execute/tabs/tabAction';
const _course = '${_base}blackboard/execute/launcher?type=Course&id=demo&url=';
const _attempts = '${_base}gradebook/do/student/viewAttempts?course_id=demo';
const _review = '${_base}assessment/review/review.jsp?attempt_id=demo';

List<Object> _rows(String kind, String destination) => [
  kind,
  [
    ['demo', null, destination],
    ['official', null, null],
  ],
];

void main() {
  late BlackboardController controller;
  late BlackboardSession session;
  late List<Uri> navigations;
  late Object response;
  late String address;
  late int reads;

  void attach() {
    controller.connect();
    session = BlackboardSession(
      address: () async => address,
      evaluate: () async {
        ++reads;
        return response;
      },
    );
    controller.attach(session, (url) async => navigations.add(url));
    controller.loaded(session);
  }

  setUp(() {
    controller = BlackboardController();
    navigations = [];
    response = _rows('courses', _course);
    address = _courses;
    reads = 0;
  });
  tearDown(() => controller.dispose());

  test(
    'each step requires a fresh foreground read and an actual current row',
    () async {
      await controller.read();
      expect(controller.connected, isFalse);
      attach();
      expect(reads, 0);
      for (final (kind, target) in [
        ('courses', _course),
        ('graded', _attempts),
        ('attempts', _review),
      ]) {
        response = _rows(kind, target);
        await controller.read();
        final items = (controller.page as BlackboardList).items;
        final count = navigations.length;
        await controller.open(
          BlackboardItem('forged', null, Uri.parse(target)),
        );
        await controller.open(items.last);
        expect(navigations, hasLength(count));
        await Future.wait([
          controller.open(items.first),
          controller.open(items.first),
        ]);
        expect(navigations, hasLength(count + 1));
        expect(navigations.last.toString(), target);
        expect(controller.page, isNull);
        expect(controller.busy, isTrue);
        await controller.read();
        expect(reads, count + 1);
        controller.loading(session);
        address = kind == 'courses'
            ? '${_base}bb-mygrades-BBLEARN/myGrades'
            : target;
        controller.loaded(session);
        expect(controller.ready, isTrue);
        expect(controller.page, isNull);
      }
      response = [
        'review',
        [
          [1, 'stem', 'demo', '1 分，满分 1 分'],
        ],
      ];
      await controller.read();
      expect(
        (controller.page as BlackboardReview).questions.single,
        isA<BlackboardStem>(),
      );
      controller.showOfficial();
      expect(controller.page, isNull);
      expect(reads, 4);
      expect(navigations, hasLength(3));
    },
  );

  test(
    'navigation, background and full logout discard pending reads',
    () async {
      attach();
      for (final action in ['background', 'loading', 'logout']) {
        final pending = Completer<Object>();
        response = pending.future;
        final done = controller.read();
        await Future<void>.delayed(Duration.zero);
        await controller.read();
        expect(controller.busy, isTrue);
        switch (action) {
          case 'background':
            controller.foreground(false);
            await controller.read();
            controller.foreground(true);
          case 'loading':
            controller.loading(session);
            controller.loaded(session);
          case 'logout':
            invalidateSchoolSession();
        }
        pending.complete(_rows('graded', _attempts));
        await done;
        expect(controller.page, isNull);
        expect(controller.busy, isFalse);
      }
      expect(reads, 3);
      expect(controller.connected, isFalse);
      expect(controller.owns(session), isFalse);
    },
  );

  test(
    'old rows and callbacks cannot navigate or replace new results',
    () async {
      attach();
      await controller.read();
      final old = session;
      final row = (controller.page as BlackboardList).items.first;
      controller.foreground(false);
      await controller.open(row);
      controller.disconnect();
      attach();
      await controller.read();
      controller.failed(old, BlackboardIssue.restricted);
      controller.loading(old);
      controller.loaded(old);
      await controller.open(row);
      expect(controller.page, isA<BlackboardList>());
      expect(navigations, isEmpty);
      invalidateSchoolSession();
      expect(controller.page, isNull);
    },
  );

  test(
    'an HTTP failure survives late load stop and recovers on fresh load',
    () async {
      attach();
      controller.loading(session);
      controller.failed(session, BlackboardIssue.gateway);
      controller.loaded(session);
      expect(controller.ready, isFalse);
      expect(
        (controller.page as BlackboardFailure).issue,
        BlackboardIssue.gateway,
      );
      controller.showOfficial();
      await controller.read();
      expect(reads, 0);
      controller.loading(session);
      controller.loaded(session);
      await controller.read();
      expect(controller.page, isA<BlackboardList>());
    },
  );

  test('same-document navigation cancels native row selection', () async {
    attach();
    await controller.read();
    final item = (controller.page as BlackboardList).items.first;
    controller.historyChanged(session);
    await controller.open(item);
    expect(controller.ready, isTrue);
    expect(controller.page, isNull);
    expect(navigations, isEmpty);
  });

  test(
    'failed dispatch gives a recoverable error, without automatic retry',
    () async {
      controller.connect();
      session = BlackboardSession(
        address: () async => _courses,
        evaluate: () async => response,
      );
      var calls = 0;
      controller.attach(session, (_) async {
        ++calls;
        throw StateError('synthetic');
      });
      controller.loaded(session);
      await controller.read();
      final item = (controller.page as BlackboardList).items.first;
      await controller.open(item);
      await controller.open(item);
      expect(calls, 1);
      expect(controller.busy, isFalse);
      expect(
        (controller.page as BlackboardFailure).issue,
        BlackboardIssue.network,
      );
      controller.disconnect();
      expect(controller.page, isNull);
    },
  );

  test('a stale dispatch failure cannot hide the next document', () async {
    final pending = Completer<void>();
    controller.connect();
    session = BlackboardSession(
      address: () async => address,
      evaluate: () async => response,
    );
    controller.attach(session, (_) => pending.future);
    controller.loaded(session);
    await controller.read();
    final navigation = controller.open(
      (controller.page as BlackboardList).items.first,
    );
    controller.loading(session);
    controller.loaded(session);
    response = ['empty', 'graded'];
    await controller.read();
    pending.completeError(StateError('synthetic'));
    await navigation;
    expect((controller.page as BlackboardList).items, isEmpty);
    expect(controller.ready, isTrue);
  });

  testWidgets('bounded connection wait and cancellation', (tester) async {
    controller.connect();
    await tester.pump(CampusLoginPolicy.pageTimeout);
    expect(
      (controller.page as BlackboardFailure).issue,
      BlackboardIssue.timeout,
    );
    expect(controller.busy, isFalse);
    controller.disconnect();
    controller.connect();
    controller.disconnect();
    await tester.pump(CampusLoginPolicy.pageTimeout);
    expect(controller.page, isNull);
  });

  test('reject unsafe entries and authentication redirects', () async {
    attach();
    response = _rows('attempts', '$_review&action=submit');
    await controller.read();
    await controller.open((controller.page as BlackboardList).items.first);
    expect(navigations, isEmpty);
    controller.showOfficial();
    address = '${_base}login/';
    await controller.read();
    expect(
      (controller.page as BlackboardFailure).issue,
      BlackboardIssue.authentication,
    );
    expect(reads, 1);
  });
}
