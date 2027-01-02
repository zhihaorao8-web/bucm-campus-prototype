import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/ui/schedule/weekday_tabs.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';
import 'support/memory_schedule_repository.dart';
import 'ui_test.dart' show app;
import 'week_grid_test.dart' show weeklyPreviewData;

void main() {
  for (final reduced in [false, true]) {
    testWidgets('01 date strip spans a month boundary, reduced=$reduced', (
      tester,
    ) async {
      var day = 3;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: MiuixThemeBridge(
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 364,
                      child: StatefulBuilder(
                        builder: (context, setState) => WeekdayTabs(
                          monday: DateTime(2026, 11, 30),
                          day: day,
                          courseDays: const {1, 3},
                          onSelected: (value) => setState(() => day = value),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final selected = find.byKey(const ValueKey('weekday-selection'));
      expect(tester.getSize(find.byType(WeekdayTabs)), const Size(364, 80));
      expect(tester.getSize(selected), const Size(44, 68));
      expect(find.text('30'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('weekday-dot-3'))),
        const Size.square(4),
      );
      expect(find.byKey(const ValueKey('weekday-dot-7')), findsNothing);
      final sunday = find.byKey(const ValueKey('weekday-7'));
      expect(tester.widget<Semantics>(sunday).properties.label, '周日，12月6日，无课');
      final start = tester.getCenter(selected).dx;
      final end = tester.getCenter(sunday).dx;
      expect(end - start, 200);
      await tester.tap(sunday);
      await tester.pump();
      expect(day, 7);
      await tester.pump(const Duration(milliseconds: 60));
      final position = tester.getCenter(selected).dx;
      expect(
        position,
        reduced ? equals(end) : allOf(greaterThan(start), lessThan(end)),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(selected).dx, end);
      expect(tester.widget<Semantics>(sunday).properties.selected, isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final mode in ['blur-off', 'glass-off', 'system-contrast']) {
    testWidgets('date controls retain an opaque fallback: $mode', (
      tester,
    ) async {
      final settings = AppearanceSettings(
        blur: mode != 'blur-off',
        glass: mode != 'glass-off',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [currentAppearanceProvider.overrideWithValue(settings)],
          child: MaterialApp(
            theme: appTheme(Brightness.dark),
            home: MediaQuery(
              data: MediaQueryData(highContrast: mode == 'system-contrast'),
              child: MiuixThemeBridge(
                child: Scaffold(
                  body: WeekdayTabs(
                    monday: DateTime(2026, 10, 12),
                    day: 1,
                    courseDays: const {1},
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final filter = tester.widget<BackdropFilter>(
        find.byKey(const ValueKey('weekday-acrylic-blur')),
      );
      expect(filter.enabled, isFalse);
      final decoration = (filter.child! as DecoratedBox).decoration;
      final (color, gradient) = switch (decoration) {
        BoxDecoration(:final color, :final gradient) => (color, gradient),
        ShapeDecoration(:final color, :final gradient) => (color, gradient),
        _ => (null, null),
      };
      expect(color!.a, 1);
      expect(gradient, isNull);
      expect(find.text('周一'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'weekday glyphs paint fully and all days switch: dark=$dark scale=$scale',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            app(
              MemoryRepository(weeklyPreviewData(schoolNow())),
              dark: dark,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('tab-1')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('日'));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<BackdropFilter>(
                  find.byKey(const ValueKey('weekday-acrylic-blur')),
                )
                .enabled,
            isTrue,
          );
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('weekday-tabs')),
              matching: find.byType(ColoredBox),
            ),
            findsNothing,
            reason:
                'The tab row must not cover its own backdrop blur with an opaque fill',
          );
          for (var d = 1; d <= 7; d++) {
            final label = find.text('周${weekdays[d - 1]}');
            expect(label, findsOneWidget);
            final text = tester.renderObject<RenderParagraph>(label);
            expect(
              text.didExceedMaxLines,
              isFalse,
              reason: 'weekday $d must be painted, not just in the widget tree',
            );
            await Scrollable.of(
              tester.element(label),
              axis: Axis.horizontal,
            ).position.ensureVisible(tester.renderObject(label), alignment: .5);
            await tester.pumpAndSettle();
            await tester.tap(label);
            await tester.pumpAndSettle();
            final selected = find.byKey(ValueKey('weekday-$d'));
            expect(
              tester.widget<Semantics>(selected).properties.label,
              endsWith('，有课'),
            );
            expect(tester.getSize(selected).width, greaterThanOrEqualTo(48));
            expect(
              tester.widget<Semantics>(selected).properties.selected,
              isTrue,
            );
            expect(tester.getSize(selected).height, greaterThanOrEqualTo(48));
            expect(
              tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
              isFalse,
            );
            final visibleCourses = tester.widgetList<CourseRow>(
              find.byType(CourseRow),
            );
            expect(visibleCourses, isNotEmpty);
            expect(
              visibleCourses.every((row) => row.event.course.day == d),
              isTrue,
            );
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets('weekday capsule spring redirects mid-flight without snapping', (
    tester,
  ) async {
    final selections = <int>[];
    await tester.pumpWidget(_tabsHarness(selections: selections));
    await tester.pumpAndSettle();
    final capsule = find.byKey(const ValueKey('weekday-selection'));
    final day1 = tester.getCenter(find.byKey(const ValueKey('weekday-1'))).dx;
    final day3 = tester.getCenter(find.byKey(const ValueKey('weekday-3'))).dx;
    final day7 = tester.getCenter(find.byKey(const ValueKey('weekday-7'))).dx;
    expect(tester.getCenter(capsule).dx, closeTo(day3, 0.1));
    expect(day1, lessThan(day3));
    expect(day3, lessThan(day7));

    await tester.tap(find.byKey(const ValueKey('weekday-7')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.getCenter(capsule).dx;
    expect(mid, greaterThan(day3));
    expect(mid, lessThan(day7));

    // Tapping the opposite end keeps position and velocity instead of
    // snapping to the old target or restarting from rest.
    await tester.tap(find.byKey(const ValueKey('weekday-1')));
    await tester.pump();
    final retargeted = tester.getCenter(capsule).dx;
    expect(retargeted, closeTo(mid, 0.01));
    expect(retargeted, lessThan(day7));
    await tester.pump(const Duration(milliseconds: 16));
    final inherited = tester.getCenter(capsule).dx;
    expect(inherited, greaterThan(retargeted));
    await tester.pumpAndSettle();
    expect(tester.getCenter(capsule).dx, closeTo(day1, 0.1));
    expect(selections, [7, 1]);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('weekday strip jumps instantly and idles with zero tickers when reduced', (
    tester,
  ) async {
    final selections = <int>[];
    await tester.pumpWidget(
      _tabsHarness(reduced: true, selections: selections),
    );
    await tester.pumpAndSettle();
    final capsule = find.byKey(const ValueKey('weekday-selection'));
    final start = tester.getCenter(capsule).dx;
    final day7 = tester.getCenter(find.byKey(const ValueKey('weekday-7'))).dx;
    expect(tester.binding.transientCallbackCount, 0);

    await tester.tap(find.byKey(const ValueKey('weekday-7')));
    await tester.pump();
    expect(tester.getCenter(capsule).dx, closeTo(day7, 0.1));
    expect(tester.getCenter(capsule).dx, isNot(closeTo(start, 0.5)));
    await tester.pumpAndSettle();
    expect(tester.getCenter(capsule).dx, closeTo(day7, 0.1));
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('weekday capsule follows right-to-left directionality', (
    tester,
  ) async {
    final selections = <int>[];
    await tester.pumpWidget(
      _tabsHarness(direction: TextDirection.rtl, selections: selections),
    );
    await tester.pumpAndSettle();
    final capsule = find.byKey(const ValueKey('weekday-selection'));
    final day1 = tester.getCenter(find.byKey(const ValueKey('weekday-1'))).dx;
    final day3 = tester.getCenter(find.byKey(const ValueKey('weekday-3'))).dx;
    final day7 = tester.getCenter(find.byKey(const ValueKey('weekday-7'))).dx;
    expect(day1, greaterThan(day7));
    expect(tester.getCenter(capsule).dx, closeTo(day3, 0.1));

    await tester.tap(find.byKey(const ValueKey('weekday-7')));
    await tester.pumpAndSettle();
    expect(tester.getCenter(capsule).dx, closeTo(day7, 0.1));
    await tester.tap(find.byKey(const ValueKey('weekday-1')));
    await tester.pumpAndSettle();
    expect(tester.getCenter(capsule).dx, closeTo(day1, 0.1));
    expect(selections, [7, 1]);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('weekday colors and dots interpolate during selection', (
    tester,
  ) async {
    final selections = <int>[];
    await tester.pumpWidget(
      _tabsHarness(initialDay: 3, selections: selections),
    );
    await tester.pumpAndSettle();
    final colors = Theme.of(
      tester.element(find.byType(WeekdayTabs)),
    ).colorScheme;
    final initialWeekday = _weekdayColor(tester, '周一');
    final initialNumber = _weekdayColor(tester, '30');
    final initialDot = _dotColor(tester, 1);
    expect(initialWeekday, colors.onSurfaceVariant);
    expect(initialNumber, colors.onSurface);
    expect(initialDot, colors.onSurfaceVariant);

    await tester.tap(find.byKey(const ValueKey('weekday-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final midWeekday = _weekdayColor(tester, '周一');
    final midNumber = _weekdayColor(tester, '30');
    final midDot = _dotColor(tester, 1);
    expect(midWeekday, isNot(initialWeekday));
    expect(midWeekday, isNot(colors.onPrimary));
    expect(midNumber, isNot(initialNumber));
    expect(midNumber, isNot(colors.onPrimary));
    expect(midDot, isNot(initialDot));
    expect(midDot, isNot(colors.onPrimary));

    await tester.pumpAndSettle();
    expect(_weekdayColor(tester, '周一'), colors.onPrimary);
    expect(_weekdayColor(tester, '30'), colors.onPrimary);
    expect(_dotColor(tester, 1), colors.onPrimary);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('weekday tap emits selection haptic only for a new day', (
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

    final selected = <int>[];
    await tester.pumpWidget(_tabsHarness(selections: selected));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('weekday-3')));
    await tester.pumpAndSettle();
    expect(selected, [3]);
    expect(selections(), 0);

    await tester.tap(find.byKey(const ValueKey('weekday-5')));
    await tester.pumpAndSettle();
    expect(selected, [3, 5]);
    expect(selections(), 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

Widget _tabsHarness({
  int initialDay = 3,
  bool reduced = false,
  TextDirection direction = TextDirection.ltr,
  List<int>? selections,
}) {
  var day = initialDay;
  return ProviderScope(
    overrides: [
      currentAppearanceProvider.overrideWithValue(const AppearanceSettings()),
    ],
    child: MaterialApp(
      theme: appTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Directionality(
          textDirection: direction,
          child: MiuixThemeBridge(
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 364,
                  child: StatefulBuilder(
                    builder: (context, setState) => WeekdayTabs(
                      monday: DateTime(2026, 11, 30),
                      day: day,
                      courseDays: const {1, 3},
                      onSelected: (value) {
                        selections?.add(value);
                        setState(() => day = value);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Color _weekdayColor(WidgetTester tester, String label) => tester
    .renderObject<RenderParagraph>(find.text(label))
    .text
    .style!
    .color!;

Color _dotColor(WidgetTester tester, int day) {
  final box = tester.widget<DecoratedBox>(
    find
        .descendant(
          of: find.byKey(ValueKey('weekday-dot-$day')),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return (box.decoration as BoxDecoration).color!;
}
