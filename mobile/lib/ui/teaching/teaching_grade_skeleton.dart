import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../common/app_skeleton.dart';
import '../common/course_surface.dart';

/// Shared breakpoint for course-grade cards and their loading placeholders.
bool gradeCardStacked(BuildContext context, double cardWidth) {
  final scale = MediaQuery.textScalerOf(context).scale(1.0);
  final innerWidth = cardWidth - AppLayout.compactCardInset * 2;
  return innerWidth < 260 || scale > 1.4;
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
    final tint = appSkeletonTint(context, highContrast: highContrast);

    final header = AppSkeletonMask(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSkeletonLine(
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
                child: AppSkeletonLine(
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
      tint: tint,
      highContrast: highContrast,
      fullWidth: stacked,
    );

    final metricsStrip = _GradeSkeletonMetricsStrip(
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

class _GradeSkeletonScoreBox extends StatelessWidget {
  const _GradeSkeletonScoreBox({
    required this.tint,
    required this.highContrast,
    required this.fullWidth,
  });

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
            child: AppSkeletonLine(
              fraction: .45,
              style: theme.textTheme.labelMedium,
              tint: tint,
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            flex: 2,
            child: AppSkeletonLine(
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
            AppSkeletonLine(
              fraction: .68,
              style: theme.textTheme.labelSmall,
              tint: tint,
              alignment: AlignmentDirectional.centerEnd,
            ),
            const SizedBox(height: 2),
            AppSkeletonLine(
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
      child: AppSkeletonMask(child: inner),
    );
  }
}

class _GradeSkeletonMetricsStrip extends StatelessWidget {
  const _GradeSkeletonMetricsStrip({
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
                      child: AppSkeletonLine(
                        fraction: _stackedSpec[i].$1,
                        style: theme.textTheme.bodySmall,
                        tint: tint,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      flex: 3,
                      child: AppSkeletonLine(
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
                      AppSkeletonLine(
                        fraction: _inlineSpec[i].$1,
                        style: theme.textTheme.labelSmall,
                        tint: tint,
                      ),
                      const SizedBox(height: 2),
                      AppSkeletonLine(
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
      child: AppSkeletonMask(child: content),
    );
  }
}
