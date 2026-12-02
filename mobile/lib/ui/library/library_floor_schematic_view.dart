import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_floor_layout.dart';
import '../../domain/library_seats.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
import 'library_spatial_geometry.dart';

/// Level 2 architectural zone schematic for the chosen floor (`2F` dedicated or
/// `3F-5F` hand-drawn wing map including unified L-shaped `西C`).
class LibraryFloorSchematicView extends StatefulWidget {
  const LibraryFloorSchematicView({
    super.key,
    required this.group,
    required this.recentZoneSlot,
    required this.busy,
    required this.onSelectZone,
    required this.onBackToFloors,
  });

  final LibraryFloorGroup group;
  final LibraryZoneSlot? recentZoneSlot;
  final bool busy;
  final void Function(LibraryArea area, LibraryZoneSlot? slot, Alignment anchor)
  onSelectZone;
  final VoidCallback onBackToFloors;

  @override
  State<LibraryFloorSchematicView> createState() =>
      _LibraryFloorSchematicViewState();
}

class _LibraryFloorSchematicViewState extends State<LibraryFloorSchematicView>
    with SingleTickerProviderStateMixin {
  LibraryZoneSlot? _pressedSlot;
  late final AnimationController _highlightController = AnimationController(
    vsync: this,
    duration: AppMotion.libraryZoneHighlight,
    value: 0.0,
  );
  bool _didInit = false;

  void _triggerRecentHighlight() {
    if (widget.recentZoneSlot == null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _highlightController.value = 0.0;
    } else {
      _highlightController.reverse(from: 1.0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      _triggerRecentHighlight();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _highlightController.value = 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant LibraryFloorSchematicView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recentZoneSlot != oldWidget.recentZoneSlot ||
        widget.group.floor != oldWidget.group.floor) {
      _pressedSlot = null;
      _triggerRecentHighlight();
    }
  }

  @override
  void dispose() {
    _highlightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final resolved = resolveFloorZones(widget.group);
    final mapped = resolved.mapped;
    final unmapped = resolved.unmapped;
    final kind = widget.group.kind;

    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.group.floor,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      kind == LibraryFloorKind.generic
                          ? '选择下方分区查看具体座位分布'
                          : '点击楼层平面分区查看具体座位分布',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                TextButton.icon(
                  key: const ValueKey('library-back-to-floors'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
                  ),
                  onPressed: widget.busy ? null : widget.onBackToFloors,
                  icon: const AppIcon(AppIcons.chevronLeft, size: 16),
                  label: const Text('返回楼层'),
                ),
              ],
            ),
            if (kind != LibraryFloorKind.generic) ...[
              const SizedBox(height: AppSpace.sm),
              LayoutBuilder(
                builder: (context, constraints) {
                  final canvasWidth = constraints.maxWidth;
                  final canvasHeight = (canvasWidth / 1.44).clamp(236.0, 310.0);
                  final canvasSize = Size(canvasWidth, canvasHeight);
                  final courtyardPx = scaleLibraryRect(
                    libraryCourtyardRect,
                    canvasSize,
                  );
                  final compassPx = scaleLibraryRect(
                    libraryCompassRect,
                    canvasSize,
                  );
                  final westCEastPx = scaleLibraryRect(
                    libraryWestCEastArmRect,
                    canvasSize,
                  );
                  final westCSouthPx = scaleLibraryRect(
                    libraryWestCSouthArmRect,
                    canvasSize,
                  );

                  final westCArea = mapped[LibraryZoneSlot.westC];

                  return ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.inset),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow.withValues(
                          alpha: highContrast ? 1.0 : 0.72,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.inset),
                        border: Border.all(
                          width: highContrast ? 1.2 : 0.7,
                          color: highContrast
                              ? colors.outline
                              : colors.outlineVariant.withValues(alpha: .75),
                        ),
                      ),
                      child: SizedBox(
                        key: const ValueKey('library-floor-schematic-canvas'),
                        width: canvasWidth,
                        height: canvasHeight,
                        child: AnimatedBuilder(
                          animation: _highlightController,
                          builder: (context, _) {
                            final highlightStrength =
                                _highlightController.value;
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _SchematicBackgroundPainter(
                                      kind: kind,
                                      colors: colors,
                                      dark: dark,
                                      highContrast: highContrast,
                                    ),
                                  ),
                                ),
                                // Central architectural atrium landmark (non-clickable).
                                Positioned.fromRect(
                                  rect: courtyardPx,
                                  child: ExcludeSemantics(
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            '中庭',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  color: colors.onSurfaceVariant
                                                      .withValues(alpha: .72),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Top-right ↑ 北 compass indicator.
                                Positioned.fromRect(
                                  rect: compassPx,
                                  child: Semantics(
                                    label: '方向 上北下南',
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '↑ 北',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Northeast wing `北区` (shared coordinates on 2F & 3F-5F).
                                _buildRectZone(
                                  context,
                                  slot: LibraryZoneSlot.north,
                                  area: mapped[LibraryZoneSlot.north],
                                  rect: scaleLibraryRect(
                                    libraryNorthZoneRect,
                                    canvasSize,
                                  ),
                                  label: '北区',
                                  highlightStrength:
                                      widget.recentZoneSlot ==
                                          LibraryZoneSlot.north
                                      ? highlightStrength
                                      : 0.0,
                                  reduced: reduced,
                                ),
                                if (kind == LibraryFloorKind.standard3to5) ...[
                                  _buildRectZone(
                                    context,
                                    slot: LibraryZoneSlot.westA,
                                    area: mapped[LibraryZoneSlot.westA],
                                    rect: scaleLibraryRect(
                                      libraryWestARect,
                                      canvasSize,
                                    ),
                                    label: '西\nA',
                                    highlightStrength:
                                        widget.recentZoneSlot ==
                                            LibraryZoneSlot.westA
                                        ? highlightStrength
                                        : 0.0,
                                    reduced: reduced,
                                  ),
                                  _buildRectZone(
                                    context,
                                    slot: LibraryZoneSlot.westB,
                                    area: mapped[LibraryZoneSlot.westB],
                                    rect: scaleLibraryRect(
                                      libraryWestBRect,
                                      canvasSize,
                                    ),
                                    label: '西\nB',
                                    highlightStrength:
                                        widget.recentZoneSlot ==
                                            LibraryZoneSlot.westB
                                        ? highlightStrength
                                        : 0.0,
                                    reduced: reduced,
                                  ),
                                  _buildRectZone(
                                    context,
                                    slot: LibraryZoneSlot.south,
                                    area: mapped[LibraryZoneSlot.south],
                                    rect: scaleLibraryRect(
                                      librarySouthZoneRect,
                                      canvasSize,
                                    ),
                                    label: '南区',
                                    highlightStrength:
                                        widget.recentZoneSlot ==
                                            LibraryZoneSlot.south
                                        ? highlightStrength
                                        : 0.0,
                                    reduced: reduced,
                                  ),
                                  // Continuous L-shaped 西C rendered & scaled as one wing.
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: AnimatedScale(
                                        scale:
                                            _pressedSlot ==
                                                    LibraryZoneSlot.westC &&
                                                !reduced
                                            ? 0.985
                                            : 1.0,
                                        alignment: const Alignment(0.05, 0.25),
                                        duration: reduced
                                            ? Duration.zero
                                            : AppMotion.libraryFloorPress,
                                        curve: AppMotion.navigationCurve,
                                        child: CustomPaint(
                                          painter: _WestCZonePainter(
                                            active: westCArea != null,
                                            pressed:
                                                _pressedSlot ==
                                                LibraryZoneSlot.westC,
                                            recent:
                                                widget.recentZoneSlot ==
                                                LibraryZoneSlot.westC,
                                            highlightStrength:
                                                widget.recentZoneSlot ==
                                                    LibraryZoneSlot.westC
                                                ? highlightStrength
                                                : 0.0,
                                            colors: colors,
                                            dark: dark,
                                            highContrast: highContrast,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  _buildWestCHitArm(
                                    context,
                                    key: const ValueKey(
                                      'library-zone-westC-east',
                                    ),
                                    rect: westCEastPx,
                                    label: '西\nC',
                                    area: westCArea,
                                    southArm: false,
                                    labelRectBottomInset:
                                        westCSouthPx.height * 0.65,
                                    reduced: reduced,
                                  ),
                                  _buildWestCHitArm(
                                    context,
                                    key: const ValueKey(
                                      'library-zone-westC-south',
                                    ),
                                    rect: westCSouthPx,
                                    label: '西C',
                                    area: westCArea,
                                    southArm: true,
                                    labelRectBottomInset: 0,
                                    reduced: reduced,
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpace.sm),
              _schematicLegend(context),
            ],
            if (unmapped.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Text(
                kind == LibraryFloorKind.generic ? '开放区域' : '本层其他选座区域',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  for (final area in unmapped)
                    OutlinedButton.icon(
                      key: ValueKey('library-zone-extra-${area.id}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, AppLayout.minTap),
                      ),
                      onPressed: widget.busy
                          ? null
                          : () => widget.onSelectZone(
                              area,
                              matchLibraryZoneSlot(area),
                              Alignment.center,
                            ),
                      icon: const AppIcon(AppIcons.map, size: 16),
                      label: Text(area.name),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRectZone(
    BuildContext context, {
    required LibraryZoneSlot slot,
    required LibraryArea? area,
    required Rect rect,
    required String label,
    required double highlightStrength,
    required bool reduced,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final active = area != null;
    final pressed = _pressedSlot == slot;
    final recent = widget.recentZoneSlot == slot;

    final fill = !active
        ? colors.surfaceContainerHighest.withValues(alpha: dark ? 0.25 : 0.38)
        : (pressed
              ? colors.primaryContainer.withValues(
                  alpha: highContrast ? 0.96 : 0.92,
                )
              : colors.primaryContainer.withValues(
                  alpha:
                      (dark ? 0.56 : 0.68) +
                      (recent ? 0.22 * highlightStrength : 0.0),
                ));
    final borderColor = !active
        ? colors.outlineVariant.withValues(alpha: 0.45)
        : (pressed || recent
              ? colors.primary
              : colors.primary.withValues(alpha: highContrast ? 0.95 : 0.48));
    final borderWidth = pressed
        ? 1.8
        : (recent
              ? 1.5 + 0.5 * highlightStrength
              : (highContrast ? 1.2 : 0.95));

    return Positioned.fromRect(
      rect: rect,
      child: AnimatedScale(
        scale: pressed && active && !reduced ? 0.985 : 1.0,
        duration: reduced ? Duration.zero : AppMotion.libraryFloorPress,
        curve: AppMotion.navigationCurve,
        child: Semantics(
          button: active,
          enabled: active && !widget.busy,
          label: active
              ? '${area.name}，${libraryZoneDirectionLabel(slot)}'
              : '$label 暂未开放',
          child: Material(
            color: fill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(width: borderWidth, color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('library-zone-${slot.name}'),
              onTap: !active || widget.busy
                  ? null
                  : () => widget.onSelectZone(
                      area,
                      slot,
                      libraryZoneAnchor(slot),
                    ),
              onHighlightChanged: active
                  ? (down) => setState(() {
                      if (down) {
                        _pressedSlot = slot;
                      } else if (_pressedSlot == slot) {
                        _pressedSlot = null;
                      }
                    })
                  : null,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 3,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? (highContrast
                                  ? colors.onSurface
                                  : colors.onPrimaryContainer)
                            : colors.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWestCHitArm(
    BuildContext context, {
    required Key key,
    required Rect rect,
    required String label,
    required LibraryArea? area,
    required bool southArm,
    required double labelRectBottomInset,
    required bool reduced,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final active = area != null;
    final pressed = _pressedSlot == LibraryZoneSlot.westC;

    return Positioned.fromRect(
      rect: rect,
      child: AnimatedScale(
        scale: pressed && active && !reduced ? 0.985 : 1.0,
        duration: reduced ? Duration.zero : AppMotion.libraryFloorPress,
        curve: AppMotion.navigationCurve,
        child: Semantics(
          button: active,
          enabled: active && !widget.busy,
          label: active
              ? '${area.name}，中庭${southArm ? '南翼' : '东翼'}'
              : '西C 暂未开放',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: key,
              borderRadius: BorderRadius.circular(10),
              onTap: !active || widget.busy
                  ? null
                  : () => widget.onSelectZone(
                      area,
                      LibraryZoneSlot.westC,
                      libraryZoneAnchor(
                        LibraryZoneSlot.westC,
                        westCSouthArm: southArm,
                      ),
                    ),
              onHighlightChanged: active
                  ? (down) => setState(() {
                      if (down) {
                        _pressedSlot = LibraryZoneSlot.westC;
                      } else if (_pressedSlot == LibraryZoneSlot.westC) {
                        _pressedSlot = null;
                      }
                    })
                  : null,
              child: Padding(
                padding: EdgeInsets.fromLTRB(3, 3, 3, 3 + labelRectBottomInset),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? (highContrast
                                  ? colors.onSurface
                                  : colors.onPrimaryContainer)
                            : colors.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _schematicLegend(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);

    Widget swatch({
      required Color fill,
      required Color border,
      required String text,
    }) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(width: 0.9, color: border),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.xs,
      children: [
        swatch(
          fill: colors.primaryContainer.withValues(alpha: dark ? 0.6 : 0.72),
          border: colors.primary.withValues(alpha: highContrast ? 0.95 : 0.55),
          text: '可选座位区',
        ),
        swatch(
          fill: colors.surfaceContainerHighest.withValues(alpha: 0.28),
          border: colors.outlineVariant,
          text: '非选座区域',
        ),
        swatch(
          fill: colors.surfaceContainerHighest.withValues(alpha: 0.5),
          border: colors.outlineVariant.withValues(alpha: 0.75),
          text: '中庭',
        ),
      ],
    );
  }
}

class _SchematicBackgroundPainter extends CustomPainter {
  const _SchematicBackgroundPainter({
    required this.kind,
    required this.colors,
    required this.dark,
    required this.highContrast,
  });

  final LibraryFloorKind kind;
  final ColorScheme colors;
  final bool dark, highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle architectural blueprint grid (disabled in high-contrast mode).
    if (!highContrast) {
      final dotPaint = Paint()
        ..color = colors.outlineVariant.withValues(alpha: dark ? 0.22 : 0.35);
      const step = 16.0;
      for (var y = 10.0; y < size.height; y += step) {
        for (var x = 10.0; x < size.width; x += step) {
          canvas.drawCircle(Offset(x, y), 0.75, dotPaint);
        }
      }
    }

    // 2. Central courtyard (中庭) recessed landmark.
    final courtyard = RRect.fromRectAndRadius(
      scaleLibraryRect(libraryCourtyardRect, size),
      const Radius.circular(12),
    );
    canvas.drawRRect(
      courtyard,
      Paint()
        ..color = colors.surfaceContainerHighest.withValues(
          alpha: dark ? 0.32 : 0.45,
        ),
    );
    canvas.drawRRect(
      courtyard,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = highContrast ? 1.1 : 0.85
        ..color = colors.outlineVariant.withValues(
          alpha: highContrast ? 0.9 : 0.7,
        ),
    );

    final nonSeatFill = Paint()
      ..color = colors.surfaceContainerHighest.withValues(
        alpha: dark ? 0.16 : 0.25,
      );
    final nonSeatStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = colors.outlineVariant.withValues(
        alpha: highContrast ? 0.72 : 0.48,
      );

    void drawNonSeatRect(Rect norm, [double radius = 9.0]) {
      final rrect = RRect.fromRectAndRadius(
        scaleLibraryRect(norm, size),
        Radius.circular(radius),
      );
      canvas.drawRRect(rrect, nonSeatFill);
      drawLibraryDashedRRect(canvas, rrect, nonSeatStroke);
    }

    // Unlabeled non-seat strip directly north of 中庭 (all schematic floors).
    drawNonSeatRect(libraryNorthNonSeatStrip);

    // 3. Dedicated 2F architectural non-seat wing contours (no fake 3F-5F labels).
    if (kind == LibraryFloorKind.floor2) {
      drawNonSeatRect(libraryFloor2WestWingContour, 10.0);
      drawNonSeatRect(librarySouthZoneRect, 10.0);
      final westCPath = libraryWestCPath(size, 10.0);
      canvas.drawPath(westCPath, nonSeatFill);
      for (final metric in westCPath.computeMetrics()) {
        var d = 0.0;
        while (d < metric.length) {
          final len = math.min(4.0, metric.length - d);
          canvas.drawPath(metric.extractPath(d, d + len), nonSeatStroke);
          d += 7.5;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SchematicBackgroundPainter old) =>
      old.kind != kind ||
      old.dark != dark ||
      old.highContrast != highContrast ||
      old.colors != colors;
}

class _WestCZonePainter extends CustomPainter {
  const _WestCZonePainter({
    required this.active,
    required this.pressed,
    required this.recent,
    required this.highlightStrength,
    required this.colors,
    required this.dark,
    required this.highContrast,
  });

  final bool active, pressed, recent, dark, highContrast;
  final double highlightStrength;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final path = libraryWestCPath(size, 10.0);
    final fill = !active
        ? colors.surfaceContainerHighest.withValues(alpha: dark ? 0.25 : 0.38)
        : (pressed
              ? colors.primaryContainer.withValues(
                  alpha: highContrast ? 0.96 : 0.92,
                )
              : colors.primaryContainer.withValues(
                  alpha:
                      (dark ? 0.56 : 0.68) +
                      (recent ? 0.22 * highlightStrength : 0.0),
                ));
    final stroke = !active
        ? colors.outlineVariant.withValues(alpha: 0.45)
        : (pressed || recent
              ? colors.primary
              : colors.primary.withValues(alpha: highContrast ? 0.95 : 0.48));
    final strokeWidth = pressed
        ? 1.8
        : (recent
              ? 1.5 + 0.5 * highlightStrength
              : (highContrast ? 1.2 : 0.95));

    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..color = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _WestCZonePainter old) =>
      old.active != active ||
      old.pressed != pressed ||
      old.recent != recent ||
      old.highlightStrength != highlightStrength ||
      old.dark != dark ||
      old.highContrast != highContrast ||
      old.colors != colors;
}
