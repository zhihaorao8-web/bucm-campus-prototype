import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'school_clock.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../schedule/course_widgets.dart';
import '../common/navigation_motion.dart';
import 'shell_common.dart';
import '../schedule/week_grid.dart';
import '../schedule/week_navigation.dart';
import '../schedule/weekday_tabs.dart';

class ScheduleTabPage extends ConsumerStatefulWidget {
  const ScheduleTabPage({
    super.key,
    this.termInHeader = false,
    required this.data,
    required this.courses,
    required this.semester,
    required this.insets,
    required this.weeklyController,
    required this.dayController,
    required this.demo,
    required this.week,
    required this.day,
    required this.daily,
    required this.onSelectTerm,
    required this.onSetDaily,
    required this.onSelectWeek,
    required this.onSelectCurrentWeek,
    required this.onSelectDay,
    required this.onOpenDay,
  });

  final ScheduleData data;
  final List<Course> courses;
  final String semester;
  final EdgeInsets insets;
  final ScrollController weeklyController;
  final ScrollController dayController;
  final bool demo;
  final int week;
  final int day;
  final bool daily;
  final bool termInHeader;
  final ValueChanged<String?> onSelectTerm;
  final ValueChanged<bool> onSetDaily;
  final ValueChanged<int> onSelectWeek;
  final ValueChanged<int> onSelectCurrentWeek;
  final ValueChanged<int> onSelectDay;
  final ValueChanged<int> onOpenDay;

  @override
  ConsumerState<ScheduleTabPage> createState() => _ScheduleTabPageState();
}

class _ScheduleTabPageState extends ConsumerState<ScheduleTabPage> {
  static const _layoutCapacity = 3;
  final _weekLayouts = <(DateTime, int), WeekGridLayout>{};
  late DateTime _selectedMonday;

  @override
  void didUpdateWidget(ScheduleTabPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.courses, widget.courses)) {
      _weekLayouts.clear();
    }
  }

  WeekGridLayout? _cachedWeekLayout(
    List<Course> courses,
    DateTime monday,
    int days,
  ) {
    // Outgoing grids can rebuild after the selected week or snapshot changes.
    if (!identical(courses, widget.courses) || monday != _selectedMonday) {
      return null;
    }
    final key = (monday, days);
    final layout =
        _weekLayouts.remove(key) ?? buildWeekGridLayout(courses, monday, days);
    if (_weekLayouts.length == _layoutCapacity) {
      _weekLayouts.remove(_weekLayouts.keys.first);
    }
    _weekLayouts[key] = layout;
    return layout;
  }

  @override
  Widget build(BuildContext context) {
    final ScheduleTabPage(
      :data,
      :courses,
      :semester,
      :insets,
      :weeklyController,
      :dayController,
      :demo,
      :week,
      :day,
      :daily,
      :onSelectTerm,
      :onSetDaily,
      :onSelectWeek,
      :onSelectCurrentWeek,
      :onSelectDay,
      :onOpenDay,
    ) = widget;
    // Week cards change at minute boundaries. Keep the layout cache keyed
    // by Monday and column count when only the active course changes.
    final now = daily
        ? ref.watch(schoolClockProvider)
        : ref.watch(
            schoolClockProvider.select(
              (t) => t.copyWith(second: 0, millisecond: 0, microsecond: 0),
            ),
          );
    final first = courses.first;
    final maximum = courses
        .map((c) => c.maxWeek)
        .reduce((a, b) => a > b ? a : b);
    final currentWeek = first.weekAt(now);
    final selectedWeek = (week == 0 || week > maximum ? currentWeek : week)
        .clamp(1, maximum);
    final monday = calendarAdd(first.termStart, (selectedWeek - 1) * 7);
    _selectedMonday = monday;
    final header = <Widget>[
      if (demo) const ShellDemoNotice(),
      if (!widget.termInHeader)
        ShellTermSelector(
          data: data,
          semester: semester,
          onChanged: onSelectTerm,
        ),
      WeekNavigation(
        modeSwitch: ScheduleModeSwitch(daily: daily, onChanged: onSetDaily),
        week: selectedWeek,
        range:
            '${monday.month}/${monday.day} – ${calendarAdd(monday, 6).month}/${calendarAdd(monday, 6).day}',
        isCurrent: selectedWeek == currentWeek,
        onPrevious: selectedWeek > 1
            ? () => onSelectWeek(selectedWeek - 1)
            : null,
        onNext: selectedWeek < maximum
            ? () => onSelectWeek(selectedWeek + 1)
            : null,
        onCurrent: () => onSelectCurrentWeek(currentWeek.clamp(1, maximum)),
      ),
      if (currentWeek < 1 || currentWeek > maximum)
        const Padding(
          padding: EdgeInsets.only(top: AppSpace.sm),
          child: Text('当前日期不在已导入的教学周范围内'),
        ),
    ];
    final padding = shellPagePadding(context, insets, horizontal: AppSpace.sm);
    final headerPadding = EdgeInsets.fromLTRB(
      padding.left,
      insets.top + AppSpace.xs,
      padding.right + AppSpace.sm,
      AppSpace.lg,
    );
    Widget buildDailyView(Key contentKey) {
      final selectedDate = calendarAdd(monday, day - 1);
      final events = occurrencesOn(courses, selectedDate);
      return ListView(
        key: const PageStorageKey('timetable-day-page'),
        controller: dayController,
        padding: EdgeInsets.only(bottom: padding.bottom),
        children: [
          Padding(
            padding: headerPadding,
            child: Column(children: header),
          ),
          Padding(
            padding: shellPagePadding(
              context,
              insets,
            ).copyWith(top: 0, bottom: 0),
            child: Column(
              children: [
                WeekdayTabs(day: day, onSelected: onSelectDay),
                const SizedBox(height: AppSpace.xl),
                ScheduleContentTransition(
                  key: contentKey,
                  order:
                      selectedDate.millisecondsSinceEpoch ~/
                      Duration.millisecondsPerDay,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (events.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(child: Text('这一天没有排课')),
                        ),
                      ...scheduleDayCourseRows(
                        events,
                        now: now,
                        showRecordingBadges: !demo,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final weeklyView = CustomScrollView(
      key: const PageStorageKey('timetable-page'),
      controller: weeklyController,
      slivers: [
        SliverPadding(
          padding: headerPadding,
          sliver: SliverList.list(children: header),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            // Fit the whole teaching day above the glass dock on normal phones.
            // Large text/short viewports may scroll vertically, never horizontally.
            final bottom = insets.bottom + AppSpace.xs;
            final available =
                constraints.viewportMainAxisExtent -
                constraints.precedingScrollExtent -
                bottom;
            final height = available < WeekGrid.minimumHeight(context)
                ? WeekGrid.minimumHeight(context)
                : available;
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(
                padding.left,
                0,
                padding.right,
                bottom,
              ),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: height,
                  child: ScheduleContentTransition(
                    order:
                        monday.millisecondsSinceEpoch ~/
                        Duration.millisecondsPerDay,
                    child: WeekGrid(
                      courses: courses,
                      showRecordingBadges: !demo,
                      monday: monday,
                      today: now,
                      onSelectDay: onOpenDay,
                      layoutFor: _cachedWeekLayout,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
    return ScheduleModeTransition(
      daily: daily,
      weekly: weeklyView,
      buildDailyView: buildDailyView,
    );
  }
}
