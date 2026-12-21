import 'package:campus_schedule/platform/blackboard_navigation.dart' as bb;
import 'package:flutter_test/flutter_test.dart';

import 'attempt_fixture.dart';

void main() {
  test('the fixture only serves the expected method and frame', () {
    expect(fixtureOrigin, 'https://practice.invalid');
    for (final trial in Trial.values) {
      for (final event in [
        catalog,
        rules,
        enter,
        questions,
        autosave,
        finish,
      ]) {
        final html = fixtureResponse(trial, event)!;
        expect(html, isNot(contains(bb.host)));
        expect(html, isNot(contains('https:')));
      }
      expect(
        fixtureResponse(trial, (method: 'GET', path: '/write', main: true)),
        isNull,
      );
      expect(
        fixtureResponse(trial, (method: 'POST', path: '/enter', main: false)),
        isNull,
      );
      expect(
        fixtureResponse(trial, (method: 'GET', path: '/unknown', main: true)),
        isNull,
      );
    }
  });

  test('different button intents can share one request signature', () {
    expect(fixtureResponse(Trial.popup, catalog), contains('_blank'));
    expect(fixtureResponse(Trial.resume, catalog), isNot(contains('_blank')));
    expect(fixtureResponse(Trial.start, rules), contains('value="start"'));
    expect(fixtureResponse(Trial.resume, rules), contains('value="resume"'));
    for (final trial in Trial.values) {
      expect(fixtureResponse(trial, rules), contains('action="/enter"'));
      expect(fixtureResponse(trial, questions), contains('value="save"'));
      expect(fixtureResponse(trial, questions), contains('value="submit"'));
    }
    const prefix = [catalog, rules, enter, questions];
    expect(completeTrace([...prefix, autosave, finish]), isTrue);
    expect(completeTrace([...prefix, finish]), isFalse);
    expect(completeTrace([...prefix, autosave, autosave, finish]), isFalse);
    expect(completeTrace([...prefix, finish, autosave]), isFalse);
  });

  test('normal and diagnostic readers keep rejecting active attempts', () {
    for (final path in [
      '/webapps/blackboard/content/launchAssessment.jsp',
      '/webapps/assessment/take/launch.jsp',
      '/webapps/assessment/review/review.jsp?action=saveAnswer',
      '/webapps/assessment/review/review.jsp?cmd=submitAttempt',
      '/webapps/portal/execute/defaultTab?method=resumeTest',
    ]) {
      final url = 'https://${bb.host}$path';
      expect(bb.blocksAssessment(Uri.parse(url)), isTrue);
      expect(bb.permitted(url), isFalse);
      expect(bb.permitsInspection(url), isFalse);
    }
  });
}
