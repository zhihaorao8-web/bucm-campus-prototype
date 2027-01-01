import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  for (final mode in [
    'blur-off',
    'glass-off',
    'app-contrast',
    'system-contrast',
  ]) {
    testWidgets('date controls retain an opaque fallback: $mode', (
      tester,
    ) async {
      final settings = AppearanceSettings(
        blur: mode != 'blur-off',
        glass: mode != 'glass-off',
        contrast: mode == 'app-contrast' ? 1 : 0,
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
}
