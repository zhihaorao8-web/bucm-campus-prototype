import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';

/// Derives placeholder card count from viewport height and text scale without
/// relying on sample counts or previous query results.
int appSkeletonCount(BuildContext context) {
  final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.4;
  final height = MediaQuery.sizeOf(context).height;
  return (height / (stacked ? 310 : 180)).ceil().clamp(2, 8);
}

/// Hosts a single shimmer animation controller for all descendant
/// placeholder shapes and stops cleanly under reduced motion, disabled
/// [TickerMode], or disposal.
class AppSkeletonScope extends StatefulWidget {
  const AppSkeletonScope({
    super.key,
    required this.reducedMotion,
    required this.child,
  });

  final bool reducedMotion;
  final Widget child;

  @override
  State<AppSkeletonScope> createState() => _AppSkeletonScopeState();
}

class _AppSkeletonScopeState extends State<AppSkeletonScope>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _animate = false;

  void _syncMotion() {
    final nextAnimate =
        !widget.reducedMotion && TickerMode.valuesOf(context).enabled;
    _animate = nextAnimate;
    if (nextAnimate) {
      final controller = _controller ??= AnimationController(
        vsync: this,
        duration: AppMotion.shimmer,
      );
      if (!controller.isAnimating) {
        controller.repeat();
      }
    } else {
      _controller?.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant AppSkeletonScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reducedMotion != widget.reducedMotion) {
      _syncMotion();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SkeletonMotion(
    animation: _animate ? _controller : null,
    child: widget.child,
  );
}

class _SkeletonMotion extends InheritedWidget {
  const _SkeletonMotion({required this.animation, required super.child});

  final Animation<double>? animation;

  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SkeletonMotion>()?.animation;

  @override
  bool updateShouldNotify(covariant _SkeletonMotion oldWidget) =>
      animation != oldWidget.animation;
}

Color appSkeletonTint(BuildContext context, {required bool highContrast}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  final animate = _SkeletonMotion.maybeOf(context) != null;
  return highContrast
      ? colors.onSurface.withValues(alpha: dark ? .30 : .22)
      : dark
      ? (animate
            ? colors.onSurface.withValues(alpha: .26)
            : AppSurface.skeletonDark)
      : AppSurface.skeletonLight;
}

class AppSkeletonMask extends StatelessWidget {
  const AppSkeletonMask({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final active = _SkeletonMotion.maybeOf(context);
    if (active == null) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return AnimatedBuilder(
      animation: active,
      child: child,
      builder: (context, child) {
        final center = (active.value * 3.2 - 1.6) * direction;
        return ShaderMask(
          blendMode: dark ? BlendMode.dstIn : BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(center - .6, 0),
            end: Alignment(center + .6, 0),
            colors: dark
                ? AppSurface.skeletonShimmerDark
                : AppSurface.skeletonShimmerLight,
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

class AppSkeletonLine extends StatelessWidget {
  const AppSkeletonLine({
    super.key,
    required this.fraction,
    this.style,
    required this.tint,
    this.alignment = AlignmentDirectional.centerStart,
  }) : assert(fraction >= 0 && fraction <= 1);

  final double fraction;
  final TextStyle? style;
  final Color tint;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final height = painter.preferredLineHeight;
    painter.dispose();
    return SizedBox(
      width: double.infinity,
      height: height,
      child: FractionallySizedBox(
        alignment: alignment,
        widthFactor: fraction,
        heightFactor: .72,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(height * .18),
          ),
        ),
      ),
    );
  }
}

/// At large text sizes leave a second line only if the usual label
/// cannot fit at this width. The estimate carries no business data.
class AppSkeletonText extends StatelessWidget {
  const AppSkeletonText({
    super.key,
    required this.fraction,
    required this.expectedEm,
    required this.style,
    required this.tint,
  });
  final double fraction;
  final double expectedEm;
  final TextStyle? style;
  final Color tint;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final em = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 14);
      final wrap = box.maxWidth < expectedEm * em;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSkeletonLine(
            fraction: wrap ? 0.89 : fraction,
            style: style,
            tint: tint,
          ),
          if (wrap) AppSkeletonLine(fraction: .43, style: style, tint: tint),
        ],
      );
    },
  );
}
