import 'classroom.dart';
import 'schedule.dart';

enum ClassroomLivePhase {
  idle,
  loading,
  ready,
  preparing,
  upcoming,
  ended,
  noMatch,
  ambiguous,
  forbidden,
  authentication,
  centerFailure,
  permissionFailure,
  scheduleFailure,
  changed,
  mediaFailure,
  watermarkFailure,
  unavailable,
}

class ClassroomLiveSlot {
  ClassroomLiveSlot.fromJson(Map<String, dynamic> row)
    : timetableId = row['timetableId'] as String,
      courseCode = row['courseCode'] as String,
      schoolCourseId = row['schoolCourseId'] as String,
      roomId = row['roomId'] as String,
      term = row['term'] as String,
      name = row['name'] as String,
      teacher = row['teacher'] as String,
      room = row['room'] as String,
      begin = row['begin'] as String,
      end = row['end'] as String,
      flag = row['flag'] as String {
    if ([
          timetableId,
          courseCode,
          schoolCourseId,
          roomId,
          name,
          term,
        ].any((value) => value.trim().isEmpty || value.length > 500) ||
        clockMinutes(end) <= clockMinutes(begin)) {
      throw const FormatException('无效直播课时');
    }
  }

  final String timetableId, courseCode, schoolCourseId, roomId, term;
  final String name, teacher, room, begin, end, flag;

  Map<String, String> get identity => {
    'timetableId': timetableId,
    'courseCode': courseCode,
    'schoolCourseId': schoolCourseId,
    'roomId': roomId,
    'term': term,
    'begin': begin,
    'end': end,
  };

  bool matches(Course course) {
    final semester = RegExp(
      r'^(20\d{2})-?(20\d{2})-?0?([12])$',
    ).firstMatch(term);
    if (semester == null ||
        [semester[1], semester[2], semester[3]].join('-') != course.semester ||
        classroomName(name) != classroomName(course.name)) {
      return false;
    }
    final start = clockMinutes(begin);
    final stop = clockMinutes(end);
    if (start < clockMinutes(course.segments.first.start) ||
        stop > clockMinutes(course.segments.last.end) ||
        !course.segments.any(
          (part) =>
              start < clockMinutes(part.end) && clockMinutes(part.start) < stop,
        )) {
      return false;
    }
    return _agrees(teacher, course.teacher) && _agrees(room, course.place);
  }

  bool _agrees(String remote, String local) =>
      remote.trim().isEmpty ||
      local.trim().isEmpty ||
      classroomName(remote) == classroomName(local);
}

/// Selects the current official row. Consecutive lessons are separate rows;
/// overlapping candidates are ambiguous even if they share the same title.
(ClassroomLivePhase, ClassroomLiveSlot?) matchClassroomLive(
  Course course,
  DateTime date,
  DateTime now,
  List<ClassroomLiveSlot> slots,
) {
  if (calendarDays(date, now) != 0 || !course.occursOn(date)) {
    return (ClassroomLivePhase.noMatch, null);
  }
  final matches = slots.where((slot) => slot.matches(course)).toList();
  if (matches.isEmpty) return (ClassroomLivePhase.noMatch, null);
  final minute = now.hour * 60 + now.minute;
  final current = matches
      .where(
        (slot) =>
            clockMinutes(slot.begin) <= minute &&
            minute < clockMinutes(slot.end),
      )
      .toList();
  if (current.length > 1) return (ClassroomLivePhase.ambiguous, null);
  if (current.isEmpty) {
    if (matches.any((slot) => clockMinutes(slot.begin) > minute)) {
      return (ClassroomLivePhase.upcoming, null);
    }
    return matches.every((slot) => slot.flag == '2')
        ? (ClassroomLivePhase.ended, null)
        : (ClassroomLivePhase.unavailable, null);
  }
  final slot = current.single;
  return switch (slot.flag) {
    '1' => (ClassroomLivePhase.ready, slot),
    '2' => (ClassroomLivePhase.ended, null),
    _ => (ClassroomLivePhase.unavailable, null),
  };
}
