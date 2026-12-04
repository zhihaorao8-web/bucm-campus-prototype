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
import 'schedule_test.dart' show MemoryRepository;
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

Widget _scheduleSurface({
  required ScheduleData data,
  required ScrollController weeklyController,
  required ScrollController dayController,
  required DateTime Function() timeSource,
  bool reduced = false,
}) => ProviderScope(
  overrides: [
    currentAppearanceProvider.overrideWithValue(
      const AppearanceSettings(showWeekend: true),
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
      data: widget.data,
      courses: widget.data.courses,
      semester: widget.data.courses.first.semester,
      insets: EdgeInsets.zero,
      weeklyController: widget.weeklyController,
      dayController: widget.dayController,
      demo: true,
      week: week,
      day: day,
      daily: daily,
      onSelectTerm: (_) {},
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
  testWidgets('week navigation only scans courses for the week grid', (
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

    void expectOneWeeklyScan(int week) {
      expect(
        tester.widget<WeekNavigation>(find.byType(WeekNavigation)).week,
        week,
      );
      expect(course.datesChecked, {
        for (var day = 0; day < 7; day++)
          calendarAdd(monday, (week - 1) * 7 + day): 1,
      });
      course.datesChecked.clear();
    }

    expectOneWeeklyScan(1);
    for (final week in [2, 3, 4]) {
      await tester.tap(find.byTooltip('下一周'));
      await tester.pumpAndSettle();
      expectOneWeeklyScan(week);
    }
    await tester.tap(find.text('本周'));
    await tester.pumpAndSettle();
    expectOneWeeklyScan(1);

    await tester.tap(find.text('日'));
    await tester.pumpAndSettle();
    expect(course.datesChecked, {monday: 1});
    course.datesChecked.clear();
    await tester.tap(find.text('周'));
    await tester.pumpAndSettle();
    expect(course.datesChecked, isEmpty);
    for (final week in [2, 3]) {
      await tester.tap(find.byTooltip('下一周'));
      await tester.pumpAndSettle();
      expectOneWeeklyScan(week);
    }
    await tester.tap(find.text('本周'));
    await tester.pumpAndSettle();
    expectOneWeeklyScan(1);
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
    for (final mode in [
      'blur-off',
      'glass-off',
      'app-contrast',
      'system-contrast',
    ]) {
      testWidgets(
        'schedule mode switch uses opaque fallback dark=$dark mode=$mode',
        (tester) async {
          final settings = AppearanceSettings(
            blur: mode != 'blur-off',
            glass: mode != 'glass-off',
            contrast: mode == 'app-contrast' ? .5 : 0,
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
}
