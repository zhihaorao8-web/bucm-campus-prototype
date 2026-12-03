import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/schedule/week_grid.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';
import 'schedule_test.dart' show MemoryRepository;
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
      await tester.tap(find.text('课程信息'));
      await tester.pumpAndSettle();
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
}
