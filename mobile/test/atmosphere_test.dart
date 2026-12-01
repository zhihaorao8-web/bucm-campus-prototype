import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/design/app_palette.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/quiet_backdrop.dart';
import 'package:campus_schedule/ui/acrylic_surface.dart';
import 'package:campus_schedule/ui/app_theme.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/domain/library_seats.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'support/memory_appearance.dart';
import 'ui_test.dart' show app;
import 'schedule_test.dart' show MemoryRepository;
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
                  home: RepaintBoundary(
                    key: boundary,
                    child: QuietBackdrop(tab: tab, child: const SizedBox()),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.binding.transientCallbackCount,
              0,
              reason: 'Reading pages must remain static',
            );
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
            final lit = await pixels(size, true);
            final plain = await pixels(size, false);
            for (var i = 0; i < 4; i++) {
              final difference = List.generate(
                3,
                (c) => (lit[i * 3 + c] - plain[i * 3 + c]).abs(),
              ).reduce((a, b) => a + b);
              expect(
                difference,
                greaterThan(18),
                reason:
                    '${brightness.name} light field must remain visible at body sample $i, $size',
              );
            }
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
      Future<List<int>> samplePixels() async => (await tester.runAsync(() async {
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
          reason: 'Airy light diffusion sample $i should stay high-key ($r,$g,$b)',
        );
        expect(
          chroma,
          greaterThan(6),
          reason: 'Airy light diffusion sample $i should stay gently tinted ($r,$g,$b)',
        );
      }
      expect(
        maxChroma,
        inInclusiveRange(22, 75),
        reason: 'Light diffusion should stay luminous without turning neon ($maxChroma)',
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
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await mount(visible: false);
      expect(tester.binding.transientCallbackCount, 0);
      await mount(reduced: true);
      expect(tester.binding.transientCallbackCount, 0);
      expect(find.byKey(const ValueKey('aurora-0')), findsOneWidget);
      await mount(tab: 1);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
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
        tester.view.physicalSize = const Size(390, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
            dark: dark,
            libraryReader: _AtmosphereLibraryReader(),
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
          (3, 'settings-page'),
        ]) {
          await tester.tap(find.byKey(ValueKey('tab-$index')));
          await tester.pumpAndSettle();
          if (page == 'timetable-day-page') {
            await tester.tap(find.text('日'));
            await tester.pumpAndSettle();
            final tuesday = find.text('周二');
            await Scrollable.ensureVisible(
              tester.element(tuesday),
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            );
            await tester.tap(tuesday);
            await tester.pumpAndSettle();
          }
          final header = find.byKey(ValueKey('topbar-$index'));
          final initial = tester.widget<MiuixTopAppBar>(header).blurTintAlpha;
          expect(initial, closeTo(.04, .001), reason: page);
          expect(tester.widget<MiuixTopAppBar>(header).blurRadius, radius);
          expect(tester.widget<MiuixTopAppBar>(header).blurred, isTrue);
          await tester.drag(
            find.byKey(PageStorageKey(page)),
            const Offset(0, -240),
          );
          await tester.pumpAndSettle();
          expect(
            tester.widget<MiuixTopAppBar>(header).blurTintAlpha,
            greaterThan(initial),
            reason: page,
          );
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
          expect(
            tester
                .widget<MiuixTopAppBar>(find.byKey(ValueKey('topbar-$index')))
                .blurred,
            isFalse,
          );
        }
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
              AppearanceSettings(
                aurora: aurora,
                paperTexture: false,
                contrast: highContrast ? 1 : 0,
              ),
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

      Future<List<int>> samplePixels() async => (await tester.runAsync(() async {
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
          reason: '$theme must begin transitioning without an initial dead pause',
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
          reason: '$theme interruption must hand off cleanly from current frame',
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
        () => moonsContainer.read(backdropProgramProvider(BackdropTheme.moons).future),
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
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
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

      Future<List<int>> samplePixels() async => (await tester.runAsync(() async {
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
          reason: '$theme handoff blend must still be unfinished before release',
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
    'page-switch speed boost accelerates smoothly across themes, restores speed, stops on reading pages, and honors degradation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final tab = ValueNotifier<int>(0);
      addTearDown(tab.dispose);

      Future<List<int>> samplePixels() async => (await tester.runAsync(() async {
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

        // Today -> Reading (0 -> 1): immediate boost peak then full static settle.
        final beforeSwitch01 = await samplePixels();
        tab.value = 1;
        await tester.pump();
        final frameZero01 = await samplePixels();
        expect(diff(beforeSwitch01, frameZero01), lessThanOrEqualTo(2));
        await tester.pump(const Duration(milliseconds: 60));
        final peak01 = motion();
        expect(peak01.boostActive, isTrue);
        expect(
          peak01.speedMultiplier,
          closeTo(AppMotion.ambientBoostMultiplier, .02),
        );
        await tester.pumpAndSettle();
        final settledTab1 = motion();
        expect(settledTab1.boostActive, isFalse);
        expect(settledTab1.speedMultiplier, 0.0);
        expect(tester.binding.transientCallbackCount, 0);
        final pixelsTab1 = await samplePixels();
        await tester.pump(const Duration(milliseconds: 2500));
        expect(motion().elapsedSeconds, settledTab1.elapsedSeconds);
        expect(diff(pixelsTab1, await samplePixels()), 0);

        // Reading -> Reading (1 -> 2): visible transient boost pulse then static 0 ticker.
        tab.value = 2;
        await tester.pump();
        final frameZero12 = await samplePixels();
        expect(diff(pixelsTab1, frameZero12), 0);
        final startElapsed12 = motion().elapsedSeconds;
        await tester.pump(const Duration(milliseconds: 60));
        expect(motion().boostActive, isTrue);
        expect(
          motion().speedMultiplier,
          closeTo(AppMotion.ambientBoostMultiplier, .02),
        );
        await tester.pump(const Duration(milliseconds: 140));
        final midElapsed12 = motion().elapsedSeconds;
        expect(midElapsed12 - startElapsed12, greaterThan(.22));
        expect(diff(frameZero12, await samplePixels()), greaterThan(0));
        await tester.pumpAndSettle();
        final settledTab2 = motion();
        expect(settledTab2.boostActive, isFalse);
        expect(settledTab2.speedMultiplier, 0.0);
        expect(tester.binding.transientCallbackCount, 0);
        final pixelsTab2 = await samplePixels();
        await tester.pump(const Duration(milliseconds: 2500));
        expect(motion().elapsedSeconds, settledTab2.elapsedSeconds);
        expect(diff(pixelsTab2, await samplePixels()), 0);

        // Reading -> Today (2 -> 0): boosted clock delta, then exact restoration to 1.0x.
        tab.value = 0;
        await tester.pump();
        final startElapsed20 = motion().elapsedSeconds;
        await tester.pump(const Duration(milliseconds: 60));
        expect(motion().boostActive, isTrue);
        expect(
          motion().speedMultiplier,
          closeTo(AppMotion.ambientBoostMultiplier, .02),
        );
        await tester.pump(const Duration(milliseconds: 140));
        expect(motion().elapsedSeconds - startElapsed20, greaterThan(.28));
        await tester.pump(const Duration(milliseconds: 450));
        final restored = motion();
        expect(restored.boostActive, isFalse);
        expect(restored.speedMultiplier, closeTo(1.0, .01));
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          motion().elapsedSeconds - restored.elapsedSeconds,
          closeTo(.200, .01),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }

      // Moons stays completely static on tab switches and settle.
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
      tab.value = 1;
      await tester.pump();
      expect(motion().boostActive, isFalse);
      expect(motion().elapsedSeconds, 0.0);
      await tester.pumpAndSettle();
      tab.value = 0;
      await tester.pump();
      expect(motion().boostActive, isFalse);
      await tester.pumpAndSettle();
      expect(motion().elapsedSeconds, 0.0);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());

      // Background/resume during active boost clears boost, accumulates 0s, never replays.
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
        await tester.pumpAndSettle();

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

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(motion().boostActive, isFalse);
        await tester.pump(const Duration(milliseconds: 100));
        if (resumeToTab == 0) {
          expect(motion().speedMultiplier, closeTo(1.0, .01));
          expect(motion().elapsedSeconds - pausedElapsed, closeTo(.100, .005));
        } else {
          expect(tester.binding.transientCallbackCount, 0);
          expect(motion().elapsedSeconds, pausedElapsed);
        }
        await tester.pumpWidget(const SizedBox());
      }

      // Degradation paths (reducedMotion, highContrast, aurora=false, hidden route): no boost & 0 tickers.
      for (final mode in [
        'reduced',
        'contrast',
        'auroraOff',
        'hidden',
      ]) {
        tab.value = 0;
        final degradeContainer = ProviderContainer(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              AppearanceSettings(
                aurora: mode != 'auroraOff',
                paperTexture: false,
                contrast: mode == 'contrast' ? 1 : 0,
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
}
