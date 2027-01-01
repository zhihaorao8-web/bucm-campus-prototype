import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/design/app_palette.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/settings/appearance_page.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart';
import 'package:campus_schedule/ui/common/acrylic_surface.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/schedule/schedule_search_page.dart';
import 'package:campus_schedule/ui/settings/settings_scaffold.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/domain/library_seats.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'support/memory_appearance.dart';
import 'ui_test.dart' show app;
import 'support/memory_schedule_repository.dart';
import 'week_grid_test.dart' show weeklyPreviewData;

class _AtmosphereLibraryReader extends LibrarySeatReader {
  @override
  Future<List<LibraryArea>> areas() async => const [
    LibraryArea('32', '二层北区', '图书馆二层'),
    LibraryArea('33', '三层北区', '图书馆三层'),
    LibraryArea('34', '四层北区', '图书馆四层'),
    LibraryArea('35', '五层北区', '图书馆五层'),
    LibraryArea('36', '六层北区', '图书馆六层'),
    LibraryArea('37', '七层北区', '图书馆七层'),
    LibraryArea('38', '八层北区', '图书馆八层'),
  ];

  @override
  Future<List<LibrarySeat>> seats(String area, DateTime date) async => [
    for (var i = 1; i <= 12; i++)
      LibrarySeat(
        id: '$i',
        label: 'A${i.toString().padLeft(3, '0')}',
        open: true,
        viewOnly: false,
        hours: const [(510, 1320)],
        reservations: const [],
      ),
  ];

  @override
  Future<void> reset() async {}
}

void main() {
  testWidgets('steady repaint clock follows frame time and excludes pauses', (
    tester,
  ) async {
    final clock = SteadyRepaintClock();
    clock.start(onTick: tester.binding.scheduleFrame);
    await tester.pumpWidget(const SizedBox());
    expect(clock.elapsedMicros, 0);
    await tester.pump(const Duration(milliseconds: 37));
    expect(clock.elapsedMicros, 37000);
    await tester.pump(const Duration(milliseconds: 71));
    expect(clock.elapsedMicros, 108000);
    expect(tester.binding.transientCallbackCount, 0);

    clock.stop();
    await tester.pump(const Duration(milliseconds: 300));
    expect(clock.elapsedMicros, 108000);
    tester.binding.scheduleFrame();
    await tester.pump();
    clock.start(onTick: tester.binding.scheduleFrame);
    await tester.pump(const Duration(milliseconds: 53));
    expect(clock.elapsedMicros, 161000);
    clock.dispose();
  });

  testWidgets('multiple steady clocks merge onto a single 33 ms pulse', (
    tester,
  ) async {
    final clockA = SteadyRepaintClock();
    final clockB = SteadyRepaintClock();
    final aTicks = <int>[];
    final bTicks = <int>[];
    final allTicks = <int>[];

    int nowUs() => tester.binding.clock.now().microsecondsSinceEpoch;

    clockA.start(
      onTick: () {
        final t = nowUs();
        aTicks.add(t);
        allTicks.add(t);
      },
    );
    // Mount clockB 16 ms after clockA, like QuietBackdrop and
    // WavyProgressIndicator landing out of phase on the home page.
    await tester.pump(const Duration(milliseconds: 16));
    clockB.start(
      onTick: () {
        final t = nowUs();
        bTicks.add(t);
        allTicks.add(t);
      },
    );

    await tester.pump(const Duration(seconds: 1));

    expect(aTicks.length, inInclusiveRange(29, 31));
    expect(bTicks.length, inInclusiveRange(29, 31));
    // Both clocks fire in the same phase: the deduped set of every trigger
    // timestamp equals one clock's trigger count (~30), not ~60.
    expect(allTicks.toSet().length, aTicks.length);
    expect(bTicks, aTicks);

    clockA.dispose();
    clockB.dispose();
  });

  testWidgets('clocks can share a callback and stop independently', (
    tester,
  ) async {
    final clockA = SteadyRepaintClock();
    final clockB = SteadyRepaintClock();
    var ticks = 0;
    void countTick() {
      ticks++;
    }

    final VoidCallback onTick = countTick;
    clockA.start(onTick: onTick);
    clockB.start(onTick: onTick);
    await tester.pump(const Duration(milliseconds: 33));
    expect(ticks, 2);

    clockA.stop();
    await tester.pump(const Duration(milliseconds: 33));
    expect(ticks, 3);

    clockB.stop();
    await tester.pump(const Duration(milliseconds: 99));
    expect(ticks, 3);
    // The widget test binding checks that no timer is pending at test end.
  });

  testWidgets(
    're-entrant peer stop during a pulse is safe and cancels the shared timer',
    (tester) async {
      final clockA = SteadyRepaintClock();
      final clockB = SteadyRepaintClock();
      var aTicks = 0;
      var bTicks = 0;

      clockA.start(
        onTick: () {
          aTicks++;
          if (aTicks == 2) {
            // Re-entrantly stop B from inside A's callback, mid-dispatch.
            clockB.stop();
          }
        },
      );
      clockB.start(onTick: () => bTicks++);

      // Pulse at 33 ms (A=1, B=1) and 66 ms (A=2 stops B; B is skipped).
      await tester.pump(const Duration(milliseconds: 66));
      expect(aTicks, 2);
      expect(bTicks, 1);
      expect(tester.takeException(), isNull);

      // B stays stopped while A keeps ticking on the shared pulse.
      await tester.pump(const Duration(milliseconds: 33));
      expect(aTicks, 3);
      expect(bTicks, 1);

      // Stopping A empties the hub, which cancels the shared timer.
      clockA.stop();
      await tester.pump(const Duration(seconds: 1));
      expect(aTicks, 3);
      expect(bTicks, 1);

      clockB.dispose();
      clockA.dispose();
    },
  );

  testWidgets(
    'low-resolution offscreen blit upscales with FilterQuality.low, no mipmap',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(aurora: true, paperTexture: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: appTheme(Brightness.light),
            home: const QuietBackdrop(
              tab: 0,
              theme: BackdropTheme.diffusion,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();

      final surface = QuietBackdrop.debugRasterSurface(
        tester.element(find.byType(QuietBackdrop)),
      );
      expect(surface, isNotNull);
      expect(surface!.scale, closeTo(0.25, .0001));
      expect(QuietBackdrop.debugBlitFilterQuality, FilterQuality.low);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final brightness in [Brightness.dark, Brightness.light]) {
    for (final tab in [1, 2, 3]) {
      testWidgets(
        '${brightness.name} reading light fields reach the page body tab=$tab',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          Future<List<int>> pixels(Size size, bool lights) async {
            tester.view.physicalSize = size;
            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey(lights),
                overrides: [
                  currentAppearanceProvider.overrideWithValue(
                    AppearanceSettings(aurora: lights, paperTexture: false),
                  ),
                ],
                child: MaterialApp(
                  theme: appTheme(brightness),
                  themeAnimationDuration: Duration.zero,
                  home: RepaintBoundary(
                    key: boundary,
                    child: QuietBackdrop(tab: tab, child: const SizedBox()),
                  ),
                ),
              ),
            );
            await tester.pump();
            if (lights) {
              expect(
                tester.binding.transientCallbackCount,
                0,
                reason:
                    'Reading pages keep continuous 1.0x backdrop motion on the '
                    'steady 30 fps timer with zero vsync tickers when aurora '
                    'is enabled',
              );
              expect(
                QuietBackdrop.debugMotionSnapshot(
                  tester.element(find.byType(QuietBackdrop)),
                )!.speedMultiplier,
                closeTo(1.0, .01),
              );
            } else {
              expect(tester.binding.transientCallbackCount, 0);
            }
            return (await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await render.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              final colors = <int>[];
              for (final point in [
                const Offset(.12, .15),
                const Offset(.88, .40),
                const Offset(.14, .66),
                const Offset(.80, .88),
              ]) {
                final offset =
                    ((point.dy * image.height).floor() * image.width +
                        (point.dx * image.width).floor()) *
                    4;
                colors.addAll(bytes!.buffer.asUint8List(offset, 3));
              }
              image.dispose();
              return colors;
            }))!;
          }

          for (final size in [const Size(390, 844), const Size(320, 720)]) {
            final plain = await pixels(size, false);
            final lit0 = await pixels(size, true);
            await tester.pump(const Duration(milliseconds: 2500));
            final lit1 = await pixels(size, true);
            await tester.pump(const Duration(milliseconds: 2500));
            final lit2 = await pixels(size, true);
            final phases = [lit0, lit1, lit2];
            for (var i = 0; i < 4; i++) {
              final best = [
                for (final sample in phases)
                  List.generate(
                    3,
                    (c) => (sample[i * 3 + c] - plain[i * 3 + c]).abs(),
                  ).reduce((a, b) => a + b),
              ].reduce((a, b) => a > b ? a : b);
              expect(
                best,
                greaterThan(18),
                reason:
                    '${brightness.name} light field must remain visible at body sample $i, $size',
              );
            }
            final motionDelta = [
              for (var i = 0; i < 4; i++)
                List.generate(
                  3,
                  (c) => (lit1[i * 3 + c] - lit0[i * 3 + c]).abs(),
                ).reduce((a, b) => a + b),
            ].reduce((a, b) => a > b ? a : b);
            expect(
              motionDelta,
              greaterThan(18),
              reason:
                  '${brightness.name} tab=$tab diffusion must visibly animate with Today amplitude ($size)',
            );
          }
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets(
    'light today diffusion stays airy, luminous and clearly animated across phases',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      Future<List<int>> samplePixels() async =>
          (await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.22, .18),
              const Offset(.75, .36),
              const Offset(.28, .62),
              const Offset(.72, .80),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: RepaintBoundary(
              key: boundary,
              child: const QuietBackdrop(tab: 0, child: SizedBox()),
            ),
          ),
        ),
      );
      await tester.pump();
      final t0 = await samplePixels();
      var maxChroma = 0;
      for (var i = 0; i < 4; i++) {
        final r = t0[i * 3], g = t0[i * 3 + 1], b = t0[i * 3 + 2];
        final minChannel = [r, g, b].reduce((a, b) => a < b ? a : b);
        final chroma = [r, g, b].reduce((a, b) => a > b ? a : b) - minChannel;
        if (chroma > maxChroma) maxChroma = chroma;
        expect(
          minChannel,
          greaterThan(175),
          reason:
              'Airy light diffusion sample $i should stay high-key ($r,$g,$b)',
        );
        expect(
          chroma,
          greaterThan(6),
          reason:
              'Airy light diffusion sample $i should stay gently tinted ($r,$g,$b)',
        );
      }
      expect(
        maxChroma,
        inInclusiveRange(22, 75),
        reason:
            'Light diffusion should stay luminous without turning neon ($maxChroma)',
      );
      await tester.pump(const Duration(milliseconds: 2500));
      final t1 = await samplePixels();
      await tester.pump(const Duration(milliseconds: 2500));
      final t2 = await samplePixels();
      int maxDelta(List<int> a, List<int> b) {
        var best = 0;
        for (var i = 0; i < 4; i++) {
          final d = List.generate(
            3,
            (c) => (a[i * 3 + c] - b[i * 3 + c]).abs(),
          ).reduce((x, y) => x + y);
          if (d > best) best = d;
        }
        return best;
      }

      expect(maxDelta(t0, t1), greaterThan(28));
      expect(maxDelta(t1, t2), greaterThan(28));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'ambient motion stops in background, hidden routes and reduced motion',
    (tester) async {
      Future<void> mount({
        bool reduced = false,
        bool visible = true,
        int tab = 0,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appearanceRepositoryProvider.overrideWithValue(
                MemoryAppearanceRepository(),
              ),
            ],
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: TickerMode(
                  enabled: visible,
                  child: QuietBackdrop(tab: tab, child: const SizedBox()),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      await mount();
      await tester.pump(const Duration(seconds: 6));
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await mount(visible: false);
      expect(tester.binding.transientCallbackCount, 0);
      await mount(reduced: true);
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.byKey(const ValueKey('aurora-0')), findsOneWidget);
      await mount(tab: 1);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(
        QuietBackdrop.debugMotionSnapshot(
          tester.element(find.byType(QuietBackdrop)),
        )!.speedMultiplier,
        closeTo(1.0, .01),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await mount(tab: 1, visible: false);
      expect(tester.binding.transientCallbackCount, 0);
      await mount(tab: 1, reduced: true);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  for (final highContrast in [false, true]) {
    testWidgets(
      'focus surface preserves content and honors contrast=$highContrast',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appearanceRepositoryProvider.overrideWithValue(
                MemoryAppearanceRepository(),
              ),
            ],
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: MediaQuery(
                data: MediaQueryData(highContrast: highContrast),
                child: const Scaffold(
                  body: AcrylicSurface(child: Text('课程名称与地点')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('课程名称与地点'), findsOneWidget);
        expect(
          tester
              .widget<BackdropFilter>(
                find.byKey(const ValueKey('focus-acrylic-blur')),
              )
              .enabled,
          !highContrast,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets(
      'main headers share blur and follow the active scroll dark=$dark',
      (tester) async {
        // The weekly grid fits the viewport on taller screens.
        tester.view.physicalSize = const Size(390, 520);
        AppAdaptiveTopBar bar(int index) => tester.widget<AppAdaptiveTopBar>(
          find.ancestor(
            of: find.byKey(ValueKey('topbar-$index')),
            matching: find.byType(AppAdaptiveTopBar),
          ),
        );
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
            dark: dark,
            libraryReader: _AtmosphereLibraryReader(),
            pinnedDockFeature: PinnedDockFeature.library,
          ),
        );
        await tester.pumpAndSettle();
        final radius = tester
            .widget<MiuixTopAppBar>(find.byKey(const ValueKey('topbar-0')))
            .blurRadius;
        for (final (index, page) in [
          (0, 'today-page'),
          (1, 'timetable-page'),
          (1, 'timetable-day-page'),
          (2, 'library-tab-page'),
          (3, 'more-page'),
        ]) {
          await tester.tap(find.byKey(ValueKey('tab-$index')));
          await tester.pumpAndSettle();
          if (page == 'timetable-day-page') {
            tester
                .widget<ScrollView>(
                  find.byKey(const PageStorageKey('timetable-page')),
                )
                .controller!
                .jumpTo(0);
            await tester.pumpAndSettle();
            await tester.tap(find.text('日'));
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('weekday-2')));
            await tester.pumpAndSettle();
          }
          final header = find.byKey(ValueKey('topbar-$index'));
          final initial = bar(index).blurTintAlpha;
          expect(initial, closeTo(.04, .001), reason: page);
          if (index == 3) {
            final filter = tester.widget<BackdropFilter>(
              find.descendant(
                of: header,
                matching: find.byType(BackdropFilter),
              ),
            );
            expect(filter.enabled, isTrue);
            expect(
              filter.filter,
              ui.ImageFilter.blur(sigmaX: radius * .45, sigmaY: radius * .45),
            );
          } else {
            expect(tester.widget<MiuixTopAppBar>(header).blurRadius, radius);
          }
          expect(bar(index).blurred, isTrue);
          await tester.drag(
            find.byKey(PageStorageKey(page)),
            const Offset(0, -240),
          );
          await tester.pumpAndSettle();
          expect(bar(index).blurTintAlpha, greaterThan(initial), reason: page);
        }
        final container = ProviderScope.containerOf(
          tester.element(find.byType(QuietBackdrop)),
        );
        await container
            .read(appearanceProvider.notifier)
            .change((p) => p.copyWith(glass: false));
        for (final index in [0, 1, 2, 3]) {
          await tester.tap(find.byKey(ValueKey('tab-$index')));
          await tester.pumpAndSettle();
          expect(bar(index).blurred, isFalse);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());

        // 3-slot default mode still renders 更多 using stable topbar-3 field & blur.
        await tester.pumpWidget(
          app(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
            dark: dark,
            pinnedDockFeature: PinnedDockFeature.none,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        final moreInitial = bar(3).blurTintAlpha;
        expect(moreInitial, closeTo(.04, .001));
        expect(bar(3).blurred, isTrue);
        await tester.drag(
          find.byKey(const PageStorageKey('more-page')),
          const Offset(0, -240),
        );
        await tester.pumpAndSettle();
        expect(bar(3).blurTintAlpha, greaterThan(moreInitial));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test('backdrop sub-styles differ across pages and interpolate smoothly', () {
    for (final theme in [
      BackdropTheme.grainGradient,
      BackdropTheme.aurora,
      BackdropTheme.horizonGradient,
    ]) {
      for (final dark in [false, true]) {
        final specs = [
          for (var tab = 0; tab < 4; tab++)
            BackdropStyleSpec.forTab(theme, dark, tab),
        ];
        for (var i = 0; i < 3; i++) {
          expect(specs[i].colors, isNot(equals(specs[i + 1].colors)));
          final mid = BackdropStyleSpec.forPosition(theme, dark, i + 0.5);
          expect(mid.colors, isNot(equals(specs[i].colors)));
          expect(mid.colors, isNot(equals(specs[i + 1].colors)));
          for (var k = 0; k < specs[i].colors.length; k++) {
            final expected = Color.lerp(
              specs[i].colors[k],
              specs[i + 1].colors[k],
              0.5,
            )!;
            expect(mid.colors[k].toARGB32(), expected.toARGB32());
          }
        }
        // In 3-slot mode [0, 1, 3], midpoint 1.5 interpolates directly between
        // Schedule (1) and More (3) without mixing Library (2).
        final directMid = BackdropStyleSpec.forSlotPosition(theme, dark, const [
          0,
          1,
          3,
        ], 1.5);
        final expectedDirect = BackdropStyleSpec.lerp(specs[1], specs[3], 0.5);
        expect(directMid.base.toARGB32(), expectedDirect.base.toARGB32());
        for (var k = 0; k < directMid.colors.length; k++) {
          expect(
            directMid.colors[k].toARGB32(),
            expectedDirect.colors[k].toARGB32(),
          );
        }
      }
    }
    final darkLab = BackdropStyleSpec.colorToOklab(const Color(0xFF070D14));
    final lightLab = BackdropStyleSpec.colorToOklab(const Color(0xFFFAFBFD));
    expect(lightLab.l, greaterThan(darkLab.l));
  });

  testWidgets(
    'shader themes load, differentiate pages, and respect policy fallbacks',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();

      Future<List<int>> sampleTheme({
        required BackdropTheme theme,
        required bool dark,
        required int tab,
        bool aurora = true,
        bool highContrast = false,
        bool reducedMotion = false,
        bool failLoad = false,
        Duration advance = Duration.zero,
      }) async {
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(!reducedMotion),
            currentAppearanceProvider.overrideWithValue(
              AppearanceSettings(aurora: aurora, paperTexture: false),
            ),
            if (failLoad)
              backdropProgramProvider.overrideWith(
                (ref, _) => Future<ui.FragmentProgram>.error(
                  StateError('synthetic shader load failure'),
                ),
              ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(dark ? Brightness.dark : Brightness.light),
              home: MediaQuery(
                data: MediaQueryData(
                  highContrast: highContrast,
                  disableAnimations: reducedMotion,
                ),
                child: RepaintBoundary(
                  key: boundary,
                  child: QuietBackdrop(
                    tab: tab,
                    theme: theme,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        final active = theme.forBrightness(dark);
        if (aurora &&
            !highContrast &&
            !failLoad &&
            active.shaderAsset != null) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(active).future),
          );
        }
        await tester.pump();
        if (advance != Duration.zero) await tester.pump(advance);
        if (reducedMotion) {
          await tester.pumpAndSettle();
          expect(tester.binding.transientCallbackCount, 0);
        }
        expect(tester.takeException(), isNull);
        return (await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final colors = <int>[];
          for (final point in [
            const Offset(.18, .16),
            const Offset(.82, .35),
            const Offset(.24, .65),
            const Offset(.76, .84),
          ]) {
            final offset =
                ((point.dy * image.height).floor() * image.width +
                    (point.dx * image.width).floor()) *
                4;
            colors.addAll(bytes!.buffer.asUint8List(offset, 3));
          }
          image.dispose();
          return colors;
        }))!;
      }

      int totalDiff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      for (final theme in BackdropTheme.values.where(
        (theme) => theme.shaderAsset != null,
      )) {
        for (final dark in [false, true].where(theme.supportsBrightness)) {
          final tab0 = await sampleTheme(
            theme: theme,
            dark: dark,
            tab: 0,
            reducedMotion: true,
          );
          final tab2 = await sampleTheme(
            theme: theme,
            dark: dark,
            tab: 2,
            reducedMotion: true,
          );
          final off = await sampleTheme(
            theme: theme,
            dark: dark,
            tab: 0,
            aurora: false,
            reducedMotion: true,
          );
          expect(
            totalDiff(tab0, off),
            greaterThan(16),
            reason: '$theme dark=$dark must visibly render over plain surface',
          );
          expect(
            totalDiff(tab0, tab2),
            greaterThan(12),
            reason: '$theme dark=$dark tab=0 and tab=2 must differ visually',
          );
        }
        final dark = !theme.supportsBrightness(false);
        final contrastPixels = await sampleTheme(
          theme: theme,
          dark: dark,
          tab: 0,
          highContrast: true,
          reducedMotion: true,
        );
        final plainPixels = await sampleTheme(
          theme: theme,
          dark: dark,
          tab: 0,
          aurora: false,
          reducedMotion: true,
        );
        expect(totalDiff(contrastPixels, plainPixels), 0);

        final fallbackPixels = await sampleTheme(
          theme: theme,
          dark: dark,
          tab: 0,
          failLoad: true,
          reducedMotion: true,
        );
        expect(fallbackPixels.length, 12);
      }
      for (final dark in [false, true]) {
        final diffusion = await sampleTheme(
          theme: BackdropTheme.diffusion,
          dark: dark,
          tab: 0,
          reducedMotion: true,
        );
        for (final theme in BackdropTheme.values.where(
          (theme) => !theme.supportsBrightness(dark),
        )) {
          final fallback = await sampleTheme(
            theme: theme,
            dark: dark,
            tab: 0,
            reducedMotion: true,
          );
          expect(fallback, diffusion);
        }
      }
      final stillLagoon = await sampleTheme(
        theme: BackdropTheme.lagoon,
        dark: false,
        tab: 0,
        reducedMotion: true,
      );
      final movingLagoon = await sampleTheme(
        theme: BackdropTheme.lagoon,
        dark: false,
        tab: 0,
        advance: const Duration(seconds: 4),
      );
      expect(totalDiff(stillLagoon, movingLagoon), greaterThan(4));
      final emeraldStill = await sampleTheme(
        theme: BackdropTheme.emeraldNight,
        dark: true,
        tab: 0,
        reducedMotion: true,
      );
      final emeraldReduced = await sampleTheme(
        theme: BackdropTheme.emeraldNight,
        dark: true,
        tab: 0,
        reducedMotion: true,
        advance: const Duration(seconds: 4),
      );
      final emeraldMoving = await sampleTheme(
        theme: BackdropTheme.emeraldNight,
        dark: true,
        tab: 0,
        advance: const Duration(seconds: 4),
      );
      expect(emeraldReduced, emeraldStill);
      expect(totalDiff(emeraldStill, emeraldMoving), greaterThan(4));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'cross-page position smoothly interpolates backdrop colors and AppShell shares one backdrop',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final position = ValueNotifier<double>(0.0);
      addTearDown(position.dispose);

      for (final theme in [
        BackdropTheme.diffusion,
        BackdropTheme.grainGradient,
      ]) {
        position.value = 0.0;
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: RepaintBoundary(
                key: boundary,
                child: QuietBackdrop(
                  tab: 0,
                  theme: theme,
                  positionListenable: position,
                  positionResolver: () => position.value,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pump();

        Future<List<int>> sampleAt(double pos) async {
          position.value = pos;
          await tester.pump();
          return (await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.20, .20),
              const Offset(.80, .35),
              const Offset(.22, .72),
              const Offset(.78, .82),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;
        }

        final p0 = await sampleAt(0.0);
        final pMid = await sampleAt(0.5);
        final p1 = await sampleAt(1.0);
        int diff(List<int> a, List<int> b) => [
          for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
        ].reduce((x, y) => x + y);

        expect(diff(p0, pMid), greaterThan(0));
        expect(diff(pMid, p1), greaterThan(0));
        expect(diff(p0, p1), greaterThan(0));
      }

      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          libraryReader: _AtmosphereLibraryReader(),
          pinnedDockFeature: PinnedDockFeature.library,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(QuietBackdrop), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(QuietBackdrop), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'QuietBackdrop follows currentAppearanceProvider backdropTheme when no explicit override is passed',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();

      Future<List<int>> sample(BackdropTheme theme) async {
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(
              AppearanceSettings(
                aurora: true,
                backdropTheme: theme,
                paperTexture: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: RepaintBoundary(
                key: boundary,
                child: const QuietBackdrop(tab: 0, child: SizedBox.expand()),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pump();
        return (await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final colors = <int>[];
          for (final point in [
            const Offset(.18, .12),
            const Offset(.82, .25),
            const Offset(.24, .65),
            const Offset(.76, .84),
          ]) {
            final offset =
                ((point.dy * image.height).floor() * image.width +
                    (point.dx * image.width).floor()) *
                4;
            colors.addAll(bytes!.buffer.asUint8List(offset, 3));
          }
          image.dispose();
          return colors;
        }))!;
      }

      final diffusionPixels = await sample(BackdropTheme.diffusion);
      final horizonPixels = await sample(BackdropTheme.horizonGradient);
      final diff = [
        for (var i = 0; i < diffusionPixels.length; i++)
          (diffusionPixels[i] - horizonPixels[i]).abs(),
      ].reduce((a, b) => a + b);
      expect(diff, greaterThan(16));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'tab change starts smoothly without dead pause, avoids intermediate hue flash, and hands off mid-flight',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final tab = ValueNotifier<int>(0);
      addTearDown(tab.dispose);

      Future<List<int>> samplePixels() async =>
          (await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.20, .14),
              const Offset(.50, .18),
              const Offset(.80, .35),
              const Offset(.22, .72),
              const Offset(.78, .82),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;

      int diff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      for (final theme in [
        BackdropTheme.diffusion,
        BackdropTheme.grainGradient,
        BackdropTheme.horizonGradient,
      ]) {
        tab.value = 0;
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: ValueListenableBuilder<int>(
                valueListenable: tab,
                builder: (context, value, _) => RepaintBoundary(
                  key: boundary,
                  child: QuietBackdrop(
                    tab: value,
                    theme: theme,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pump();
        final before = await samplePixels();

        tab.value = 3;
        await tester.pump();
        final atZero = await samplePixels();
        expect(diff(before, atZero), 0);

        await tester.pump(const Duration(milliseconds: 110));
        final earlyMove = await samplePixels();
        expect(
          diff(before, earlyMove),
          greaterThan(0),
          reason:
              '$theme must begin transitioning without an initial dead pause',
        );
        if (theme == BackdropTheme.horizonGradient) {
          // Direct 0->3 blend must never pass through Tab 2's mint-green (G > B) sky.
          expect(earlyMove[1], lessThanOrEqualTo(earlyMove[2]));
          expect(earlyMove[4], lessThanOrEqualTo(earlyMove[5]));
        }

        await tester.pump(const Duration(milliseconds: 120));
        final midBloom = await samplePixels();
        expect(diff(earlyMove, midBloom), greaterThan(0));
        if (theme == BackdropTheme.horizonGradient) {
          expect(midBloom[1], lessThanOrEqualTo(midBloom[2]));
          expect(midBloom[4], lessThanOrEqualTo(midBloom[5]));
        }

        await tester.pumpAndSettle();
        final settled = await samplePixels();
        expect(diff(before, settled), greaterThan(0));
        expect(diff(midBloom, settled), greaterThan(0));
        expect(tester.binding.transientCallbackCount, 0);

        // Mid-flight interruption must preserve current visual state without snapping.
        tab.value = 0;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 140));
        final beforeInterrupt = await samplePixels();
        tab.value = 1;
        await tester.pump();
        final afterInterrupt = await samplePixels();
        expect(
          diff(beforeInterrupt, afterInterrupt),
          0,
          reason:
              '$theme interruption must hand off cleanly from current frame',
        );
        await tester.pumpAndSettle();
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(const SizedBox());
      tab.value = 0;
      final reducedContainer = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(aurora: true, paperTexture: false),
          ),
        ],
      );
      addTearDown(reducedContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: reducedContainer,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: ValueListenableBuilder<int>(
                valueListenable: tab,
                builder: (context, value, _) => RepaintBoundary(
                  key: boundary,
                  child: QuietBackdrop(
                    tab: value,
                    theme: BackdropTheme.diffusion,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final reducedBefore = await samplePixels();
      tab.value = 3;
      await tester.pump();
      final reducedAfter = await samplePixels();
      expect(diff(reducedBefore, reducedAfter), greaterThan(0));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'today motion visibly animates dynamic presets, keeps moons static, and preserves shader time on tab change',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();

      Future<List<int>> readSamples() async => (await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final colors = <int>[];
        for (final point in [
          const Offset(.18, .16),
          const Offset(.82, .28),
          const Offset(.32, .52),
          const Offset(.72, .76),
          const Offset(.26, .84),
        ]) {
          final offset =
              ((point.dy * image.height).floor() * image.width +
                  (point.dx * image.width).floor()) *
              4;
          colors.addAll(bytes!.buffer.asUint8List(offset, 3));
        }
        image.dispose();
        return colors;
      }))!;

      int diff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      final dynamicVariants = <(BackdropTheme, bool)>[
        (BackdropTheme.diffusion, true),
        (BackdropTheme.grainGradient, false),
        (BackdropTheme.grainGradient, true),
        (BackdropTheme.aurora, false),
        (BackdropTheme.aurora, true),
        (BackdropTheme.horizonGradient, false),
        (BackdropTheme.horizonGradient, true),
        (BackdropTheme.wisteriaHaze, false),
        (BackdropTheme.lagoon, false),
        (BackdropTheme.peachSorbet, false),
        (BackdropTheme.blueSky, false),
        (BackdropTheme.deepSea, true),
        (BackdropTheme.emeraldNight, true),
        (BackdropTheme.inkOrbit, true),
      ];

      for (final (theme, dark) in dynamicVariants) {
        final container = ProviderContainer(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(dark ? Brightness.dark : Brightness.light),
              home: RepaintBoundary(
                key: boundary,
                child: QuietBackdrop(
                  tab: 0,
                  theme: theme,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pump();
        final t0 = await readSamples();
        await tester.pump(const Duration(milliseconds: 2500));
        final t2500 = await readSamples();
        expect(
          diff(t0, t2500),
          greaterThan(12),
          reason: '$theme dark=$dark must visibly animate on Today',
        );
      }

      // Moons deliberately stays still on Today with zero active tickers.
      final moonsContainer = ProviderContainer(
        overrides: [
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(aurora: true, paperTexture: false),
          ),
        ],
      );
      addTearDown(moonsContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: moonsContainer,
          child: MaterialApp(
            theme: appTheme(Brightness.dark),
            home: RepaintBoundary(
              key: boundary,
              child: const QuietBackdrop(
                tab: 0,
                theme: BackdropTheme.moons,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => moonsContainer.read(
          backdropProgramProvider(BackdropTheme.moons).future,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      final moons0 = await readSamples();
      await tester.pump(const Duration(milliseconds: 2500));
      final moons2500 = await readSamples();
      expect(diff(moons0, moons2500), 0);

      // Leaving Today must freeze shader u_time in place instead of snapping to 0.
      await tester.pumpWidget(const SizedBox());
      final tab = ValueNotifier<int>(0);
      addTearDown(tab.dispose);
      final continuityContainer = ProviderContainer(
        overrides: [
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(aurora: true, paperTexture: false),
          ),
        ],
      );
      addTearDown(continuityContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: continuityContainer,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: ValueListenableBuilder<int>(
              valueListenable: tab,
              builder: (context, value, _) => RepaintBoundary(
                key: boundary,
                child: QuietBackdrop(
                  tab: value,
                  theme: BackdropTheme.lagoon,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => continuityContainer.read(
          backdropProgramProvider(BackdropTheme.lagoon).future,
        ),
      );
      await tester.pump();
      final t0Today = await readSamples();
      await tester.pump(const Duration(seconds: 3));
      final liveToday = await readSamples();
      expect(diff(t0Today, liveToday), greaterThan(12));
      tab.value = 1;
      await tester.pump();
      final switchFrame0 = await readSamples();
      expect(diff(liveToday, switchFrame0), lessThanOrEqualTo(3));
      expect(diff(t0Today, switchFrame0), greaterThan(12));
      await tester.pump(const Duration(milliseconds: 650));
      final settledTab1 = await readSamples();
      final settledSnap = QuietBackdrop.debugMotionSnapshot(
        tester.element(find.byType(QuietBackdrop)),
      )!;
      expect(settledSnap.boostActive, isFalse);
      expect(settledSnap.speedMultiplier, closeTo(1.0, .01));
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'settled backdrop falls back to the steady 30 fps timer',
      );
      await tester.pump(const Duration(milliseconds: 2500));
      expect(diff(settledTab1, await readSamples()), greaterThan(12));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'scrub ending during unfinished handoff preserves first-frame continuity even when page aligns at destination',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final tab = ValueNotifier<int>(0);
      final position = ValueNotifier<double>(0.0);
      final scrubActive = ValueNotifier<bool>(false);
      addTearDown(tab.dispose);
      addTearDown(position.dispose);
      addTearDown(scrubActive.dispose);

      Future<List<int>> samplePixels() async =>
          (await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.20, .14),
              const Offset(.50, .18),
              const Offset(.80, .35),
              const Offset(.22, .72),
              const Offset(.78, .82),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;

      int diff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      for (final theme in [
        BackdropTheme.diffusion,
        BackdropTheme.grainGradient,
      ]) {
        tab.value = 0;
        position.value = 0.0;
        scrubActive.value = false;
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: ValueListenableBuilder<int>(
                valueListenable: tab,
                builder: (context, value, _) => RepaintBoundary(
                  key: boundary,
                  child: QuietBackdrop(
                    tab: value,
                    theme: theme,
                    positionListenable: position,
                    positionResolver: () => position.value,
                    scrubActiveListenable: scrubActive,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pumpAndSettle();
        final settledTab0 = await samplePixels();

        // Start a 0 -> 3 tap transition, then take over mid-flight while the
        // physical page position is already aligned to destination tab 0.
        tab.value = 3;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        position.value = 0.0;
        scrubActive.value = true;
        tab.value = 0;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 25));

        final beforeScrubEnd = await samplePixels();
        expect(
          diff(beforeScrubEnd, settledTab0),
          greaterThan(8),
          reason:
              '$theme handoff blend must still be unfinished before release',
        );

        // Ending the scrub at aligned pos == 0.0 must keep first-frame pixel
        // continuity instead of snapping straight to targetSpec.
        scrubActive.value = false;
        await tester.pump();
        final firstFrameAfterScrubEnd = await samplePixels();
        expect(
          diff(beforeScrubEnd, firstFrameAfterScrubEnd),
          0,
          reason:
              '$theme must resume from the real blended handoff frame on release',
        );
        expect(diff(firstFrameAfterScrubEnd, settledTab0), greaterThan(8));
        expect(tester.binding.transientCallbackCount, greaterThan(0));

        await tester.pump(const Duration(milliseconds: 120));
        final midContinue = await samplePixels();
        expect(diff(firstFrameAfterScrubEnd, midContinue), greaterThan(0));
        expect(
          diff(midContinue, settledTab0),
          lessThan(diff(firstFrameAfterScrubEnd, settledTab0)),
        );

        await tester.pumpAndSettle();
        final afterSettle = await samplePixels();
        expect(diff(afterSettle, settledTab0), 0);
        expect(tester.binding.transientCallbackCount, 0);

        // Normal settled scrub (no unfinished handoff) must end cleanly with zero tickers.
        scrubActive.value = true;
        await tester.pump();
        position.value = 0.45;
        await tester.pump();
        position.value = 1.0;
        tab.value = 1;
        await tester.pump();
        scrubActive.value = false;
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);

        // Sub-pixel settled offset within alignment threshold must also stop with zero tickers.
        scrubActive.value = true;
        await tester.pump();
        position.value = 1.002;
        await tester.pump();
        scrubActive.value = false;
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'all tabs share continuous 1.0x clock, boost smoothly to 1.9x across themes, and honor degradation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final tab = ValueNotifier<int>(0);
      addTearDown(tab.dispose);

      Future<List<int>> samplePixels() async =>
          (await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.20, .14),
              const Offset(.50, .18),
              const Offset(.80, .35),
              const Offset(.22, .72),
              const Offset(.78, .82),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;

      int diff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      ({double elapsedSeconds, double speedMultiplier, bool boostActive})
      motion() => QuietBackdrop.debugMotionSnapshot(
        tester.element(find.byType(QuietBackdrop)),
      )!;

      for (final theme in [
        BackdropTheme.diffusion,
        BackdropTheme.grainGradient,
        BackdropTheme.lagoon,
      ]) {
        tab.value = 0;
        final container = ProviderContainer(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: ValueListenableBuilder<int>(
                valueListenable: tab,
                builder: (context, value, _) => RepaintBoundary(
                  key: boundary,
                  child: QuietBackdrop(
                    tab: value,
                    theme: theme,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pump();

        // Today steady ambient rate == 1.0x with no active boost.
        final steadyStart = motion();
        expect(steadyStart.boostActive, isFalse);
        expect(steadyStart.speedMultiplier, closeTo(1.0, .01));
        await tester.pump(const Duration(milliseconds: 200));
        final steadyEnd = motion();
        expect(
          steadyEnd.elapsedSeconds - steadyStart.elapsedSeconds,
          closeTo(.200, .005),
        );
        expect(
          tester.binding.transientCallbackCount,
          0,
          reason: 'steady ambient motion runs on the 30 fps timer, no tickers',
        );

        // Switching across all four tabs (0 -> 1 -> 2 -> 3 -> 0):
        // frame-0 phase continuity -> 400ms / 1.9x boost -> smooth restore to 1.0x continuous motion.
        for (final nextTab in [1, 2, 3, 0]) {
          final beforeSwitch = await samplePixels();
          final beforeElapsed = motion().elapsedSeconds;
          tab.value = nextTab;
          await tester.pump();
          final frameZero = await samplePixels();
          expect(
            diff(beforeSwitch, frameZero),
            lessThanOrEqualTo(2),
            reason: '$theme -> tab $nextTab must preserve phase on frame 0',
          );
          expect(motion().elapsedSeconds, beforeElapsed);

          await tester.pump(const Duration(milliseconds: 60));
          final peak = motion();
          expect(peak.boostActive, isTrue);
          expect(
            peak.speedMultiplier,
            closeTo(AppMotion.ambientBoostMultiplier, .02),
          );
          expect(
            tester.binding.transientCallbackCount,
            greaterThan(0),
            reason: 'tab-switch boost runs on the full-frame vsync ticker',
          );

          await tester.pump(const Duration(milliseconds: 140));
          expect(motion().elapsedSeconds - beforeElapsed, greaterThan(.30));
          expect(diff(frameZero, await samplePixels()), greaterThan(0));

          await tester.pump(const Duration(milliseconds: 201));
          expect(motion().boostActive, isFalse);
          expect(
            tester.binding.transientCallbackCount,
            greaterThan(0),
            reason: 'the 560 ms palette transition outlives the 400 ms boost',
          );

          await tester.pump(const Duration(milliseconds: 200));
          final restored = motion();
          expect(restored.boostActive, isFalse);
          expect(restored.speedMultiplier, closeTo(1.0, .01));
          expect(
            tester.binding.transientCallbackCount,
            0,
            reason:
                'the ticker hands back to the steady timer the same frame the '
                'boost and transition finish',
          );

          final steadyPixels0 = await samplePixels();
          await tester.pump(const Duration(milliseconds: 200));
          expect(
            motion().elapsedSeconds - restored.elapsedSeconds,
            closeTo(.200, .01),
          );
          await tester.pump(const Duration(milliseconds: 1500));
          expect(
            diff(steadyPixels0, await samplePixels()),
            greaterThan(8),
            reason:
                '$theme tab=$nextTab must continue animating smoothly at 1.0x',
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }

      // Moons stays completely static on all tabs.
      tab.value = 0;
      final moonsContainer = ProviderContainer(
        overrides: [
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(aurora: true, paperTexture: false),
          ),
        ],
      );
      addTearDown(moonsContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: moonsContainer,
          child: MaterialApp(
            theme: appTheme(Brightness.dark),
            home: ValueListenableBuilder<int>(
              valueListenable: tab,
              builder: (context, value, _) => QuietBackdrop(
                tab: value,
                theme: BackdropTheme.moons,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => moonsContainer.read(
          backdropProgramProvider(BackdropTheme.moons).future,
        ),
      );
      await tester.pumpAndSettle();
      for (final nextTab in [1, 2, 3, 0]) {
        tab.value = nextTab;
        await tester.pump();
        expect(motion().boostActive, isFalse);
        await tester.pumpAndSettle();
        expect(motion().elapsedSeconds, 0.0);
        expect(tester.binding.transientCallbackCount, 0);
      }
      await tester.pumpWidget(const SizedBox());

      // Background/resume during active boost on Today or reading tab clears boost,
      // accumulates 0s while paused, and resumes cleanly at steady 1.0x without stale replay.
      final position = ValueNotifier<double>(1.0);
      final scrubActive = ValueNotifier<bool>(false);
      addTearDown(position.dispose);
      addTearDown(scrubActive.dispose);
      for (final resumeToTab in [0, 2]) {
        tab.value = 1;
        position.value = 1.0;
        scrubActive.value = false;
        final bgContainer = ProviderContainer(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(bgContainer.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: bgContainer,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: ValueListenableBuilder<int>(
                valueListenable: tab,
                builder: (context, value, _) => QuietBackdrop(
                  tab: value,
                  theme: BackdropTheme.grainGradient,
                  positionListenable: position,
                  positionResolver: () => position.value,
                  scrubActiveListenable: scrubActive,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => bgContainer.read(
            backdropProgramProvider(BackdropTheme.grainGradient).future,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Trigger a clean scrub commit boost (1 -> resumeToTab) at aligned position so no _tabTransition runs.
        scrubActive.value = true;
        await tester.pump();
        position.value = resumeToTab.toDouble();
        tab.value = resumeToTab;
        await tester.pump();
        scrubActive.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(motion().boostActive, isTrue);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);
        expect(motion().boostActive, isFalse);
        final pausedElapsed = motion().elapsedSeconds;
        await tester.pump(const Duration(seconds: 3));
        expect(motion().elapsedSeconds, pausedElapsed);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(motion().boostActive, isFalse);
        expect(
          tester.binding.transientCallbackCount,
          0,
          reason: 'resume returns to the steady 30 fps timer without tickers',
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(motion().speedMultiplier, closeTo(1.0, .01));
        expect(motion().elapsedSeconds - pausedElapsed, closeTo(.100, .005));
        await tester.pumpWidget(const SizedBox());
      }

      // Degradation paths (reducedMotion, highContrast, aurora=false, hidden route): no boost & 0 tickers.
      for (final mode in ['reduced', 'contrast', 'auroraOff', 'hidden']) {
        tab.value = 0;
        final degradeContainer = ProviderContainer(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              AppearanceSettings(
                aurora: mode != 'auroraOff',
                paperTexture: false,
              ),
            ),
          ],
        );
        addTearDown(degradeContainer.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: degradeContainer,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: mode == 'reduced',
                  highContrast: mode == 'contrast',
                ),
                child: TickerMode(
                  enabled: mode != 'hidden',
                  child: ValueListenableBuilder<int>(
                    valueListenable: tab,
                    builder: (context, value, _) => QuietBackdrop(
                      tab: value,
                      theme: BackdropTheme.grainGradient,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => degradeContainer.read(
            backdropProgramProvider(BackdropTheme.grainGradient).future,
          ),
        );
        await tester.pump();
        final startElapsed = motion().elapsedSeconds;
        tab.value = 1;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(motion().boostActive, isFalse, reason: '$mode must not boost');
        expect(motion().elapsedSeconds, startElapsed);
        await tester.pumpAndSettle();
        expect(tester.binding.transientCallbackCount, 0);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'full-screen subpages animate continuously while obscured AppShell and ThemePhonePreview stay frozen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
          ),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(
              const AppearanceSettings(
                backdropTheme: BackdropTheme.diffusion,
                paperTexture: false,
              ),
            ),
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
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: const AppShell(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final shellBackdropFinder = find.descendant(
        of: find.byType(AppShell, skipOffstage: false),
        matching: find.byType(QuietBackdrop, skipOffstage: false),
      );
      ({double elapsedSeconds, double speedMultiplier, bool boostActive})
      snapFor(Finder finder) =>
          QuietBackdrop.debugMotionSnapshot(tester.element(finder.first))!;

      expect(snapFor(shellBackdropFinder).speedMultiplier, closeTo(1.0, .01));

      // Push AppearancePage (SettingsScaffold + static ThemePhonePreview).
      Navigator.of(
        tester.element(find.byType(AppShell)),
      ).push(MaterialPageRoute<void>(builder: (_) => const AppearancePage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));

      final settingsBackdropFinder = find.descendant(
        of: find.byType(SettingsScaffold),
        matching: find.byType(QuietBackdrop),
      );
      final previewBackdropFinder = find.descendant(
        of: find.byType(ThemePhonePreview),
        matching: find.byType(QuietBackdrop),
      );
      expect(
        identical(
          tester.element(settingsBackdropFinder.first),
          tester.element(previewBackdropFinder.first),
        ),
        isFalse,
      );

      final shellPausedAt = snapFor(shellBackdropFinder);
      final settingsAt0 = snapFor(settingsBackdropFinder);
      final previewAt0 = snapFor(previewBackdropFinder);
      expect(shellPausedAt.speedMultiplier, 0.0);
      expect(shellPausedAt.boostActive, isFalse);
      expect(settingsAt0.speedMultiplier, closeTo(1.0, .01));
      expect(previewAt0.speedMultiplier, 0.0);
      expect(previewAt0.elapsedSeconds, 0.0);

      await tester.pump(const Duration(milliseconds: 250));
      expect(
        snapFor(shellBackdropFinder).elapsedSeconds,
        shellPausedAt.elapsedSeconds,
      );
      expect(
        snapFor(settingsBackdropFinder).elapsedSeconds -
            settingsAt0.elapsedSeconds,
        closeTo(.250, .01),
      );
      expect(snapFor(previewBackdropFinder).elapsedSeconds, 0.0);

      // Pop AppearancePage: AppShell resumes cleanly at 1.0x without phase jump or stale boost.
      Navigator.of(tester.element(find.byType(AppearancePage))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      final shellResumed = snapFor(shellBackdropFinder);
      expect(shellResumed.boostActive, isFalse);
      expect(shellResumed.speedMultiplier, closeTo(1.0, .01));
      expect(
        shellResumed.elapsedSeconds,
        greaterThan(shellPausedAt.elapsedSeconds),
      );

      // Mount ScheduleSearchPage: full-screen search subpage animates at 1.0x too.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(
              MemoryRepository(weeklyPreviewData(DateTime.now())),
            ),
            appearanceRepositoryProvider.overrideWithValue(
              MemoryAppearanceRepository(
                const AppearanceSettings(
                  backdropTheme: BackdropTheme.diffusion,
                  paperTexture: false,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: ScheduleSearchPage(
              semester: null,
              onImport: () {},
              demoData: weeklyPreviewData(DateTime.now()),
            ),
          ),
        ),
      );
      await tester.pump();
      final searchFinder = find.byType(QuietBackdrop);
      final searchAt0 = snapFor(searchFinder);
      expect(searchAt0.speedMultiplier, closeTo(1.0, .01));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        snapFor(searchFinder).elapsedSeconds - searchAt0.elapsedSeconds,
        closeTo(.200, .01),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'AppShell preserves QuietBackdrop field and 1.0x continuous clock across 3<->4 remapping',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = MemoryAppearanceRepository(
        const AppearanceSettings(
          backdropTheme: BackdropTheme.diffusion,
          paperTexture: false,
          pinnedDockFeature: PinnedDockFeature.none,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
          ),
          appearanceRepositoryProvider.overrideWithValue(repo),
          appInfoProvider.overrideWith(
            (ref) async => const AppPlatformInfo(
              version: 'test',
              build: '7',
              sdk: 36,
              systemAccent: 0xff00897b,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: const AppShell(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      ({double elapsedSeconds, double speedMultiplier, bool boostActive})
      motion() => QuietBackdrop.debugMotionSnapshot(
        tester.element(find.byType(QuietBackdrop)),
      )!;
      int backdropTab() =>
          tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab;

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(backdropTab(), 3);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      for (final nextPinned in [
        PinnedDockFeature.library,
        PinnedDockFeature.exam,
        PinnedDockFeature.grade,
        PinnedDockFeature.fitness,
        PinnedDockFeature.none,
      ]) {
        final before = motion().elapsedSeconds;
        await container
            .read(appearanceProvider.notifier)
            .change((v) => v.copyWith(pinnedDockFeature: nextPinned));
        await tester.pump();
        expect(backdropTab(), 3);
        expect(motion().boostActive, isFalse);
        await tester.pump(const Duration(milliseconds: 200));
        expect(motion().elapsedSeconds - before, closeTo(.200, .02));
        expect(motion().speedMultiplier, closeTo(1.0, .01));
      }

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Phase 1B raster surface: 1/4 dynamic themes, 1/2 emeraldNight, direct moons, thumbnail floor',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<({int width, int height, double scale})?> probe({
        required BackdropTheme theme,
        required bool dark,
        required Size physicalSize,
        required double dpr,
      }) async {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = physicalSize;
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(aurora: true, paperTexture: false),
            ),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(dark ? Brightness.dark : Brightness.light),
              home: QuietBackdrop(
                tab: 0,
                theme: theme,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        );
        if (theme != BackdropTheme.diffusion) {
          await tester.runAsync(
            () => container.read(backdropProgramProvider(theme).future),
          );
        }
        await tester.pump();
        final raster = QuietBackdrop.debugRasterSurface(
          tester.element(find.byType(QuietBackdrop)),
        );
        await tester.pumpWidget(const SizedBox());
        return raster;
      }

      // 390x844 logical @ dpr 3 = 1170x2532 physical.
      const phone = Size(1170, 2532);
      final diffusion = (await probe(
        theme: BackdropTheme.diffusion,
        dark: false,
        physicalSize: phone,
        dpr: 3.0,
      ))!;
      expect(diffusion.scale, closeTo(0.25, .0001));
      expect(diffusion.width, 293);
      expect(diffusion.height, 633);
      expect(diffusion.width / 1170, closeTo(0.25, .002));
      expect(diffusion.height / 2532, closeTo(0.25, .002));

      final grain = (await probe(
        theme: BackdropTheme.grainGradient,
        dark: false,
        physicalSize: phone,
        dpr: 3.0,
      ))!;
      expect(grain.scale, closeTo(0.25, .0001));
      expect(grain.width, 293);
      expect(grain.height, 633);

      final emerald = (await probe(
        theme: BackdropTheme.emeraldNight,
        dark: true,
        physicalSize: phone,
        dpr: 3.0,
      ))!;
      expect(emerald.scale, closeTo(0.5, .0001));
      expect(emerald.width, 585);
      expect(emerald.height, 1266);

      // Static moons draws directly at full resolution (null = direct draw).
      expect(
        await probe(
          theme: BackdropTheme.moons,
          dark: true,
          physicalSize: phone,
          dpr: 3.0,
        ),
        isNull,
      );

      // Tiny ThemePhonePreview-like surfaces keep at least a 64px target so
      // they never rasterize below legibility.
      final thumbnail = (await probe(
        theme: BackdropTheme.diffusion,
        dark: false,
        physicalSize: const Size(136, 246),
        dpr: 1.0,
      ))!;
      expect(thumbnail.width, 64);
      expect(thumbnail.height, 64);

      final subpixel = (await probe(
        theme: BackdropTheme.diffusion,
        dark: false,
        physicalSize: const Size(0.25, 0.25),
        dpr: 1.0,
      ))!;
      expect(subpixel.width, 1);
      expect(subpixel.height, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'low-resolution offscreen keeps crisp paper grain and releases textures on switch and dispose',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(aurora: true, paperTexture: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: appTheme(Brightness.light),
            home: const QuietBackdrop(
              tab: 0,
              theme: BackdropTheme.grainGradient,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => container.read(
          backdropProgramProvider(BackdropTheme.grainGradient).future,
        ),
      );
      await tester.pump();
      final element = tester.element(find.byType(QuietBackdrop));

      // Shader runs offscreen at 1/4 with its own grain disabled; the crisp
      // 1:1 paper painter stays mounted on top instead.
      expect(
        QuietBackdrop.debugRasterSurface(element)?.scale,
        closeTo(0.25, .0001),
      );
      expect(find.byKey(const ValueKey('aurora-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('paper-grain')), findsOneWidget);

      final texture = QuietBackdrop.debugRasterImage(element);
      expect(texture, isNotNull);
      expect(texture!.debugDisposed, isFalse);

      // Switching to the direct-draw static moons releases the offscreen
      // texture in the same rebuild.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: appTheme(Brightness.dark),
            home: const QuietBackdrop(
              tab: 0,
              theme: BackdropTheme.moons,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () =>
            container.read(backdropProgramProvider(BackdropTheme.moons).future),
      );
      await tester.pump();
      expect(texture.debugDisposed, isTrue);
      expect(QuietBackdrop.debugRasterImage(element), isNull);
      expect(QuietBackdrop.debugRasterSurface(element), isNull);

      // A fresh offscreen mount disposes its texture on unmount.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: appTheme(Brightness.light),
            home: const QuietBackdrop(
              tab: 0,
              theme: BackdropTheme.diffusion,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pump();
      final diffusionElement = tester.element(find.byType(QuietBackdrop));
      final diffusionTexture = QuietBackdrop.debugRasterImage(diffusionElement);
      expect(diffusionTexture, isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(diffusionTexture!.debugDisposed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
