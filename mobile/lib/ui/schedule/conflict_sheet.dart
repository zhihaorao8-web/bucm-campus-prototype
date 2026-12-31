import '../../design/app_tokens.dart';
import 'package:flutter/material.dart';
import '../../domain/schedule.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_sheet_header.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'course_widgets.dart';

/// Returns (course, prefer-in-grid); the caller opens the normal course route.
Future<(Course, bool)?> showConflictCourses(
  BuildContext context,
  List<Occurrence> events,
  Course preferred,
) => showQuietSheet<(Course, bool)>(
  context,
  barrierLabel: '关闭重叠课程',
  constraints: BoxConstraints(
    maxWidth: 640,
    maxHeight: MediaQuery.sizeOf(context).height * .86,
  ),
  headerBuilder: (context) => const AppSheetHeader(
    title: '重叠课程',
    closeLabel: '关闭重叠课程',
    info: AppInfoDisclosure(
      label: '优先显示规则',
      content: '优先显示仅在本次周表中生效，不会修改学校课表。',
    ),
  ),
  builder: (context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      AppSpace.comfortable,
      0,
      AppSpace.comfortable,
      AppSpace.xl,
    ),
    child: Column(
      children: [
        for (final event in events)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.md),
            child: QuietCard(
              key: ValueKey('conflict-details-${event.course.id}'),
              cornerRadius: 20,
              insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.course.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      '${event.segment.start}–${event.segment.end} · ${shortDate(event.date)}',
                      style: const TextStyle(fontFeatures: tabularTime),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      courseLocation(event.course),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      event.course.teacher.isEmpty
                          ? '学校未提供教师'
                          : event.course.teacher,
                    ),
                    Text(
                      '${event.course.weeks}周 · 第${event.course.periods.join('、')}节',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          key: ValueKey('prefer-course-${event.course.id}'),
                          onPressed: event.course.id == preferred.id
                              ? null
                              : () => Navigator.pop(context, (
                                  event.course,
                                  true,
                                )),
                          child: Text(
                            event.course.id == preferred.id
                                ? '当前优先显示'
                                : '设为优先显示',
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              Navigator.pop(context, (event.course, false)),
                          child: const Text('查看课程与录播'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  ),
);
