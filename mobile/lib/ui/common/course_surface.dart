import '../../design/app_shape.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import 'navigation_motion.dart';
import 'visual_policy.dart';

Future<T?> showQuietSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  WidgetBuilder? headerBuilder,
  String? barrierLabel,
  BoxConstraints? constraints,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  showDragHandle: false,
  barrierLabel: barrierLabel,
  constraints: constraints,
  // Keyboard or mouse (traditional highlight) opens at once so focus lands without a wait.
  sheetAnimationStyle:
      MediaQuery.disableAnimationsOf(context) ||
          FocusManager.instance.highlightMode == FocusHighlightMode.traditional
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: AppMotion.routeEnter,
          reverseDuration: AppMotion.routeExit,
          curve: navigationCurve,
          reverseCurve: FlippedCurve(navigationCurve),
        ),
  builder: (context) =>
      QuietSheet(header: headerBuilder?.call(context), child: builder(context)),
);

class QuietSheet extends ConsumerWidget {
  const QuietSheet({super.key, required this.child, this.header});
  final Widget? header;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppearanceProvider);
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final opaque = AppVisualPolicy.of(context, settings).opaque;
    final content = header == null
        ? child
        : Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  header!,
                  Flexible(child: child),
                ],
              ),
            ),
          );
    return BackdropTransitionBuilder(
      builder: (context, suspended) => AppShape.clip(
        radius: AppRadius.sheet,
        topOnly: true,
        child: BackdropFilter(
          enabled: !opaque && !suspended,
          filter: ui.ImageFilter.blur(
            sigmaX: AppSurface.sheetBlur,
            sigmaY: AppSurface.sheetBlur,
            tileMode: ui.TileMode.clamp,
          ),
          child: Material(
            color: Colors.transparent,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.surface.withValues(
                  alpha: opaque ? 1 : AppSurface.sheetAlpha(dark),
                ),
                shape: AppShape.rounded(
                  AppRadius.sheet,
                  topOnly: true,
                  side: BorderSide(
                    width: .7,
                    color: opaque
                        ? colors.outlineVariant
                        : Colors.white.withValues(alpha: dark ? .12 : .75),
                  ),
                ),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class QuietCard extends StatelessWidget {
  const QuietCard({
    super.key,
    required this.child,
    this.cornerRadius = AppRadius.card,
    this.insideMargin = EdgeInsets.zero,
  });
  final Widget child;
  final double cornerRadius;
  final EdgeInsetsGeometry insideMargin;

  @override
  Widget build(BuildContext context) {
    final contentColor = Theme.of(context).colorScheme.onSurface;
    final body = insideMargin != EdgeInsets.zero
        ? Padding(padding: insideMargin, child: child)
        : child;
    return CourseSurface(
      radius: cornerRadius,
      continuous: true,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: contentColor),
        child: IconTheme.merge(
          data: IconThemeData(color: contentColor),
          child: body,
        ),
      ),
    );
  }
}

/// Single source for the acrylic course-card surface. Pages that replace
/// [CourseSurface] with a raw [DecoratedBox] (e.g. the dense week grid) must
/// call this instead of copying the theme/alpha/edge-variation algorithm.
BoxDecoration courseSurfaceDecoration({
  required ColorScheme colors,
  required bool dark,
  required bool glass,
  Color? color,
  double radius = AppRadius.card,
  bool dense = false,
}) {
  final base =
      color ?? (glass ? AppSurface.cardBase(colors) : colors.surfaceContainer);
  // An individual course cell keeps its subject tint above the dense board.
  final courseCell = dense && color != null;
  final alpha = courseCell
      ? AppSurface.courseAlpha(dark)
      : AppSurface.listAlpha(dark, dense: dense);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: glass ? null : base,
    gradient: glass
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              base.withValues(alpha: alpha + AppSurface.edgeVariation),
              base.withValues(alpha: alpha - AppSurface.edgeVariation),
            ],
          )
        : null,
    border: Border.all(
      width: dense ? .5 : .7,
      color: glass
          ? Colors.white.withValues(
              alpha: courseCell
                  ? (dark ? .12 : .75)
                  : AppSurface.cardEdgeAlpha(dark, dense: dense),
            )
          : colors.outlineVariant,
    ),
  );
}

/// Lightweight acrylic for course lists and dense grids. The background is
/// already diffused, so these surfaces need no individual backdrop filters.
class CourseSurface extends ConsumerWidget {
  const CourseSurface({
    super.key,
    required this.child,
    this.color,
    this.outline,
    this.radius = AppRadius.card,
    this.dense = false,
    this.translucent = true,
    this.clip = false,
    this.continuous = false,
  });
  final Widget child;
  final Color? color;
  final BorderSide? outline;
  final double radius;
  final bool dense, translucent, clip, continuous;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppearanceProvider);
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glass =
        translucent && AppVisualPolicy.of(context, settings).translucent;
    final base = courseSurfaceDecoration(
      colors: colors,
      dark: dark,
      glass: glass,
      color: color,
      radius: radius,
      dense: dense,
    );
    final box = outline == null
        ? base
        : base.copyWith(border: Border.fromBorderSide(outline!));
    final decorated = DecoratedBox(
      decoration: continuous
          ? ShapeDecoration(
              color: box.color,
              gradient: box.gradient,
              shape: AppShape.rounded(radius, side: box.border!.top),
            )
          : box,
      child: child,
    );
    if (!clip) return decorated;
    return AppShape.clip(
      radius: radius,
      continuous: continuous,
      child: decorated,
    );
  }
}
