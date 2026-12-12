import 'package:campus_schedule/domain/schedule.dart';

Course sample({
  String id = 'synthetic-1',
  String name = '合成课程',
  String teacher = '示例教师',
  String place = '示例楼',
  String term = '2026-2027-1',
  String termStart = '2026-09-07',
  int day = DateTime.monday,
  String weeks = '1-16',
  List<TeachingSegment> segments = const [TeachingSegment('08:30', '10:00')],
}) => Course.fromJson({
  'id': id,
  'name': name,
  'teacher': teacher,
  'place': place,
  'day': day,
  'weeks': weeks,
  'periods': [1, 2],
  'segments': segments.map((s) => s.toJson()).toList(),
  'semester': term,
  'termStart': termStart,
});
