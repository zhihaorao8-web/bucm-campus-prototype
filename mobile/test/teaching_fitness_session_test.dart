import 'package:campus_schedule/domain/teaching_fitness_result.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/teaching_fitness_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fitness results keep school text, missing values and actual zero', () {
    final supplied = {'50m跑（秒）': '0', '引体向上': '免测'};
    final row = TeachingFitnessResult.fromPayload([
      '2099-2100-1',
      '合成计划',
      '0',
      '',
      supplied,
    ]);
    supplied.clear();
    expect(row.term, '2099-2100-1');
    expect(row.plan, '合成计划');
    expect(row.score, '0');
    expect(row.level, isEmpty);
    expect(row.items, {'50m跑（秒）': '0', '引体向上': '免测'});
    expect(() => row.items.clear(), throwsUnsupportedError);
    expect(
      () => TeachingFitnessResult.fromPayload([
        '2099-2100-1',
        '合成计划',
        '80',
        '良好',
        {'体重': null},
      ]),
      throwsFormatException,
    );
  });

  test('cancel and unsupported all terms never query a result', () async {
    final session = TeachingFitnessSession();
    addTearDown(session.dispose);
    final seen = <TeachingQueryStatus>[];
    session.addListener(() => seen.add(session.status));
    final connection = session.connect(CampusLoginTarget.teaching);
    session.cancel();
    await connection;
    await session.query('');
    expect(seen, [TeachingQueryStatus.loading, TeachingQueryStatus.idle]);
    expect(session.records, isEmpty);
    expect(session.selectedTerm, isNull);
  });
}
