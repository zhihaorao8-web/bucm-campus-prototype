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
    final next = nextOccurrence(courses, now);
    final current = today.where((e) => e.activeAt(now)).length;
    final teachingWeek = courses.first.weekAt(now);
    final maxWeek = courses
        .map((c) => c.maxWeek)
        .reduce((a, b) => a > b ? a : b);
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width - insets.horizontal;
    final em = MediaQuery.textScalerOf(context).scale(AppType.body);
    final compact =
        width <= 320 || (width <= 360 && em > AppType.body) || em >= 24;
    final dateAndTerm = <Widget>[
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.xs,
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
    ];
    return ListView(
      key: const PageStorageKey('today-page'),
      controller: scrollController,
      padding: shellPagePadding(context, insets),
      children: [
        if (demo) const ShellDemoNotice(compact: true),
        if (!compact) ...[...dateAndTerm, const SizedBox(height: AppSpace.lg)],
        if (next != null)
          FocusCourseCard(
            event: next,
            now: now,
            overlaps: current,
            compact: compact,
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: Text(
              '本学期暂无后续课程',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        if (compact) ...[const SizedBox(height: AppSpace.lg), ...dateAndTerm],
        const SizedBox(height: AppSpace.lg),
        const TodayQuoteBanner(),
        const SizedBox(height: AppSpace.xl),
        Row(
          children: [
            Expanded(
              child: Text(
                '今日安排',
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
            child: Text('今日无课'),
          ),
        TodayCourseTimeline(
          events: today,
          now: now,
          showRecordingBadges: !demo,
        ),
        if (!data.isDemo) ...[
          const SizedBox(height: AppSpace.lg),
          Text(
            '本学期${data.lastImportFor(semester) == null ? '更新时间未知' : '更新于 ${schoolTimestamp(data.lastImportFor(semester)!)}'}',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}
