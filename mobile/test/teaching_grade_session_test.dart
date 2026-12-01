import 'package:campus_schedule/domain/teaching_grade.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/teaching_grade_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keeps original and final score, grade marker, and missing fields', () {
    final score = TeachingGrade.fromPayload([
      '2099-2100-1',
      '合成课程',
      '0',
      '',
      '3',
      '0.0',
      '补考',
      '缺考',
      '2099-2100-2',
    ]);
    expect(score.score, '0');
    expect(score.originalScore, isEmpty);
    expect(score.gradePoint, '0.0');
    expect(score.mark, '缺考');
    expect(score.retakeTerm, '2099-2100-2');
    expect(
      () => TeachingGrade.fromPayload(['discarded']),
      throwsFormatException,
    );
  });

  test(
    'cancelled grade preparation does not query an academic record',
    () async {
      final session = TeachingGradeSession();
      addTearDown(session.dispose);
      final states = <TeachingQueryStatus>[];
      session.addListener(() => states.add(session.status));
      final connection = session.connect(CampusLoginTarget.teaching);
      session.cancel();
      await connection;
      await session.query('');
      expect(states, [TeachingQueryStatus.loading, TeachingQueryStatus.idle]);
      expect(session.records, isEmpty);
      expect(session.selectedTerm, isNull);
    },
  );
}
