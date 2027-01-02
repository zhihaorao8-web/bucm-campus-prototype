import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/common/acrylic_surface.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/schedule/today_focus.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'support/memory_appearance.dart';
import 'support/sample_course.dart';

final date = DateTime(2026, 11, 13);
Occurrence event(String start, String end, [String id = 'a']) => Occurrence(
  Course.fromJson({...sample().toJson(), 'id': id}),
  TeachingSegment(start, end),
  date,
);
Widget frame(Widget child, {bool large = false}) => ProviderScope(
  overrides: [
    appearanceRepositoryProvider.overrideWithValue(
      MemoryAppearanceRepository(),
    ),
  ],
  child: MaterialApp(
    theme: appTheme(large ? Brightness.dark : Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(large ? 1.5 : 1),
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);
void main() {
  testWidgets(
    'live halo follows visibility and accessibility without tickers',
    (tester) async {
      final lesson = event('13:30', '15:00');
      final halo = find.byKey(const ValueKey('today-live-halo'));
      final dot = find.byKey(const ValueKey('today-status-dot'));
      Future<void> mount({
        bool active = true,
        bool reduced = false,
        bool contrast = false,
        bool visible = true,
        bool ambient = true,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ambientMotionEnabledProvider.overrideWithValue(ambient),
              appearanceRepositoryProvider.overrideWithValue(
                MemoryAppearanceRepository(),
              ),
            ],
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: reduced,
                  highContrast: contrast,
                ),
                child: TickerMode(
                  enabled: visible,
                  child: MiuixThemeBridge(
                    child: Scaffold(
                      body: FocusCourseCard(
                        event: lesson,
                        // At the start of class the wave is still at zero.
                        now: active
                            ? lesson.start
                            : lesson.start.subtract(const Duration(minutes: 1)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(dot), const Size.square(8));
      }

      Future<void> expectStatic() async {
        expect(halo, findsNothing);
        expect(tester.binding.transientCallbackCount, 0);
        final frame = tester.binding.currentSystemFrameTimeStamp;
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.binding.currentSystemFrameTimeStamp, frame);
      }

      await mount();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.ancestor(of: halo, matching: find.byType(RepaintBoundary)).first,
      );
      final first = boundary.debugLayer!.firstChild;
      await tester.pump(const Duration(milliseconds: 550));
      expect(boundary.debugLayer!.firstChild, isNot(same(first)));
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      await expectStatic();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(halo, findsOneWidget);

      await mount(contrast: true);
      await expectStatic();
      await mount(reduced: true);
      await expectStatic();
      await mount(visible: false);
      await expectStatic();
      await mount(ambient: false);
      await expectStatic();
      await mount(active: false);
      await expectStatic();
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('progress and remaining time respect exact segment endpoints', () {
    final lesson = event('13:30', '15:00');
    expect(lessonProgress(lesson, DateTime(2026, 11, 13, 13)), 0);
    expect(lessonProgress(lesson, DateTime(2026, 11, 13, 14, 15)), .5);
    expect(lessonProgress(lesson, DateTime(2026, 11, 13, 15, 1)), 1);
    expect(remainingMinutes(lesson.end, DateTime(2026, 11, 13, 14, 59, 59)), 1);
    expect(remainingMinutes(lesson.end, lesson.end), 0);
    expect(lesson.activeAt(lesson.end), isFalse);
    expect(lessonGaps([event('10:30', '12:00'), event('13:30', '15:00')]), [
      (DateTime(2026, 11, 13, 12), DateTime(2026, 11, 13, 13, 30)),
    ]);
  });
  test(
    'breaks use union coverage for chained overlaps and touching lessons',
    () {
      expect(
        lessonGaps([
          event('08:30', '12:00'),
          event('09:00', '10:00'),
          event('11:00', '12:00'),
          event('12:00', '13:00'),
        ]),
        isEmpty,
      );
    },
  );
  testWidgets('a single timeline marker follows a wrapping course name', (
    tester,
  ) async {
    final lesson = Occurrence(
      sample(name: '中医基础理论与临床应用综合实践课程'),
      const TeachingSegment('13:30', '15:00'),
      date,
    );
    await tester.pumpWidget(
      frame(
        SizedBox(
          width: 288,
          child: TodayCourseTimeline(events: [lesson], now: date),
        ),
        large: true,
      ),
    );
    await tester.pumpAndSettle();
    final marker = find.byKey(
      ValueKey('timeline-${lesson.course.id}-13:30-未开始'),
    );
    expect(tester.getSize(find.byType(CourseSurface)).height, greaterThan(100));
    expect(
      tester.getCenter(marker).dy,
      closeTo(tester.getCenter(find.byType(CourseSurface)).dy, .01),
    );
    expect(tester.takeException(), isNull);
  });

  for (final large in [false, true]) {
    testWidgets(
      'focus and timeline states remain usable ${large ? 'small dark large' : 'light'}',
      (tester) async {
        tester.view.physicalSize = Size(large ? 320 : 390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final lesson = event('13:30', '15:00');
        final now = DateTime(2026, 11, 13, 14, 15);
        await tester.pumpWidget(
          frame(
            Column(
              children: [
                FocusCourseCard(event: lesson, now: now, overlaps: 2),
                TodayCourseTimeline(
                  events: [
                    event('10:30', '12:00', 'past'),
                    lesson,
                    event('18:00', '20:25', 'future'),
                  ],
                  now: now,
                  hasRecordings: (_) => false,
                ),
              ],
            ),
            large: large,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('剩 45 分钟'), findsOneWidget);
        expect(find.text('有2门课程重叠'), findsOneWidget);
        final focus = find.byType(FocusCourseCard);
        final colors = Theme.of(tester.element(focus)).colorScheme;
        final wave = tester.widget<WavyProgressIndicator>(
          find.byKey(const ValueKey('today-lesson-progress')),
        );
        expect(wave.value, .5);
        expect(wave.activeColor, AppSurface.focusAccent(colors));
        Color? textColor(Finder parent, String text) => tester
            .widget<Text>(
              find.descendant(of: parent, matching: find.text(text)),
            )
            .style
            ?.color;
        expect(textColor(focus, '13:30'), wave.activeColor);
        expect(
          textColor(focus, '今天 · 11月13日'),
          AppSurface.textAccent(colors, onContainer: true),
        );
        final cards = find.descendant(
          of: find.byType(TodayCourseTimeline),
          matching: find.byType(CourseSurface),
        );
        expect(cards, findsNWidgets(3));
        expect(
          find.descendant(
            of: find.byType(TodayCourseTimeline),
            matching: find.ancestor(
              of: cards.first,
              matching: find.byType(Opacity),
            ),
          ),
          findsNothing,
        );
        expect(textColor(cards.first, '10:30'), colors.onSurfaceVariant);
        expect(
          textColor(cards.first, lesson.course.name),
          colors.onSurfaceVariant,
        );
        expect(
          textColor(cards.first, lesson.course.place),
          colors.onSurfaceVariant,
        );
        expect(textColor(cards.first, '12:00'), colors.onSurfaceVariant);
        expect(textColor(cards.at(1), '13:30'), AppSurface.textAccent(colors));
        expect(textColor(cards.last, '18:00'), AppSurface.textAccent(colors));
        expect(textColor(cards.at(1), lesson.course.name), colors.onSurface);
        Color rail(Finder card) {
          final widget = tester.widget<Container>(
            find.descendant(
              of: card,
              matching: find.byKey(const ValueKey('course-color-rail')),
            ),
          );
          return (widget.decoration! as BoxDecoration).color!;
        }

        expect(rail(cards.first).a, lessThan(rail(cards.last).a));
        for (final (index, value) in [
          'past-10:30-已结束',
          'a-13:30-进行中',
          'future-18:00-未开始',
        ].indexed) {
          final marker = find.byKey(ValueKey('timeline-$value'));
          expect(marker, findsOneWidget);
          expect(
            tester.getCenter(marker).dy,
            closeTo(tester.getCenter(cards.at(index)).dy, .01),
            reason: value,
          );
        }
        expect(find.text('午休 · 12:00–13:30'), findsOneWidget);
        await tester.pumpWidget(
          frame(
            FocusCourseCard(event: lesson, now: DateTime(2026, 11, 13, 13)),
            large: large,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('下一节课'), findsOneWidget);
        expect(find.text('30 分钟后开始'), findsOneWidget);
        expect(find.byType(WavyProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'focus card enables restrained liquid glass optics with natural height in ListView across light/dark and 320dp 2.0x',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final lesson = event('13:30', '15:00');
      final now = DateTime(2026, 11, 13, 14, 15);
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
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
                  data: MediaQueryData(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: MiuixThemeBridge(child: child!),
                ),
                home: Scaffold(
                  body: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      FocusCourseCard(event: lesson, now: now, overlaps: 2),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final surfaceFinder = find.byType(LiquidGlassSurface);
          expect(surfaceFinder, findsOneWidget);
          final surface = tester.widget<LiquidGlassSurface>(surfaceFinder);
          expect(surface.radius, AppRadius.focus);
          expect(surface.blur, AppSurface.focusBlur);
          expect(surface.edgeDepth, AppLiquidGlass.focusEdgeDepth);
          expect(surface.refraction, AppLiquidGlass.focusRefraction);
          expect(surface.blurKey, const ValueKey('focus-acrylic-blur'));

          final acrylicSize = tester.getSize(find.byType(AcrylicSurface));
          final surfaceSize = tester.getSize(surfaceFinder);
          expect(surfaceSize.width, closeTo(288, .1));
          expect(surfaceSize.height.isFinite, isTrue);
          expect(surfaceSize.height, greaterThan(100));
          expect(surfaceSize.height, closeTo(acrylicSize.height, .1));

          final blurFinder = find.byKey(const ValueKey('focus-acrylic-blur'));
          expect(find.byType(BackdropFilter), findsOneWidget);
          expect(blurFinder, findsOneWidget);
          expect(tester.widget<BackdropFilter>(blurFinder).enabled, isTrue);

          expect(find.text(lesson.course.name), findsOneWidget);
          expect(
            find.descendant(
              of: surfaceFinder,
              matching: find.text(lesson.course.name),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: blurFinder,
              matching: find.text(lesson.course.name),
            ),
            findsNothing,
          );

          final gesture = await tester.startGesture(
            tester.getCenter(find.byKey(const ValueKey('today-focus'))),
          );
          await tester.pump();
          await gesture.cancel();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'focus card unmounts liquid glass and degrades cleanly under glass/blur/contrast overrides',
    (tester) async {
      final lesson = event('13:30', '15:00');
      final now = DateTime(2026, 11, 13, 14, 15);
      for (final mode in ['glass-off', 'blur-off', 'system-contrast']) {
        final settings = AppearanceSettings(
          glass: mode != 'glass-off',
          blur: mode != 'blur-off',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [currentAppearanceProvider.overrideWithValue(settings)],
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQueryData(
                  highContrast: mode == 'system-contrast',
                  disableAnimations: true,
                ),
                child: MiuixThemeBridge(child: child!),
              ),
              home: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [FocusCourseCard(event: lesson, now: now)],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LiquidGlassSurface), findsNothing, reason: mode);
        final blurFinder = find.byKey(const ValueKey('focus-acrylic-blur'));
        expect(find.byType(BackdropFilter), findsOneWidget, reason: mode);
        expect(blurFinder, findsOneWidget, reason: mode);
        expect(
          tester.widget<BackdropFilter>(blurFinder).enabled,
          isFalse,
          reason: mode,
        );
        expect(find.text(lesson.course.name), findsOneWidget, reason: mode);
        expect(tester.takeException(), isNull, reason: mode);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'wavy lesson progress animates smoothly in foreground and stops under reduced motion, hidden route, background, and boundary values',
    (tester) async {
      Future<void> mountWave({
        required double value,
        bool dark = false,
        bool highContrast = false,
        bool reduced = false,
        bool visible = true,
        bool ambientEnabled = true,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ambientMotionEnabledProvider.overrideWithValue(ambientEnabled),
              appearanceRepositoryProvider.overrideWithValue(
                MemoryAppearanceRepository(),
              ),
            ],
            child: MaterialApp(
              theme: appTheme(dark ? Brightness.dark : Brightness.light),
              themeAnimationDuration: Duration.zero,
              home: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: reduced,
                  highContrast: highContrast,
                ),
                child: TickerMode(
                  enabled: visible,
                  child: Scaffold(
                    body: Padding(
                      padding: const EdgeInsets.all(16),
                      child: WavyProgressIndicator(
                        key: const ValueKey('test-wavy-progress'),
                        value: value,
                        semanticsLabel: '当前授课分段进度',
                        semanticsValue: '${(value * 100).round()}%',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        if (reduced || !visible || !ambientEnabled) {
          await tester.pumpAndSettle();
        }
      }

      for (final dark in [false, true]) {
        for (final highContrast in [false, true]) {
          for (final value in [0.0, 0.5, 1.0]) {
            await mountWave(
              value: value,
              dark: dark,
              highContrast: highContrast,
              reduced: true,
            );
            expect(find.byType(WavyProgressIndicator), findsOneWidget);
            expect(tester.binding.transientCallbackCount, 0);
            expect(tester.takeException(), isNull);
          }
        }
      }

      await tester.pumpWidget(const SizedBox());
      await mountWave(value: 0.5);
      final semantics = tester.getSemantics(
        find.byKey(const ValueKey('test-wavy-progress')),
      );
      expect(semantics.label, '当前授课分段进度');
      expect(semantics.value, '50%');

      final wavePaint = find.descendant(
        of: find.byType(WavyProgressIndicator),
        matching: find.byType(CustomPaint),
      );
      final paintBoundary = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(of: wavePaint, matching: find.byType(RepaintBoundary))
            .first,
      );
      PictureLayer picture() =>
          paintBoundary.debugLayer!.firstChild! as PictureLayer;
      Future<List<int>> pixels() async => (await tester.runAsync(() async {
        final image = await paintBoundary.toImage();
        try {
          return (await image.toByteData())!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }))!;

      // A pump only renders a scheduled frame. In this fixture only the
      // wave's timer can ask for paint between these simulated vsyncs.
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final beforePixels = await pixels();
      var lastPicture = picture();
      var paints = 0;
      for (var frame = 0; frame < 120; frame++) {
        await tester.pump(const Duration(microseconds: 8333));
        final nextPicture = picture();
        if (!identical(lastPicture, nextPicture)) paints++;
        lastPicture = nextPicture;
        expect(tester.binding.transientCallbackCount, 0);
      }
      expect(paints, inInclusiveRange(29, 31));
      expect(listEquals(beforePixels, await pixels()), isFalse);

      double phase() => WavyProgressIndicator.debugPhase(
        tester.element(find.byKey(const ValueKey('test-wavy-progress'))),
      )!;
      expect(tester.binding.transientCallbackCount, 0);
      final phaseAfterOneSecond = phase();
      expect(phaseAfterOneSecond, closeTo(1000 / 2400, .005));
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        ((phase() - phaseAfterOneSecond) % 1.0 + 1.0) % 1.0,
        closeTo(240 / 2400, .01),
      );
      expect(tester.binding.transientCallbackCount, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      final pausedPhase = phase();
      lastPicture = picture();
      await tester.pump(const Duration(milliseconds: 500));
      expect(phase(), pausedPhase);
      expect(picture(), same(lastPicture));
      expect(tester.binding.transientCallbackCount, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'the resumed wave uses the steady timer, not a vsync ticker',
      );
      await tester.pump(const Duration(milliseconds: 240));
      expect(
        ((phase() - pausedPhase) % 1.0 + 1.0) % 1.0,
        closeTo(240 / 2400, .01),
      );
      expect(tester.binding.transientCallbackCount, 0);

      await mountWave(value: 0.5, visible: false);
      expect(tester.binding.transientCallbackCount, 0);

      await mountWave(value: 0.5, reduced: true);
      expect(find.byType(WavyProgressIndicator), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      await mountWave(value: 0.5, ambientEnabled: false);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
