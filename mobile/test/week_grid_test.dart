import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/recording_badge_provider.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/schedule/week_grid.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';

import 'support/memory_schedule_repository.dart';
import 'ui_test.dart' show app;
import 'support/memory_appearance.dart';

// Entirely invented data, unrelated to the user's reference screenshot.
ScheduleData weeklyPreviewData(DateTime now) {
  final monday = calendarAdd(dateOnly(now), 1 - now.weekday - 9 * 7);
  Course course(
    String id,
    int day,
    String name,
    List<TeachingSegment> segments,
  ) => Course(
    id: id,
    name: name,
    teacher: '合成教师',
    place: '示例楼201',
    day: day,
    weeks: '1-16',
    periods: [1, 2],
    segments: segments,
    semester: '2026-2027-1',
    termStart: monday,
    dataSource: 'synthetic',
  );
  return ScheduleData(
    courses: [
      for (var d = 1; d <= 7; d++) ...[
        course('morning-$d', d, '合成基础课$d', [
          const TeachingSegment('08:30', '10:00'),
        ]),
        course('evening-$d', d, '合成晚课$d', [
          const TeachingSegment('18:00', '20:25'),
        ]),
      ],
      course('split', 2, '合成分段实验', [
        const TeachingSegment('13:30', '15:00'),
        const TeachingSegment('15:30', '16:15'),
      ]),
      course('conflict', 4, '合成冲突讨论', [
        const TeachingSegment('08:30', '10:00'),
      ]),
    ],
  );
}

// Six courses per day for seven days, with the second Monday slot overlapping
// the first to exercise the conflict stack at a 42-cell scale.
ScheduleData fortyTwoCourses(DateTime now) {
  final monday = calendarAdd(dateOnly(now), 1 - now.weekday - 9 * 7);
  Course course(String id, int day, String name, String start, String end) =>
      Course(
        id: id,
        name: name,
        teacher: '合成教师',
        place: '示例楼201',
        day: day,
        weeks: '1-16',
        periods: [1, 2],
        segments: [TeachingSegment(start, end)],
        semester: '2026-2027-1',
        termStart: monday,
        dataSource: 'synthetic',
      );
  const times = <(String, String)>[
    ('08:30', '10:00'),
    ('10:30', '12:00'),
    ('13:30', '15:00'),
    ('15:30', '16:15'),
    ('18:00', '20:25'),
    ('20:30', '21:30'),
  ];
  final courses = <Course>[];
  for (var d = 1; d <= 7; d++) {
    for (var i = 0; i < 6; i++) {
      final (start, end) = (d == 1 && i == 1) ? times.first : times[i];
      courses.add(course('c$d-$i', d, '合成课$d-$i', start, end));
    }
  }
  return ScheduleData(courses: courses);
}

class _TestRecordingBadges extends RecordingBadgeController {
  @override
  Set<String> build() => const {};

  void update(Set<String> keys) => state = keys;
}

class _TrackedCourses extends ListBase<Course> {
  _TrackedCourses(this._courses);

  final List<Course> _courses;
  int reads = 0;

  @override
  int get length => _courses.length;

  @override
  Course operator [](int index) {
    reads++;
    return _courses[index];
  }

  @override
  set length(int value) => throw UnsupportedError('Course snapshot');

  @override
  void operator []=(int index, Course value) =>
      throw UnsupportedError('Course snapshot');
}

void main() {
  testWidgets('切换单双位周次、跨月和回到本周时日期单行，周日控件和网格不跳动', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 11, 9);
    for (final (width, scale) in [(420.0, 1.0), (360.0, 1.0), (320.0, 2.0)]) {
      tester.view.physicalSize = Size(width, 880);
      await tester.pumpWidget(
        KeyedSubtree(
          key: ValueKey(width),
          child: app(
            MemoryRepository(weeklyPreviewData(now)),
            now: now,
            scale: scale,
            dark: scale > 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();

      final mode = find.byKey(const ValueKey('schedule-mode-indicator'));
      final initialMode = tester.getRect(mode);
      final gridTop = tester.getTopLeft(find.byType(WeekGrid)).dy;
      Future<void> check(Finder action, String range) async {
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(mode), initialMode, reason: '$width / $range');
        expect(
          tester.getTopLeft(find.byType(WeekGrid)).dy,
          closeTo(gridTop, .1),
        );
        final dates = find.text(range);
        expect(tester.widget<Text>(dates).maxLines, 1);
        expect(
          tester.renderObject<RenderParagraph>(dates).didExceedMaxLines,
          isFalse,
        );
      }

      await check(find.byTooltip('上一周'), '11/2–11/8');
      await check(find.byTooltip('上一周'), '10/26–11/1');
      await check(find.text('本周'), '11/9–11/15');
      await check(find.byTooltip('下一周'), '11/16–11/22');
    }
  });

  testWidgets('周视图的日期、今日列与正在上课的卡片对齐，换周移除高亮', (tester) async {
    // Leave room for the test font's full-width digits in the date range.
    tester.view.physicalSize = const Size(480, 880);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2026, 10, 14, 9);
    await tester.pumpWidget(
      app(MemoryRepository(weeklyPreviewData(now)), now: now),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await tester.pumpAndSettle();

    Finder keyed(String key) => find.byKey(ValueKey(key));
    double outline(String id) {
      final card = tester.widget<DecoratedBox>(keyed('week-primary-$id'));
      return (card.decoration as BoxDecoration).border!.top.width;
    }

    final column = keyed('week-today-column');
    final date = keyed('week-today-date');
    final center = tester.getCenter(column).dx;
    expect(tester.getCenter(date).dx, closeTo(center, .5));
    expect(
      tester.getCenter(keyed('week-primary-morning-3')).dx,
      closeTo(center, .5),
    );
    expect(
      tester.getCenter(keyed('week-navigation')).dy,
      closeTo(tester.getCenter(keyed('schedule-mode-indicator')).dy, 1),
    );
    final normal = outline('evening-3');
    expect(outline('morning-3'), greaterThan(normal));

    await tester.tap(find.byTooltip('下一周'));
    await tester.pumpAndSettle();
    expect(column, findsNothing);
    expect(date, findsNothing);
    expect(outline('morning-3'), normal);
  });

  testWidgets(
    'week grid reuses layout across rebuilds and invalidates inputs',
    (tester) async {
      final monday = DateTime(2026, 11, 9);
      final data = weeklyPreviewData(monday);
      final courses = _TrackedCourses(data.courses);
      final container = ProviderContainer.test(
        overrides: [
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
        ],
      );
      await container.read(appearanceProvider.future);
      Widget surface(List<Course> courses, DateTime week, DateTime today) =>
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: (context, child) => MiuixThemeBridge(child: child!),
              home: Scaffold(
                body: WeekGrid(courses: courses, monday: week, today: today),
              ),
            ),
          );
      final board = find.byKey(const ValueKey('week-overview'));
      final weekendLesson = find.byKey(
        const ValueKey('week-primary-morning-6'),
      );
      await tester.pumpWidget(surface(courses, monday, monday));
      expect(courses.reads, greaterThan(0));
      final boundary = tester
          .element(board)
          .findAncestorWidgetOfExactType<RepaintBoundary>();
      expect(boundary?.child, same(tester.widget(board)));
      expect(weekendLesson, findsNothing);

      final initialReads = courses.reads;
      await tester.pumpWidget(surface(courses, monday, calendarAdd(monday, 1)));
      expect(courses.reads, initialReads);
      final highlighted = find.byKey(const ValueKey('week-today-date'));
      expect(highlighted, findsOneWidget);

      final nextWeek = calendarAdd(monday, 7);
      await tester.pumpWidget(surface(courses, nextWeek, nextWeek));
      expect(courses.reads, greaterThan(initialReads));

      final weekdayReads = courses.reads;
      await container
          .read(appearanceProvider.notifier)
          .change((settings) => settings.copyWith(showWeekend: true));
      await tester.pumpAndSettle();
      expect(courses.reads, greaterThan(weekdayReads));
      expect(weekendLesson, findsOneWidget);

      await tester.pumpWidget(
        surface(List.unmodifiable(data.courses.take(2)), nextWeek, nextWeek),
      );
      expect(weekendLesson, findsNothing);
      expect(
        find.byKey(const ValueKey('week-primary-morning-1')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'adjacent same-name cards have different ${dark ? 'dark' : 'light'} colors',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final data = weeklyPreviewData(schoolNow());
        final sameNames = ScheduleData(
          courses: [
            for (final c in data.courses)
              Course.fromJson({...c.toJson(), 'name': '同名合成课程'}),
          ],
        );
        await tester.pumpWidget(app(MemoryRepository(sameNames), dark: dark));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-1')));
        await tester.pumpAndSettle();
        Color? color(String id, String start) =>
            (tester
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: find.byKey(
                                  ValueKey('week-event-$id-$start'),
                                ),
                                matching: find.byKey(
                                  const ValueKey('week-color-rail'),
                                ),
                              )
                              .first,
                        )
                        .decoration
                    as BoxDecoration)
                .color;
        final morning = [
          for (var d in [1, 2, 3, 5]) color('morning-$d', '08:30'),
        ];
        for (var d = 0; d < 2; d++) {
          expect(morning[d], isNot(morning[d + 1]));
        }
        final stack = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.key.toString().contains('week-stack-'),
        );
        final stackColor =
            (tester
                        .widget<DecoratedBox>(
                          find.descendant(
                            of: stack,
                            matching: find.byKey(
                              const ValueKey('week-color-rail'),
                            ),
                          ),
                        )
                        .decoration
                    as BoxDecoration)
                .color;
        expect(morning[2], isNot(stackColor));
        expect(stackColor, isNot(morning[3]));
        expect(morning[1], isNot(color('split', '13:30')));
        expect(color('split', '13:30'), isNot(color('split', '15:30')));
        expect(color('split', '15:30'), isNot(color('evening-2', '18:00')));
        await tester.tap(find.byKey(const ValueKey('week-day-1')));
        await tester.pumpAndSettle();
        final rows = find.byType(CourseRow);
        expect(rows.evaluate().length, greaterThanOrEqualTo(2));
        final rowColors = [
          for (var i = 0; i < rows.evaluate().length; i++)
            (tester
                        .widget<Container>(
                          find
                              .descendant(
                                of: rows.at(i),
                                matching: find.byKey(
                                  const ValueKey('course-color-rail'),
                                ),
                              )
                              .first,
                        )
                        .decoration!
                    as BoxDecoration)
                .color,
        ];
        for (var i = 1; i < rowColors.length; i++) {
          expect(rowColors[i], isNot(rowColors[i - 1]));
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  for (final size in [const Size(390, 844), const Size(360, 800)]) {
    testWidgets(
      'working week including Friday evening fits $size without scrolling',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(MemoryRepository(weeklyPreviewData(schoolNow()))),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-1')));
        await tester.pumpAndSettle();
        final grid = tester.getRect(
          find.byKey(const ValueKey('week-overview')),
        );
        final dock = tester.getRect(find.byKey(const ValueKey('dock-blur')));
        expect(grid.left, greaterThanOrEqualTo(0));
        expect(grid.right, lessThanOrEqualTo(size.width));
        expect(grid.bottom, lessThanOrEqualTo(dock.top));
        for (var d = 1; d <= 5; d++) {
          final card = tester.getRect(
            find.byKey(ValueKey('week-event-evening-$d-18:00')),
          );
          expect(card.right, lessThanOrEqualTo(size.width));
          expect(card.bottom, lessThan(dock.top));
          expect(
            find.byKey(ValueKey('week-event-evening-$d-18:00')).hitTestable(),
            findsOneWidget,
          );
        }
        expect(find.byKey(const ValueKey('week-day-5')), findsNothing);
        expect(find.byKey(const ValueKey('week-day-6')), findsNothing);
        expect(
          find.byKey(const ValueKey('week-event-evening-7-18:00')),
          findsNothing,
        );
        final view = tester.widget<CustomScrollView>(
          find.byKey(const PageStorageKey('timetable-page')),
        );
        expect(view.controller!.position.maxScrollExtent, closeTo(0, .1));
        expect(
          find.descendant(
            of: find.byType(WeekGrid),
            matching: find.byType(Scrollable),
          ),
          findsNothing,
        );
        expect(find.text('午休'), findsOneWidget);
        expect(find.text('晚休'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'conflicts stack at full column width; drawer exposes all and can change priority',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(MemoryRepository(weeklyPreviewData(schoolNow()))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      final stack = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.key.toString().contains('week-stack-'),
      );
      final ordinary = tester.getRect(
        find.byKey(const ValueKey('week-event-morning-5-08:30')),
      );
      expect(tester.getRect(stack).width, closeTo(ordinary.width, .1));
      expect(find.text('+1 冲突'), findsOneWidget);
      await tester.tap(stack);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('conflict-details-conflict')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('conflict-details-morning-4')),
        findsOneWidget,
      );
      expect(find.textContaining('仅在本次周表中生效'), findsNothing);
      await tester.tap(find.bySemanticsLabel('优先显示规则'));
      await tester.pumpAndSettle();
      expect(find.textContaining('仅在本次周表中生效'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('prefer-course-morning-4')),
      );
      await tester.tap(find.byKey(const ValueKey('prefer-course-morning-4')));
      await tester.pumpAndSettle();
      expect(find.text('重叠课程'), findsNothing);
      expect(
        find.descendant(
          of: stack,
          matching: find.byKey(const ValueKey('week-primary-morning-4')),
        ),
        findsOneWidget,
      );
      final full = tester.getRect(
        find.byKey(const ValueKey('week-event-split-13:30')),
      );
      final half = tester.getRect(
        find.byKey(const ValueKey('week-event-split-15:30')),
      );
      expect((half.height + 4) / (full.height + 4), closeTo(.5, .001));
      await tester.tap(
        find.byKey(const ValueKey('week-event-evening-5-18:00')),
      );
      await tester.pumpAndSettle();
      expect(find.text('合成晚课5'), findsWidgets);
      expect(find.text('合成教师'), findsWidgets);
      expect(find.text('周次与课程详情'), findsOneWidget);
      expect(find.text('18:00–20:25'), findsOneWidget);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('week-day-4')));
      await tester.pumpAndSettle();
      expect(find.byType(WeekGrid), findsNothing);
      expect(find.text('合成晚课5'), findsOneWidget);
      await tester.ensureVisible(find.text('周日'));
      await tester.tap(find.text('周日'));
      await tester.pumpAndSettle();
      expect(find.text('合成晚课7'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'small dark phone with large text keeps all five columns and evening reachable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(schoolNow())),
          dark: true,
          scale: 1.5,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      final last = find.byKey(const ValueKey('week-event-evening-5-18:00'));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      expect(tester.getRect(last).right, lessThanOrEqualTo(320));
      expect(
        tester.getRect(last).bottom,
        lessThan(tester.getRect(find.byKey(const ValueKey('dock-blur'))).top),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    '42-course grid drops per-cell CourseSurface and clip Material and keeps navigation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(
          MemoryRepository(fortyTwoCourses(schoolNow())),
          appearanceRepository: MemoryAppearanceRepository(
            const AppearanceSettings(showWeekend: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();

      // The whole board shares one lightweight surface, even with all seven days.
      final board = find.descendant(
        of: find.byType(WeekGrid),
        matching: find.byType(CourseSurface),
      );
      expect(board, findsOneWidget);
      final surface = tester.widget<CourseSurface>(board);
      expect(surface.dense, isTrue);
      expect(surface.continuous, isTrue);
      expect(surface.radius, AppRadius.card);
      expect(surface.color, isNull);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: board,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      expect(decoration.shadows, isNull);
      expect(
        find.descendant(
          of: find.byType(WeekGrid),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(WeekGrid),
          matching: find.byType(MiuixPressable),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(WeekGrid),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material &&
                (widget.key?.toString().contains('week-primary-') ?? false),
          ),
        ),
        findsNothing,
      );

      // The primary card key survives as a plain DecoratedBox.
      final primary = find.byKey(const ValueKey('week-primary-c1-0'));
      expect(primary, findsOneWidget);
      final cell =
          tester.widget<DecoratedBox>(primary).decoration as BoxDecoration;
      expect(cell.borderRadius, BorderRadius.circular(10));

      // Color rails and the conflict stack still render.
      expect(
        find.descendant(
          of: find.byType(WeekGrid),
          matching: find.byKey(const ValueKey('week-color-rail')),
        ),
        findsNWidgets(41),
      );
      final stack = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.key.toString().contains('week-stack-'),
      );
      expect(stack, findsOneWidget);
      expect(find.text('+1 冲突'), findsOneWidget);

      // Conflict stack opens the sheet with both courses.
      await tester.tap(stack);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('conflict-details-c1-0')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('conflict-details-c1-1')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('关闭重叠课程'));
      await tester.pumpAndSettle();

      // Tapping a single event still opens the course details route.
      await tester.tap(find.byKey(const ValueKey('week-event-c2-0-08:30')));
      await tester.pumpAndSettle();
      expect(find.text('合成课2-0'), findsWidgets);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.byType(WeekGrid), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'week grid updates semantics from the shared recording badge index',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final monday = DateTime(2026, 11, 9);
      final data = fortyTwoCourses(monday);
      final badges = _TestRecordingBadges();
      final container = ProviderContainer.test(
        overrides: [
          recordingBadgeKeysProvider.overrideWith(() => badges),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
        ],
      );
      await container.read(appearanceProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: Scaffold(
              body: SizedBox(
                height: 600,
                child: WeekGrid(
                  courses: data.courses,
                  monday: monday,
                  today: monday,
                  showRecordingBadges: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      String? label(String key) =>
          tester.widget<Semantics>(find.byKey(ValueKey(key))).properties.label;
      const target = 'week-event-c2-0-08:30';
      final badgeLabel = contains('本地目录中有可播放录播');
      expect(label(target), isNot(badgeLabel));
      final course = data.courses.singleWhere((course) => course.id == 'c2-0');
      badges.update({ClassroomLibrary.key(course)});
      await tester.pumpAndSettle();
      expect(label(target), badgeLabel);
      expect(label('week-event-c2-1-10:30'), isNot(badgeLabel));
      badges.update({});
      await tester.pumpAndSettle();
      expect(label(target), isNot(badgeLabel));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
