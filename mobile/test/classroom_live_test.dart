import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/classroom_live_controller.dart';
import 'package:campus_schedule/domain/classroom_live.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/classroom_live_reader.dart';

final day = DateTime(2026, 9, 7);
final during = DateTime(2026, 9, 7, 10, 30);
const row = <String, dynamic>{
  'timetableId': 'lesson-test',
  'courseCode': 'code-test',
  'schoolCourseId': 'course-test',
  'roomId': 'room-test',
  'term': '202620271',
  'name': '合成示例（甲）',
  'room': '教室甲',
  'teacher': '教师甲',
  'begin': '10:00',
  'end': '10:40',
  'flag': '1',
};

Course course({String dataSource = 'test'}) => Course(
  id: 'local-test',
  name: '合成示例(甲)',
  teacher: '教师甲',
  place: '教室甲',
  day: DateTime.monday,
  weeks: '1',
  periods: [1, 2],
  segments: const [
    TeachingSegment('10:00', '10:40'),
    TeachingSegment('10:50', '11:30'),
  ],
  semester: '2026-2027-1',
  termStart: day,
  dataSource: dataSource,
);

class FakeLiveReader extends ClassroomLiveReader {
  int lists = 0;
  int preparations = 0;
  bool needsAuth = false;
  ClassroomLiveSlot? prepared;

  @override
  Future<Map<String, dynamic>> list(String date) async {
    lists++;
    return {
      'state': 'slots',
      'slots': [row],
    };
  }

  @override
  Future<Map<String, dynamic>> prepare(
    String date,
    ClassroomLiveSlot slot,
  ) async {
    preparations++;
    prepared = slot;
    return {
      'state': needsAuth ? 'authentication' : 'ready',
      'sources': [],
      'watermark': {},
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('matches a unique current row and separates consecutive lessons', () {
    final first = ClassroomLiveSlot.fromJson(row);
    final second = ClassroomLiveSlot.fromJson({
      ...row,
      'timetableId': 'later-test',
      'begin': '10:50',
      'end': '11:30',
    });
    expect(matchClassroomLive(course(), day, during, [first, second]), (
      ClassroomLivePhase.ready,
      first,
    ));
    expect(
      matchClassroomLive(course(), day, during, [first, first]).$1,
      ClassroomLivePhase.ambiguous,
    );
    expect(
      matchClassroomLive(course(), day, DateTime(2026, 9, 7, 10, 45), [
        first,
        second,
      ]).$1,
      ClassroomLivePhase.upcoming,
    );
    expect(
      matchClassroomLive(course(), day, during, [
        ClassroomLiveSlot.fromJson({...row, 'term': '202520261'}),
      ]).$1,
      ClassroomLivePhase.noMatch,
    );
    expect(
      matchClassroomLive(course(), day, during, [
        ClassroomLiveSlot.fromJson({...row, 'flag': '2'}),
      ]).$1,
      ClassroomLivePhase.ended,
    );
  });

  test('uses the same slot after one visible authentication', () async {
    const channel = MethodChannel('classroom.live.test');
    final reader = FakeLiveReader()..needsAuth = true;
    final controller = ClassroomLiveController(
      course: course(),
      date: day,
      now: () => during,
      reader: reader,
      channel: channel,
    );
    addTearDown(controller.dispose);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'prepareLive');
      return {
        'session': 'synthetic-session',
        'main': 'teacher',
        'available': ['teacher'],
        'textures': [],
        'position': 0,
        'duration': 0,
        'speed': 1.0,
        'watermark': '',
        'live': true,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await controller.refresh();
    var signIns = 0;
    final state = await controller.watch(
      signIn: () async {
        signIns++;
        reader.needsAuth = false;
        return true;
      },
    );
    expect(state?.live, isTrue);
    expect(reader.prepared?.identity['timetableId'], row['timetableId']);
    expect(reader.preparations, 2);
    expect(signIns, 1);
  });

  test('synthetic schedule does not query the school', () async {
    final reader = FakeLiveReader();
    final controller = ClassroomLiveController(
      course: course(dataSource: 'synthetic'),
      now: () => during,
      reader: reader,
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.phase, ClassroomLivePhase.noMatch);
    expect(reader.lists, 0);
  });
}
