import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_floor_layout.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'library_spatial_geometry.dart';

/// Compact architectural footprint thumbnail used on Level 1 floor cards and
/// inside Level 3 directional locator pill.
class LibraryFloorMiniPreview extends StatelessWidget {
  const LibraryFloorMiniPreview({
    super.key,
    required this.kind,
    this.activeSlots = const {},
    this.highlightedSlot,
    this.size = const Size(54, 38),
  });

  final LibraryFloorKind kind;
  final Set<LibraryZoneSlot> activeSlots;
  final LibraryZoneSlot? highlightedSlot;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: CustomPaint(
          painter: _MiniFloorPainter(
            kind: kind,
            activeSlots: activeSlots,
            highlightedSlot: highlightedSlot,
            colors: colors,
            dark: dark,
            highContrast: highContrast,
          ),
        ),
      ),
    );
  }
}

class _MiniFloorPainter extends CustomPainter {
  const _MiniFloorPainter({
    required this.kind,
    required this.activeSlots,
    required this.highlightedSlot,
    required this.colors,
    required this.dark,
    required this.highContrast,
  });

  final LibraryFloorKind kind;
  final Set<LibraryZoneSlot> activeSlots;
  final LibraryZoneSlot? highlightedSlot;
  final ColorScheme colors;
  final bool dark, highContrast;

  Paint _fillFor(LibraryZoneSlot slot) {
    final isFocused = highlightedSlot == slot;
    final hasFocusMode = highlightedSlot != null;
    final active = activeSlots.contains(slot);
    if (isFocused) {
      return Paint()..color = colors.primary;
    }
    if (!active || hasFocusMode) {
      return Paint()
        ..color = colors.onSurfaceVariant.withValues(
          alpha: highContrast ? 0.65 : (dark ? 0.40 : 0.32),
        );
    }
    return Paint()
      ..color = colors.primary.withValues(alpha: highContrast ? 0.85 : 0.62);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final mutePaint = Paint()
      ..color = colors.onSurfaceVariant.withValues(
        alpha: highContrast ? 0.52 : (dark ? 0.30 : 0.24),
      );
    final courtyardPaint = Paint()
      ..color = colors.surfaceContainerHighest.withValues(
        alpha: dark ? 0.48 : 0.55,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    void rect(Rect norm, Paint paint, [double radius = 1.6]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          scaleLibraryRect(norm, size),
          Radius.circular(radius),
        ),
        paint,
      );
    }

    rect(libraryCourtyardRect, courtyardPaint, 1.5);
    rect(libraryNorthNonSeatStrip, mutePaint, 1.4);

    if (kind == LibraryFloorKind.generic) {
      rect(libraryFloor2WestWingContour, mutePaint, 2.0);
      rect(libraryNorthZoneRect, mutePaint, 1.6);
      rect(librarySouthZoneRect, mutePaint, 1.6);
      return;
    }

    if (kind == LibraryFloorKind.floor2) {
      rect(libraryFloor2WestWingContour, mutePaint, 2.0);
      canvas.drawPath(libraryWestCPath(size, 2.0), mutePaint);
      rect(librarySouthZoneRect, mutePaint, 1.6);
      rect(libraryNorthZoneRect, _fillFor(LibraryZoneSlot.north), 1.8);
      return;
    }

    rect(libraryWestARect, _fillFor(LibraryZoneSlot.westA), 1.4);
    rect(libraryWestBRect, _fillFor(LibraryZoneSlot.westB), 1.4);
    canvas.drawPath(
      libraryWestCPath(size, 2.0),
      _fillFor(LibraryZoneSlot.westC),
    );
    rect(libraryNorthZoneRect, _fillFor(LibraryZoneSlot.north), 1.6);
    rect(librarySouthZoneRect, _fillFor(LibraryZoneSlot.south), 1.6);
  }

  @override
  bool shouldRepaint(covariant _MiniFloorPainter old) =>
      old.kind != kind ||
      old.highlightedSlot != highlightedSlot ||
      old.dark != dark ||
      old.highContrast != highContrast ||
      old.colors != colors ||
      old.activeSlots.length != activeSlots.length ||
      !old.activeSlots.containsAll(activeSlots);
}

/// Top path breadcrumb showing `全部楼层 › 图书馆三层 › 三层南区`.
class LibrarySpatialBreadcrumbBar extends StatelessWidget {
  const LibrarySpatialBreadcrumbBar({
    super.key,
    required this.level,
    required this.floorName,
    required this.areaName,
    required this.onChooseArea,
    required this.busy,
    required this.onSelectFloors,
    required this.onSelectFloorMap,
  });

  final LibrarySelectionLevel level;
  final String? floorName;
  final String? areaName;
  final VoidCallback? onChooseArea;
  final bool busy;
  final VoidCallback onSelectFloors;
  final VoidCallback onSelectFloorMap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canStepFloors = level != LibrarySelectionLevel.floors && !busy;
    final canStepFloorMap = level == LibrarySelectionLevel.areaSeats && !busy;
    final smallStyle = theme.textTheme.bodySmall;
    final strut = StrutStyle(
      fontSize: smallStyle?.fontSize ?? 12,
      height: 1.2,
      forceStrutHeight: true,
    );

    Widget crumb({
      required Key key,
      required String label,
      required bool active,
      VoidCallback? onTap,
    }) {
      return Semantics(
        button: onTap != null,
        selected: active,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppRadius.small),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.minTap),
            child: Center(
              widthFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        strutStyle: strut,
                        style: smallStyle?.copyWith(
                          height: 1.2,
                          color: active
                              ? colors.onSurface
                              : (onTap != null
                                    ? colors.primary
                                    : colors.onSurfaceVariant),
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    if (active && onTap != null)
                      AppIcon(
                        AppIcons.chevronDown,
                        size: 16,
                        color: colors.primary,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget separator() => SizedBox(
      height: 36,
      child: Center(
        widthFactor: 1,
        child: AppIcon(
          AppIcons.chevronRight,
          size: 14,
          color: colors.onSurfaceVariant,
        ),
      ),
    );

    return CourseSurface(
      dense: true,
      radius: AppRadius.input,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs,
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          runSpacing: 2,
          children: [
            crumb(
              key: const ValueKey('library-breadcrumb-floors'),
              label: '全部楼层',
              active: level == LibrarySelectionLevel.floors,
              onTap: canStepFloors ? onSelectFloors : null,
            ),
            if (level != LibrarySelectionLevel.floors && floorName != null) ...[
              separator(),
              crumb(
                key: const ValueKey('library-breadcrumb-floor'),
                label: floorName!,
                active: level == LibrarySelectionLevel.floorMap,
                onTap: canStepFloorMap ? onSelectFloorMap : null,
              ),
            ],
            if (level == LibrarySelectionLevel.areaSeats &&
                areaName != null) ...[
              separator(),
              KeyedSubtree(
                key: const ValueKey('library-area-picker'),
                child: crumb(
                  key: const ValueKey('library-breadcrumb-area'),
                  label: areaName!,
                  active: true,
                  onTap: busy ? null : onChooseArea,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Level 3 directional pill showing which architectural wing of the floor is open.
class LibrarySpatialLocatorPill extends StatelessWidget {
  const LibrarySpatialLocatorPill({
    super.key,
    required this.floorKind,
    required this.activeSlots,
    required this.activeSlot,
    required this.busy,
    required this.onBackToFloorMap,
  });

  final LibraryFloorKind floorKind;
  final Set<LibraryZoneSlot> activeSlots;
  final LibraryZoneSlot? activeSlot;
  final bool busy;
  final VoidCallback onBackToFloorMap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    return Semantics(
      button: true,
      label: '返回楼层平面图，当前方位 ${libraryZoneDirectionLabel(activeSlot)}',
      child: Material(
        color: colors.primaryContainer.withValues(
          alpha: highContrast ? 0.95 : 0.65,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(
            width: highContrast ? 1.1 : 0.7,
            color: colors.primary.withValues(alpha: highContrast ? 0.9 : 0.35),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('library-level3-locator'),
          onTap: busy ? null : onBackToFloorMap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.minTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.compact,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(
                    AppIcons.chevronLeft,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  LibraryFloorMiniPreview(
                    size: const Size(26, 18),
                    kind: floorKind,
                    activeSlots: activeSlots,
                    highlightedSlot: activeSlot,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Flexible(
                    child: Text(
                      '${libraryZoneDirectionLabel(activeSlot)} · ↑ 北',
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Level 1 skeleton shown while initial `/ic-web/seatMenu` floors load.
class LibraryFloorListSkeleton extends StatelessWidget {
  const LibraryFloorListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = colors.surfaceContainerHighest.withValues(alpha: .42);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          QuietCard(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Row(
                children: [
                  Container(
                    width: 54,
                    height: 38,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 16,
                          width: 110,
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(AppSpace.sm),
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Container(
                          height: 12,
                          width: 170,
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(AppSpace.sm),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Level 1 view: displays only floors with architectural mini previews.
class LibraryFloorListView extends StatelessWidget {
  const LibraryFloorListView({
    super.key,
    required this.floors,
    required this.recentFloor,
    required this.busy,
    required this.onSelectFloor,
  });

  final List<LibraryFloorGroup> floors;
  final String? recentFloor;
  final bool busy;
  final ValueChanged<LibraryFloorGroup> onSelectFloor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final totalAreas = floors.fold<int>(
      0,
      (sum, floor) => sum + floor.areas.length,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs,
            vertical: AppSpace.xs,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            children: [
              Text('选择楼层', style: theme.textTheme.titleMedium),
              Text(
                '共 ${floors.length} 层 · $totalAreas 个区域',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: tabularTime,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        for (var i = 0; i < floors.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          _LibraryFloorCard(
            group: floors[i],
            recent: recentFloor == floors[i].floor,
            busy: busy,
            onTap: () => onSelectFloor(floors[i]),
          ),
        ],
      ],
    );
  }
}

class _LibraryFloorCard extends StatefulWidget {
  const _LibraryFloorCard({
    required this.group,
    required this.recent,
    required this.busy,
    required this.onTap,
  });

  final LibraryFloorGroup group;
  final bool recent;
  final bool busy;
  final VoidCallback onTap;

  @override
  State<_LibraryFloorCard> createState() => _LibraryFloorCardState();
}

class _LibraryFloorCardState extends State<_LibraryFloorCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final resolved = resolveFloorZones(widget.group);
    final activeSlots = resolved.mapped.keys.toSet();
    final areaSummary = widget.group.areas.map((a) => a.name).join(' · ');

    return AnimatedScale(
      scale: _pressed && !reduced ? 0.98 : 1.0,
      duration: reduced ? Duration.zero : AppMotion.libraryFloorPress,
      curve: AppMotion.navigationCurve,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: widget.recent
              ? Border.all(
                  width: highContrast ? 1.5 : 1.1,
                  color: colors.primary.withValues(
                    alpha: highContrast ? 1.0 : 0.48,
                  ),
                )
              : null,
        ),
        child: QuietCard(
          child: Semantics(
            button: true,
            label: '${widget.group.floor}，${widget.group.areas.length} 个选座区域',
            child: InkWell(
              key: ValueKey('library-floor-card-${widget.group.floor}'),
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: widget.busy ? null : widget.onTap,
              onHighlightChanged: (active) {
                if (_pressed != active) setState(() => _pressed = active);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg,
                    vertical: AppSpace.md,
                  ),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow.withValues(
                            alpha: highContrast ? 1.0 : 0.72,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.small),
                          border: Border.all(
                            width: highContrast ? 1.0 : 0.7,
                            color: highContrast
                                ? colors.outline
                                : colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.sm),
                          child: LibraryFloorMiniPreview(
                            kind: widget.group.kind,
                            activeSlots: activeSlots,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              spacing: AppSpace.sm,
                              runSpacing: 2,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  widget.group.floor,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (widget.recent)
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer.withValues(
                                        alpha: 0.78,
                                      ),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.small,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpace.sm,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        '刚才查看',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: AppType.caption,
                                              color: colors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              areaSummary.isEmpty
                                  ? '${widget.group.areas.length} 个区域'
                                  : '${widget.group.areas.length} 个区域 · $areaSummary',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontFeatures: tabularTime,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      AppIcon(
                        AppIcons.chevronRight,
                        size: AppControl.icon,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
