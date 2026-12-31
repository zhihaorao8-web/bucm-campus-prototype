import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../../domain/library_seats.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'library_seat_palette.dart';

export 'library_seat_palette.dart';

export 'library_seat_controls.dart' show LibrarySeatGridControls;

bool canUseLibraryFloorMap(List<LibrarySeat>? seats) =>
    seats != null && seats.any((seat) => seat.hasCoordinates);

/// Computed isotropic viewport geometry and non-overlapping node sizes for
/// a library room's floor map.
@immutable
class LibraryFloorMapLayout {
  const LibraryFloorMapLayout({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.positions,
    required this.sizes,
    required this.medianNodeWidth,
  });

  final double canvasWidth;
  final double canvasHeight;
  final List<Offset> positions;
  final List<Size> sizes;
  final double medianNodeWidth;
}

/// Projects school percentage coordinates isotropically onto [canvasWidth]
/// using [LibrarySeatFloorMap.schoolCanvasAspect] so strip zones (e.g. 西A区)
/// and mixed round-table halls (e.g. 南区) keep their real physical proportions.
@visibleForTesting
LibraryFloorMapLayout computeLibraryFloorMapLayout(
  List<LibrarySeat> seats,
  double canvasWidth,
) {
  final coordSeats = [
    for (final seat in seats)
      if (seat.hasCoordinates) seat,
  ];
  final count = coordSeats.length;
  final safeWidth = math.max(1.0, canvasWidth);
  if (count == 0) {
    return LibraryFloorMapLayout(
      canvasWidth: safeWidth,
      canvasHeight: 168.0,
      positions: const [],
      sizes: const [],
      medianNodeWidth: 0,
    );
  }

  var physMinX = double.infinity,
      physMaxX = -double.infinity,
      physMinY = double.infinity,
      physMaxY = -double.infinity;
  final physCoords = <Offset>[];
  for (final seat in coordSeats) {
    final px = seat.x! * LibrarySeatFloorMap.schoolCanvasAspect;
    final py = seat.y!;
    physCoords.add(Offset(px, py));
    physMinX = math.min(physMinX, px);
    physMaxX = math.max(physMaxX, px);
    physMinY = math.min(physMinY, py);
    physMaxY = math.max(physMaxY, py);
  }

  final physSpanX = physMaxX - physMinX;
  final physSpanY = physMaxY - physMinY;
  final pad = count > 16 ? 12.0 : 24.0;
  final usableW = math.max(1.0, safeWidth - pad * 2);

  final double naturalH;
  if (physSpanX > 0.5 && physSpanY > 0.5) {
    naturalH = usableW * (physSpanY / physSpanX);
  } else if (physSpanY <= 0.5) {
    naturalH = 48.0;
  } else {
    naturalH = usableW * 0.75;
  }

  final canvasHeight = (naturalH + pad * 2).clamp(168.0, 320.0);
  final usableH = math.max(1.0, canvasHeight - pad * 2);

  final positions = <Offset>[];
  if (physSpanX < 0.01 && physSpanY < 0.01) {
    for (var i = 0; i < count; i++) {
      positions.add(Offset(safeWidth / 2, canvasHeight / 2));
    }
  } else {
    final double unitScale;
    if (physSpanY < 0.01) {
      unitScale = usableW / physSpanX;
    } else if (physSpanX < 0.01) {
      unitScale = usableH / physSpanY;
    } else {
      unitScale = math.min(usableW / physSpanX, usableH / physSpanY);
    }
    final originX = (safeWidth - physSpanX * unitScale) / 2;
    final originY = (canvasHeight - physSpanY * unitScale) / 2;
    for (final p in physCoords) {
      positions.add(
        Offset(
          originX + (p.dx - physMinX) * unitScale,
          originY + (p.dy - physMinY) * unitScale,
        ),
      );
    }
  }

  _separateCoincidentSeats(positions, Size(safeWidth, canvasHeight));
  final sizes = _computeIsotropicNodeSizes(positions, usableW, usableH);
  final sortedWidths = [for (final s in sizes) s.width]..sort();
  final medianNodeWidth = sortedWidths.isEmpty
      ? 0.0
      : sortedWidths[sortedWidths.length ~/ 2];
  return LibraryFloorMapLayout(
    canvasWidth: safeWidth,
    canvasHeight: canvasHeight,
    positions: positions,
    sizes: sizes,
    medianNodeWidth: medianNodeWidth,
  );
}

/// Separates coincident school coordinates within a small area so every seat
/// can retain a positive hit target. Distinct source positions stay fixed.
void _separateCoincidentSeats(List<Offset> positions, Size canvas) {
  final occupied = positions.toSet();
  if (occupied.length == positions.length) return;

  final seen = <Offset>{};
  final nextSlot = <Offset, int>{};
  final side = math.sqrt(positions.length).ceil() + 1;
  final width = math.min(8.0, canvas.width);
  final height = math.min(8.0, canvas.height);
  for (var i = 0; i < positions.length; i++) {
    final center = positions[i];
    if (seen.add(center)) continue;
    final left = (center.dx - width / 2).clamp(0.0, canvas.width - width);
    final top = (center.dy - height / 2).clamp(0.0, canvas.height - height);
    var slot = nextSlot[center] ?? 0;
    Offset point;
    do {
      point = Offset(
        left + (slot % side + .5) * width / side,
        top + (slot ~/ side + .5) * height / side,
      );
      slot++;
      // The square has more slots than seats, even if other points occupy it.
    } while (!occupied.add(point));
    nextSlot[center] = slot;
    positions[i] = point;
  }
}

class _SeatGrid {
  _SeatGrid(this.centers, this.cell) {
    for (var i = 0; i < centers.length; i++) {
      _buckets.putIfAbsent(_cellAt(centers[i]), () => []).add(i);
    }
  }

  final List<Offset> centers;
  final double cell;
  final _buckets = <(int, int), List<int>>{};

  (int, int) _cellAt(Offset point) =>
      ((point.dx / cell).floor(), (point.dy / cell).floor());

  List<int> followingNeighbors(int i) {
    final (x, y) = _cellAt(centers[i]);
    final neighbors = <int>[
      for (var row = y - 1; row <= y + 1; row++)
        for (var col = x - 1; col <= x + 1; col++)
          for (final j in _buckets[(col, row)] ?? const <int>[])
            if (j > i) j,
    ];
    // Shrinking a pair changes later pairs. Preserve the original index order.
    return neighbors..sort();
  }

  double nearestSpacing(int i, int maxRing) {
    final center = centers[i];
    final (x, y) = _cellAt(center);
    var best = _closestSeat(center, _buckets[(x, y)]!, centers);
    for (var ring = 1; ring <= maxRing; ring++) {
      final left = x - ring;
      final right = x + ring;
      final top = y - ring;
      final bottom = y + ring;
      void scan(int col, int row) {
        final bucket = _buckets[(col, row)];
        if (bucket != null) {
          best = _closestSeat(center, bucket, centers, best);
        }
      }

      for (var col = left; col <= right; col++) {
        scan(col, top);
        scan(col, bottom);
      }
      for (var row = top + 1; row < bottom; row++) {
        scan(left, row);
        scan(right, row);
      }
      // An unseen cell is at least ring * cell away along one axis.
      if (best <= ring * cell) return best;
    }
    // In a sparse region, a direct scan can cost less than more empty rings.
    return _closestSeat(
      center,
      Iterable<int>.generate(centers.length),
      centers,
      best,
    );
  }
}

double _closestSeat(
  Offset center,
  Iterable<int> candidates,
  List<Offset> centers, [
  double best = double.infinity,
]) {
  for (final j in candidates) {
    final distance = (center - centers[j]).distance;
    if (distance > .5 && distance < best) best = distance;
  }
  return best;
}

/// Nearest separation along an axis within the perpendicular tolerance band.
/// Sorting the parallel axis lets each scan stop at the first eligible seat.
double _axisSpacing(
  Iterable<Offset> centers, {
  required double tolerance,
  required bool horizontal,
  required double fallback,
}) {
  double parallel(Offset p) => horizontal ? p.dx : p.dy;
  double perpendicular(Offset p) => horizontal ? p.dy : p.dx;
  final ordered = centers.toList()
    ..sort((a, b) => parallel(a).compareTo(parallel(b)));
  final distances = <double>[];
  for (var i = 0; i < ordered.length; i++) {
    final origin = ordered[i];
    final axis = parallel(origin);
    final cross = perpendicular(origin);
    var best = double.infinity;
    for (final step in [-1, 1]) {
      for (var j = i + step; j >= 0 && j < ordered.length; j += step) {
        final distance = (axis - parallel(ordered[j])).abs();
        if (distance >= best) break;
        if (distance > .5 &&
            (cross - perpendicular(ordered[j])).abs() <= tolerance) {
          best = distance;
          break;
        }
      }
    }
    if (best.isFinite) distances.add(best);
  }
  distances.sort();
  return distances.isEmpty
      ? fallback
      : distances[(distances.length * .35).floor()];
}

double _collisionLimit(double separation, double gap, double minimum) {
  final limit = math.max(
    math.min(minimum, math.max(2.0, separation - .3)),
    separation - gap,
  );
  // A minimum of two pixels overlaps when distinct seats are closer than that.
  return limit < separation ? limit : separation * .8;
}

List<Size> _computeIsotropicNodeSizes(
  List<Offset> centers,
  double usableW,
  double usableH,
) {
  final count = centers.length;
  if (count == 0) return const [];
  if (count == 1) return const [Size(52.0, 32.0)];

  final useGrid = count > 32;
  final indices = List<int>.generate(count, (i) => i, growable: false);
  final estimateCell = math.max(8.0, math.sqrt(usableW * usableH / count));
  final estimateGrid = useGrid ? _SeatGrid(centers, estimateCell) : null;
  final maxRing = math.sqrt(count).ceil() ~/ 2;
  final nearestDists = <double>[];
  for (var i = 0; i < count; i++) {
    final best =
        estimateGrid?.nearestSpacing(i, maxRing) ??
        _closestSeat(centers[i], indices, centers);
    if (best.isFinite) nearestDists.add(best);
  }
  nearestDists.sort();
  final typicalSpacing = nearestDists.isEmpty
      ? 44.0
      : nearestDists[(nearestDists.length * .25).floor()];
  final gap = typicalSpacing < 16.0 ? 1.1 : 1.6;

  if (typicalSpacing < 26.0) {
    final base = (typicalSpacing * .86).clamp(5.5, 24.0);
    final sides = List<double>.filled(count, base);
    // Dimensions only shrink, so possible collisions fit the 3x3 buckets.
    final grid = useGrid ? _SeatGrid(centers, base + gap) : null;
    for (var i = 0; i < count; i++) {
      for (final j in grid?.followingNeighbors(i) ?? indices.skip(i + 1)) {
        final delta = centers[i] - centers[j];
        final separation = math.max(delta.dx.abs(), delta.dy.abs());
        if (separation < (sides[i] + sides[j]) / 2 + gap) {
          final limit = _collisionLimit(separation, gap, 4.2);
          sides[i] = math.min(sides[i], limit);
          sides[j] = math.min(sides[j], limit);
        }
      }
    }
    return [for (final side in sides) Size.square(side)];
  }

  final typicalDx = _axisSpacing(
    centers,
    tolerance: math.max(6.0, usableH * .025),
    horizontal: true,
    fallback: 48.0,
  );
  final typicalDy = _axisSpacing(
    centers,
    tolerance: math.max(6.0, usableW * .025),
    horizontal: false,
    fallback: 34.0,
  );
  var targetW = (typicalDx * .84).clamp(18.0, 52.0);
  var targetH = (typicalDy * .82).clamp(16.0, 32.0);
  targetW = math.min(targetW, targetH * 1.65);
  targetH = math.min(targetH, targetW * 1.20);

  final widths = List<double>.filled(count, targetW);
  final heights = List<double>.filled(count, targetH);

  void enforceAspect(int i) {
    widths[i] = math.min(widths[i], heights[i] * 1.65);
    heights[i] = math.min(heights[i], widths[i] * 1.20);
  }

  final grid = useGrid
      ? _SeatGrid(centers, math.max(targetW, targetH) + gap)
      : null;
  for (var i = 0; i < count; i++) {
    for (final j in grid?.followingNeighbors(i) ?? indices.skip(i + 1)) {
      final dx = (centers[i].dx - centers[j].dx).abs();
      final dy = (centers[i].dy - centers[j].dy).abs();
      if (dx < (widths[i] + widths[j]) / 2 + gap &&
          dy < (heights[i] + heights[j]) / 2 + gap) {
        if (dx / targetW >= dy / targetH) {
          final limit = _collisionLimit(dx, gap, 4.5);
          widths[i] = math.min(widths[i], limit);
          widths[j] = math.min(widths[j], limit);
        } else {
          final limit = _collisionLimit(dy, gap, 4.5);
          heights[i] = math.min(heights[i], limit);
          heights[j] = math.min(heights[j], limit);
        }
        enforceAspect(i);
        enforceAspect(j);
      }
    }
  }
  return [for (var i = 0; i < count; i++) Size(widths[i], heights[i])];
}

class LibrarySeatFloorMap extends StatefulWidget {
  static const double schoolCanvasAspect = 1.72;

  const LibrarySeatFloorMap({
    super.key,
    required this.allSeats,
    required this.visibleSeats,
    required this.selectedSeatId,
    required this.busy,
    required this.onSelectSeat,
    required this.onInspectPartial,
    required this.onUnavailableTap,
  });

  final List<(LibrarySeat, LibrarySeatStatus)> allSeats;
  final List<(LibrarySeat, LibrarySeatStatus)> visibleSeats;
  final String? selectedSeatId;
  final bool busy;
  final ValueChanged<LibrarySeat> onSelectSeat;
  final ValueChanged<LibrarySeat> onInspectPartial;
  final void Function(LibrarySeat seat, LibrarySeatStatus status)
  onUnavailableTap;

  @override
  State<LibrarySeatFloorMap> createState() => _LibrarySeatFloorMapState();
}

class _LibrarySeatFloorMapState extends State<LibrarySeatFloorMap> {
  static const double _minScale = 1.0, _maxScale = 6.0;
  final TransformationController _controller = TransformationController();
  final _zoomControls = ValueNotifier((
    percent: 100,
    showPercent: false,
    canZoomIn: true,
    canZoomOut: false,
  ));
  final _labelCutoff = ValueNotifier(0.0);
  final _keyboardSeatId = ValueNotifier<String?>(null);
  late final Listenable _paintUpdates = Listenable.merge([
    _labelCutoff,
    _keyboardSeatId,
  ]);
  final _labelPainters = <int, TextPainter>{};
  List<(String, double, double)> _geometrySignature = const [];
  double? _geometryWidth;
  _LibraryMapGeometry? _geometry;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onMatrixChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onMatrixChanged);
    _controller.dispose();
    _zoomControls.dispose();
    _labelCutoff.dispose();
    _keyboardSeatId.dispose();
    for (final label in _labelPainters.values) {
      label.dispose();
    }
    super.dispose();
  }

  void _onMatrixChanged() {
    final scale = _controller.value.getMaxScaleOnAxis();
    _zoomControls.value = (
      percent: (scale * 100).round(),
      showPercent: scale > 1.05,
      canZoomIn: scale < _maxScale - 0.05,
      canZoomOut: scale > _minScale + 0.05,
    );
    _updateLabelCutoff(scale, hysteresis: scale > _minScale);
  }

  void _updateLabelCutoff(double scale, {required bool hysteresis}) {
    final thresholds = _geometry?.sortedThresholds;
    if (thresholds == null) return;
    // Show labels at the original threshold, then keep them until the scale
    // falls slightly below it. A pan or a scale update between thresholds
    // only updates the InteractiveViewer transform.
    final target = hysteresis
        ? _labelCutoff.value.clamp(scale, scale + 0.05)
        : scale;
    var low = 0;
    var high = thresholds.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (thresholds[mid] <= target) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    _labelCutoff.value = low == 0 ? 0 : thresholds[low - 1];
  }

  _LibraryMapGeometry _geometryFor(List<LibrarySeat> seats, double width) {
    final signature = [for (final seat in seats) (seat.id, seat.x!, seat.y!)];
    if (_geometryWidth != width || !listEquals(signature, _geometrySignature)) {
      _geometrySignature = signature;
      _geometryWidth = width;
      _geometry = _LibraryMapGeometry(
        computeLibraryFloorMapLayout(seats, width),
      );
      _updateLabelCutoff(
        _controller.value.getMaxScaleOnAxis(),
        hysteresis: false,
      );
    }
    return _geometry!;
  }

  void _zoomBy(double factor, Size viewport) {
    final current = _controller.value;
    final currentScale = current.getMaxScaleOnAxis();
    final nextScale = (currentScale * factor).clamp(_minScale, _maxScale);
    final applied = nextScale / currentScale;
    if ((applied - 1).abs() < 0.01) return;

    final fx = viewport.width / 2;
    final fy = viewport.height / 2;
    final tx = fx - (fx - current.storage[12]) * applied;
    final ty = fy - (fy - current.storage[13]) * applied;
    final minTx = viewport.width * (1 - nextScale);
    final minTy = viewport.height * (1 - nextScale);
    _controller.value = Matrix4.diagonal3Values(nextScale, nextScale, 1)
      ..setTranslationRaw(
        tx.clamp(minTx, 0.0).toDouble(),
        ty.clamp(minTy, 0.0).toDouble(),
        0,
      );
  }

  void _resetZoom() {
    _controller.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) => Consumer(
    builder: (context, ref, _) {
      final highContrast = AppVisualPolicy.of(
        context,
        ref.watch(currentAppearanceProvider),
      ).highContrast;
      final card = _buildCard(context, highContrast);
      if (!highContrast || MediaQuery.highContrastOf(context)) return card;
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(highContrast: true),
        child: card,
      );
    },
  );

  Widget _buildCard(BuildContext context, bool highContrast) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visibleIds = {for (final (seat, _) in widget.visibleSeats) seat.id};
    final coordEntries = widget.allSeats
        .where((item) => item.$1.hasCoordinates)
        .toList();
    final coordSeats = [for (final (seat, _) in coordEntries) seat];

    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final geometry = _geometryFor(coordSeats, constraints.maxWidth);
            final layout = geometry.layout;
            final viewportSize = Size(layout.canvasWidth, layout.canvasHeight);
            final tones = {
              for (final status in LibrarySeatStatus.values)
                status: LibrarySeatPalette.toneOf(context, status),
            };
            final painter = LibrarySeatMapPainter._(
              geometry,
              [
                for (var i = 0; i < coordEntries.length; i++)
                  (
                    seat: coordEntries[i].$1,
                    status: coordEntries[i].$2,
                    visible: visibleIds.contains(coordEntries[i].$1.id),
                    selected:
                        widget.selectedSeatId == coordEntries[i].$1.id &&
                        coordEntries[i].$2 == LibrarySeatStatus.available &&
                        visibleIds.contains(coordEntries[i].$1.id),
                  ),
              ],
              tones: tones,
              selectedTone: LibrarySeatPalette.toneOf(
                context,
                LibrarySeatStatus.available,
                selected: true,
              ),
              hiddenBorder: colors.outlineVariant.withValues(alpha: .35),
              highContrast: highContrast,
              busy: widget.busy,
              onSeatTap: _activateSeat,
              labelCutoff: _labelCutoff,
              keyboardSeatId: _keyboardSeatId,
              keyboardOutline: colors.onSurface,
              repaint: _paintUpdates,
              textStyle: theme.textTheme.bodyMedium ?? const TextStyle(),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
              locale: Localizations.maybeLocaleOf(context),
              labelPainters: _labelPainters,
            );
            for (final label in _labelPainters.values) {
              label.dispose();
            }
            _labelPainters.clear();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ValueListenableBuilder(
                  valueListenable: _zoomControls,
                  builder: (context, zoom, _) => Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.xs,
                    children: [
                      Text(
                        zoom.showPercent
                            ? '平面分布 · 缩放 ${zoom.percent}%'
                            : '平面分布',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFeatures: tabularTime,
                        ),
                      ),
                      CourseSurface(
                        dense: true,
                        radius: AppRadius.input,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: const ValueKey('library-map-zoom-in'),
                              tooltip: '放大平面图',
                              constraints: const BoxConstraints(
                                minWidth: AppLayout.minTap,
                                minHeight: AppLayout.minTap,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const AppIcon(
                                AppIcons.zoomIn,
                                size: AppControl.icon,
                              ),
                              onPressed: !zoom.canZoomIn
                                  ? null
                                  : () => _zoomBy(1.5, viewportSize),
                            ),
                            IconButton(
                              key: const ValueKey('library-map-zoom-out'),
                              tooltip: '缩小平面图',
                              constraints: const BoxConstraints(
                                minWidth: AppLayout.minTap,
                                minHeight: AppLayout.minTap,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const AppIcon(
                                AppIcons.zoomOut,
                                size: AppControl.icon,
                              ),
                              onPressed: !zoom.canZoomOut
                                  ? null
                                  : () => _zoomBy(1 / 1.5, viewportSize),
                            ),
                            IconButton(
                              key: const ValueKey('library-map-zoom-fit'),
                              tooltip: '重置视图',
                              constraints: const BoxConstraints(
                                minWidth: AppLayout.minTap,
                                minHeight: AppLayout.minTap,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const AppIcon(
                                AppIcons.zoomFit,
                                size: AppControl.icon,
                              ),
                              onPressed: !zoom.canZoomOut ? null : _resetZoom,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.inset),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow.withValues(
                        alpha: highContrast ? 1.0 : 0.65,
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
                      key: const ValueKey('library-floor-map-viewport'),
                      width: layout.canvasWidth,
                      height: layout.canvasHeight,
                      child: InteractiveViewer(
                        key: const ValueKey('library-floor-map-viewer'),
                        transformationController: _controller,
                        minScale: _minScale,
                        maxScale: _maxScale,
                        clipBehavior: Clip.none,
                        boundaryMargin: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 12,
                        ),
                        child: Focus(
                          includeSemantics: false,
                          canRequestFocus:
                              !widget.busy &&
                              painter._nextSeatId(null, backwards: false) !=
                                  null,
                          onFocusChange: (focused) {
                            _keyboardSeatId.value = focused
                                ? painter._nextSeatId(
                                    null,
                                    backwards: HardwareKeyboard
                                        .instance
                                        .isShiftPressed,
                                  )
                                : null;
                          },
                          onKeyEvent: (node, event) =>
                              _handleSeatKey(event, painter),
                          child: RepaintBoundary(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              excludeFromSemantics: true,
                              onTapUp: widget.busy
                                  ? null
                                  : (details) =>
                                        painter._tapAt(details.localPosition),
                              child: CustomPaint(
                                size: viewportSize,
                                painter: painter,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (highContrast) _LibrarySeatHighContrastLegend(tones: tones),
              ],
            );
          },
        ),
      ),
    );
  }

  KeyEventResult _handleSeatKey(KeyEvent event, LibrarySeatMapPainter painter) {
    if (widget.busy || event is KeyUpEvent) return KeyEventResult.ignored;
    final id = _keyboardSeatId.value;
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      final next = painter._nextSeatId(
        id,
        backwards: HardwareKeyboard.instance.isShiftPressed,
      );
      // The normal traversal policy handles leaving the canvas at either end.
      if (next == null) return KeyEventResult.ignored;
      _keyboardSeatId.value = next;
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) painter._activateId(id);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _activateSeat(LibrarySeat seat, LibrarySeatStatus status) {
    if (widget.busy) return;
    switch (status) {
      case LibrarySeatStatus.available:
        widget.onSelectSeat(seat);
      case LibrarySeatStatus.partial:
        widget.onInspectPartial(seat);
      default:
        widget.onUnavailableTap(seat, status);
    }
  }
}

class _LibraryMapGeometry {
  _LibraryMapGeometry(this.layout)
    : rects = [
        for (var i = 0; i < layout.positions.length; i++)
          Rect.fromCenter(
            center: layout.positions[i],
            width: layout.sizes[i].width,
            height: layout.sizes[i].height,
          ),
      ],
      labelThresholds = [
        for (final size in layout.sizes)
          math.max(12.5 / layout.medianNodeWidth, 10.5 / size.width),
      ] {
    sortedThresholds = labelThresholds.toSet().toList()..sort();
  }

  final LibraryFloorMapLayout layout;
  final List<Rect> rects;
  final List<double> labelThresholds;
  late final List<double> sortedThresholds;
}

typedef _LibraryMapSeat = ({
  LibrarySeat seat,
  LibrarySeatStatus status,
  bool visible,
  bool selected,
});

@visibleForTesting
class LibrarySeatMapPainter extends CustomPainter {
  LibrarySeatMapPainter._(
    this._geometry,
    this._nodes, {
    required this.tones,
    required this.selectedTone,
    required this.hiddenBorder,
    required this.highContrast,
    required this.busy,
    required this.onSeatTap,
    required this.labelCutoff,
    required this.keyboardSeatId,
    required this.keyboardOutline,
    required Listenable repaint,
    required this.textStyle,
    required this.textScaler,
    required this.textDirection,
    required this.locale,
    required this.labelPainters,
  }) : super(repaint: repaint);

  final _LibraryMapGeometry _geometry;
  final List<_LibraryMapSeat> _nodes;
  final Map<LibrarySeatStatus, LibrarySeatTone> tones;
  final LibrarySeatTone selectedTone;
  final Color hiddenBorder;
  final bool highContrast;
  final bool busy;
  final void Function(LibrarySeat, LibrarySeatStatus) onSeatTap;
  final ValueListenable<double> labelCutoff;
  final ValueListenable<String?> keyboardSeatId;
  final Color keyboardOutline;
  final TextStyle textStyle;
  final TextScaler textScaler;
  final TextDirection textDirection;
  final Locale? locale;
  final Map<int, TextPainter> labelPainters;

  LibraryFloorMapLayout get layout => _geometry.layout;

  String? _nextSeatId(String? currentId, {required bool backwards}) {
    final start = _nodes.indexWhere(
      (node) => node.visible && node.seat.id == currentId,
    );
    final step = backwards ? -1 : 1;
    final initial = start == -1 && backwards ? _nodes.length : start;
    for (var i = initial + step; i >= 0 && i < _nodes.length; i += step) {
      if (_nodes[i].visible) return _nodes[i].seat.id;
    }
    return null;
  }

  void _activateId(String? id) {
    for (final node in _nodes) {
      if (node.visible && node.seat.id == id) {
        onSeatTap(node.seat, node.status);
        return;
      }
    }
  }

  void _tapAt(Offset point) {
    // Hit test in reverse paint order, as Stack did for coincident seats.
    for (var i = _nodes.length - 1; i >= 0; i--) {
      final node = _nodes[i];
      if (node.visible && _geometry.rects[i].contains(point)) {
        onSeatTap(node.seat, node.status);
        return;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final outline = Paint()..style = PaintingStyle.stroke;
    final cutoff = labelCutoff.value;
    final focusedId = keyboardSeatId.value;
    for (var i = 0; i < _nodes.length; i++) {
      final node = _nodes[i];
      final rect = _geometry.rects[i];
      final radius = (rect.shortestSide * 0.24).clamp(2.0, 7.0);
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      final narrow = rect.width < 12;
      if (!node.visible) {
        _paintHiddenSeat(canvas, shape, outline, narrow ? 0.55 : 0.7);
        continue;
      }
      final tone = node.selected ? selectedTone : tones[node.status]!;
      final showLabel = _geometry.labelThresholds[i] <= cutoff;
      final borderWidth = node.selected
          ? (narrow ? 1.0 : 1.5)
          : (highContrast ? (narrow ? 0.85 : 1.0) : (narrow ? 0.55 : 0.8));
      canvas.drawRRect(shape, fill..color = tone.background);
      canvas.drawDRRect(
        shape,
        shape.deflate(borderWidth),
        fill..color = tone.border,
      );
      if (highContrast && !node.selected) {
        _paintHighContrastSeatMarker(
          canvas,
          status: node.status,
          rect: rect,
          shape: shape,
          borderWidth: borderWidth,
          radius: radius,
          showLabel: showLabel,
          ink: tone.foreground,
          fill: fill,
          stroke: outline,
        );
      }
      if (showLabel) {
        _paintLabel(canvas, i, node, rect, borderWidth, tone.foreground);
      }
      if (node.seat.id == focusedId) {
        final focusWidth = highContrast && narrow ? 1.1 : 1.5;
        canvas.drawRRect(
          shape.deflate(focusWidth / 2),
          outline
            ..color = keyboardOutline
            ..strokeWidth = focusWidth
            ..strokeCap = StrokeCap.butt,
        );
      }
    }
  }

  void _paintHiddenSeat(Canvas canvas, RRect shape, Paint paint, double width) {
    final path = Path()..addRRect(shape.deflate(width / 2));
    final dashes = Path();
    for (final metric in path.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 3.5) {
        dashes.addPath(
          metric.extractPath(start, math.min(start + 2, metric.length)),
          Offset.zero,
        );
      }
    }
    canvas.drawPath(
      dashes,
      paint
        ..color = hiddenBorder
        ..strokeWidth = width
        ..strokeCap = StrokeCap.butt,
    );
  }

  Rect _labelBoundsFor(Rect rect, _LibraryMapSeat node, double borderWidth) {
    if (!highContrast || node.selected) return rect;
    final narrow = rect.width < 12;
    switch (node.status) {
      case LibrarySeatStatus.available:
        return rect;
      case LibrarySeatStatus.partial:
      case LibrarySeatStatus.occupied:
      case LibrarySeatStatus.closed:
        final insetY = borderWidth + (narrow ? 0.45 : 0.8);
        final bandH = _highContrastIndicatorBandHeight(rect);
        final airGap = narrow ? 0.25 : 0.6;
        final bottom = rect.bottom - insetY - bandH - airGap;
        final top = rect.top + borderWidth;
        if (bottom <= top + 1.0) return rect;
        return Rect.fromLTRB(rect.left, top, rect.right, bottom);
      case LibrarySeatStatus.viewOnly:
        final frame = _highContrastViewOnlyFrame(
          rect,
          borderWidth,
          showLabel: true,
        );
        final inner = rect.deflate(frame.innerDeflate);
        return inner.width > 2.0 && inner.height > 2.0 ? inner : rect;
    }
  }

  void _paintLabel(
    Canvas canvas,
    int index,
    _LibraryMapSeat node,
    Rect rect,
    double borderWidth,
    Color foreground,
  ) {
    final label = labelPainters.putIfAbsent(
      index,
      () => TextPainter(
        text: TextSpan(
          text: node.seat.label,
          style: textStyle.copyWith(
            color: foreground,
            fontSize: AppType.caption,
            fontWeight: node.selected ? FontWeight.w700 : FontWeight.w600,
            fontFeatures: tabularTime,
          ),
        ),
        textScaler: textScaler,
        textDirection: textDirection,
        locale: locale,
        maxLines: 1,
        textWidthBasis: TextWidthBasis.longestLine,
      )..layout(),
    );
    final labelRect = _labelBoundsFor(rect, node, borderWidth);
    final compactHc =
        highContrast &&
        !node.selected &&
        node.status != LibrarySeatStatus.available;
    final padX = compactHc
        ? (labelRect.width * 0.04).clamp(0.2, 2.0)
        : (labelRect.width * 0.08).clamp(0.5, 3.0);
    final padY = compactHc
        ? (labelRect.height * 0.04).clamp(0.15, 1.5)
        : (labelRect.height * 0.06).clamp(0.5, 2.0);
    final availableWidth = math.max(1.0, labelRect.width - 2 * padX);
    final availableHeight = math.max(1.0, labelRect.height - 2 * padY);
    final scale = math.min(
      1.0,
      math.min(availableWidth / label.width, availableHeight / label.height),
    );
    canvas.save();
    canvas.translate(labelRect.center.dx, labelRect.center.dy);
    canvas.scale(scale);
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    canvas.restore();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (_) => [
        for (var i = 0; i < _nodes.length; i++)
          if (_nodes[i].visible)
            CustomPainterSemantics(
              key: ValueKey((_nodes[i].seat.id, i)),
              rect: _geometry.rects[i],
              properties: SemanticsProperties(
                label:
                    '${_nodes[i].seat.label}，${LibrarySeatPalette.statusLabel(_nodes[i].status)}',
                textDirection: textDirection,
                button: true,
                selected: _nodes[i].selected,
                enabled: !busy,
                onTap: busy
                    ? null
                    : () => onSeatTap(_nodes[i].seat, _nodes[i].status),
              ),
            ),
      ];

  @override
  bool shouldRebuildSemantics(LibrarySeatMapPainter oldDelegate) =>
      _geometry != oldDelegate._geometry ||
      busy != oldDelegate.busy ||
      onSeatTap != oldDelegate.onSeatTap ||
      textDirection != oldDelegate.textDirection ||
      !listEquals(_nodes, oldDelegate._nodes);

  @override
  bool shouldRepaint(LibrarySeatMapPainter oldDelegate) => true;
}

double _highContrastIndicatorBandHeight(Rect rect) => rect.width < 12
    ? (rect.height * 0.21).clamp(1.5, 2.2)
    : (rect.height * 0.24).clamp(2.2, 5.0);

({double outerDeflate, double innerDeflate}) _highContrastViewOnlyFrame(
  Rect rect,
  double borderWidth, {
  required bool showLabel,
}) {
  final narrow = rect.width < 12;
  final innerShortest = math.max(
    1.0,
    math.min(rect.width, rect.height) - borderWidth * 2,
  );
  final gap = narrow
      ? (showLabel
            ? (innerShortest * 0.075).clamp(0.50, 0.70)
            : (innerShortest * 0.16).clamp(0.55, 1.35))
      : (showLabel
            ? (innerShortest * 0.10).clamp(1.0, 1.8)
            : (innerShortest * 0.12).clamp(1.2, 2.2));
  final outerDeflate = borderWidth + gap;
  final remaining = math.min(rect.width, rect.height) - outerDeflate * 2;
  if (remaining <= 0.6) {
    return (outerDeflate: outerDeflate, innerDeflate: outerDeflate);
  }
  final rawStroke = narrow
      ? (showLabel
            ? (innerShortest * 0.055).clamp(0.42, 0.55)
            : (innerShortest * 0.10).clamp(0.55, 0.85))
      : (showLabel
            ? (innerShortest * 0.05).clamp(0.75, 0.95)
            : (innerShortest * 0.06).clamp(0.85, 1.1));
  final innerStroke = math.min(rawStroke, remaining * 0.35);
  return (outerDeflate: outerDeflate, innerDeflate: outerDeflate + innerStroke);
}

void _paintHighContrastSeatMarker(
  Canvas canvas, {
  required LibrarySeatStatus status,
  required Rect rect,
  required RRect shape,
  required double borderWidth,
  required double radius,
  required bool showLabel,
  required Color ink,
  required Paint fill,
  required Paint stroke,
}) {
  final narrow = rect.width < 12;
  final innerShortest = math.max(
    1.0,
    math.min(rect.width, rect.height) - borderWidth * 2,
  );
  final insetY = borderWidth + (narrow ? 0.45 : 0.8);

  switch (status) {
    case LibrarySeatStatus.available:
      return;
    case LibrarySeatStatus.partial:
      final rawInsetX = math.max(
        borderWidth + (narrow ? 0.55 : 0.9),
        radius * 0.52,
      );
      final insetX = math.min(rawInsetX, rect.width * 0.25);
      final left = rect.left + insetX;
      final right = rect.right - insetX;
      if (right <= left) return;
      final bottom = rect.bottom - insetY;
      final top = showLabel
          ? bottom -
                (_highContrastIndicatorBandHeight(rect) * 0.62).clamp(1.1, 3.0)
          : math.min(bottom - 1.0, rect.center.dy + (narrow ? 0.15 : 0.35));
      if (bottom <= top) return;
      canvas.drawRect(
        Rect.fromLTRB(left, top, right, bottom),
        fill..color = ink,
      );
    case LibrarySeatStatus.occupied:
      if (showLabel) {
        final bandH = _highContrastIndicatorBandHeight(rect);
        final dotR = (bandH * 0.40).clamp(0.75, 2.2);
        final cy = rect.bottom - insetY - bandH / 2;
        canvas.drawCircle(Offset(rect.center.dx, cy), dotR, fill..color = ink);
      } else {
        final dotR = (innerShortest * 0.26).clamp(1.0, 5.5);
        canvas.drawCircle(rect.center, dotR, fill..color = ink);
      }
    case LibrarySeatStatus.closed:
      final double arm, strokeW, cy;
      if (showLabel) {
        final bandH = _highContrastIndicatorBandHeight(rect);
        arm = (bandH * 0.38).clamp(0.75, 2.2);
        strokeW = (bandH * 0.24).clamp(0.7, 1.35);
        cy = rect.bottom - insetY - bandH / 2;
      } else {
        arm = (innerShortest * 0.27).clamp(1.0, 6.0);
        strokeW = (innerShortest * 0.14).clamp(0.85, 1.8);
        cy = rect.center.dy;
      }
      final cx = rect.center.dx;
      stroke
        ..color = ink
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - arm, cy - arm),
        Offset(cx + arm, cy + arm),
        stroke,
      );
      canvas.drawLine(
        Offset(cx + arm, cy - arm),
        Offset(cx - arm, cy + arm),
        stroke,
      );
    case LibrarySeatStatus.viewOnly:
      final frame = _highContrastViewOnlyFrame(
        rect,
        borderWidth,
        showLabel: showLabel,
      );
      if (frame.innerDeflate <= frame.outerDeflate) return;
      canvas.drawDRRect(
        shape.deflate(frame.outerDeflate),
        shape.deflate(frame.innerDeflate),
        fill..color = ink,
      );
  }
}

class _LibrarySeatHighContrastLegend extends StatelessWidget {
  const _LibrarySeatHighContrastLegend({required this.tones});

  final Map<LibrarySeatStatus, LibrarySeatTone> tones;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w600,
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '图例',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final status in LibrarySeatStatus.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: CustomPaint(
                      size: const Size.square(14),
                      painter: _LibrarySeatLegendGlyphPainter(
                        status: status,
                        tone: tones[status]!,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    LibrarySeatPalette.statusLabel(status),
                    style: labelStyle,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _LibrarySeatLegendGlyphPainter extends CustomPainter {
  const _LibrarySeatLegendGlyphPainter({
    required this.status,
    required this.tone,
  });

  final LibrarySeatStatus status;
  final LibrarySeatTone tone;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = (rect.shortestSide * 0.24).clamp(2.0, 7.0);
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final fill = Paint();
    final stroke = Paint()..style = PaintingStyle.stroke;
    const borderWidth = 1.0;
    canvas.drawRRect(shape, fill..color = tone.background);
    canvas.drawDRRect(
      shape,
      shape.deflate(borderWidth),
      fill..color = tone.border,
    );
    _paintHighContrastSeatMarker(
      canvas,
      status: status,
      rect: rect,
      shape: shape,
      borderWidth: borderWidth,
      radius: radius,
      showLabel: false,
      ink: tone.foreground,
      fill: fill,
      stroke: stroke,
    );
  }

  @override
  bool shouldRepaint(_LibrarySeatLegendGlyphPainter oldDelegate) =>
      status != oldDelegate.status ||
      tone.background != oldDelegate.tone.background ||
      tone.border != oldDelegate.tone.border ||
      tone.foreground != oldDelegate.tone.foreground;
}

class LibrarySeatGridRow extends StatelessWidget {
  const LibrarySeatGridRow({
    super.key,
    required this.items,
    required this.columns,
    required this.date,
    required this.start,
    required this.end,
    required this.hasValidRange,
    required this.selectedSeatId,
    required this.busy,
    required this.onSelectSeat,
    required this.onInspectPartial,
    required this.onUnavailableTap,
  });

  final List<(LibrarySeat, LibrarySeatStatus)> items;
  final int columns;
  final DateTime date;
  final TimeOfDay? start;
  final TimeOfDay? end;
  final bool hasValidRange;
  final String? selectedSeatId;
  final bool busy;
  final ValueChanged<LibrarySeat> onSelectSeat;
  final ValueChanged<LibrarySeat> onInspectPartial;
  final void Function(LibrarySeat seat, LibrarySeatStatus status)
  onUnavailableTap;

  static int columnsFor(BuildContext context, double width) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    if (width < 340 || scale >= 1.8) return 2;
    if (width < 460 && scale >= 1.35) return 3;
    return width >= 600 ? 5 : 4;
  }

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            Expanded(
              child: i < items.length
                  ? _tile(context, items[i].$1, items[i].$2)
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    LibrarySeat seat,
    LibrarySeatStatus status,
  ) {
    final theme = Theme.of(context);
    final selected =
        selectedSeatId == seat.id && status == LibrarySeatStatus.available;
    final tone = LibrarySeatPalette.toneOf(context, status, selected: selected);
    final label = LibrarySeatPalette.statusLabel(status);
    final highContrast = MediaQuery.highContrastOf(context);
    final canSelect = status == LibrarySeatStatus.available;

    String? subText;
    if (hasValidRange &&
        (status == LibrarySeatStatus.partial ||
            status == LibrarySeatStatus.occupied)) {
      final overlaps = seat.overlappingReservations(
        date,
        start!.hour * 60 + start!.minute,
        end!.hour * 60 + end!.minute,
      );
      if (overlaps.isNotEmpty) {
        subText = '已约 ${overlaps.map(formatLibraryInterval).join('、')}';
      }
    }

    return Semantics(
      button: true,
      selected: selected,
      label: '${seat.label}，$label${subText == null ? '' : '，$subText'}',
      child: Material(
        color: tone.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(
            width: selected ? 1.5 : (highContrast ? 1.2 : 0.7),
            color: tone.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: busy
              ? null
              : () {
                  if (canSelect) {
                    onSelectSeat(seat);
                  } else if (status == LibrarySeatStatus.partial) {
                    onInspectPartial(seat);
                  } else {
                    onUnavailableTap(seat, status);
                  }
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.sm,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          seat.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: selected
                                ? tone.foreground
                                : theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                            fontFeatures: tabularTime,
                          ),
                        ),
                      ),
                      if (selected)
                        AppIcon(
                          AppIcons.check,
                          size: 14,
                          color: tone.foreground,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone.dot,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: AppType.caption,
                            color: tone.foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (subText != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: AppType.micro,
                        color: tone.foreground.withValues(alpha: .88),
                        fontFeatures: tabularTime,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LibrarySeatLoadingSkeleton extends StatelessWidget {
  const LibrarySeatLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = colors.surfaceContainerHighest.withValues(alpha: .42);
    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 16,
              width: 140,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(AppSpace.sm),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Container(
              height: 220,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(AppRadius.inset),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
