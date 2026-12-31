import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/recording_badge_provider.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_theme.dart';
import '../common/course_information_sheet.dart';
import '../common/course_interaction.dart';
import '../common/course_surface.dart';

export '../common/course_information_sheet.dart';

typedef OpenCourse =
    Future<void> Function(
      BuildContext context,
      Course course, {
      DateTime? date,
      Object? transitionTag,
    });

/// The shell supplies the route for both the timetable and its search page.
class CourseNavigation extends InheritedWidget {
  const CourseNavigation({super.key, required this.open, required super.child});

  final OpenCourse open;

  @override
  bool updateShouldNotify(CourseNavigation oldWidget) => open != oldWidget.open;
}

Future<void> showCourseDetails(
  BuildContext context,
  Course course, {
  DateTime? date,
  Object? transitionTag,
}) {
  final navigation = context.getInheritedWidgetOfExactType<CourseNavigation>();
  if (navigation == null) {
    throw FlutterError(
      'Opening a course requires a CourseNavigation ancestor.',
    );
  }
  return navigation.open(
    context,
    course,
    date: date,
    transitionTag: transitionTag,
  );
}

Iterable<CourseRow> scheduleDayCourseRows(
  List<Occurrence> events, {
  required DateTime now,
  bool showRecordingBadges = false,
  Set<Course>? matchingCourses,
  Set<String> disambiguateNames = const {},
}) sync* {
  for (final (index, event) in events.indexed) {
    if (matchingCourses != null && !matchingCourses.contains(event.course)) {
      continue;
    }
    yield CourseRow(
      event: event,
      showTeacher: disambiguateNames.contains(event.course.name),
      showRecordingBadge: showRecordingBadges,
      colorIndex: index % 5,
      now: now,
      conflict: events.any((other) => other != event && event.overlaps(other)),
    );
  }
}

class CourseRow extends ConsumerWidget {
  const CourseRow({
    super.key,
    required this.event,
    this.conflict = false,
    this.showTeacher = false,
    this.now,
    this.colorIndex = 0,
    this.hasRecordings = false,
    this.showRecordingBadge = false,
    this.translucent = true,
    this.timeline = false,
  });
  final Occurrence event;
  final bool conflict;
  final bool showTeacher;
  final bool hasRecordings, showRecordingBadge;
  final bool translucent;

  /// The timeline supplies spacing and its own accessible course status.
  final bool timeline;
  final DateTime? now;
  final int colorIndex;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final appearance = ref.watch(currentAppearanceProvider);
    final soft = appearance.softCards;
    final surface = soft
        ? AppColors.courseAt(context, colorIndex)
        : colors.surfaceContainer;
    final active = now != null && event.activeAt(now!);
    final ink = timeline && active
        ? colors.primary
        : AppColors.courseInk(context, colorIndex);
    final stacked = MediaQuery.textScalerOf(context).scale(AppType.body) >= 24;
    final title = Theme.of(context).textTheme.titleMedium!;
    final courseTitle = timeline ? title.copyWith(height: 1.3) : title;
    final detail = timeline
        ? const TextStyle(fontSize: AppType.label, height: 1.3)
        : const TextStyle();
    final times = [
      Text(
        event.segment.start,
        style: courseTitle.copyWith(fontFeatures: tabularTime),
      ),
      Text(
        event.segment.end,
        style: detail.copyWith(
          color: colors.onSurfaceVariant,
          fontFeatures: tabularTime,
        ),
      ),
    ];
    return Padding(
      padding: timeline
          ? EdgeInsets.zero
          : const EdgeInsets.only(bottom: AppSpace.md),
      child: CourseCardLink(
        onOpen: (tag) => showCourseDetails(
          context,
          event.course,
          date: event.date,
          transitionTag: tag,
        ),
        child: CourseSurface(
          color: surface,
          translucent: translucent,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colors.onSurface),
            child: IconTheme.merge(
              data: IconThemeData(color: colors.onSurface),
              child: Padding(
                padding: EdgeInsets.all(
                  timeline ? AppLayout.compactCardInset : AppSpace.comfortable,
                ),
                child: Row(
                  crossAxisAlignment: timeline
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    if (!soft) ...[
                      Container(
                        key: const ValueKey('course-color-rail'),
                        width: 3,
                        height: timeline ? 40 : 42,
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (!stacked) ...[
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: timeline ? 52 : 64,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: timeline ? 2 : 0,
                          children: times,
                        ),
                      ),
                      SizedBox(width: timeline ? AppSpace.md : AppSpace.lg),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (stacked) ...[
                            Wrap(
                              spacing: AppSpace.sm,
                              runSpacing: AppSpace.xs,
                              children: times,
                            ),
                            const SizedBox(height: AppSpace.sm),
                          ],
                          Text(event.course.name, style: courseTitle),
                          SizedBox(height: timeline ? 2 : AppSpace.sm),
                          Text(
                            courseLocation(event.course),
                            style: timeline ? detail : null,
                          ),
                          if (showTeacher)
                            Text(
                              event.course.teacher.isEmpty
                                  ? '学校未提供教师'
                                  : event.course.teacher,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          if (conflict || (active && !timeline))
                            Padding(
                              padding: const EdgeInsets.only(top: AppSpace.sm),
                              child: Text(
                                [
                                  if (active) '正在上课',
                                  if (conflict) '时段重叠',
                                ].join('，'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: conflict
                                      ? colors.error
                                      : colors.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (hasRecordings)
                      _recordingBadge
                    else if (showRecordingBadge)
                      Consumer(
                        builder: (context, ref, _) =>
                            watchRecordingBadge(ref, event.course)
                            ? _recordingBadge
                            : const SizedBox.shrink(),
                      ),
                    if (timeline)
                      AppIcon(
                        AppIcons.chevronRight,
                        size: AppControl.icon,
                        color: colors.onSurfaceVariant,
                      )
                    else
                      const AppIcon(AppIcons.chevronRight, size: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _recordingBadge = Tooltip(
  message: '本地目录中有可播放录播',
  child: AppIcon(AppIcons.mediaLibrary, size: 20),
);

class EmptySchedule extends StatelessWidget {
  const EmptySchedule({
    super.key,
    required this.onImport,
    required this.onDemo,
  });
  final VoidCallback onImport, onDemo;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.xxl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(
          AppIcons.calendar,
          size: 48,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 24),
        Text('导入课表', style: Theme.of(context).textTheme.headlineMedium),
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text('默认不保存密码')),
            AppInfoDisclosure(
              label: '密码保存说明',
              content:
                  '从学校导入后可离线查看课表。默认不保存密码；仅在本人勾选、完成学校全部验证并匹配本次服务回跳后，才在本机加密保存一组账号密码。',
            ),
          ],
        ),
        const SizedBox(height: AppSpace.lg),
        MiuixButton(
          colors: MiuixButtonDefaults.buttonColorsPrimary(context),
          onPressed: onImport,
          child: const Text('从学校导入课表'),
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: onDemo, child: const Text('先体验合成示例')),
      ],
    ),
  );
}
