import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'school_clock.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_anchored_menu.dart';
import '../common/app_icons.dart';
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
    final compact = (width <= 360 && em > AppType.body) || em >= 24;
    final heading = <Widget>[
      Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            shortDate(now),
            style: Theme.of(context).textTheme.titleLarge!.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: tabularTime,
            ),
          ),
          Text(
            '星期${weekdays[now.weekday - 1]}',
            style: TextStyle(
              fontSize: AppType.control,
              color: colors.onSurfaceVariant,
            ),
          ),
          _TeachingWeek(
            label: teachingWeek >= 1 && teachingWeek <= maxWeek
                ? '第 $teachingWeek 教学周'
                : '非教学周',
            semester: semester,
            semesters: data.semesters,
            onSelect: onSelectTerm,
          ),
        ],
      ),
      const SizedBox(height: AppSpace.md),
      const TodayQuoteBanner(key: ValueKey('today-quote')),
    ];
    return ListView(
      key: const PageStorageKey('today-page'),
      controller: scrollController,
      padding: shellPagePadding(
        context,
        insets,
      ).copyWith(top: insets.top + (compact ? AppSpace.md : AppSpace.xs)),
      children: [
        if (demo) const ShellDemoNotice(compact: true),
        if (!compact) ...[...heading, const SizedBox(height: AppSpace.lg)],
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
        if (compact) ...[const SizedBox(height: AppSpace.lg), ...heading],
        SizedBox(
          height: compact ? AppSpace.xl : AppSpace.xl + AppSpace.comfortable,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '今日安排',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              '${today.map((e) => e.course.id).toSet().length} 门课',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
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

class _TeachingWeek extends StatelessWidget {
  const _TeachingWeek({
    required this.label,
    required this.semester,
    required this.semesters,
    required this.onSelect,
  });

  final String label;
  final String semester;
  final List<String> semesters;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selectable = semesters.length > 1;
    final chip = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.xs,
      ),
      decoration: ShapeDecoration(
        color: colors.surfaceContainer,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: AppType.smallLabel,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant,
                fontFeatures: tabularTime,
              ),
            ),
          ),
          if (selectable) ...[
            const SizedBox(width: AppSpace.xs),
            AppIcon(
              AppIcons.chevronDown,
              size: AppType.label,
              color: colors.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );
    if (!selectable) return Tooltip(message: '$semester 学期', child: chip);
    return TextButton(
      key: const ValueKey('today-select-term'),
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
      ),
      onPressed: () async {
        final selected = await showAppAnchoredMenu<String>(
          context: context,
          anchorContext: context,
          selected: semester,
          headerTitle: '切换学期',
          barrierLabel: '关闭学期选择',
          options: [
            for (final term in semesters)
              AppMenuOption(value: term, label: '$term 学期'),
          ],
        );
        if (context.mounted && selected != null && selected != semester) {
          onSelect(selected);
        }
      },
      child: Semantics(label: '切换学期，当前 $semester', child: chip),
    );
  }
}
