import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../common/course_surface.dart';

/// Shared breakpoint for course-grade cards and their loading placeholders.
bool gradeCardStacked(BuildContext context, double cardWidth) {
  final scale = MediaQuery.textScalerOf(context).scale(1.0);
  final innerWidth = cardWidth - AppLayout.compactCardInset * 2;
  return innerWidth < 260 || scale > 1.4;
}

/// Derives placeholder card count from viewport height and text scale without
/// relying on sample counts or previous query results.
int gradeSkeletonCount(BuildContext context) {
  final stacked = MediaQuery.textScalerOf(context).scale(1.0) > 1.4;
  final height = MediaQuery.sizeOf(context).height;
  return (height / (stacked ? 310 : 180)).ceil().clamp(2, 8);
}

/// Shared card layout for both real course-grade cards and loading placeholders.
class GradeRecordCardShell extends StatelessWidget {
  const GradeRecordCardShell({
    super.key,
    required this.header,
    required this.scoreBox,
    required this.metricsStrip,
    required this.stacked,
    this.retakeRow,
  });

  final Widget header;
  final Widget scoreBox;
  final Widget metricsStrip;
  final bool stacked;
  final Widget? retakeRow;

  @override
  Widget build(BuildContext context) => QuietCard(
    cornerRadius: AppRadius.card,
    insideMargin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stacked) ...[
            header,
            const SizedBox(height: AppSpace.sm),
            scoreBox,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: header),
                const SizedBox(width: AppSpace.md),
                scoreBox,
              ],
            ),
          const SizedBox(height: AppSpace.md),
          metricsStrip,
          if (retakeRow != null) ...[
            const SizedBox(height: AppSpace.sm),
            retakeRow!,
          ],
        ],
      ),
    ),
  );
}

/// Shared surface container for the score box in real and skeleton grade cards.
class GradeScoreSurface extends StatelessWidget {
  const GradeScoreSurface({
    super.key,
    required this.background,
    required this.border,
    required this.highContrast,
    required this.child,
  });

  final Color background;
  final Color border;
  final bool highContrast;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(AppRadius.small),
      border: Border.all(width: highContrast ? 1.1 : .7, color: border),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      child: child,
    ),
  );
}

/// Shared surface container for the 3-metric strip in real and skeleton cards.
class GradeMetricsSurface extends StatelessWidget {
  const GradeMetricsSurface({
    super.key,
    required this.highContrast,
    required this.child,
  });

  final bool highContrast;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerLow.withValues(alpha: .65);
    final border = highContrast ? colors.outline : colors.outlineVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(width: highContrast ? 1 : .6, color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: child,
      ),
    );
  }
}

/// Hosts a single shimmer animation controller for all descendant grade
/// placeholder shapes and stops cleanly under reduced motion, disabled
/// [TickerMode], or disposal.
class TeachingGradeSkeletonScope extends StatefulWidget {
  const TeachingGradeSkeletonScope({
    super.key,
    required this.reducedMotion,
    required this.child,
  });

  final bool reducedMotion;
  final Widget child;

  @override
  State<TeachingGradeSkeletonScope> createState() =>
      _TeachingGradeSkeletonScopeState();
}

class _TeachingGradeSkeletonScopeState extends State<TeachingGradeSkeletonScope>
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
  void didUpdateWidget(covariant TeachingGradeSkeletonScope oldWidget) {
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
  Widget build(BuildContext context) => _GradeShimmerMotion(
    animation: _animate ? _controller : null,
    child: widget.child,
  );
}

class _GradeShimmerMotion extends InheritedWidget {
  const _GradeShimmerMotion({required this.animation, required super.child});

  final Animation<double>? animation;

  static Animation<double>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_GradeShimmerMotion>()
      ?.animation;

  @override
  bool updateShouldNotify(covariant _GradeShimmerMotion oldWidget) =>
      animation != oldWidget.animation;
}

/// Passive loading placeholder card matching guaranteed slots of a grade record.
///
/// Decorative shapes are excluded from semantics; the caller provides one
/// region-level announcement above the list.
class TeachingGradeSkeletonCard extends StatelessWidget {
  const TeachingGradeSkeletonCard({
    super.key,
    required this.highContrast,
    required this.stacked,
  });

  final bool highContrast;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final animation = _GradeShimmerMotion.maybeOf(context);
    final animate = animation != null;
    final tint = highContrast
        ? colors.onSurface.withValues(alpha: dark ? .30 : .22)
        : dark
        ? (animate
              ? colors.onSurface.withValues(alpha: .26)
              : AppSurface.skeletonDark)
        : AppSurface.skeletonLight;

    final header = _GradeShimmerMask(
      animation: animation,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _GradeSkeletonLine(
            fraction: .62,
            style: theme.textTheme.titleMedium,
            tint: tint,
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const SizedBox.square(dimension: 14),
              ),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: _GradeSkeletonLine(
                  fraction: .42,
                  style: theme.textTheme.bodySmall,
                  tint: tint,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final scoreBox = _GradeSkeletonScoreBox(
      animation: animation,
      tint: tint,
      highContrast: highContrast,
      fullWidth: stacked,
    );

    final metricsStrip = _GradeSkeletonMetricsStrip(
      animation: animation,
      tint: tint,
      highContrast: highContrast,
      stacked: stacked,
    );

    return ExcludeSemantics(
      child: IgnorePointer(
        child: GradeRecordCardShell(
          header: header,
          scoreBox: scoreBox,
          metricsStrip: metricsStrip,
          stacked: stacked,
        ),
      ),
    );
  }
}

class _GradeShimmerMask extends StatelessWidget {
  const _GradeShimmerMask({required this.animation, required this.child});

  final Animation<double>? animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final active = animation;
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

class _GradeSkeletonLine extends StatelessWidget {
  const _GradeSkeletonLine({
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

class _GradeSkeletonScoreBox extends StatelessWidget {
  const _GradeSkeletonScoreBox({
    required this.animation,
    required this.tint,
    required this.highContrast,
    required this.fullWidth,
  });

  final Animation<double>? animation;
  final Color tint;
  final bool highContrast;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = colors.surfaceContainerHighest.withValues(
      alpha: highContrast ? 1 : .58,
    );
    final border = highContrast ? colors.outline : colors.outlineVariant;
    final scoreStyle = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );

    final Widget inner;
    if (fullWidth) {
      inner = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: _GradeSkeletonLine(
              fraction: .45,
              style: theme.textTheme.labelMedium,
              tint: tint,
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            flex: 2,
            child: _GradeSkeletonLine(
              fraction: .62,
              style: scoreStyle,
              tint: tint,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ),
        ],
      );
    } else {
      final scoreWidth = math.max(
        72.0,
        MediaQuery.textScalerOf(context).scale(48.0),
      );
      inner = SizedBox(
        width: scoreWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _GradeSkeletonLine(
              fraction: .68,
              style: theme.textTheme.labelSmall,
              tint: tint,
              alignment: AlignmentDirectional.centerEnd,
            ),
            const SizedBox(height: 2),
            _GradeSkeletonLine(
              fraction: .56,
              style: scoreStyle,
              tint: tint,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ],
        ),
      );
    }

    return GradeScoreSurface(
      background: bg,
      border: border,
      highContrast: highContrast,
      child: _GradeShimmerMask(animation: animation, child: inner),
    );
  }
}

class _GradeSkeletonMetricsStrip extends StatelessWidget {
  const _GradeSkeletonMetricsStrip({
    required this.animation,
    required this.tint,
    required this.highContrast,
    required this.stacked,
  });

  static const _inlineSpec = <(double label, double value)>[
    (.64, .46),
    (.44, .36),
    (.44, .40),
  ];
  static const _stackedSpec = <(double label, double value)>[
    (.62, .34),
    (.42, .24),
    (.42, .28),
  ];

  final Animation<double>? animation;
  final Color tint;
  final bool highContrast;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    final Widget content = stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _stackedSpec.length; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 2,
                      child: _GradeSkeletonLine(
                        fraction: _stackedSpec[i].$1,
                        style: theme.textTheme.bodySmall,
                        tint: tint,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      flex: 3,
                      child: _GradeSkeletonLine(
                        fraction: _stackedSpec[i].$2,
                        style: valueStyle,
                        tint: tint,
                        alignment: AlignmentDirectional.centerEnd,
                      ),
                    ),
                  ],
                ),
                if (i < _stackedSpec.length - 1)
                  const SizedBox(height: AppSpace.xs),
              ],
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _inlineSpec.length; i++) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _GradeSkeletonLine(
                        fraction: _inlineSpec[i].$1,
                        style: theme.textTheme.labelSmall,
                        tint: tint,
                      ),
                      const SizedBox(height: 2),
                      _GradeSkeletonLine(
                        fraction: _inlineSpec[i].$2,
                        style: valueStyle,
                        tint: tint,
                      ),
                    ],
                  ),
                ),
                if (i < _inlineSpec.length - 1)
                  const SizedBox(width: AppSpace.sm),
              ],
            ],
          );

    return GradeMetricsSurface(
      highContrast: highContrast,
      child: _GradeShimmerMask(animation: animation, child: content),
    );
  }
}
