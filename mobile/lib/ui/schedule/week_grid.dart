import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/recording_badge_provider.dart';
import '../../data/classroom_library.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/acrylic_surface.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_interaction.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'conflict_sheet.dart';
import 'course_colors.dart';
import 'course_widgets.dart';

class EventPlacement {
  const EventPlacement(this.event, this.lane, this.lanes);
  final Occurrence event;
  final int lane, lanes;
}

// Connected overlap groups share a lane count; touching endpoints don't overlap.
List<EventPlacement> layoutEvents(List<Occurrence> events) {
  final sorted = [...events]..sort((a, b) => a.start.compareTo(b.start));
  final output = <EventPlacement>[];
  var index = 0;
  while (index < sorted.length) {
    final group = <Occurrence>[sorted[index++]];
    var end = group.first.end;
    while (index < sorted.length && sorted[index].start.isBefore(end)) {
      final event = sorted[index++];
      group.add(event);
      if (event.end.isAfter(end)) end = event.end;
    }
    final laneEnds = <DateTime>[];
    final assigned = <int>[];
    for (final event in group) {
      var lane = laneEnds.indexWhere((end) => !end.isAfter(event.start));
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.add(event.end);
      } else {
        laneEnds[lane] = event.end;
      }
      assigned.add(lane);
    }
    for (var i = 0; i < group.length; i++) {
      output.add(EventPlacement(group[i], assigned[i], laneEnds.length));
    }
  }
  return output;
}

// Sweep at actual segment endpoints: a conflict stack only covers time shared
// by the displayed entries. Chain overlaps never imply a longer lesson.
class EventStack {
  const EventStack(this.start, this.end, this.events);
  final DateTime start, end;
  final List<Occurrence> events;
  String get key =>
      '${isoDate(start)}-${start.hour}:${start.minute}-${end.hour}:${end.minute}';
}

List<EventStack> stackEvents(List<Occurrence> events) {
  final points = {
    for (final event in events) ...[event.start, event.end],
  }.toList()..sort();
  final result = <EventStack>[];
  for (var i = 0; i + 1 < points.length; i++) {
    final start = points[i], end = points[i + 1];
    final active =
        events
            .where(
              (event) =>
                  !event.start.isAfter(start) && event.end.isAfter(start),
            )
            .toList()
          ..sort((a, b) => a.course.id.compareTo(b.course.id));
    if (active.isNotEmpty) result.add(EventStack(start, end, active));
  }
  return result;
}

typedef WeekGridLayout = ({
  List<Course> courses,
  DateTime monday,
  int days,
  List<List<EventStack>> stacks,
  Map<EventStack, int> colorIndex,
});

WeekGridLayout buildWeekGridLayout(
  List<Course> courses,
  DateTime monday,
  int days,
) {
  final stacks = [
    for (var day = 0; day < days; day++)
      stackEvents(occurrencesOn(courses, calendarAdd(monday, day))),
  ];
  final all = stacks.expand((day) => day).toList();
  final colorIndices = adjacentCourseColors([
    for (final stack in all)
      Rect.fromLTRB(
        stack.start.weekday - 1,
        (stack.start.hour * 60 + stack.start.minute).toDouble(),
        stack.start.weekday.toDouble(),
        (stack.end.hour * 60 + stack.end.minute).toDouble(),
      ),
  ]);
  final colorIndex = {
    for (var i = 0; i < all.length; i++) all[i]: colorIndices[i],
  };
  return (
    courses: courses,
    monday: monday,
    days: days,
    stacks: stacks,
    colorIndex: colorIndex,
  );
}

class WeekGrid extends ConsumerStatefulWidget {
  const WeekGrid({
    super.key,
    required this.courses,
    required this.monday,
    required this.today,
    this.onSelectDay,
    this.hasRecordings,
    this.showRecordingBadges = false,
    this.layoutFor,
  });

  /// The ordered course snapshot for the selected semester. Replace on edits.
  final List<Course> courses;

  /// Supplies the page's cached layout, or null to use the grid's own layout.
  final WeekGridLayout? Function(List<Course>, DateTime, int)? layoutFor;
  final bool Function(Course)? hasRecordings;
  final bool showRecordingBadges;
  final DateTime monday, today;
  final ValueChanged<int>? onSelectDay;
  static const _header = 58.0;
  static double _restHeight(TextScaler scale) =>
      math.max(18.0, scale.scale(AppType.micro) * 1.4 + AppSpace.xs);
  static double minimumHeight(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return _header +
        2 * _restHeight(scale) +
        5 * 56 * scale.scale(AppType.smallLabel) / AppType.smallLabel;
  }

  static const blocks = [
    (510, 600),
    (630, 720),
    (810, 900),
    (930, 1020),
    (1080, 1225),
  ];
  @override
  ConsumerState<WeekGrid> createState() => _WeekGridState();
}

class _WeekGridState extends ConsumerState<WeekGrid> {
  final preferred = <String, String>{};
  bool opening = false;

  WeekGridLayout? _layout;
  @override
  void didUpdateWidget(WeekGrid old) {
    super.didUpdateWidget(old);
    if (old.monday != widget.monday ||
        (!identical(old.courses, widget.courses) &&
            old.courses.firstOrNull?.semester !=
                widget.courses.firstOrNull?.semester)) {
      preferred.clear();
    }
  }

  Future<void> open(EventStack stack, Occurrence primary) async {
    if (opening) return;
    opening = true;
    try {
      if (stack.events.length == 1) {
        await showCourseDetails(context, primary.course, date: primary.date);
        return;
      }
      final choice = await showConflictCourses(
        context,
        stack.events,
        primary.course,
      );
      if (!mounted || choice == null) return;
      if (choice.$2) {
        setState(() => preferred[stack.key] = choice.$1.id);
      } else {
        await showCourseDetails(context, choice.$1, date: primary.date);
      }
    } finally {
      opening = false;
    }
  }

  WeekGridLayout _layoutFor(int count) {
    final courses = widget.courses;
    final monday = widget.monday;
    final shared = widget.layoutFor?.call(courses, monday, count);
    if (shared != null) return _layout = shared;

    final cached = _layout;
    if (cached != null &&
        identical(cached.courses, courses) &&
        cached.monday == monday &&
        cached.days == count) {
      return cached;
    }
    return _layout = buildWeekGridLayout(courses, monday, count);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final settings = ref.watch(currentAppearanceProvider);
    final count = settings.showWeekend ? 7 : 5;
    final scale = MediaQuery.textScalerOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final policy = AppVisualPolicy.of(context, settings);
    final glass = policy.translucent;
    final todayIndex = calendarDays(widget.today, widget.monday);
    final titleSize = count == 7 ? AppType.caption : AppType.smallLabel;
    final lineHeight = scale.scale(titleSize) * 1.28;
    // One subscription for every recording badge instead of one per cell.
    final badgeKeys = widget.showRecordingBadges && widget.hasRecordings == null
        ? ref.watch(recordingBadgeKeysProvider)
        : null;
    final layout = _layoutFor(count);
    const cardPadding = EdgeInsets.symmetric(
      horizontal: 2,
      vertical: AppSpace.xs,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        const header = WeekGrid._header;
        final rest = WeekGrid._restHeight(scale);
        final gutter = math.max(
          AppLayout.minTap,
          scale.scale(AppType.micro) * 4.4 + AppSpace.xs,
        );
        final height = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : WeekGrid.minimumHeight(context);
        final row = (height - header - rest * 2) / 5;
        const endInset = 6.0;
        final col = (constraints.maxWidth - gutter - endInset) / count;
        double blockTop(int i) =>
            i * row + (i >= 2 ? rest : 0) + (i >= 4 ? rest : 0);
        double position(DateTime time) {
          final minute = time.hour * 60 + time.minute;
          for (var i = 0; i < WeekGrid.blocks.length; i++) {
            final (start, end) = WeekGrid.blocks[i];
            if (minute <= end) {
              return blockTop(i) +
                  ((minute - start) / (end - start)).clamp(0, 1) * row;
            }
          }
          return height - header;
        }

        String clock(int minute) =>
            '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
        final grid = Column(
          children: [
            SizedBox(
              height: header,
              child: Row(
                children: [
                  SizedBox(
                    width: gutter,
                    child: Text(
                      '${widget.monday.month}月',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: AppType.caption,
                        color: colors.onSurfaceVariant,
                        fontFeatures: tabularTime,
                      ),
                    ),
                  ),
                  for (var day = 0; day < count; day++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final date = calendarAdd(widget.monday, day);
                          final current = day == todayIndex;
                          final selectDay = widget.onSelectDay;
                          final interactive = selectDay != null;
                          final openDay = interactive
                              ? () => selectDay(day + 1)
                              : null;
                          final dateLabel =
                              '周${weekdays[day]}，${shortDate(date)}';
                          return Semantics(
                            label: interactive ? '$dateLabel，查看日课表' : dateLabel,
                            button: interactive,
                            excludeSemantics: true,
                            onTap: openDay,
                            child: InkWell(
                              key: ValueKey('week-day-$day'),
                              onTap: openDay,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '周${weekdays[day]}',
                                        style: TextStyle(
                                          fontSize: AppType.smallLabel,
                                          fontWeight: current
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: current
                                              ? colors.primary
                                              : colors.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Container(
                                        key: current
                                            ? const ValueKey('week-today-date')
                                            : null,
                                        width: 26,
                                        height: 26,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: current
                                              ? colors.primary
                                              : null,
                                          border:
                                              interactive &&
                                                  !current &&
                                                  policy.highContrast
                                              ? Border.all(
                                                  color: colors.outline,
                                                )
                                              : null,
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            '${date.day}',
                                            style: TextStyle(
                                              fontSize: AppType.control,
                                              fontWeight: FontWeight.w600,
                                              color: current
                                                  ? colors.onPrimary
                                                  : colors.onSurface,
                                              fontFeatures: tabularTime,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: Stack(
                  children: [
                    for (var i = 0; i < WeekGrid.blocks.length; i++) ...[
                      if (i == 1 || i == 3)
                        Positioned(
                          top: blockTop(i),
                          left: AppSpace.sm,
                          right: 2,
                          child: Divider(
                            height: 1,
                            color: colors.outlineVariant,
                          ),
                        ),
                      Positioned(
                        top: blockTop(i),
                        left: 0,
                        width: gutter,
                        height: row,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontSize: AppType.control,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: tabularTime,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${clock(WeekGrid.blocks[i].$1)}\n${clock(WeekGrid.blocks[i].$2)}',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: AppType.caption,
                                    height: 1.3,
                                    color: colors.onSurfaceVariant,
                                    fontFeatures: tabularTime,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    for (final (index, label) in [(2, '午休'), (4, '晚休')])
                      Positioned(
                        top: blockTop(index) - rest + 1,
                        left: AppSpace.sm,
                        right: AppSpace.sm - endInset,
                        height: rest - 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: policy.highContrast
                                ? colors.surfaceContainerHighest
                                : colors.onSurface.withValues(alpha: .04),
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: TextStyle(
                                height: 1.2,
                                fontSize: AppType.micro,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    for (var day = 0; day < count; day++)
                      for (final stack in layout.stacks[day])
                        Builder(
                          builder: (context) {
                            final primary =
                                stack.events
                                    .where(
                                      (event) =>
                                          event.course.id ==
                                          preferred[stack.key],
                                    )
                                    .firstOrNull ??
                                stack.events.first;
                            final hasRecordings =
                                widget.hasRecordings?.call(primary.course) ??
                                (badgeKeys?.contains(
                                      ClassroomLibrary.key(primary.course),
                                    ) ??
                                    false);
                            final conflicting = stack.events.length > 1;
                            final active =
                                !widget.today.isBefore(stack.start) &&
                                widget.today.isBefore(stack.end);
                            final width = math.max(1.0, col - AppSpace.xs);
                            final start = position(stack.start);
                            final height = math.max(
                              1.0,
                              position(stack.end) - start - 4,
                            );
                            final stackInset = conflicting ? 3.0 : 0.0;
                            final contentSize = Size(
                              math.max(
                                0.0,
                                width - stackInset - cardPadding.horizontal,
                              ),
                              math.max(
                                0.0,
                                height -
                                    stackInset -
                                    cardPadding.vertical -
                                    AppSpace.xs,
                              ),
                            );
                            void target() => open(stack, primary);
                            return Positioned(
                              left: gutter + day * col + 2,
                              width: width,
                              top: start + 2,
                              height: height,
                              child: Semantics(
                                key: ValueKey(
                                  conflicting
                                      ? 'week-stack-${stack.key}'
                                      : 'week-event-${primary.course.id}-${primary.segment.start}${stack.start != primary.start || stack.end != primary.end ? '-slice-${stack.start.hour}:${stack.start.minute}' : ''}',
                                ),
                                button: true,
                                value: active ? '正在上课' : null,
                                excludeSemantics: true,
                                onTap: target,
                                label: conflicting
                                    ? '时段重叠，${stack.events.length}门课程：${stack.events.map((event) => '${event.course.name}，${event.segment.start}到${event.segment.end}').join('；')}，点击展开全部课程'
                                    : '${primary.course.name}，周${weekdays[day]}，${primary.segment.start}到${primary.segment.end}，${courseLocation(primary.course)}，${primary.course.teacher}${hasRecordings ? '，本地目录中有可播放录播' : ''}',
                                child: Stack(
                                  children: [
                                    if (conflicting)
                                      Positioned.fill(
                                        left: 3,
                                        top: 5,
                                        bottom: 2,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: AppColors.courseAt(
                                              context,
                                              layout.colorIndex[stack]!,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              _WeekCourseCard.radius,
                                            ),
                                            border: Border.all(
                                              color: colors.outlineVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    Positioned.fill(
                                      right: stackInset,
                                      bottom: stackInset,
                                      child: _WeekCourseCard(
                                        event: primary,
                                        additional: stack.events.length - 1,
                                        colorIndex: layout.colorIndex[stack]!,
                                        soft: settings.softCards,
                                        titleSize: titleSize,
                                        active: active,
                                        highContrast: policy.highContrast,
                                        dark: dark,
                                        glass: glass,
                                        lineHeight: lineHeight,
                                        padding: cardPadding,
                                        contentSize: contentSize,
                                        onTap: target,
                                        hasRecordings: hasRecordings,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                  ],
                ),
              ),
            ),
          ],
        );
        final board = SizedBox(
          key: const ValueKey('week-overview'),
          height: height,
          child: AcrylicSurface(
            radius: AppRadius.card,
            blurKey: const ValueKey('week-acrylic-blur'),
            child: Stack(
              children: [
                if (todayIndex >= 0 && todayIndex < count)
                  Positioned(
                    top: 6,
                    bottom: 6,
                    left: gutter + todayIndex * col,
                    width: col,
                    child: DecoratedBox(
                      key: const ValueKey('week-today-column'),
                      decoration: BoxDecoration(
                        color: policy.highContrast
                            ? colors.primaryContainer
                            : colors.primary.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: endInset),
                  child: grid,
                ),
              ],
            ),
          ),
        );
        return RepaintBoundary(child: board);
      },
    );
  }
}

class _WeekCourseCard extends StatelessWidget {
  const _WeekCourseCard({
    required this.event,
    required this.additional,
    required this.colorIndex,
    required this.soft,
    required this.active,
    required this.highContrast,
    required this.titleSize,
    required this.dark,
    required this.glass,
    required this.lineHeight,
    required this.padding,
    required this.contentSize,
    required this.onTap,
    required this.hasRecordings,
  });
  final Occurrence event;
  final int additional, colorIndex;
  static const radius = 10.0;
  final bool soft, dark, glass, hasRecordings, active, highContrast;
  final double lineHeight, titleSize;
  final EdgeInsets padding;
  final Size contentSize;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = highContrast
        ? colors.onSurface
        : AppColors.courseInk(context, colorIndex);
    final detail = highContrast ? colors.onSurface : colors.onSurfaceVariant;
    final available = contentSize.height;
    final badge = additional > 0 && available >= 26;
    final showPlace =
        !badge && available >= lineHeight * 3 + 3 && contentSize.width >= 22;
    final showTeacher =
        showPlace && available >= lineHeight * 4 + 6 && contentSize.width >= 44;
    final placeLines = contentSize.width < 44 && available >= lineHeight * 5 + 3
        ? 2
        : 1;
    final lines =
        ((available -
                    (badge ? 14 : 0) -
                    (showPlace ? lineHeight * placeLines + 3 : 0) -
                    (showTeacher ? lineHeight + 3 : 0)) /
                lineHeight)
            .floor()
            .clamp(1, 4);
    final titleHeight =
        math.min(lines, contentSize.width < 44 ? 3 : 2) * lineHeight;
    final decoration =
        courseSurfaceDecoration(
          colors: colors,
          dark: dark,
          glass: glass,
          radius: radius,
          dense: true,
          color: AppColors.courseAt(context, colorIndex),
        ).copyWith(
          border: Border.all(
            color: active
                ? colors.primary
                : highContrast
                ? colors.outline
                : ink.withValues(alpha: .14),
            width: active ? (highContrast ? 2.5 : 1.5) : .8,
          ),
        );
    return CoursePressable(
      radius: radius,
      dense: true,
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: DecoratedBox(
          key: ValueKey('week-primary-${event.course.id}'),
          decoration: decoration,
          child: Stack(
            children: [
              if (!soft)
                Positioned(
                  top: 8,
                  bottom: 8,
                  left: 0,
                  width: 1.5,
                  child: DecoratedBox(
                    key: const ValueKey('week-color-rail'),
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Positioned.fill(
                child: Padding(
                  padding: padding,
                  child: ClipRect(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: titleHeight),
                            child: Center(
                              heightFactor: 1,
                              child: Text(
                                event.course.name,
                                textAlign: TextAlign.center,
                                maxLines: lines,
                                overflow: TextOverflow.clip,
                                style: TextStyle(
                                  fontSize: titleSize,
                                  height: 1.28,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (badge)
                          SizedBox(
                            height: 14,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '+$additional 冲突',
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  fontWeight: FontWeight.w600,
                                  color: colors.error,
                                ),
                              ),
                            ),
                          ),
                        if (showPlace) ...[
                          const SizedBox(height: 3),
                          Text(
                            courseLocation(event.course),
                            maxLines: placeLines,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: contentSize.width < 44
                                  ? AppType.micro
                                  : AppType.caption,
                              height: 1.25,
                              fontWeight: FontWeight.w500,
                              color: detail,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ],
                        if (showTeacher &&
                            (event.course.teacher.isNotEmpty ||
                                hasRecordings)) ...[
                          const SizedBox(height: 3),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  event.course.teacher,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: AppType.micro,
                                    height: 1.25,
                                    color: detail,
                                  ),
                                ),
                              ),
                              if (hasRecordings)
                                AppIcon(
                                  AppIcons.mediaLibrary,
                                  size: 14,
                                  color: ink,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
