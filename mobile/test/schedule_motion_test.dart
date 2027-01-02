import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';
import 'package:campus_schedule/ui/shell/schedule_tab_page.dart';
import 'package:campus_schedule/ui/shell/school_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/ui/schedule/week_navigation.dart';
import 'package:campus_schedule/ui/schedule/week_grid.dart';
import 'package:campus_schedule/ui/shell/today_tab_page.dart';
import 'ui_test.dart' show app;
import 'support/memory_schedule_repository.dart';
import 'support/sample_course.dart';
import 'week_grid_test.dart' show weeklyPreviewData;

class _CountedCourse extends Course {
  _CountedCourse(String name, DateTime monday, {super.day = 1})
    : super(
        id: name,
        name: name,
        teacher: '合成教师',
        place: '合成教室',
        weeks: '1-5',
        periods: const [1, 2],
        segments: const [TeachingSegment('08:30', '10:00')],
        semester: '2026-2027-1',
        termStart: monday,
      );

  final datesChecked = <DateTime, int>{};

  @override
  bool occursOn(DateTime date) {
    datesChecked.update(date, (calls) => calls + 1, ifAbsent: () => 1);
    return super.occursOn(date);
  }
}

void _expectWeeklyScan(_CountedCourse course, DateTime monday, int days) {
  expect(course.datesChecked, {
    for (var day = 0; day < days; day++) calendarAdd(monday, day): 1,
  });
  course.datesChecked.clear();
}

Widget _scheduleSurface({
  required ScheduleData data,
  required ScrollController weeklyController,
  required ScrollController dayController,
  required DateTime Function() timeSource,
  bool reduced = false,
  bool showWeekend = true,
}) => ProviderScope(
  overrides: [
    currentAppearanceProvider.overrideWithValue(
      AppearanceSettings(showWeekend: showWeekend),
    ),
    schoolTimeSourceProvider.overrideWithValue(timeSource),
  ],
  child: MaterialApp(
    theme: appTheme(Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: MiuixThemeBridge(child: child!),
    ),
    home: _ScheduleTestPage(
      data: data,
      weeklyController: weeklyController,
      dayController: dayController,
    ),
  ),
);

class _ScheduleTestPage extends StatefulWidget {
  const _ScheduleTestPage({
    required this.data,
    required this.weeklyController,
    required this.dayController,
  });

  final ScheduleData data;
  final ScrollController weeklyController, dayController;

  @override
  State<_ScheduleTestPage> createState() => _ScheduleTestPageState();
}

class _ScheduleTestPageState extends State<_ScheduleTestPage> {
  var week = 1, day = DateTime.monday;
  var daily = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ScheduleTabPage(
      courses: widget.data.courses,
      insets: EdgeInsets.zero,
      weeklyController: widget.weeklyController,
      dayController: widget.dayController,
      demo: true,
      week: week,
      day: day,
      daily: daily,
      onSetDaily: (value) => setState(() => daily = value),
      onSelectWeek: (value) => setState(() => week = value),
      onSelectCurrentWeek: (value) => setState(() => week = value),
      onSelectDay: (value) => setState(() => day = value),
      onOpenDay: (value) => setState(() {
        day = value;
        daily = true;
      }),
    ),
  );
}

void main() {
  testWidgets('日课表按课程计数，跨周更新日期、有课圆点和空态', (tester) async {
    tester.view.physicalSize = const Size(360, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final weekly = ScrollController();
    final daily = ScrollController();
    addTearDown(weekly.dispose);
    addTearDown(daily.dispose);
    final data = ScheduleData(
      courses: [
        sample(
          weeks: '1',
          segments: const [
            TeachingSegment('08:30', '10:00'),
            TeachingSegment('13:30', '15:00'),
          ],
        ),
        sample(id: 'weekend', name: '周末实验', day: 7, weeks: '2'),
      ],
    );
    await tester.pumpWidget(
      _scheduleSurface(
        data: data,
        weeklyController: weekly,
        dayController: daily,
        timeSource: () => DateTime(2026, 9, 7, 9),
        showWeekend: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('日'));
    await tester.pumpAndSettle();
    final mondayDot = find.byKey(const ValueKey('weekday-dot-1'));
    final sundayDot = find.byKey(const ValueKey('weekday-dot-7'));
    final strip = tester.getRect(find.byKey(const ValueKey('weekday-tabs')));
    for (var i = 1; i <= 7; i++) {
      final tab = tester.getRect(find.byKey(ValueKey('weekday-$i')));
      expect(tab.width, greaterThanOrEqualTo(AppLayout.minTap));
      expect(tab.left, greaterThanOrEqualTo(strip.left));
      expect(tab.right, lessThanOrEqualTo(strip.right));
    }
    expect(find.text('9月7日'), findsOneWidget);
    expect(find.text('1 门课'), findsOneWidget);
    expect(find.byType(CourseRow), findsNWidgets(2));
    expect(find.text('示例教师'), findsNWidgets(2));
    expect(find.text('上课中'), findsOneWidget);
    expect(mondayDot, findsOneWidget);
    expect(sundayDot, findsNothing);

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(find.text('9月14日'), findsOneWidget);
    expect(find.text('0 门课'), findsOneWidget);
    expect(find.text('这一天没有排课'), findsOneWidget);
    expect(find.text('上课中'), findsNothing);
    expect(mondayDot, findsNothing);
    expect(sundayDot, findsOneWidget);

    await tester.tap(find.text('周日'));
    await tester.pumpAndSettle();
    expect(find.text('9月20日'), findsOneWidget);
    expect(find.text('周末实验'), findsOneWidget);
    expect(find.text('1 门课'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('week navigation reuses the three most recent layouts', (
    tester,
  ) async {
    final monday = DateTime(2026, 11, 9);
    final course = _CountedCourse('合成周视图课程', monday);
    final weeklyController = ScrollController();
    final dayController = ScrollController();
    addTearDown(weeklyController.dispose);
    addTearDown(dayController.dispose);
    await tester.pumpWidget(
      _scheduleSurface(
        data: ScheduleData(courses: [course]),
        weeklyController: weeklyController,
        dayController: dayController,
        timeSource: () => monday,
        reduced: true,
      ),
    );
    await tester.pumpAndSettle();

    void expectWeek(int week, {required bool scanned}) {
      expect(
        tester.widget<WeekNavigation>(find.byType(WeekNavigation)).week,
        week,
      );
      if (scanned) {
        _expectWeeklyScan(course, calendarAdd(monday, (week - 1) * 7), 7);
      } else {
        expect(course.datesChecked, isEmpty);
      }
    }

    expectWeek(1, scanned: true);
    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expectWeek(2, scanned: true);
    await tester.tap(find.byTooltip('上一周'));
    await tester.pumpAndSettle();
    expectWeek(1, scanned: false);
    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expectWeek(2, scanned: false);
    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expectWeek(3, scanned: true);
    await tester.tap(find.text('本周'));
    await tester.pumpAndSettle();
    expectWeek(1, scanned: false);

    tester
        .widget<ScheduleTabPage>(find.byType(ScheduleTabPage))
        .onSelectWeek(4);
    await tester.pumpAndSettle();
    expectWeek(4, scanned: true);
    await tester.tap(find.text('本周'));
    await tester.pumpAndSettle();
    expectWeek(1, scanned: false);

    await tester.tap(find.text('日'));
    await tester.pumpAndSettle();
    expect(course.datesChecked, {monday: 1});
    course.datesChecked.clear();
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expectWeek(1, scanned: false);
    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expectWeek(2, scanned: true);
  });

  testWidgets(
    'course replacement clears cached weeks and ignores stale grids',
    (tester) async {
      final monday = DateTime(2026, 11, 9);
      final old = _CountedCourse('旧周课表课程', monday);
      final replacement = _CountedCourse('新周课表课程', monday);
      final weeklyController = ScrollController();
      final dayController = ScrollController();
      addTearDown(weeklyController.dispose);
      addTearDown(dayController.dispose);
      Widget surface(ScheduleData data) => _scheduleSurface(
        data: data,
        weeklyController: weeklyController,
        dayController: dayController,
        timeSource: () => monday,
        reduced: true,
      );

      await tester.pumpWidget(surface(ScheduleData(courses: [old])));
      await tester.pumpAndSettle();
      final oldGrid = tester.widget<WeekGrid>(find.byType(WeekGrid));
      await tester.tap(find.byTooltip('下一周'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('本周'));
      await tester.pumpAndSettle();
      old.datesChecked.clear();

      await tester.pumpWidget(surface(ScheduleData(courses: [replacement])));
      await tester.pumpAndSettle();
      _expectWeeklyScan(replacement, monday, 7);
      expect(find.text(old.name), findsNothing);
      expect(find.text(replacement.name), findsOneWidget);

      // Simulate an outgoing grid requesting layout for the same Monday.
      expect(oldGrid.layoutFor!(oldGrid.courses, oldGrid.monday, 7), isNull);
      await tester.tap(find.byTooltip('下一周'));
      await tester.pumpAndSettle();
      _expectWeeklyScan(replacement, calendarAdd(monday, 7), 7);
      await tester.tap(find.text('本周'));
      await tester.pumpAndSettle();
      expect(replacement.datesChecked, isEmpty);
      expect(old.datesChecked, isEmpty);
    },
  );

  testWidgets('five-day and seven-day layouts are cached separately', (
    tester,
  ) async {
    final monday = DateTime(2026, 11, 9);
    final course = _CountedCourse('周末课程', monday, day: DateTime.saturday);
    final data = ScheduleData(courses: [course]);
    final weeklyController = ScrollController();
    final dayController = ScrollController();
    addTearDown(weeklyController.dispose);
    addTearDown(dayController.dispose);
    Future<void> showWeek({required bool weekend}) async {
      await tester.pumpWidget(
        _scheduleSurface(
          data: data,
          weeklyController: weeklyController,
          dayController: dayController,
          timeSource: () => monday,
          reduced: true,
          showWeekend: weekend,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(course.name), weekend ? findsOneWidget : findsNothing);
    }

    await showWeek(weekend: true);
    _expectWeeklyScan(course, monday, 7);
    await showWeek(weekend: false);
    _expectWeeklyScan(course, monday, 5);
    await showWeek(weekend: true);
    expect(course.datesChecked, isEmpty);
    await showWeek(weekend: false);
    expect(course.datesChecked, isEmpty);
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'day mode shows the latest snapshot on entry reduced=$reduced',
      (tester) async {
        final monday = DateTime(2026, 11, 9);
        final tuesday = calendarAdd(monday, 1);
        var now = DateTime(2026, 11, 10, 8);
        final weeklyController = ScrollController();
        final dayController = ScrollController();
        addTearDown(weeklyController.dispose);
        addTearDown(dayController.dispose);
        final old = _CountedCourse('旧课程', monday);
        final first = _CountedCourse('新课程甲', monday, day: DateTime.tuesday);
        final second = _CountedCourse('新课程乙', monday, day: DateTime.tuesday);
        final initial = ScheduleData(courses: [old]);
        final replacement = ScheduleData(courses: [first, second]);
        DateTime timeSource() => now;
        Widget surface(ScheduleData data) => _scheduleSurface(
          data: data,
          weeklyController: weeklyController,
          dayController: dayController,
          timeSource: timeSource,
          reduced: reduced,
        );
        final dayPage = find.byKey(
          const PageStorageKey('timetable-day-page'),
          skipOffstage: false,
        );
        final dayRows = find.descendant(
          of: dayPage,
          matching: find.byType(CourseRow),
        );
        final oldRow = find.descendant(
          of: dayPage,
          matching: find.text(old.name),
        );

        await tester.pumpWidget(surface(initial));
        await tester.pumpAndSettle();
        final changeMode = tester
            .widget<ScheduleTabPage>(find.byType(ScheduleTabPage))
            .onSetDaily;
        if (!reduced) {
          changeMode(true);
          await tester.pump();
          changeMode(false);
          await tester.pumpAndSettle();
          expect(dayPage, findsNothing);
        }
        await tester.tap(find.text('日'));
        await tester.pumpAndSettle();
        expect(oldRow.hitTestable(), findsOneWidget);
        final oldDayElement = tester.element(dayPage);
        await tester.tap(find.text('周'));
        await tester.pump();
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(oldRow, findsOneWidget);
          expect(oldRow.hitTestable(), findsNothing);
          expect(
            tester.semantics.simulatedAccessibilityTraversal().where(
              (node) => node.label.contains(old.name),
            ),
            hasLength(1),
            reason: 'Only the incoming week grid exposes the old course.',
          );
          expect(oldDayElement.mounted, isTrue);
          await tester.pump(AppMotion.segment);
        }
        expect(dayPage, findsNothing);
        expect(oldDayElement.mounted, isFalse);
        await tester.pumpAndSettle();

        now = DateTime(2026, 11, 10, 9);
        await tester.pumpWidget(surface(replacement));
        await tester.pump(const Duration(seconds: 30));
        await tester.pumpAndSettle();
        expect(dayPage, findsNothing);
        expect(find.text(old.name, skipOffstage: false), findsNothing);
        tester.widget<WeekGrid>(find.byType(WeekGrid)).onSelectDay!(
          DateTime.tuesday,
        );
        await tester.pump();
        if (!reduced) await tester.pump(const Duration(milliseconds: 16));

        void expectDay(DateTime date, {required bool active}) {
          final rows = tester.widgetList<CourseRow>(dayRows).toList();
          expect(
            rows.map((row) => row.event.course),
            unorderedEquals([first, second]),
          );
          for (final row in rows) {
            expect(row.event.date, date);
            expect(row.now, now);
            expect(row.conflict, isTrue);
          }
          expect(oldRow, findsNothing);
          expect(
            find.descendant(
              of: dayPage,
              matching: find.text(active ? '正在上课，时段重叠' : '时段重叠'),
            ),
            findsNWidgets(2),
          );
          final dayFade = find.descendant(
            of: dayPage,
            matching: find.ancestor(
              of: dayRows.first,
              matching: find.byType(FadeTransition),
            ),
          );
          expect(tester.widget<FadeTransition>(dayFade).opacity.value, 1);
        }

        expectDay(tuesday, active: true);
        if (!reduced) {
          changeMode(false);
          await tester.pump();
          tester
              .widget<ScheduleTabPage>(find.byType(ScheduleTabPage))
              .onSelectWeek(2);
          await tester.pump(const Duration(milliseconds: 16));
          expectDay(tuesday, active: true);
          expect(dayRows.first.hitTestable(), findsNothing);
          changeMode(true);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          expectDay(calendarAdd(tuesday, 7), active: false);
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  Future<void> mount(WidgetTester tester, {bool reduced = false}) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      app(
        MemoryRepository(weeklyPreviewData(DateTime.now())),
        scale: 1.5,
        reduceMotion: reduced,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pumpAndSettle();
  }

  testWidgets('week navigation leaves the retained Today page untouched', (
    tester,
  ) async {
    await mount(tester, reduced: true);
    final today = find.byType(TodayTabPage, skipOffstage: false);
    final retainedToday = tester.widget<TodayTabPage>(today);
    final navigation = find.byType(WeekNavigation);
    final currentWeek = tester.widget<WeekNavigation>(navigation).week;

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(tester.widget<WeekNavigation>(navigation).week, currentWeek + 1);
    expect(tester.widget<TodayTabPage>(today), same(retainedToday));

    await tester.tap(find.text('本周'));
    await tester.pumpAndSettle();
    expect(tester.widget<WeekNavigation>(navigation).week, currentWeek);
    expect(tester.widget<TodayTabPage>(today), same(retainedToday));
  });

  testWidgets(
    'mode changes retain independent weekly and daily scroll positions under rapid reversal',
    (tester) async {
      await mount(tester);
      final changeMode = tester
          .widget<ScheduleModeSwitch>(find.byType(ScheduleModeSwitch))
          .onChanged;
      final weekly = find.byKey(const PageStorageKey('timetable-page'));
      await tester.drag(weekly, const Offset(0, -180));
      await tester.pumpAndSettle();
      final weeklyOffset = tester.widget<ScrollView>(weekly).controller!.offset;
      expect(weeklyOffset, greaterThan(0));
      // Invoke the same control callback without scrolling the header back to top.
      changeMode(true);
      await tester.pumpAndSettle();
      final daily = find.byKey(const PageStorageKey('timetable-day-page'));
      expect(tester.widget<ScrollView>(daily).controller!.offset, 0);
      await tester.drag(daily, const Offset(0, -120));
      await tester.pumpAndSettle();
      final dailyOffset = tester.widget<ScrollView>(daily).controller!.offset;
      expect(dailyOffset, greaterThan(0));
      changeMode(false);
      await tester.pump(const Duration(milliseconds: 60));
      // Reversing before the outgoing mode finishes must not duplicate controllers.
      changeMode(true);
      await tester.pumpAndSettle();
      expect(tester.widget<ScrollView>(daily).controller!.offset, dailyOffset);
      changeMode(false);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ScrollView>(weekly).controller!.offset,
        weeklyOffset,
      );
      changeMode(true);
      await tester.pumpAndSettle();
      expect(tester.widget<ScrollView>(daily).controller!.offset, dailyOffset);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final reduced in [false, true]) {
    testWidgets(
      'week changes end on latest date and mode honors reduced motion=$reduced',
      (tester) async {
        await mount(tester, reduced: reduced);
        final monday = tester.widget<WeekGrid>(find.byType(WeekGrid)).monday;
        await tester.tap(find.byTooltip('下一周'));
        await tester.pump(const Duration(milliseconds: 35));
        await tester.tap(find.byTooltip('下一周'));
        await tester.pump(const Duration(milliseconds: 35));
        await tester.tap(find.byTooltip('上一周'));
        await tester.pumpAndSettle();
        expect(find.byType(WeekGrid), findsOneWidget);
        expect(
          tester
              .widget<WeekGrid>(find.byType(WeekGrid))
              .monday
              .difference(monday)
              .inDays,
          7,
        );
        await tester.tap(find.text('日'));
        if (reduced) {
          await tester.pump();
        } else {
          await tester.pumpAndSettle();
        }
        expect(
          find.byKey(const PageStorageKey('timetable-day-page')),
          findsOneWidget,
        );
        expect(find.byType(WeekGrid), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets(
      'schedule mode switch renders compact liquid glass lens and slides cleanly dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var daily = false;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentAppearanceProvider.overrideWithValue(
                const AppearanceSettings(),
              ),
            ],
            child: MaterialApp(
              theme: appTheme(dark ? Brightness.dark : Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: MiuixThemeBridge(child: child!),
              ),
              home: Scaffold(
                body: Center(
                  child: StatefulBuilder(
                    builder: (context, setState) => ScheduleModeSwitch(
                      daily: daily,
                      onChanged: (v) => setState(() => daily = v),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final modeSwitch = find.byType(ScheduleModeSwitch);
        final indicator = find.byKey(const ValueKey('schedule-mode-indicator'));
        final surfaceFinder = find.descendant(
          of: indicator,
          matching: find.byType(LiquidGlassSurface),
        );
        expect(indicator, findsOneWidget);
        expect(
          tester.widget<DecoratedBox>(indicator).decoration,
          isA<BoxDecoration>(),
        );
        expect(surfaceFinder, findsOneWidget);
        final surface = tester.widget<LiquidGlassSurface>(surfaceFinder);
        expect(surface.radius, AppRadius.small);
        expect(surface.blur, AppLiquidGlass.segmentLensBlur);
        expect(surface.edgeDepth, AppLiquidGlass.segmentLensEdgeDepth);
        expect(surface.refraction, AppLiquidGlass.segmentLensRefraction);
        expect(
          find.descendant(
            of: find.byType(AppSegmentIndicator),
            matching: find.byType(IgnorePointer),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AppSegmentIndicator),
            matching: find.byType(ExcludeSemantics),
          ),
          findsOneWidget,
        );
        for (final label in ['周', '日']) {
          expect(
            find.descendant(of: surfaceFinder, matching: find.text(label)),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byType(AppSegmentIndicator),
              matching: find.text(label),
            ),
            findsNothing,
          );
        }
        for (final element
            in find
                .descendant(
                  of: modeSwitch,
                  matching: find.byType(MiuixPressable),
                )
                .evaluate()) {
          final size = tester.getSize(
            find.byElementPredicate((candidate) => candidate == element),
          );
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
        }
        final switchRect = tester.getRect(modeSwitch);
        final indicatorRect = tester.getRect(indicator);
        expect(indicatorRect.left, greaterThanOrEqualTo(switchRect.left));
        expect(indicatorRect.right, lessThanOrEqualTo(switchRect.right));
        expect(indicatorRect.top, greaterThanOrEqualTo(switchRect.top));
        expect(indicatorRect.bottom, lessThanOrEqualTo(switchRect.bottom));
        final weekDx = tester.getCenter(find.text('周')).dx;
        final dayDx = tester.getCenter(find.text('日')).dx;
        expect(tester.getCenter(indicator).dx, closeTo(weekDx, 1));

        await tester.tap(find.text('日'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final midDx = tester.getCenter(indicator).dx;
        expect(midDx, greaterThan(weekDx));
        expect(midDx, lessThan(dayDx));

        await tester.tap(find.text('周'));
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tap(find.text('日'));
        await tester.pumpAndSettle();
        expect(daily, isTrue);
        expect(tester.getCenter(indicator).dx, closeTo(dayDx, 1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'schedule mode switch retains static lens and jumps under reduced motion',
    (tester) async {
      var daily = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: MiuixThemeBridge(child: child!),
            ),
            home: Scaffold(
              body: Center(
                child: StatefulBuilder(
                  builder: (context, setState) => ScheduleModeSwitch(
                    daily: daily,
                    onChanged: (v) => setState(() => daily = v),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final indicator = find.byKey(const ValueKey('schedule-mode-indicator'));
      expect(
        find.descendant(
          of: indicator,
          matching: find.byType(LiquidGlassSurface),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('日'));
      await tester.pump();
      expect(daily, isTrue);
      expect(
        tester.getCenter(indicator).dx,
        closeTo(tester.getCenter(find.text('日')).dx, 1),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    for (final mode in ['blur-off', 'glass-off', 'system-contrast']) {
      testWidgets(
        'schedule mode switch uses opaque fallback dark=$dark mode=$mode',
        (tester) async {
          final settings = AppearanceSettings(
            blur: mode != 'blur-off',
            glass: mode != 'glass-off',
          );
          var daily = false;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentAppearanceProvider.overrideWithValue(settings),
              ],
              child: MaterialApp(
                theme: appTheme(dark ? Brightness.dark : Brightness.light),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(highContrast: mode == 'system-contrast'),
                  child: MiuixThemeBridge(child: child!),
                ),
                home: Scaffold(
                  body: Center(
                    child: StatefulBuilder(
                      builder: (context, setState) => ScheduleModeSwitch(
                        daily: daily,
                        onChanged: (v) => setState(() => daily = v),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(LiquidGlassSurface), findsNothing);
          final indicator = find.byKey(
            const ValueKey('schedule-mode-indicator'),
          );
          final box =
              tester.widget<DecoratedBox>(indicator).decoration
                  as BoxDecoration;
          expect(box.color!.a, 1);
          expect(box.gradient, isNull);
          expect(box.boxShadow, isNull);
          expect(box.border, isNotNull);
          await tester.tap(find.text('日'));
          await tester.pumpAndSettle();
          expect(daily, isTrue);
          expect(
            tester.getCenter(indicator).dx,
            closeTo(tester.getCenter(find.text('日')).dx, 1),
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    'schedule mode switch supports keyboard focus and Enter activation',
    (tester) async {
      var daily = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: Scaffold(
              body: Center(
                child: StatefulBuilder(
                  builder: (context, setState) => ScheduleModeSwitch(
                    daily: daily,
                    onChanged: (v) => setState(() => daily = v),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final indicator = find.byKey(const ValueKey('schedule-mode-indicator'));
      expect(
        tester.getCenter(indicator).dx,
        closeTo(tester.getCenter(find.text('周')).dx, 1),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(daily, isTrue);
      final daySemantics = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '日视图',
      );
      expect(
        tester.widget<Semantics>(daySemantics).properties.selected,
        isTrue,
      );
      expect(
        tester.getCenter(indicator).dx,
        closeTo(tester.getCenter(find.text('日')).dx, 1),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'week caption mirrors flip direction for title and date range',
    (tester) async {
      await tester.pumpWidget(_weekMotionHarness());
      await tester.pumpAndSettle();
      final harness = tester.state<_WeekNavigationHarnessState>(
        find.byType(_WeekNavigationHarness),
      );
      final settledTitleDx = tester.getTopLeft(find.text('第 10 周')).dx;
      final settledRangeDx = tester.getTopLeft(find.text(harness.range)).dx;
      expect(find.text('本周'), findsNothing);
      final hidden = find.byKey(const ValueKey('week-current-hidden'));
      expect(hidden, findsOneWidget);
      expect(tester.getSize(hidden).width, 0);
      expect(
        find.byKey(const ValueKey('week-current-visibility')),
        findsNothing,
      );

      // Advancing: the incoming caption enters from the right.
      await tester.tap(find.byTooltip('下一周'));
      await tester.pump();
      final incomingRange = find.text(harness.range);
      await tester.pump(const Duration(milliseconds: 40));
      final incomingTitle = find.text('第 11 周');
      final outgoingTitle = find.text('第 10 周');
      expect(incomingTitle, findsOneWidget);
      expect(outgoingTitle, findsOneWidget);
      final incomingTitleMid = tester.getTopLeft(incomingTitle).dx;
      final outgoingTitleMid = tester.getTopLeft(outgoingTitle).dx;
      final incomingRangeMid = tester.getTopLeft(incomingRange).dx;
      expect(outgoingTitleMid, lessThan(settledTitleDx));
      await tester.pumpAndSettle();
      expect(incomingRange, findsOneWidget);
      expect(find.text('9/7–9/13'), findsNothing);
      expect(
        tester.getTopLeft(incomingTitle).dx,
        closeTo(settledTitleDx, 0.5),
      );
      expect(incomingTitleMid, greaterThan(tester.getTopLeft(incomingTitle).dx));
      expect(incomingRangeMid, greaterThan(tester.getTopLeft(incomingRange).dx));
      expect(settledRangeDx, isNonZero);

      // Going back: the incoming caption enters from the left.
      final settledWeek11Dx = tester.getTopLeft(find.text('第 11 周')).dx;
      await tester.tap(find.byTooltip('上一周'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final backIncoming = find.text('第 10 周');
      final backOutgoing = find.text('第 11 周');
      expect(backIncoming, findsOneWidget);
      expect(backOutgoing, findsOneWidget);
      final backIncomingMid = tester.getTopLeft(backIncoming).dx;
      final backOutgoingMid = tester.getTopLeft(backOutgoing).dx;
      expect(backOutgoingMid, greaterThan(settledWeek11Dx));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('第 10 周')).dx,
        closeTo(settledTitleDx, 0.5),
      );
      expect(backIncomingMid, lessThan(tester.getTopLeft(backIncoming).dx));
      expect(find.text('本周'), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('current week button expands in and collapses out smoothly', (
    tester,
  ) async {
    await tester.pumpWidget(_weekMotionHarness());
    await tester.pumpAndSettle();
    final visibility = find.byKey(const ValueKey('week-current-visibility'));
    final hidden = find.byKey(const ValueKey('week-current-hidden'));
    expect(hidden, findsOneWidget);
    expect(tester.getSize(hidden).width, 0);
    expect(visibility, findsNothing);

    double currentScale() => tester
        .widget<Transform>(
          find
              .ancestor(
                of: find.text('本周'),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform
        .storage[0];
    double currentOpacity() {
      final layers = find.ancestor(
        of: find.text('本周'),
        matching: find.byType(Opacity),
      );
      // Stable endpoints skip the Opacity layer entirely.
      if (layers.evaluate().isEmpty) return 1;
      return tester.widget<Opacity>(layers.first).opacity;
    }
    bool currentIgnoresPointer() => tester
        .widget<IgnorePointer>(
          find
              .ancestor(
                of: find.text('本周'),
                matching: find.byType(IgnorePointer),
              )
              .first,
        )
        .ignoring;

    await tester.tap(find.byTooltip('下一周'));
    await tester.pump();
    expect(find.text('本周'), findsOneWidget);
    expect(tester.getSize(visibility).width, closeTo(0, 0.5));
    await tester.pump(const Duration(milliseconds: 60));
    final midWidth = tester.getSize(visibility).width;
    expect(midWidth, greaterThan(0));
    final openingScale = currentScale();
    expect(openingScale, greaterThan(0.86));
    expect(openingScale, lessThan(1));
    final openingOpacity = currentOpacity();
    expect(openingOpacity, greaterThan(0));
    expect(openingOpacity, lessThan(1));
    expect(currentIgnoresPointer(), isFalse);
    await tester.pumpAndSettle();
    final openWidth = tester.getSize(visibility).width;
    expect(openWidth, greaterThanOrEqualTo(48));
    expect(midWidth, lessThan(openWidth));
    expect(tester.getSize(find.text('本周')).height, greaterThan(0));
    expect(currentScale(), closeTo(1, 1e-3));
    expect(
      find.ancestor(
        of: find.text('本周'),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    expect(currentOpacity(), closeTo(1, 1e-3));

    await tester.tap(find.text('本周'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('本周'), findsOneWidget, reason: 'outgoing collapses out');
    expect(visibility, findsOneWidget);
    final closingWidth = tester.getSize(visibility).width;
    expect(closingWidth, greaterThan(0));
    expect(closingWidth, lessThan(openWidth));
    final closingScale = currentScale();
    expect(closingScale, greaterThan(0.86));
    expect(closingScale, lessThan(1));
    final closingOpacity = currentOpacity();
    expect(closingOpacity, greaterThan(0));
    expect(closingOpacity, lessThan(1));
    expect(currentIgnoresPointer(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('本周'), findsNothing);
    expect(hidden, findsOneWidget);
    expect(tester.getSize(hidden).width, 0);
    expect(visibility, findsNothing);
    expect(find.text('第 10 周'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('week navigation switches instantly under reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(_weekMotionHarness(reduced: true));
    await tester.pumpAndSettle();
    final visibility = find.byKey(const ValueKey('week-current-visibility'));
    final hidden = find.byKey(const ValueKey('week-current-hidden'));
    expect(hidden, findsOneWidget);
    expect(tester.getSize(hidden).width, 0);
    expect(visibility, findsNothing);
    await tester.tap(find.byTooltip('下一周'));
    await tester.pump();
    expect(find.text('第 10 周'), findsNothing);
    expect(find.text('第 11 周'), findsOneWidget);
    expect(find.text('本周'), findsOneWidget);
    expect(tester.getSize(visibility).width, greaterThanOrEqualTo(48));

    await tester.tap(find.text('本周'));
    await tester.pump();
    expect(find.text('第 11 周'), findsNothing);
    expect(find.text('第 10 周'), findsOneWidget);
    expect(find.text('本周'), findsNothing);
    expect(hidden, findsOneWidget);
    expect(tester.getSize(hidden).width, 0);
    expect(visibility, findsNothing);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('week flips and mode changes emit selection haptics', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    int selections() => calls
        .where(
          (call) =>
              call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.selectionClick',
        )
        .length;

    await tester.pumpWidget(_weekMotionHarness());
    await tester.pumpAndSettle();
    final harness = tester.state<_WeekNavigationHarnessState>(
      find.byType(_WeekNavigationHarness),
    );

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(harness.week, 11);
    expect(selections(), 1);

    await tester.tap(find.byTooltip('上一周'));
    await tester.pumpAndSettle();
    expect(harness.week, 10);
    expect(selections(), 2);

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本周'));
    await tester.pumpAndSettle();
    expect(harness.week, 10);
    expect(selections(), 4);

    await tester.drag(
      find.byKey(const ValueKey('week-navigation')),
      const Offset(-120, 0),
    );
    await tester.pumpAndSettle();
    expect(harness.week, 11);
    expect(selections(), 5);

    await tester.tap(find.text('日'));
    await tester.pumpAndSettle();
    expect(harness.daily, isTrue);
    expect(selections(), 6);

    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(harness.daily, isFalse);
    expect(selections(), 7);

    // Re-selecting the active view must not add another haptic.
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(harness.daily, isFalse);
    expect(selections(), 7);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

class _WeekNavigationHarness extends StatefulWidget {
  const _WeekNavigationHarness();

  @override
  State<_WeekNavigationHarness> createState() =>
      _WeekNavigationHarnessState();
}

class _WeekNavigationHarnessState extends State<_WeekNavigationHarness> {
  static const _initialWeek = 10;
  int week = _initialWeek;
  bool daily = false;

  String get range {
    final start = DateTime(2026, 9, 7 + (week - 10) * 7);
    final end = calendarAdd(start, 6);
    return '${start.month}/${start.day}–${end.month}/${end.day}';
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 390,
    child: WeekNavigation(
      week: week,
      range: range,
      isCurrent: week == _initialWeek,
      onCurrent: () => setState(() => week = _initialWeek),
      onPrevious: week > 1 ? () => setState(() => week--) : null,
      onNext: () => setState(() => week++),
      modeSwitch: ScheduleModeSwitch(
        daily: daily,
        onChanged: (value) => setState(() => daily = value),
      ),
    ),
  );
}

Widget _weekMotionHarness({bool reduced = false}) => ProviderScope(
  overrides: [
    currentAppearanceProvider.overrideWithValue(const AppearanceSettings()),
  ],
  child: MaterialApp(
    theme: appTheme(Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: MiuixThemeBridge(child: child!),
    ),
    home: const Scaffold(body: Center(child: _WeekNavigationHarness())),
  ),
);
