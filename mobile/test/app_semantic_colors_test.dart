import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/design/app_palette.dart';
import 'package:campus_schedule/design/app_semantic_colors.dart';
import 'package:campus_schedule/design/app_shape.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  test('semantic ramps retain readable foreground, muted text and outline', () {
    for (final brightness in Brightness.values) {
      final theme = appTheme(brightness);
      final colors = theme.extension<AppSemanticColors>()!;
      expect(
        colors.success.accent,
        brightness == Brightness.dark
            ? AppPalette.librarySeatAvailableDark
            : AppPalette.success,
      );
      expect(
        contrast(colors.success.accent, theme.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      for (final tone in AppTone.values) {
        final group = colors[tone];
        expect(
          contrast(group.foreground, group.container),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(group.muted, group.container),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(group.border, group.container),
          greaterThanOrEqualTo(3),
        );
        expect(
          colors.copyWith().lerp(colors, 1)[tone].foreground,
          group.foreground,
        );
      }
      expect(theme.bottomSheetTheme.shape, isA<RoundedSuperellipseBorder>());
      final corners =
          (theme.bottomSheetTheme.shape! as RoundedSuperellipseBorder)
              .borderRadius
              .resolve(TextDirection.ltr);
      expect(corners.topLeft.x, AppRadius.sheet);
      expect(corners.bottomRight, Radius.zero);
    }
  });
  testWidgets(
    'missing extension and both high contrast sources resolve safely',
    (tester) async {
      for (final system in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(highContrast: system),
              child: Builder(
                builder: (context) {
                  final scheme = Theme.of(context).colorScheme;
                  for (final contrast in [0.0, .5]) {
                    final policy = AppVisualPolicy.of(
                      context,
                      AppearanceSettings(contrast: contrast),
                    );
                    final colors = appToneOf(context, AppTone.warning, policy);
                    if (system || contrast > 0) {
                      expect(
                        appToneOf(context, AppTone.success, policy).accent,
                        scheme.onSurface,
                      );
                      expect(colors.border, scheme.onSurface);
                      expect(colors.muted, scheme.onSurface);
                      expect(colors.container, scheme.surface);
                    } else {
                      expect(
                        colors.container,
                        AppSemanticColors.fromScheme(scheme).warning.container,
                      );
                    }
                  }
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
      }
    },
  );
  testWidgets(
    'pill radius 999 has a bounded continuous outline and painted center at 32 and 48',
    (tester) async {
      for (final height in [32.0, 48.0]) {
        final rect = Rect.fromLTWH(0, 0, 156, height);
        final shape = AppShape.rounded(
          AppRadius.pill,
          side: const BorderSide(width: 1),
        );
        expect(shape, isA<RoundedSuperellipseBorder>());
        final path = shape.getOuterPath(rect);
        expect(path.getBounds(), rect);
        expect(path.contains(rect.center), isTrue);
        expect(path.contains(Offset(1, height / 2)), isTrue);
        expect(path.contains(const Offset(.1, .1)), isFalse);
        await tester.pumpWidget(
          Center(
            child: AppShape.clip(
              radius: AppRadius.pill,
              child: DecoratedBox(
                decoration: ShapeDecoration(shape: shape, color: Colors.blue),
                child: SizedBox.fromSize(size: rect.size),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
      expect(AppRadius.concentric(AppRadius.card, AppSpace.lg), AppRadius.xs);
      expect(AppRadius.concentric(AppRadius.card, AppSpace.xxl), AppRadius.xs);
      expect(AppRadius.concentric(AppRadius.focus, AppSpace.lg), AppRadius.sm);
    },
  );
}
