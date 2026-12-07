import 'dart:async';
import 'dart:ui' as ui;
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart';
import 'package:flutter/material.dart';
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
  for (final settings in [
    const AppearanceSettings(),
    const AppearanceSettings(glass: false),
    const AppearanceSettings(blur: false),
    const AppearanceSettings(contrast: 1),
  ]) {
    testWidgets('unsupported renderer respects material policy $settings', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(settings),
            liquidGlassSupportedProvider.overrideWithValue(false),
            liquidGlassProgramProvider.overrideWith(
              (ref) => throw StateError('must not load'),
            ),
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
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(
        filter.enabled,
        settings.glass && settings.blur && settings.contrast == 0,
      );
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

      final filter = (await mount()).filter!;
      expect(identical(filter, previous), isFalse);
      expect(identical((await mount()).filter, filter), isTrue);
      previous = filter;

      if (blur > 0) {
        expect(filter.debugShortDescription, endsWith(' -> shader'));
      } else {
        expect(filter.debugShortDescription, 'shader');
        final paused = await mount(suspended: true);
        expect(paused.enabled, isFalse);
        expect(paused.filter, _zeroBlur);
        expect(identical((await mount()).filter, filter), isTrue);

        final contrast = await mount(highContrast: true);
        expect(contrast.enabled, isFalse);
        expect(contrast.filter, _zeroBlur);
        final resumed = await mount();
        expect(resumed.enabled, isTrue);
        expect(resumed.filter!.debugShortDescription, 'shader');
        expect(identical(resumed.filter, filter), isFalse);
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
      expect(filter.filter, _zeroBlur);
      expect((filter.child! as ColoredBox).color.a, highContrast ? 1 : 0);
      expect(find.text('foreground'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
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
