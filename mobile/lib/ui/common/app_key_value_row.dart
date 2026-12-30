import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import 'visual_policy.dart';
import 'package:flutter/material.dart';
import '../../design/app_tokens.dart';
import 'app_theme.dart';

enum AppKeyValueLayout { auto, inline, stacked }

class AppKeyValueRow extends StatelessWidget {
  const AppKeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.missingLabel = '未提供',
    this.tabular = false,
    this.layout = AppKeyValueLayout.auto,
  });
  final String label, missingLabel;
  final String? value;
  final bool tabular;
  final AppKeyValueLayout layout;
  @override
  Widget build(BuildContext context) => AppKeyValueGroup._single(this);

  Widget _content(
    BuildContext context,
    double labelWidth,
    bool stacked,
    bool highContrast,
  ) {
    final theme = Theme.of(context);
    final text = value ?? missingLabel;
    final heading = Text(label, style: theme.textTheme.bodyMedium);
    final detail = Text(
      text,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: value == null && !highContrast
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.onSurface,
        fontFeatures: tabular ? tabularTime : null,
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label，$text',
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: AppSpace.xs),
                detail,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: labelWidth, child: heading),
                const SizedBox(width: AppSpace.md),
                Expanded(child: detail),
              ],
            ),
    );
  }
}

class AppKeyValueGroup extends ConsumerWidget {
  AppKeyValueGroup._single(AppKeyValueRow row)
    : rows = [row],
      maxLabelFraction = .4,
      rowGap = AppSpace.sm,
      _singleRow = true;
  final bool _singleRow;
  const AppKeyValueGroup({
    super.key,
    required this.rows,
    this.maxLabelFraction = .40,
    this.rowGap = AppSpace.sm,
  }) : _singleRow = false,
       assert(maxLabelFraction > 0 && maxLabelFraction < 1),
       assert(rowGap >= 0);
  final List<AppKeyValueRow> rows;
  final double maxLabelFraction, rowGap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final width = constraints.maxWidth;
        final style = Theme.of(context).textTheme.bodyMedium;
        double labelWidth = 0;
        for (final row in rows) {
          final painter = TextPainter(
            text: TextSpan(text: row.label, style: style),
            textDirection: Directionality.of(context),
            locale: Localizations.maybeLocaleOf(context),
            textScaler: scaler,
          )..layout();
          if (painter.width > labelWidth) {
            labelWidth = painter.width.ceilToDouble();
          }
          painter.dispose();
        }
        final em = scaler.scale(AppType.body);
        final mustStack =
            !width.isFinite ||
            labelWidth > width * maxLabelFraction ||
            width - labelWidth - AppSpace.md < 6 * em;
        final stack =
            mustStack ||
            rows.any((r) => r.layout == AppKeyValueLayout.stacked) ||
            (rows.any((r) => r.layout == AppKeyValueLayout.auto) &&
                (width < 260 || (width <= 320 && em >= 24)));
        final gap = stack ? math.max(rowGap, AppSpace.md) : rowGap;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) SizedBox(height: gap),
              KeyedSubtree(
                key: _singleRow ? null : rows[i].key,
                child: rows[i]._content(
                  context,
                  labelWidth,
                  stack,
                  policy.highContrast,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
