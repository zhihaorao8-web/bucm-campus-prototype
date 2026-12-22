import 'dart:math' as math;

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/design/app_palette.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/library_seats.dart';
import 'package:campus_schedule/ui/common/acrylic_surface.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart';
import 'package:campus_schedule/ui/library/library_seat_palette.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

double _toLinear(double channel) => channel <= 0.04045
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color color) =>
    0.2126 * _toLinear(color.r) +
    0.7152 * _toLinear(color.g) +
    0.0722 * _toLinear(color.b);

/// Standard WCAG 2.2 contrast ratio between two opaque colors.
double _contrastRatio(Color foreground, Color background) {
  final effectiveFg = foreground.a < 1.0
      ? Color.alphaBlend(foreground, background)
      : foreground;
  final l1 = _relativeLuminance(effectiveFg);
  final l2 = _relativeLuminance(background);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('WCAG 2.2 AA default ColorScheme and MiuixThemeBridge contrast', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final label = brightness == Brightness.dark ? 'dark' : 'light';
      test('default $label ColorScheme text pairs meet >= 4.5:1', () {
        final theme = appTheme(brightness);
        final colors = theme.colorScheme;

        final pairs = <(String, Color, Color)>[
          ('onPrimary on primary', colors.onPrimary, colors.primary),
          ('primary on surface', colors.primary, colors.surface),
          (
            'primary on surfaceContainer',
            colors.primary,
            colors.surfaceContainer,
          ),
          (
            'primary on surfaceContainerHighest',
            colors.primary,
            colors.surfaceContainerHighest,
          ),
          (
            'onPrimaryContainer on primaryContainer',
            colors.onPrimaryContainer,
            colors.primaryContainer,
          ),
          ('onSurface on surface', colors.onSurface, colors.surface),
          (
            'onSurface on surfaceContainer',
            colors.onSurface,
            colors.surfaceContainer,
          ),
          (
            'onSurface on surfaceContainerHighest',
            colors.onSurface,
            colors.surfaceContainerHighest,
          ),
          (
            'onSurfaceVariant on surface',
            colors.onSurfaceVariant,
            colors.surface,
          ),
          (
            'onSurfaceVariant on surfaceContainer',
            colors.onSurfaceVariant,
            colors.surfaceContainer,
          ),
          (
            'onSurfaceVariant on surfaceContainerHighest',
            colors.onSurfaceVariant,
            colors.surfaceContainerHighest,
          ),
          ('onError on error', colors.onError, colors.error),
          (
            'onInverseSurface on inverseSurface',
            colors.onInverseSurface,
            colors.inverseSurface,
          ),
        ];

        for (final (name, fg, bg) in pairs) {
          final ratio = _contrastRatio(fg, bg);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '$label $name contrast is ${ratio.toStringAsFixed(2)}:1 '
                '(expected >= 4.5:1)',
          );
        }
      });

      testWidgets(
        '$label MiuixThemeBridge and showAppNotice propagate AA tokens',
        (tester) async {
          late MiuixColors bridged;
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(brightness),
              home: MiuixThemeBridge(
                child: Builder(
                  builder: (context) {
                    bridged = MiuixTheme.of(context).colors;
                    return Scaffold(
                      body: ElevatedButton(
                        onPressed: () =>
                            showAppNotice(context, 'Saved', success: true),
                        child: const Text('Show'),
                      ),
                    );
                  },
                ),
              ),
            ),
          );

          final expected = appTheme(brightness).colorScheme;
          expect(bridged.primary, expected.primary);
          expect(bridged.onPrimary, expected.onPrimary);
          expect(bridged.primaryContainer, expected.primaryContainer);
          expect(bridged.onPrimaryContainer, expected.onPrimaryContainer);
          expect(bridged.onSurfaceVariantSummary, expected.onSurfaceVariant);

          expect(
            _contrastRatio(bridged.onPrimary, bridged.primary),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            _contrastRatio(
              bridged.onPrimaryContainer,
              bridged.primaryContainer,
            ),
            greaterThanOrEqualTo(4.5),
          );

          await tester.tap(find.text('Show'));
          await tester.pump();
          final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
          expect(snackBar.backgroundColor, expected.primaryContainer);
          final noticeText = tester.widget<Text>(find.text('Saved'));
          expect(noticeText.style?.color, expected.onPrimaryContainer);
          expect(
            _contrastRatio(
              noticeText.style!.color!,
              snackBar.backgroundColor!,
            ),
            greaterThanOrEqualTo(4.5),
          );
        },
      );
    }
  });

  group('WCAG 2.2 AA course palette and overflow ink contrast', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final label = brightness == Brightness.dark ? 'dark' : 'light';
      testWidgets(
        '$label AppColors.courseInk meets >= 4.5:1 for indexes 0..20',
        (tester) async {
          late BuildContext ctx;
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(brightness),
              home: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );

          for (var index = 0; index <= 20; index++) {
            final bg = AppColors.courseAt(ctx, index);
            final fg = AppColors.courseInk(ctx, index);
            final ratio = _contrastRatio(fg, bg);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '$label course[$index] contrast is '
                  '${ratio.toStringAsFixed(2)}:1 (expected >= 4.5:1)',
            );
          }
        },
      );

      testWidgets(
        '$label AppColors.courseInk honors AppVisualPolicy.highContrast',
        (tester) async {
          late BuildContext inAppHighContrastCtx;
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(
                brightness,
                settings: const AppearanceSettings(contrast: 0.5),
              ),
              home: Builder(
                builder: (context) {
                  inAppHighContrastCtx = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          final onSurface = Theme.of(inAppHighContrastCtx).colorScheme.onSurface;
          expect(AppVisualPolicy.highContrastOf(inAppHighContrastCtx), isTrue);
          expect(AppColors.courseInk(inAppHighContrastCtx, 0), onSurface);
          expect(AppColors.courseInk(inAppHighContrastCtx, 7), onSurface);

          late BuildContext systemHighContrastCtx;
          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(highContrast: true),
              child: MaterialApp(
                theme: appTheme(brightness),
                home: Builder(
                  builder: (context) {
                    systemHighContrastCtx = context;
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
          );
          expect(
            AppColors.courseInk(systemHighContrastCtx, 7),
            Theme.of(systemHighContrastCtx).colorScheme.onSurface,
          );
        },
      );
    }
  });

  group('WCAG 2.2 AA LibrarySeatPalette contrast', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final label = brightness == Brightness.dark ? 'dark' : 'light';
      testWidgets(
        '$label LibrarySeatPalette.toneOf meets >= 4.5:1 text and >= 3:1 dot',
        (tester) async {
          late BuildContext ctx;
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(brightness),
              home: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );

          final baseSurface = Theme.of(ctx).colorScheme.surfaceContainer;
          for (final status in LibrarySeatStatus.values) {
            for (final selected in [false, true]) {
              final tone = LibrarySeatPalette.toneOf(
                ctx,
                status,
                selected: selected,
              );
              final effectiveBg = tone.background.a < 1.0
                  ? Color.alphaBlend(tone.background, baseSurface)
                  : tone.background;

              expect(
                tone.foreground.a,
                1.0,
                reason:
                    '$label $status (selected=$selected) foreground should not '
                    'use sub-1.0 alpha reduction',
              );

              final textRatio = _contrastRatio(tone.foreground, effectiveBg);
              expect(
                textRatio,
                greaterThanOrEqualTo(4.5),
                reason:
                    '$label $status (selected=$selected) text contrast is '
                    '${textRatio.toStringAsFixed(2)}:1 (expected >= 4.5:1)',
              );

              final dotRatio = _contrastRatio(tone.dot, effectiveBg);
              expect(
                dotRatio,
                greaterThanOrEqualTo(3.0),
                reason:
                    '$label $status (selected=$selected) dot contrast is '
                    '${dotRatio.toStringAsFixed(2)}:1 (expected >= 3.0:1)',
              );
            }
          }
        },
      );

      testWidgets(
        '$label LibrarySeatPalette.toneOf honors AppVisualPolicy.highContrast',
        (tester) async {
          late BuildContext inAppCtx;
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(
                brightness,
                settings: const AppearanceSettings(contrast: 0.5),
              ),
              home: Builder(
                builder: (context) {
                  inAppCtx = context;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          final colors = Theme.of(inAppCtx).colorScheme;
          final partial = LibrarySeatPalette.toneOf(
            inAppCtx,
            LibrarySeatStatus.partial,
          );
          expect(partial.foreground, colors.onSurface);
          expect(partial.background, colors.surface);
          expect(partial.border, colors.outline);
        },
      );
    }
  });

  group('WCAG 2.2 AA composited dock and AcrylicSurface contrast', () {
    for (final dark in [false, true]) {
      final brightness = dark ? Brightness.dark : Brightness.light;
      final label = dark ? 'dark' : 'light';

      testWidgets(
        '$label active dock tab label meets >= 4.5:1 over all BackdropTheme bases',
        (tester) async {
          final theme = appTheme(brightness);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: theme,
                home: Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: GlassNavigation(
                      selected: 0,
                      onSelect: (_) {},
                      items: const [
                        GlassNavigationItem(
                          id: 'today',
                          label: '今日',
                          icon: AppIcons.sun,
                        ),
                        GlassNavigationItem(
                          id: 'schedule',
                          label: '课表',
                          icon: AppIcons.calendarWeek,
                        ),
                        GlassNavigationItem(
                          id: 'more',
                          label: '更多',
                          icon: AppIcons.grid,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final activeLabel = tester.widget<Text>(find.text('今日'));
          final activeColor = activeLabel.style!.color!;
          final dockTint = AppLiquidGlass.dockTint(dark);
          final restSel = AppLiquidGlass.dockRestingSelection(dark);

          for (final backdrop in BackdropTheme.values) {
            if (!backdrop.supportsBrightness(dark)) continue;
            for (var tab = 0; tab < 4; tab++) {
              final spec = BackdropStyleSpec.forTab(backdrop, dark, tab);
              final dockBg = Color.alphaBlend(dockTint, spec.base);
              final pillBg = Color.alphaBlend(restSel, dockBg);
              final ratio = _contrastRatio(activeColor, pillBg);
              expect(
                ratio,
                greaterThanOrEqualTo(4.5),
                reason:
                    '$label dock active label over ${backdrop.name}[$tab] '
                    'is ${ratio.toStringAsFixed(2)}:1 (expected >= 4.5:1)',
              );
            }
          }
        },
      );

      testWidgets(
        '$label AcrylicSurface text meets >= 4.5:1 over all BackdropTheme surfaces',
        (tester) async {
          final theme = appTheme(brightness);
          final colors = theme.colorScheme;
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: theme,
                home: const Scaffold(
                  body: AcrylicSurface(child: Text('Focus')),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final fills = AppSurface.focusFill(dark);
          for (final backdrop in BackdropTheme.values) {
            if (!backdrop.supportsBrightness(dark)) continue;
            for (var tab = 0; tab < 4; tab++) {
              final spec = BackdropStyleSpec.forTab(backdrop, dark, tab);
              final samples = <Color>[spec.base, ...spec.colors];
              for (final sample in samples) {
                for (final fill in fills) {
                  final compositedBg = Color.alphaBlend(fill, sample);
                  for (final (tokenName, fg) in [
                    ('primary', colors.primary),
                    ('onSurface', colors.onSurface),
                    ('onSurfaceVariant', colors.onSurfaceVariant),
                  ]) {
                    final ratio = _contrastRatio(fg, compositedBg);
                    expect(
                      ratio,
                      greaterThanOrEqualTo(4.5),
                      reason:
                          '$label AcrylicSurface $tokenName over '
                          '${backdrop.name}[$tab] ($sample) is '
                          '${ratio.toStringAsFixed(2)}:1 (expected >= 4.5:1)',
                    );
                  }
                }
              }
            }
          }
        },
      );
    }
  });
}
