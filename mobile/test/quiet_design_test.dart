import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/acrylic_surface.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'ui_test.dart' show app;
import 'schedule_test.dart' show MemoryRepository;
import 'week_grid_test.dart' show weeklyPreviewData;

void main() {
  testWidgets('quiet card keeps inset and foreground without clipping', (
    tester,
  ) async {
    const margin = EdgeInsets.fromLTRB(7, 11, 13, 17);
    const foreground = Color(0xff123456);
    const content = ValueKey('quiet-card-content');
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: const ColorScheme.light(onSurface: foreground),
          ),
          home: const Scaffold(
            body: Center(
              child: QuietCard(
                insideMargin: margin,
                child: SizedBox(key: content, width: 40, height: 30),
              ),
            ),
          ),
        ),
      ),
    );

    final card = find.byType(QuietCard);
    final child = find.byKey(content);
    for (final type in [MiuixCard, ClipRRect]) {
      expect(
        find.descendant(of: card, matching: find.byType(type)),
        findsNothing,
      );
    }
    expect(tester.getRect(card), margin.inflateRect(tester.getRect(child)));
    final context = tester.element(child);
    expect(DefaultTextStyle.of(context).style.color, foreground);
    expect(IconTheme.of(context).color, foreground);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'shared surfaces honor live accessibility/preferences dark=$dark',
      (tester) async {
        for (final mode in [
          'normal',
          'blur-off',
          'glass-off',
          'app-contrast',
          'system-contrast',
          'reduced',
        ]) {
          final settings = AppearanceSettings(
            blur: mode != 'blur-off',
            glass: mode != 'glass-off',
            contrast: mode == 'app-contrast' ? .5 : 0,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentAppearanceProvider.overrideWithValue(settings),
              ],
              child: MaterialApp(
                theme: appTheme(dark ? Brightness.dark : Brightness.light),
                home: MediaQuery(
                  data: MediaQueryData(
                    highContrast: mode == 'system-contrast',
                    disableAnimations: mode == 'reduced',
                  ),
                  child: const Scaffold(
                    body: Column(
                      children: [
                        AcrylicSurface(child: SizedBox(width: 100, height: 40)),
                        QuietSheet(child: SizedBox(width: 100, height: 40)),
                        CourseSurface(child: SizedBox(width: 100, height: 40)),
                        CourseSurface(
                          dense: true,
                          child: SizedBox(width: 100, height: 40),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final translucent = mode == 'normal' || mode == 'reduced';
          for (final filter in tester.widgetList<BackdropFilter>(
            find.byType(BackdropFilter),
          )) {
            expect(filter.enabled, translucent, reason: mode);
          }
          for (final surface in find.byType(CourseSurface).evaluate()) {
            final decorated =
                tester
                        .widgetList<DecoratedBox>(
                          find.descendant(
                            of: find.byWidget(surface.widget),
                            matching: find.byType(DecoratedBox),
                          ),
                        )
                        .first
                        .decoration
                    as BoxDecoration;
            expect(decorated.gradient != null, translucent, reason: mode);
            if (!translucent) expect(decorated.color!.a, 1, reason: mode);
          }
          expect(tester.takeException(), isNull, reason: mode);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'decorations honor switches; card style changes real course rows',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(MemoryRepository(weeklyPreviewData(DateTime.now()))),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('aurora-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('paper-grain')), findsOneWidget);
      expect(find.byKey(const ValueKey('course-color-rail')), findsWidgets);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(QuietBackdrop)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change(
            (p) =>
                p.copyWith(aurora: false, paperTexture: false, softCards: true),
          );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('aurora-0')), findsNothing);
      expect(find.byKey(const ValueKey('paper-grain')), findsNothing);
      expect(find.byKey(const ValueKey('course-color-rail')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'high contrast removes decorative layers and reduced motion settles',
    (tester) async {
      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          highContrast: true,
          reduceMotion: true,
          dark: true,
          scale: 1.5,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('paper-grain')), findsNothing);
      expect(find.byKey(const ValueKey('aurora-0')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('paper surfaces and course inks remain legible', () {
    final theme = appTheme(Brightness.light);
    expect(theme.colorScheme.surface, AppColors.paper);
    expect(theme.colorScheme.onSurface, const Color(0xFF1E2022));
    expect(theme.colorScheme.surfaceContainer, Colors.white);
  });

  for (final dark in [false, true]) {
    for (final pinned in [PinnedDockFeature.none, PinnedDockFeature.library]) {
      testWidgets(
        'dock liquid lens honors glass, blur, floating, contrast and reduced motion dark=$dark pinned=$pinned',
        (tester) async {
          for (final mode in [
            'normal',
            'reduced',
            'glass-off',
            'blur-off',
            'non-floating',
            'app-contrast',
            'system-contrast',
          ]) {
            final settings = AppearanceSettings(
              blur: mode != 'blur-off',
              glass: mode != 'glass-off',
              floating: mode != 'non-floating',
              contrast: mode == 'app-contrast' ? .5 : 0,
              pinnedDockFeature: pinned,
            );
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  currentAppearanceProvider.overrideWithValue(settings),
                ],
                child: MaterialApp(
                  theme: appTheme(dark ? Brightness.dark : Brightness.light),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      highContrast: mode == 'system-contrast',
                      disableAnimations: mode == 'reduced',
                    ),
                    child: MiuixThemeBridge(child: child!),
                  ),
                  home: Scaffold(
                    bottomNavigationBar: GlassNavigation(
                      selected: 1,
                      onSelect: (_) {},
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final dockBlur = find.byKey(const ValueKey('dock-blur'));
            final dockFilter = tester.widget<BackdropFilter>(dockBlur);
            final dockBlurred =
                mode == 'normal' || mode == 'reduced' || mode == 'glass-off';
            final liquidLens = mode == 'normal' || mode == 'reduced';
            expect(dockFilter.enabled, dockBlurred, reason: mode);

            if (liquidLens) {
              final restingLens = find.byKey(const ValueKey('dock-lens'));
              expect(restingLens, findsOneWidget, reason: mode);
              expect(
                find.descendant(
                  of: restingLens,
                  matching: find.byType(BackdropFilter),
                ),
                findsNothing,
                reason: mode,
              );
              expect(
                find.byKey(const ValueKey('dock-lifted-lens')),
                findsNothing,
                reason: mode,
              );
              final dockSurface = find.byType(LiquidGlassSurface);
              expect(dockSurface, findsOneWidget, reason: mode);
              final optics = tester.widget<LiquidGlassSurface>(dockSurface);
              expect(optics.blur, AppLiquidGlass.dockBlur, reason: mode);
              expect(
                optics.rimStyle,
                LiquidGlassRimStyle.alongTopBottom,
                reason: mode,
              );
              expect(
                optics.dispersion,
                AppLiquidGlass.dockDispersion,
                reason: mode,
              );
              expect(
                optics.rimShine,
                AppLiquidGlass.dockRimShine(dark),
                reason: mode,
              );
              expect(
                find.byKey(const ValueKey('dock-lens-fallback')),
                findsNothing,
                reason: mode,
              );
              expect(
                find.descendant(of: dockSurface, matching: dockBlur),
                findsOneWidget,
                reason: mode,
              );
              expect(
                find.descendant(of: dockSurface, matching: find.text('课表')),
                findsNothing,
                reason: mode,
              );
            } else {
              final dockBox =
                  (dockFilter.child as DecoratedBox).decoration
                      as BoxDecoration;
              expect(dockBox.gradient, isNull, reason: mode);
              if (!dockBlurred) {
                expect(dockBox.color!.a, 1, reason: mode);
              } else if (mode == 'glass-off') {
                expect(dockBox.color!.a, closeTo(.95, .001), reason: mode);
              }
              expect(
                find.byKey(const ValueKey('dock-lens')),
                findsNothing,
                reason: mode,
              );
              expect(
                find.byType(LiquidGlassSurface),
                findsNothing,
                reason: mode,
              );
              final fallback = tester.widget<DecoratedBox>(
                find.byKey(const ValueKey('dock-lens-fallback')),
              );
              final fallbackBox = fallback.decoration as BoxDecoration;
              final contrastMode =
                  mode == 'app-contrast' || mode == 'system-contrast';
              expect(fallbackBox.border != null, contrastMode, reason: mode);
            }

            for (final label in GlassNavigation.labelsFor(pinned)) {
              expect(find.text(label), findsOneWidget, reason: mode);
            }
            expect(tester.takeException(), isNull, reason: mode);
          }
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  for (final dark in [false, true]) {
    testWidgets(
      'acrylic liquidGlass variant honors policy, keeps single blurKey, bounded background and sharp foreground dark=$dark',
      (tester) async {
        for (final mode in [
          'normal',
          'reduced',
          'glass-off',
          'blur-off',
          'app-contrast',
          'system-contrast',
        ]) {
          final settings = AppearanceSettings(
            blur: mode != 'blur-off',
            glass: mode != 'glass-off',
            contrast: mode == 'app-contrast' ? .5 : 0,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentAppearanceProvider.overrideWithValue(settings),
              ],
              child: MaterialApp(
                theme: appTheme(dark ? Brightness.dark : Brightness.light),
                home: MediaQuery(
                  data: MediaQueryData(
                    highContrast: mode == 'system-contrast',
                    disableAnimations: mode == 'reduced',
                  ),
                  child: Scaffold(
                    body: SizedBox(
                      width: 320,
                      height: 480,
                      child: ListView(
                        children: const [
                          AcrylicSurface(
                            key: ValueKey('plain-acrylic-surface'),
                            blurKey: ValueKey('plain-acrylic-blur'),
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('普通亚克力'),
                            ),
                          ),
                          AcrylicSurface(
                            key: ValueKey('liquid-acrylic-surface'),
                            liquidGlass: true,
                            child: Padding(
                              padding: EdgeInsets.all(22),
                              child: Text('微折射焦点卡'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final translucent = mode == 'normal' || mode == 'reduced';
          final plainFinder = find.byKey(
            const ValueKey('plain-acrylic-surface'),
          );
          final focusFinder = find.byKey(
            const ValueKey('liquid-acrylic-surface'),
          );

          expect(
            find.descendant(
              of: plainFinder,
              matching: find.byType(LiquidGlassSurface),
            ),
            findsNothing,
            reason: mode,
          );
          final plainBlur = find.descendant(
            of: plainFinder,
            matching: find.byKey(const ValueKey('plain-acrylic-blur')),
          );
          expect(plainBlur, findsOneWidget, reason: mode);
          expect(
            tester.widget<BackdropFilter>(plainBlur).enabled,
            translucent,
            reason: mode,
          );

          final focusBackdrop = find.descendant(
            of: focusFinder,
            matching: find.byType(BackdropFilter),
          );
          expect(focusBackdrop, findsOneWidget, reason: mode);
          final focusBlur = find.descendant(
            of: focusFinder,
            matching: find.byKey(const ValueKey('focus-acrylic-blur')),
          );
          expect(focusBlur, findsOneWidget, reason: mode);
          expect(
            tester.widget<BackdropFilter>(focusBlur).enabled,
            translucent,
            reason: mode,
          );

          final boxes = tester
              .widgetList<DecoratedBox>(
                find.descendant(
                  of: focusFinder,
                  matching: find.byType(DecoratedBox),
                ),
              )
              .toList();
          expect(boxes.length, 2, reason: mode);
          final outerBox = boxes.first.decoration as BoxDecoration;
          final foregroundBox = boxes.last.decoration as BoxDecoration;

          if (translucent) {
            final glassFinder = find.descendant(
              of: focusFinder,
              matching: find.byType(LiquidGlassSurface),
            );
            expect(glassFinder, findsOneWidget, reason: mode);
            final glass = tester.widget<LiquidGlassSurface>(glassFinder);
            expect(glass.radius, AppRadius.focus, reason: mode);
            expect(glass.blur, AppSurface.focusBlur, reason: mode);
            expect(
              glass.edgeDepth,
              AppLiquidGlass.focusEdgeDepth,
              reason: mode,
            );
            expect(
              glass.refraction,
              AppLiquidGlass.focusRefraction,
              reason: mode,
            );
            expect(
              glass.blurKey,
              const ValueKey('focus-acrylic-blur'),
              reason: mode,
            );

            final glassSize = tester.getSize(glassFinder);
            final focusSize = tester.getSize(focusFinder);
            expect(glassSize.width, closeTo(320, .1), reason: mode);
            expect(glassSize.height.isFinite, isTrue, reason: mode);
            expect(glassSize.height, greaterThan(0), reason: mode);
            expect(
              glassSize.height,
              closeTo(focusSize.height, .1),
              reason: mode,
            );

            expect(
              find.descendant(of: glassFinder, matching: find.text('微折射焦点卡')),
              findsNothing,
              reason: mode,
            );
            expect(
              find.descendant(of: focusBackdrop, matching: find.text('微折射焦点卡')),
              findsNothing,
              reason: mode,
            );
            expect(outerBox.boxShadow, isNotEmpty, reason: mode);
            expect(foregroundBox.gradient, isNotNull, reason: mode);
            expect(foregroundBox.color, isNull, reason: mode);
            expect(foregroundBox.border, isNotNull, reason: mode);
          } else {
            expect(find.byType(LiquidGlassSurface), findsNothing, reason: mode);
            expect(outerBox.boxShadow, isNull, reason: mode);
            expect(foregroundBox.gradient, isNull, reason: mode);
            expect(foregroundBox.color!.a, 1, reason: mode);
            expect(foregroundBox.border, isNotNull, reason: mode);
          }

          expect(find.text('微折射焦点卡'), findsOneWidget, reason: mode);
          expect(tester.takeException(), isNull, reason: mode);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
