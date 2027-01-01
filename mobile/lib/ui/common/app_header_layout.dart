import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import '../../design/app_tokens.dart';

/// Width excludes side safe areas. Heights never include the status bar.
class AppHeaderLayout {
  const AppHeaderLayout._(
    this.adaptive,
    this.split,
    this.artistic,
    this.glyphSize,
    this.inset,
    this.rowHeight,
    this.collapsedHeight,
    this.expandedHeight,
    this.expandedWidth,
    this.smallLeft,
    this.smallWidth,
    this.smallHeight,
    this.inlineTitle,
  );
  final bool adaptive, split, artistic, inlineTitle;
  final double glyphSize,
      inset,
      rowHeight,
      collapsedHeight,
      expandedHeight,
      expandedWidth,
      smallLeft,
      smallWidth,
      smallHeight;
  double get expansion => expandedHeight - collapsedHeight;

  static TextPainter _painter(
    BuildContext context,
    String text,
    TextStyle style,
  ) => TextPainter(
    text: TextSpan(text: text, style: style),
    locale: Localizations.maybeLocaleOf(context),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );

  static Size measureText(
    BuildContext context,
    String text,
    TextStyle style, {
    double maxWidth = double.infinity,
  }) {
    final painter = _painter(context, text, style)..layout(maxWidth: maxWidth);
    final size = Size(
      painter.width.ceilToDouble(),
      painter.height.ceilToDouble(),
    );
    painter.dispose();
    return size;
  }

  // Try one narrower wrap for a short final line. Keep the original font
  // metrics, explicit breaks and line count, even with nonlinear scaling.
  static Size _expandedSize(
    BuildContext context,
    String title,
    TextStyle style,
    double width,
  ) {
    final painter = _painter(context, title, style)..layout(maxWidth: width);
    try {
      final original = Size(width, painter.height.ceilToDouble());
      final lines = painter.computeLineMetrics();
      if (lines.length < 2 ||
          title.contains('\n') ||
          lines.last.width <= 0 ||
          lines.last.width >= lines.first.width * .35) {
        return original;
      }
      final candidate = (lines.first.width - lines.last.width / 2)
          .ceilToDouble();
      if (candidate >= width) return original;
      painter.layout(maxWidth: candidate);
      final adjusted = painter.computeLineMetrics();
      return adjusted.length == lines.length &&
              adjusted.last.width > lines.last.width
          ? Size(candidate, painter.height.ceilToDouble())
          : original;
    } finally {
      painter.dispose();
    }
  }

  static AppHeaderLayout measure(
    BuildContext context, {
    required double width,
    required String title,
    required TextStyle expandedStyle,
    required TextStyle collapsedStyle,
    required double leadingWidth,
    required double actionsWidth,
    double actionHeight = AppLayout.minTap,
    bool artistic = false,
    bool inlineTitle = false,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    const padding = MiuixTopAppBarDefaults.titlePadding;
    const toolbar = MiuixTopAppBarDefaults.collapsedHeight;
    final small = measureText(context, title, collapsedStyle);
    final large = measureText(context, title, expandedStyle);
    final left = leadingWidth > 0 ? leadingWidth + AppSpace.lg : 0.0;
    final right = actionsWidth > 0 ? actionsWidth + AppSpace.lg : 0.0;
    final free = width - left - right;
    final adaptive =
        scaler.scale(collapsedStyle.fontSize!) != collapsedStyle.fontSize ||
        scaler.scale(expandedStyle.fontSize!) != expandedStyle.fontSize ||
        large.width > width - 2 * padding ||
        small.width > free ||
        small.height > toolbar ||
        actionHeight > toolbar ||
        MediaQuery.paddingOf(context).horizontal > 0;
    final inset = width <= 360 ? AppSpace.lg : padding;
    final lineWidth = math.max(1.0, width - 2 * inset);
    final split = small.width + AppSpace.sm > free;
    final narrow = split
        ? measureText(context, title, collapsedStyle, maxWidth: lineWidth)
        : small;
    final smallWidth = split ? lineWidth : narrow.width;
    final smallLeft = split
        ? inset
        : ((width - smallWidth) / 2).clamp(left, width - right - smallWidth);
    final rowHeight = math.max(toolbar, actionHeight);
    final collapsed = split
        ? rowHeight + AppSpace.xs + narrow.height + AppSpace.md
        : math.max(rowHeight, narrow.height + AppSpace.sm) + AppSpace.xs;
    // _PreparedWord uses a 100-unit cell with 94-unit pitch. The entire
    // painted band is below the actions, including an oversized action row.
    final glyphSize =
        46.0 * scaler.scale(AppType.artisticHeader) / AppType.artisticHeader;
    final inkWidth = (1 + .94 * (title.length - 1)) * glyphSize;
    final useArt = artistic && inkWidth <= lineWidth;
    final titleSize = useArt
        ? Size(lineWidth, glyphSize)
        : large.width <= lineWidth
        ? Size(lineWidth, large.height)
        : _expandedSize(context, title, expandedStyle, lineWidth);
    final inline =
        inlineTitle &&
        !artistic &&
        !adaptive &&
        leadingWidth == 0 &&
        large.width + actionsWidth <= lineWidth;
    final expanded = inline
        ? math.max(
            AppLayout.minTap + AppSpace.xl,
            math.max(rowHeight, large.height) + AppSpace.md,
          )
        : math.max(
            collapsed + AppSpace.xs,
            rowHeight + titleSize.height + AppSpace.sm,
          );
    return AppHeaderLayout._(
      inline || adaptive || (artistic && !useArt),
      split,
      useArt,
      glyphSize,
      inset,
      rowHeight,
      collapsed,
      expanded,
      inline ? large.width : titleSize.width,
      smallLeft,
      smallWidth,
      narrow.height,
      inline,
    );
  }
}
