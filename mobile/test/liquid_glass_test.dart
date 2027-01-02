import 'dart:async';
import 'dart:ui' as ui;
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'system contrast is opaque and reduced motion retains static blur',
    (tester) async {
      for (final highContrast in [false, true]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentAppearanceProvider.overrideWithValue(
                const AppearanceSettings(),
              ),
              liquidGlassSupportedProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  highContrast: highContrast,
                  disableAnimations: true,
                ),
                child: const SizedBox(
                  width: 240,
                  height: 60,
                  child: LiquidGlassSurface(child: Text('foreground')),
                ),
              ),
            ),
          ),
        );
        expect(
          tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
          !highContrast,
        );
      }
    },
  );
  for (final mode in ['normal', 'glass-off', 'blur-off', 'system-contrast']) {
    testWidgets('unsupported renderer respects material policy $mode', (
      tester,
    ) async {
      final settings = AppearanceSettings(
        glass: mode != 'glass-off',
        blur: mode != 'blur-off',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(settings),
            liquidGlassSupportedProvider.overrideWithValue(false),
            liquidGlassProgramProvider.overrideWith(
              (ref) => throw StateError('must not load'),
            ),
          ],
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(highContrast: mode == 'system-contrast'),
              child: const SizedBox(
                width: 240,
                height: 60,
                child: LiquidGlassSurface(child: Text('foreground')),
              ),
            ),
          ),
        ),
      );
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.enabled, mode == 'normal');
      expect(find.text('foreground'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('loading and failed program retain blur and foreground', (
    tester,
  ) async {
    final completer = Completer<ui.FragmentProgram>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentAppearanceProvider.overrideWithValue(
            const AppearanceSettings(),
          ),
          liquidGlassSupportedProvider.overrideWithValue(true),
          liquidGlassProgramProvider.overrideWith((ref) => completer.future),
        ],
        child: const MaterialApp(
          home: SizedBox(
            width: 240,
            height: 60,
            child: LiquidGlassSurface(child: Text('foreground')),
          ),
        ),
      ),
    );
    expect(
      tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
      isTrue,
    );
    completer.completeError(StateError('synthetic load failure'));
    await tester.pumpAndSettle();
    expect(find.text('foreground'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'BackdropSuspensionScope disables LiquidGlassSurface filter while staying translucent',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(),
            ),
            liquidGlassSupportedProvider.overrideWithValue(false),
          ],
          child: const MaterialApp(
            home: BackdropSuspensionScope(
              suspended: true,
              child: SizedBox(
                width: 240,
                height: 60,
                child: LiquidGlassSurface(
                  blurKey: ValueKey('scoped-glass'),
                  child: Text('foreground'),
                ),
              ),
            ),
          ),
        ),
      );
      final filter = tester.widget<BackdropFilter>(
        find.byKey(const ValueKey('scoped-glass')),
      );
      expect(filter.enabled, isFalse);
      final box = filter.child! as ColoredBox;
      expect(box.color, Colors.transparent);
      expect(find.text('foreground'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BackdropSuspensionAnimation tracks active animation values and respects outer suspension',
    (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(milliseconds: 200),
      );
      addTearDown(controller.dispose);
      Future<void> mount({required bool outerSuspended}) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentAppearanceProvider.overrideWithValue(
                const AppearanceSettings(),
              ),
              liquidGlassSupportedProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              home: BackdropSuspensionScope(
                suspended: outerSuspended,
                child: BackdropSuspensionAnimation(
                  animation: controller,
                  child: const SizedBox(
                    width: 240,
                    height: 60,
                    child: LiquidGlassSurface(
                      blurKey: ValueKey('anim-glass'),
                      child: Text('foreground'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await mount(outerSuspended: false);
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('anim-glass')))
            .enabled,
        isTrue,
      );

      controller.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('anim-glass')))
            .enabled,
        isFalse,
      );

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('anim-glass')))
            .enabled,
        isTrue,
      );

      controller.value = 0.5;
      await tester.pump();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('anim-glass')))
            .enabled,
        isFalse,
      );

      controller.value = 1.0;
      await tester.pump();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('anim-glass')))
            .enabled,
        isTrue,
      );

      await mount(outerSuspended: true);
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('anim-glass')))
            .enabled,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BackdropTransitionBuilder suspends outgoing and incoming routes across push and pop',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(),
            ),
            liquidGlassSupportedProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    const SizedBox(
                      width: 240,
                      height: 60,
                      child: LiquidGlassSurface(
                        blurKey: ValueKey('route-a-glass'),
                        child: Text('Route A'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(
                            body: SizedBox(
                              width: 240,
                              height: 60,
                              child: LiquidGlassSurface(
                                blurKey: ValueKey('route-b-glass'),
                                child: Text('Route B'),
                              ),
                            ),
                          ),
                        ),
                      ),
                      child: const Text('Push B'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('route-a-glass')))
            .enabled,
        isTrue,
      );

      await tester.tap(find.text('Push B'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester
            .widget<BackdropFilter>(
              find.byKey(const ValueKey('route-a-glass'), skipOffstage: false),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('route-b-glass')))
            .enabled,
        isFalse,
      );

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('route-b-glass')))
            .enabled,
        isTrue,
      );

      Navigator.of(tester.element(find.text('Route B'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        tester
            .widget<BackdropFilter>(
              find.byKey(const ValueKey('route-a-glass'), skipOffstage: false),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<BackdropFilter>(
              find.byKey(const ValueKey('route-b-glass'), skipOffstage: false),
            )
            .enabled,
        isFalse,
      );

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(find.byKey(const ValueKey('route-a-glass')))
            .enabled,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shader filter is reused until its size or optics change', (
    tester,
  ) async {
    final program = await tester.runAsync(
      () => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
    );
    expect(program, isNotNull);

    final sizesAndOptics = [
      (const Size(240, 60), 28.0, 14.0, 5.0, 10.0),
      (const Size(260, 60), 28.0, 14.0, 5.0, 10.0),
      (const Size(260, 64), 28.0, 14.0, 5.0, 10.0),
      (const Size(260, 64), 30.0, 14.0, 5.0, 10.0),
      (const Size(260, 64), 30.0, 12.0, 5.0, 10.0),
      (const Size(260, 64), 30.0, 12.0, 3.0, 10.0),
      (const Size(260, 64), 30.0, 12.0, 3.0, 0.0),
    ];
    ui.ImageFilter? previous;
    for (final (size, radius, edgeDepth, refraction, blur) in sizesAndOptics) {
      Future<BackdropFilter> mount({
        bool suspended = false,
        bool highContrast = false,
      }) => _pumpSurface(
        tester,
        program: program!,
        size: size,
        radius: radius,
        edgeDepth: edgeDepth,
        refraction: refraction,
        blur: blur,
        suspended: suspended,
        highContrast: highContrast,
      );

      final first = await mount();
      final Matcher description = blur > 0
          ? endsWith(' -> shader')
          : equals('shader');
      final filter = _expectShaderFilter(tester, first, description);
      expect(identical(filter, previous), isFalse);
      final second = await mount();
      expect(
        identical(_expectShaderFilter(tester, second, description), filter),
        isTrue,
      );
      previous = filter;

      if (blur == 0) {
        final paused = await mount(suspended: true);
        expect(paused.enabled, isFalse);
        expect(paused.filterConfig!.filter, _zeroBlur);
        final afterPause = await mount();
        expect(
          _expectShaderFilter(tester, afterPause, description),
          same(filter),
        );

        final contrast = await mount(highContrast: true);
        expect(contrast.enabled, isFalse);
        expect(contrast.filterConfig!.filter, _zeroBlur);
        final resumed = await mount();
        expect(resumed.enabled, isTrue);
        expect(
          _expectShaderFilter(tester, resumed, description),
          isNot(same(filter)),
        );
      }
      expect(tester.takeException(), isNull);
    }
  }, skip: !ui.ImageFilter.isShaderFilterSupported);

  testWidgets('zero blur respects suspension and contrast without shaders', (
    tester,
  ) async {
    expect(AppLiquidGlass.dockLensBlur, 0.0);
    for (final (suspended, highContrast) in [
      (false, false),
      (true, false),
      (false, true),
    ]) {
      final filter = await _pumpSurface(
        tester,
        blur: 0,
        suspended: suspended,
        highContrast: highContrast,
      );
      expect(filter.enabled, !suspended && !highContrast);
      expect(filter.filterConfig!.filter, _zeroBlur);
      expect((filter.child! as ColoredBox).color.a, highContrast ? 1 : 0);
      expect(find.text('foreground'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  test('LiquidGlassSurface defaults match the AppLiquidGlass contract', () {
    const surface = LiquidGlassSurface(child: SizedBox());
    expect(surface.radius, AppLiquidGlass.radius);
    expect(surface.blur, AppLiquidGlass.blur);
    expect(surface.edgeDepth, AppLiquidGlass.edgeDepth);
    expect(surface.refraction, AppLiquidGlass.refraction);
    expect(surface.dispersion, 0.0);
    expect(surface.saturation, 1.0);
    expect(surface.gain, 1.0);
    expect(surface.tint, Colors.transparent);
    expect(surface.rimLineWidth, AppLiquidGlass.rimLineWidth);
    expect(surface.rimShine, 0.0);
    expect(surface.rimGlowWidth, AppLiquidGlass.rimGlowWidth);
    expect(surface.rimStyle, LiquidGlassRimStyle.diagonal);
    expect(surface.zoom, 1.0);
  });

  test('LiquidGlassSurface rejects out-of-bounds optical parameters', () {
    final invalid = <Widget Function()>[
      () => LiquidGlassSurface(radius: -1, child: const SizedBox()),
      () => LiquidGlassSurface(blur: -1, child: const SizedBox()),
      () => LiquidGlassSurface(edgeDepth: 0, child: const SizedBox()),
      () => LiquidGlassSurface(edgeDepth: -1, child: const SizedBox()),
      () => LiquidGlassSurface(refraction: -1, child: const SizedBox()),
      () => LiquidGlassSurface(dispersion: -0.1, child: const SizedBox()),
      () => LiquidGlassSurface(saturation: -0.1, child: const SizedBox()),
      () => LiquidGlassSurface(gain: -0.1, child: const SizedBox()),
      () => LiquidGlassSurface(rimLineWidth: 0, child: const SizedBox()),
      () => LiquidGlassSurface(rimShine: -0.1, child: const SizedBox()),
      () => LiquidGlassSurface(rimGlowWidth: 0, child: const SizedBox()),
      () => LiquidGlassSurface(zoom: 0, child: const SizedBox()),
      () => LiquidGlassSurface(zoom: -1, child: const SizedBox()),
    ];
    for (final build in invalid) {
      expect(build, throwsAssertionError);
    }
  });

  test('LiquidGlassRimStyle indices match the shader u_rimLight.w modes', () {
    expect(LiquidGlassRimStyle.diagonal.index, 0);
    expect(LiquidGlassRimStyle.alongTopBottom.index, 1);
    expect(LiquidGlassRimStyle.liftedLens.index, 2);
    expect(LiquidGlassRimStyle.values.length, 3);
  });

  test('AppLiquidGlass tokens preserve legacy and Glisse dock contracts', () {
    expect(AppLiquidGlass.blur, 10.0);
    expect(AppLiquidGlass.radius, 28.0);
    expect(AppLiquidGlass.dockLensBlur, 0.0);

    expect(AppLiquidGlass.dockBlur, 11.0);
    expect(AppLiquidGlass.dockEdgeDepth, greaterThan(0.0));
    expect(AppLiquidGlass.dockRefraction, greaterThan(0.0));
    expect(AppLiquidGlass.dockDispersion, greaterThan(0.0));
    expect(AppLiquidGlass.rimLineWidth, greaterThan(0.0));
    expect(AppLiquidGlass.rimGlowWidth, greaterThan(0.0));

    expect(
      AppLiquidGlass.dockSaturation(false),
      greaterThan(AppLiquidGlass.dockSaturation(true)),
    );
    expect(AppLiquidGlass.dockSaturation(false), greaterThan(1.0));
    expect(AppLiquidGlass.dockSaturation(true), greaterThan(1.0));

    expect(
      AppLiquidGlass.dockGain(true),
      greaterThanOrEqualTo(AppLiquidGlass.dockGain(false)),
    );
    expect(AppLiquidGlass.dockGain(false), greaterThanOrEqualTo(1.0));
    expect(AppLiquidGlass.dockGain(true), greaterThanOrEqualTo(1.0));

    expect(AppLiquidGlass.dockTint(false).a, greaterThan(0.0));
    expect(AppLiquidGlass.dockTint(false).a, lessThan(1.0));
    expect(AppLiquidGlass.dockTint(true).a, greaterThan(0.0));
    expect(AppLiquidGlass.dockTint(true).a, lessThan(1.0));

    expect(
      AppLiquidGlass.dockRimShine(false),
      greaterThan(AppLiquidGlass.dockRimShine(true)),
    );
    expect(AppLiquidGlass.dockRimShine(false), greaterThan(0.0));
    expect(AppLiquidGlass.dockRimShine(true), greaterThan(0.0));

    expect(AppLiquidGlass.liftedLensEdgeDepth, greaterThan(0.0));
    expect(AppLiquidGlass.liftedLensRefraction, greaterThan(0.0));
    expect(AppLiquidGlass.liftedLensDispersion, greaterThan(0.0));
    expect(AppLiquidGlass.liftedLensZoom, greaterThan(1.0));
    expect(AppLiquidGlass.liftedLensGrowX, greaterThan(0.0));
    expect(AppLiquidGlass.liftedLensGrowY, greaterThan(0.0));

    expect(
      AppLiquidGlass.liftedLensRimShine(false),
      greaterThan(AppLiquidGlass.liftedLensRimShine(true)),
    );
    expect(AppLiquidGlass.liftedLensRimShine(false), greaterThan(0.0));
    expect(AppLiquidGlass.liftedLensRimShine(true), greaterThan(0.0));

    expect(
      AppLiquidGlass.dockRestingSelection(false).a,
      lessThan(AppLiquidGlass.dockRestingSelection(true).a),
    );
    expect(AppLiquidGlass.dockRestingSelection(false).a, greaterThan(0.0));
    expect(AppLiquidGlass.dockRestingSelection(false).a, lessThan(1.0));
    expect(AppLiquidGlass.dockRestingSelection(true).a, greaterThan(0.0));
    expect(AppLiquidGlass.dockRestingSelection(true).a, lessThan(1.0));
    expect(AppLiquidGlass.dockRestingSelection(false).a, .075);
    expect(AppLiquidGlass.dockRestingSelection(true).a, .12);
    expect(AppLiquidGlass.liftedLensBorder(false, 1).a, .045);
    expect(AppLiquidGlass.liftedLensBorder(true, 1).a, .22);
    final lightShadows = AppLiquidGlass.liftedLensShadows(false, 1);
    final darkShadows = AppLiquidGlass.liftedLensShadows(true, 1);
    expect(lightShadows.map((shadow) => shadow.color.a), [.045, .16]);
    expect(darkShadows.map((shadow) => shadow.color.a), [.34]);
    expect(lightShadows.last.blurRadius, 16);
    expect(lightShadows.last.offset, const Offset(0, 6));
  });

  testWidgets('graceful fallback renders Glisse dock and lens presets', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      for (final (suspended, highContrast) in [
        (false, false),
        (true, false),
        (false, true),
      ]) {
        final dock = await _pumpSurface(
          tester,
          blur: AppLiquidGlass.dockBlur,
          edgeDepth: AppLiquidGlass.dockEdgeDepth,
          refraction: AppLiquidGlass.dockRefraction,
          dispersion: AppLiquidGlass.dockDispersion,
          saturation: AppLiquidGlass.dockSaturation(dark),
          gain: AppLiquidGlass.dockGain(dark),
          tint: AppLiquidGlass.dockTint(dark),
          rimShine: AppLiquidGlass.dockRimShine(dark),
          rimStyle: LiquidGlassRimStyle.alongTopBottom,
          suspended: suspended,
          highContrast: highContrast,
        );
        expect(dock.enabled, !suspended && !highContrast);
        expect((dock.child! as ColoredBox).color.a, highContrast ? 1 : 0);
        expect(find.text('foreground'), findsOneWidget);
        expect(tester.takeException(), isNull);

        final lens = await _pumpSurface(
          tester,
          blur: 0.0,
          edgeDepth: AppLiquidGlass.liftedLensEdgeDepth,
          refraction: AppLiquidGlass.liftedLensRefraction,
          dispersion: AppLiquidGlass.liftedLensDispersion,
          rimShine: AppLiquidGlass.liftedLensRimShine(dark),
          rimStyle: LiquidGlassRimStyle.liftedLens,
          zoom: AppLiquidGlass.liftedLensZoom,
          suspended: suspended,
          highContrast: highContrast,
        );
        expect(lens.enabled, !suspended && !highContrast);
        expect((lens.child! as ColoredBox).color.a, highContrast ? 1 : 0);
        expect(find.text('foreground'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
    'per-parameter shader filter cache invalidates across every optical uniform',
    (tester) async {
      final program = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
      );
      expect(program, isNotNull);

      var dispersion = 0.0;
      var saturation = 1.0;
      var gain = 1.0;
      var tint = Colors.transparent;
      var rimLineWidth = AppLiquidGlass.rimLineWidth;
      var rimShine = 0.2;
      var rimGlowWidth = AppLiquidGlass.rimGlowWidth;
      var rimStyle = LiquidGlassRimStyle.diagonal;
      var zoom = 1.0;
      var blur = 10.0;

      Future<BackdropFilter> mount() => _pumpSurface(
        tester,
        program: program!,
        blur: blur,
        dispersion: dispersion,
        saturation: saturation,
        gain: gain,
        tint: tint,
        rimLineWidth: rimLineWidth,
        rimShine: rimShine,
        rimGlowWidth: rimGlowWidth,
        rimStyle: rimStyle,
        zoom: zoom,
        suspended: false,
        highContrast: false,
      );

      ui.ImageFilter? previous;
      Future<void> step(Matcher description) async {
        final first = await mount();
        final filter = _expectShaderFilter(tester, first, description);
        expect(identical(filter, previous), isFalse);
        final second = await mount();
        expect(_expectShaderFilter(tester, second, description), same(filter));
        expect(tester.takeException(), isNull);
        previous = filter;
      }

      final composed = endsWith(' -> shader');
      await step(composed);

      dispersion = 0.12;
      await step(composed);

      saturation = 1.95;
      await step(composed);

      gain = 1.1;
      await step(composed);

      tint = AppLiquidGlass.dockTint(false);
      await step(composed);
      tint = AppLiquidGlass.dockTint(true);
      await step(composed);

      rimLineWidth = 2.0;
      await step(composed);

      rimShine = 0.5;
      await step(composed);

      rimGlowWidth = 9.0;
      await step(composed);

      rimStyle = LiquidGlassRimStyle.alongTopBottom;
      await step(composed);
      rimStyle = LiquidGlassRimStyle.liftedLens;
      await step(composed);

      zoom = AppLiquidGlass.liftedLensZoom;
      await step(composed);

      blur = 0.0;
      await step(equals('shader'));
      zoom = 1.0;
      await step(equals('shader'));
    },
    skip: !ui.ImageFilter.isShaderFilterSupported,
  );

  testWidgets(
    'Impeller dock preset reuses its filter and invalidates between modes',
    (tester) async {
      final program = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
      );
      expect(program, isNotNull);

      Future<BackdropFilter> mount({required bool dark}) => _pumpSurface(
        tester,
        program: program!,
        blur: AppLiquidGlass.dockBlur,
        edgeDepth: AppLiquidGlass.dockEdgeDepth,
        refraction: AppLiquidGlass.dockRefraction,
        dispersion: AppLiquidGlass.dockDispersion,
        saturation: AppLiquidGlass.dockSaturation(dark),
        gain: AppLiquidGlass.dockGain(dark),
        tint: AppLiquidGlass.dockTint(dark),
        rimShine: AppLiquidGlass.dockRimShine(dark),
        rimStyle: LiquidGlassRimStyle.alongTopBottom,
        suspended: false,
        highContrast: false,
      );

      final lightFilter = await mount(dark: false);
      expect(lightFilter.enabled, isTrue);
      final description = endsWith(' -> shader');
      final light = _expectShaderFilter(tester, lightFilter, description);
      final lightAgain = await mount(dark: false);
      expect(_expectShaderFilter(tester, lightAgain, description), same(light));

      final darkFilter = await mount(dark: true);
      expect(darkFilter.enabled, isTrue);
      expect(
        _expectShaderFilter(tester, darkFilter, description),
        isNot(same(light)),
      );
      expect(tester.takeException(), isNull);
    },
    skip: !ui.ImageFilter.isShaderFilterSupported,
  );

  testWidgets(
    'Impeller lifted lens preset reuses its filter and invalidates between modes',
    (tester) async {
      final program = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
      );
      expect(program, isNotNull);

      Future<BackdropFilter> mount({required bool dark}) => _pumpSurface(
        tester,
        program: program!,
        blur: 0.0,
        edgeDepth: AppLiquidGlass.liftedLensEdgeDepth,
        refraction: AppLiquidGlass.liftedLensRefraction,
        dispersion: AppLiquidGlass.liftedLensDispersion,
        rimShine: AppLiquidGlass.liftedLensRimShine(dark),
        rimStyle: LiquidGlassRimStyle.liftedLens,
        zoom: AppLiquidGlass.liftedLensZoom,
        suspended: false,
        highContrast: false,
      );

      final lightFilter = await mount(dark: false);
      expect(lightFilter.enabled, isTrue);
      final description = equals('shader');
      final light = _expectShaderFilter(tester, lightFilter, description);
      final lightAgain = await mount(dark: false);
      expect(_expectShaderFilter(tester, lightAgain, description), same(light));

      final darkFilter = await mount(dark: true);
      expect(darkFilter.enabled, isTrue);
      expect(
        _expectShaderFilter(tester, darkFilter, description),
        isNot(same(light)),
      );
      expect(tester.takeException(), isNull);
    },
    skip: !ui.ImageFilter.isShaderFilterSupported,
  );

  testWidgets(
    'Impeller filter cache tracks paint offset and capture pixel ratio',
    (tester) async {
      final program = (await tester.runAsync(
        () => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
      ))!;
      final capture = GlobalKey();
      const surface = LiquidGlassSurface(blur: 0, child: SizedBox.expand());

      Future<ui.ImageFilter> mount(double left, double ratio) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentAppearanceProvider.overrideWithValue(
                const AppearanceSettings(),
              ),
              liquidGlassProgramProvider.overrideWith((ref) async => program),
            ],
            child: MaterialApp(
              home: Center(
                child: SizedBox(
                  width: 320,
                  height: 440,
                  child: LiquidGlassCaptureScope(
                    boundaryKey: capture,
                    pixelRatio: ratio,
                    child: RepaintBoundary(
                      key: capture,
                      child: Stack(
                        children: [
                          const Positioned.fill(
                            child: ColoredBox(color: Colors.blue),
                          ),
                          Positioned(
                            left: left,
                            top: 300,
                            width: 120,
                            height: 60,
                            child: surface,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final widget = tester.widget<BackdropFilter>(
          find.byType(BackdropFilter),
        );
        return _expectShaderFilter(tester, widget, equals('shader'));
      }

      final first = await mount(50, 1);
      expect(await mount(50, 1), same(first));
      final moved = await mount(75, 1);
      expect(moved, isNot(same(first)));
      expect(await mount(75, 1), same(moved));
      final scaled = await mount(75, 2);
      expect(scaled, isNot(same(moved)));
      expect(await mount(75, 2), same(scaled));
      expect(tester.takeException(), isNull);
    },
    skip: !ui.ImageFilter.isShaderFilterSupported,
  );
}

ui.ImageFilter _expectShaderFilter(
  WidgetTester tester,
  BackdropFilter widget,
  Matcher description,
) {
  expect(widget.filter, isNull);
  expect(widget.filterConfig!.debugShortDescription, description);
  final renderFilter = tester.renderObject<RenderBackdropFilter>(
    find.byType(BackdropFilter),
  );
  final filter = renderFilter.layer?.filter;
  expect(filter?.debugShortDescription, description);
  return filter!;
}

final _zeroBlur = ui.ImageFilter.blur(
  sigmaX: 0,
  sigmaY: 0,
  tileMode: ui.TileMode.clamp,
);

Future<BackdropFilter> _pumpSurface(
  WidgetTester tester, {
  ui.FragmentProgram? program,
  Size size = const Size(240, 60),
  double radius = AppLiquidGlass.radius,
  double edgeDepth = AppLiquidGlass.edgeDepth,
  double refraction = AppLiquidGlass.refraction,
  required double blur,
  required bool suspended,
  required bool highContrast,
  double dispersion = 0.0,
  double saturation = 1.0,
  double gain = 1.0,
  Color tint = Colors.transparent,
  double rimLineWidth = AppLiquidGlass.rimLineWidth,
  double rimShine = 0.0,
  double rimGlowWidth = AppLiquidGlass.rimGlowWidth,
  LiquidGlassRimStyle rimStyle = LiquidGlassRimStyle.diagonal,
  double zoom = 1.0,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentAppearanceProvider.overrideWithValue(const AppearanceSettings()),
        liquidGlassSupportedProvider.overrideWithValue(program != null),
        liquidGlassProgramProvider.overrideWith((ref) async => program!),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(highContrast: highContrast),
          child: BackdropSuspensionScope(
            suspended: suspended,
            child: Center(
              child: SizedBox.fromSize(
                size: size,
                child: LiquidGlassSurface(
                  radius: radius,
                  edgeDepth: edgeDepth,
                  refraction: refraction,
                  blur: blur,
                  dispersion: dispersion,
                  saturation: saturation,
                  gain: gain,
                  tint: tint,
                  rimLineWidth: rimLineWidth,
                  rimShine: rimShine,
                  rimGlowWidth: rimGlowWidth,
                  rimStyle: rimStyle,
                  zoom: zoom,
                  child: const Text('foreground'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.widget<BackdropFilter>(find.byType(BackdropFilter));
}
