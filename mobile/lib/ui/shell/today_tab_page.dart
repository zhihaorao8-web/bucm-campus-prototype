import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'school_clock.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_theme.dart';
import 'shell_common.dart';
import '../schedule/today_focus.dart';
import '../schedule/today_quote_banner.dart';

class TodayTabPage extends ConsumerWidget {
  const TodayTabPage({
    super.key,
    required this.data,
    required this.courses,
    required this.semester,
    required this.insets,
    required this.scrollController,
    required this.demo,
    required this.onSelectTerm,
  });

  final ScheduleData data;
  final List<Course> courses;
  final String semester;
  final EdgeInsets insets;
  final ScrollController scrollController;
  final bool demo;
  final ValueChanged<String?> onSelectTerm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(schoolClockProvider);
    final today = occurrencesOn(courses, now);
    final next = nextOccurrences(courses, now).firstOrNull;
    final current = today.where((e) => e.activeAt(now)).length;
    final teachingWeek = courses.first.weekAt(now);
    final maxWeek = courses
        .map((c) => c.maxWeek)
        .reduce((a, b) => a > b ? a : b);
    final colors = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('today-page'),
      controller: scrollController,
      padding: shellPagePadding(insets),
      children: [
        if (demo) const ShellDemoNotice(),
        const TodayQuoteBanner(),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${shortDate(now)}，星期${weekdays[now.weekday - 1]}',
              style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                color: colors.onSurfaceVariant,
                fontFeatures: tabularTime,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.control,
                vertical: AppSpace.xs,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.inset),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                teachingWeek >= 1 && teachingWeek <= maxWeek
                    ? '第 $teachingWeek 教学周'
                    : '非教学周',
                style: TextStyle(
                  fontSize: AppType.caption,
                  color: colors.onSurfaceVariant,
                  fontFeatures: tabularTime,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ShellTermSelector(
          data: data,
          semester: semester,
          onChanged: onSelectTerm,
        ),
        const SizedBox(height: 16),
        if (next != null)
          FocusCourseCard(event: next, now: now, overlaps: current)
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: Text(
              '这个学期没有后续课程了',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        const SizedBox(height: 32),
        Row(
          children: [
            Expanded(
              child: Text(
                '今天的安排',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Text('${today.map((e) => e.course.id).toSet().length} 门课'),
          ],
        ),
        const SizedBox(height: 16),
        if (today.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: Text('今天没有排课，留一点时间给自己。'),
          ),
        TodayCourseTimeline(
          events: today,
          now: now,
          showRecordingBadges: !demo,
        ),
        const SizedBox(height: 16),
        Text(
          data.isDemo
              ? '所有课程均为合成示例'
              : '已保存到本机 · 本学期${data.lastImportFor(semester) == null ? '更新时间未知' : '更新于 ${schoolTimestamp(data.lastImportFor(semester)!)}'}',
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}
