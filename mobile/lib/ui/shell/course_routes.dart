import 'package:flutter/material.dart';

import '../../domain/schedule.dart';
import '../classroom/classroom_course_page.dart';
import '../common/course_information_sheet.dart';
import '../common/course_interaction.dart';
import '../schedule/course_widgets.dart' show CourseNavigation;

Widget withCourseNavigation(Widget child) =>
    CourseNavigation(open: _openCourse, child: child);

Future<void> _openCourse(
  BuildContext context,
  Course course, {
  DateTime? date,
  Object? transitionTag,
}) async {
  await Navigator.of(context).push(
    CourseDetailsRoute(
      reducedMotion: MediaQuery.disableAnimationsOf(context),
      builder: (_) => ClassroomCoursePage(
        course: course,
        date: date,
        transitionTag: transitionTag,
        onDetails: (context) => showCourseInformation(context, course),
      ),
    ),
  );
}
