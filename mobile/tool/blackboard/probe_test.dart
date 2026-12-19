import 'dart:async';

import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter_test/flutter_test.dart';

import 'probe.dart';

void main() {
  test(
    'QR return, SSO intermediates, portal and new school pages can navigate',
    () {
      for (final page in [
        'https://cas.bucm.edu.cn/cas/login?service=${Uri.encodeComponent(entry)}',
        'https://cas.bucm.edu.cn/cas/qr/next',
        '$entry?ticket=ST-synthetic',
        entry,
        'https://$host/webapps/bb-sso-BBLEARN/step.jsp',
        'https://$host/webapps/portal/execute/defaultTab',
        'https://$host/webapps/portal/execute/tabs/tabAction',
        'https://$host/webapps/login/',
        'https://$host/?tab=home',
        'https://$host/new/portal',
      ]) {
        expect(permitted(page), isTrue);
      }
    },
  );

  test('navigation does not grant access to inspect arbitrary documents', () {
    expect(permitsInspection(entry), isFalse);
    expect(permitsInspection('https://$host/unknown'), isFalse);
    expect(permitsInspection('https://cas.bucm.edu.cn/cas/other'), isFalse);
    expect(
      permitsInspection('https://$host/webapps/assessment/review/review.jsp'),
      isTrue,
    );
  });

  test('assessment actions stay closed in top documents and resources', () {
    for (final path in [
      '/webapps/blackboard/content/launchAssessment.jsp;session',
      '/webapps/ASSESSMENT/attempt/continue',
      '/webapps/assessment%2Ftake/launch.jsp',
      '/webapps/blackboard/execute/launcher?action=submitAttempt',
      '/webapps/assessment/review/review.jsp?method=saveAnswer',
    ]) {
      final url = 'https://$host$path';
      expect(blocksAssessment(Uri.parse(url)), isTrue);
      expect(permitted(url), isFalse);
    }
  });

  test('only matching HTTPS origins and CAS services are eligible', () {
    const cas = 'https://cas.bucm.edu.cn/cas/login?service=';
    expect(permitted(entry), isTrue);
    expect(permitted(cas + Uri.encodeComponent(entry)), isTrue);
    expect(
      permitted('https://$host/webapps/assessment/review/review.jsp'),
      isTrue,
    );
    for (final url in [
      null,
      'http://$host/webapps/assessment/review/review.jsp',
      '$cas$entry&service=$entry',
      cas,
      '$cas$entry/other',
      'https://@$host/webapps/assessment/review/review.jsp',
      'https://$host:444/webapps/assessment/review/review.jsp',
      'https://$host.invalid/webapps/assessment/review/review.jsp',
      'https://$host/webapps/blackboard/content/launchAssessment.jsp',
      'https://$host/webapps/assessment/take/launch.jsp',
    ]) {
      expect(permitted(url), isFalse);
    }
  });

  test('diagnostics only emit fixed categories', () {
    expect(permitted('https://$host/'), isTrue);
    expect(permitted('https://$host/?action=other'), isTrue);
    expect(permitted('http://$host/'), isFalse);
    expect(permitted('https://$host/webapps/login/'), isTrue);
    expect(navigationKind('$entry?ticket=sample'), 'bb-tls-return');
    expect(navigationKind('https://$host/opaque?value=sample'), 'bb-tls-other');
    expect(
      navigationKind('https://cas.bucm.edu.cn/cas/login?service=sample'),
      'cas-other-service',
    );
    expect(navigationKind('https://other.invalid/opaque'), 'other');
  });

  test('only bounded anonymous counts are shown', () {
    expect(
      summary(['structured', 3, 1, 0, 1, 1, 0, 1]),
      '共3 单标1 多标0 仅题干1 待核1 原选1 曾多选1 明确题型0',
    );
    expect(summary(['structured', 3, 1, 0, 1, 2, 0, 0]), unknown);
    expect(summary(['structured', 3, 1, 0, 1, 0, 0, 1]), unknown);
    expect(summary(['courses', 3]), '课程 3');
    expect(summary(['review', 4, 1, 1, 1]), '共4 单标1 多标1 仅题干1 待核1');
    for (final data in [
      null,
      [],
      ['attempts', 0],
      ['graded', -1],
      ['courses', 10001],
      ['review', 1, 1, 1, 0],
      ['review', 1, 0, 0, 'text'],
      ['courses', 1, 'extra'],
      ['raw', 1],
    ]) {
      expect(summary(data), unknown);
    }
  });

  test(
    'cancel, logout and duplicate reads cannot publish stale results',
    () async {
      final op = Observation();
      final pending = Completer<Object?>();
      final first = op.inspect(() => pending.future);
      expect(await op.inspect(() async => fail('duplicate')), isNull);
      op.cancel();
      expect(await op.inspect(() async => ['catalog', 1]), '测验入口 1');
      final second = op.inspect(() => pending.future);
      invalidateSchoolSession();
      pending.complete(['graded', 3]);
      expect(await first, isNull);
      expect(await second, isNull);
    },
  );

  test('timeouts and exceptions do not leak source text', () async {
    final op = Observation(timeout: Duration.zero);
    expect(await op.inspect(() => Completer<Object?>().future), '读取超时');
    expect(await op.inspect(() async => throw StateError('sample')), '读取失败');
  });
}
