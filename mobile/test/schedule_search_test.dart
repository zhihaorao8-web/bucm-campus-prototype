import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/classroom/classroom_course_page.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';
import 'package:campus_schedule/ui/schedule/schedule_search_page.dart';
import 'package:campus_schedule/ui/schedule/week_navigation.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/shell/school_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sample_course.dart';
import 'support/memory_schedule_repository.dart';
import 'support/memory_appearance.dart';

final _searchButton = find.byKey(const ValueKey('course-search-button'));
final _searchInput = find.byKey(const ValueKey('course-search-input'));
final _searchResults = find.byKey(const ValueKey('course-search-results'));
final _searchCards = find.descendant(
  of: _searchResults,
  matching: find.byType(CourseRow),
);

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _searchApp(
  ScheduleData data, {
  bool dark = false,
  double scale = 1,
  bool reduced = true,
}) => ProviderScope(
  overrides: [
    ambientMotionEnabledProvider.overrideWithValue(false),
    repositoryProvider.overrideWithValue(MemoryRepository(data)),
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(),
    ),
    appInfoProvider.overrideWith(
      (ref) async => const AppPlatformInfo(
        version: 'test',
        build: '7',
        sdk: 36,
        systemAccent: 0xff00897b,
      ),
    ),
  ],
  child: MaterialApp(
    theme: appTheme(dark ? Brightness.dark : Brightness.light),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: reduced,
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: const AppShell(),
  ),
);

Future<void> _openTimetable(
  WidgetTester tester,
  ScheduleData data, {
  bool dark = false,
  double scale = 1,
}) async {
  await tester.pumpWidget(_searchApp(data, dark: dark, scale: scale));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('tab-1')));
  await tester.pumpAndSettle();
}

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(_searchButton);
  await tester.pumpAndSettle();
  expect(find.text('学期内找课'), findsOneWidget);
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(_searchInput, query);
  await tester.pumpAndSettle();
}

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'clear control fades, scales and restores focus (reduced=$reduced)',
      (tester) async {
        await tester.pumpWidget(
          _searchApp(ScheduleData(courses: [sample()]), reduced: reduced),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-1')));
        await tester.pumpAndSettle();
        await _openSearch(tester);
        final clear = find.byTooltip('清空课程名');
        expect(clear, findsNothing);
        await tester.enterText(_searchInput, '合成');
        await tester.pump();
        double scale() => tester
            .widget<ScaleTransition>(
              find
                  .ancestor(of: clear, matching: find.byType(ScaleTransition))
                  .first,
            )
            .scale
            .value;
        double opacity() => tester
            .widget<FadeTransition>(
              find
                  .ancestor(of: clear, matching: find.byType(FadeTransition))
                  .first,
            )
            .opacity
            .value;
        expect(scale(), reduced ? 1 : .85);
        if (!reduced) {
          await tester.pump(AppMotion.contentEnter ~/ 3);
          expect(scale(), allOf(greaterThan(.85), lessThan(1)));
          expect(opacity(), allOf(greaterThan(0), lessThan(1)));
          await tester.pump(AppMotion.contentEnter);
        }
        expect(opacity(), 1);
        await tester.tap(clear);
        await tester.pump();
        final input = tester.widget<TextField>(_searchInput);
        expect(input.controller!.text, isEmpty);
        expect(input.focusNode!.hasFocus, isTrue);
        if (!reduced) {
          await tester.pump(AppMotion.contentExit ~/ 2);
          expect(opacity(), allOf(greaterThan(0), lessThan(1)));
          expect(clear.hitTestable(), findsNothing);
          await tester.pump(AppMotion.contentExit);
        }
        await tester.pump();
        expect(clear, findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('search uses the same daily course cards and opens that date', (
    tester,
  ) async {
    _setViewport(tester, const Size(390, 844));
    final courses = [
      sample(
        id: 'split',
        name: '示例人体结构',
        teacher: '示例教师甲',
        place: '示例教室 101',
        day: DateTime.saturday,
        weeks: '1',
        segments: const [
          TeachingSegment('08:30', '09:15'),
          TeachingSegment('10:30', '11:15'),
        ],
      ),
      sample(
        id: 'same-name',
        name: '示例人体结构',
        teacher: '示例教师乙',
        place: '示例教室 202',
        day: DateTime.saturday,
        weeks: '1',
        segments: const [TeachingSegment('13:30', '15:00')],
      ),
      sample(
        id: 'overlap',
        name: '示例讨论课',
        day: DateTime.saturday,
        weeks: '1',
        segments: const [TeachingSegment('09:00', '09:45')],
      ),
    ];
    await _openTimetable(tester, ScheduleData(courses: courses));
    await tester.tap(
      find.descendant(
        of: find.byType(ScheduleModeSwitch),
        matching: find.text('日'),
      ),
    );
    await tester.pumpAndSettle();
    final saturday = find.text('周六');
    await Scrollable.of(
      tester.element(saturday),
      axis: Axis.horizontal,
    ).position.ensureVisible(tester.renderObject(saturday), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(saturday);
    await tester.pumpAndSettle();

    final dayCards = tester
        .widgetList<CourseRow>(find.byType(CourseRow))
        .where((card) => card.event.course.name == '示例人体结构')
        .toList();
    expect(dayCards, hasLength(3));
    expect(dayCards.map((card) => card.conflict), [true, false, false]);
    (String, String, String, String, DateTime, bool) cardDetails(
      CourseRow card,
    ) {
      final event = card.event;
      return (
        event.course.id,
        event.course.place,
        event.segment.start,
        event.segment.end,
        event.date,
        card.conflict,
      );
    }

    await _openSearch(tester);
    await _search(tester, '结构');
    final searchCards = tester.widgetList<CourseRow>(_searchCards).toList();
    expect(searchCards.map(cardDetails), dayCards.map(cardDetails));
    expect(find.text('示例教师甲'), findsNWidgets(2));
    expect(find.text('示例教师乙'), findsOneWidget);

    final lastCard = find.byWidget(searchCards.last);
    await tester.ensureVisible(lastCard);
    await tester.pumpAndSettle();
    await tester.tap(lastCard);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final detailsFinder = find.byType(ClassroomCoursePage);
    final details = tester.widget<ClassroomCoursePage>(detailsFinder);
    expect(details.course, same(searchCards.last.event.course));
    expect(details.transitionTag, isNull, reason: 'Reduced motion skips Hero');
    expect(details.course.id, 'same-name');
    expect(details.course.teacher, '示例教师乙');
    expect(details.date, DateTime(2026, 9, 12));
    expect(find.text('13:30–15:00'), findsOneWidget);
    expect(find.text('示例教室 202'), findsOneWidget);
    expect(find.text('周次与课程详情'), findsOneWidget);
    Navigator.of(tester.element(detailsFinder)).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_searchInput).controller?.text, '结构');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'search filters names only within the semester selected on Today',
    (tester) async {
      final courses = [
        sample(id: 'current', name: '示例结构课', weeks: '1'),
        sample(
          id: 'older',
          name: '示例结构课',
          teacher: '专用教师关键词',
          place: '专用教室关键词',
          term: '2025-2026-1',
          termStart: '2025-09-08',
          weeks: '1',
        ),
      ];
      await tester.pumpWidget(_searchApp(ScheduleData(courses: courses)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('today-select-term')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2025-2026-1 学期').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButton<String>), findsNothing);
      await _openSearch(tester);
      expect(find.text('2025-2026-1 学期'), findsOneWidget);

      for (final query in ['专用教师关键词', '专用教室关键词']) {
        await _search(tester, query);
        expect(find.text('未找到匹配的课程'), findsOneWidget);
        expect(_searchCards, findsNothing);
      }
      await _search(tester, '结构');
      expect(tester.widget<CourseRow>(_searchCards).event.course.id, 'older');
      await tester.tap(find.byTooltip('清空课程名'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_searchInput).controller?.text, isEmpty);
      expect(_searchCards, findsNothing);
      expect(find.text('未找到匹配的课程'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_searchInput, findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);
      await _openSearch(tester);
      expect(find.text('2025-2026-1 学期'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('search shows the import entry when there is no local schedule', (
    tester,
  ) async {
    await _openTimetable(tester, const ScheduleData());
    await _openSearch(tester);
    expect(find.text('尚未导入课表'), findsOneWidget);
    expect(find.text('从学校导入课表'), findsOneWidget);
    expect(_searchInput, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'search refreshes immediately after lesson end and data changes',
    (tester) async {
      _setViewport(tester, const Size(390, 844));
      var now = DateTime(2026, 9, 7, 8);
      final first = sample(id: 'a', name: '示例课', day: 1, weeks: '1');
      final second = sample(id: 'b', name: '示例课', day: 2, weeks: '1');
      final replacement = sample(id: 'c', name: '替换示例课', day: 1, weeks: '1');
      final container = ProviderContainer.test(
        overrides: [
          schoolTimeSourceProvider.overrideWithValue(() => now),
          ambientMotionEnabledProvider.overrideWithValue(false),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
        ],
      );
      Widget surface(ScheduleData data, {String? semester}) =>
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              builder: (context, child) => MiuixThemeBridge(child: child!),
              home: ScheduleSearchPage(
                semester: semester,
                demoData: data,
                onImport: () {},
              ),
            ),
          );
      Iterable<String> cardIds() => tester
          .widgetList<CourseRow>(_searchCards)
          .map((card) => card.event.course.id);
      final data = ScheduleData(courses: [first, second], isDemo: true);
      await tester.pumpWidget(surface(data));
      await tester.enterText(_searchInput, '示例');
      await tester.pump();
      expect(cardIds(), ['a', 'b']);

      now = DateTime(2026, 9, 7, 23);
      await tester.pumpWidget(surface(data));
      expect(cardIds(), ['b', 'a']);

      final updated = ScheduleData(courses: [replacement], isDemo: true);
      await tester.pumpWidget(surface(updated));
      expect(cardIds(), ['c']);
      await tester.pumpWidget(surface(updated, semester: '2025-2026-1'));
      expect(_searchCards, findsNothing);
      expect(find.text('尚未导入课表'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('large dark layout scrolls results above the keyboard at 320dp', (
    tester,
  ) async {
    _setViewport(tester, const Size(320, 720));
    final course = sample(name: '示例人体结构实验', weeks: '1-12');
    await _openTimetable(
      tester,
      ScheduleData(courses: [course]),
      dark: true,
      scale: 2,
    );
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(find.byType(ScheduleModeSwitch), findsOneWidget);
    await _openSearch(tester);
    await _search(tester, '结构');
    tester.view.viewInsets = const FakeViewPadding(bottom: 244);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.getRect(_searchResults).bottom, lessThanOrEqualTo(476));
    expect(_searchCards, findsWidgets);
    final courseName = find.descendant(
      of: _searchCards.first,
      matching: find.text(course.name),
    );
    expect(
      tester.renderObject<RenderParagraph>(courseName).didExceedMaxLines,
      isFalse,
    );
    final position = Scrollable.of(
      tester.element(_searchCards.first),
      axis: Axis.vertical,
    ).position;
    final before = position.pixels;
    await tester.drag(_searchResults, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(before));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
