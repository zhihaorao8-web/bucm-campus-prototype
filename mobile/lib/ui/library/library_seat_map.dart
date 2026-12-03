import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_seats.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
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

List<Size> _computeIsotropicNodeSizes(
  List<Offset> centers,
  double usableW,
  double usableH,
) {
  final count = centers.length;
  if (count == 0) return const [];
  if (count == 1) return const [Size(52.0, 32.0)];

  final nearestDists = <double>[];
  for (var i = 0; i < count; i++) {
    var best = double.infinity;
    for (var j = 0; j < count; j++) {
      if (i == j) continue;
      final dist = (centers[i] - centers[j]).distance;
      if (dist > 0.5 && dist < best) best = dist;
    }
    if (best.isFinite) nearestDists.add(best);
  }
  nearestDists.sort();
  final typicalSpacing = nearestDists.isEmpty
      ? 44.0
      : nearestDists[(nearestDists.length * 0.25).floor()];
  final gap = typicalSpacing < 16.0 ? 1.1 : 1.6;

  if (typicalSpacing < 26.0) {
    final base = (typicalSpacing * 0.86).clamp(5.5, 24.0);
    final side = List<double>.filled(count, base);
    for (var i = 0; i < count; i++) {
      for (var j = i + 1; j < count; j++) {
        final dx = (centers[i].dx - centers[j].dx).abs();
        final dy = (centers[i].dy - centers[j].dy).abs();
        final needed = (side[i] + side[j]) / 2 + gap;
        if (dx < needed && dy < needed) {
          final maxEdge = math.max(dx, dy);
          final lowerBound = math.min(4.2, math.max(2.0, maxEdge - 0.3));
          final limit = math.max(lowerBound, maxEdge - gap);
          side[i] = math.min(side[i], limit);
          side[j] = math.min(side[j], limit);
        }
      }
    }
    return [for (var i = 0; i < count; i++) Size(side[i], side[i])];
  }

  final rowTol = math.max(6.0, usableH * 0.025);
  final colTol = math.max(6.0, usableW * 0.025);
  final sameRowDx = <double>[];
  final sameColDy = <double>[];

  for (var i = 0; i < count; i++) {
    var bestDx = double.infinity;
    var bestDy = double.infinity;
    for (var j = 0; j < count; j++) {
      if (i == j) continue;
      final dx = (centers[i].dx - centers[j].dx).abs();
      final dy = (centers[i].dy - centers[j].dy).abs();
      if (dy <= rowTol && dx > 0.5 && dx < bestDx) bestDx = dx;
      if (dx <= colTol && dy > 0.5 && dy < bestDy) bestDy = dy;
    }
    if (bestDx.isFinite) sameRowDx.add(bestDx);
    if (bestDy.isFinite) sameColDy.add(bestDy);
  }

  sameRowDx.sort();
  sameColDy.sort();
  final typicalDx = sameRowDx.isEmpty
      ? 48.0
      : sameRowDx[(sameRowDx.length * 0.35).floor()];
  final typicalDy = sameColDy.isEmpty
      ? 34.0
      : sameColDy[(sameColDy.length * 0.35).floor()];

  var targetW = (typicalDx * 0.84).clamp(18.0, 52.0);
  var targetH = (typicalDy * 0.82).clamp(16.0, 32.0);
  targetW = math.min(targetW, targetH * 1.65);
  targetH = math.min(targetH, targetW * 1.20);

  final widths = List<double>.filled(count, targetW);
  final heights = List<double>.filled(count, targetH);

  void enforceAspect(int index) {
    widths[index] = math.min(widths[index], heights[index] * 1.65);
    heights[index] = math.min(heights[index], widths[index] * 1.20);
  }

  for (var i = 0; i < count; i++) {
    for (var j = i + 1; j < count; j++) {
      final dx = (centers[i].dx - centers[j].dx).abs();
      final dy = (centers[i].dy - centers[j].dy).abs();
      if (dx < (widths[i] + widths[j]) / 2 + gap &&
          dy < (heights[i] + heights[j]) / 2 + gap) {
        if (dx / targetW >= dy / targetH) {
          final maxW = math.max(
            math.min(4.5, math.max(2.0, dx - 0.3)),
            dx - gap,
          );
          widths[i] = math.min(widths[i], maxW);
          widths[j] = math.min(widths[j], maxW);
        } else {
          final maxH = math.max(
            math.min(4.5, math.max(2.0, dy - 0.3)),
            dy - gap,
          );
          heights[i] = math.min(heights[i], maxH);
          heights[j] = math.min(heights[j], maxH);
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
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
              tones: {
                for (final status in LibrarySeatStatus.values)
                  status: LibrarySeatPalette.toneOf(context, status),
              },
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
                            : '平面分布 · 双指缩放或点选座位',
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
                                minWidth: 40,
                                minHeight: 40,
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
                                minWidth: 40,
                                minHeight: 40,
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
                                minWidth: 40,
                                minHeight: 40,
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
      final borderWidth = node.selected
          ? (narrow ? 1.0 : 1.5)
          : (highContrast ? 1.0 : (narrow ? 0.55 : 0.8));
      canvas.drawRRect(shape, fill..color = tone.background);
      canvas.drawDRRect(
        shape,
        shape.deflate(borderWidth),
        fill..color = tone.border,
      );
      if (_geometry.labelThresholds[i] <= cutoff) {
        _paintLabel(canvas, i, node, rect, tone.foreground);
      }
      if (node.seat.id == focusedId) {
        canvas.drawRRect(
          shape.deflate(.75),
          outline
            ..color = keyboardOutline
            ..strokeWidth = 1.5,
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
        ..strokeWidth = width,
    );
  }

  void _paintLabel(
    Canvas canvas,
    int index,
    _LibraryMapSeat node,
    Rect rect,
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
    final availableWidth = rect.width - 2 * (rect.width * 0.08).clamp(0.5, 3.0);
    final availableHeight =
        rect.height - 2 * (rect.height * 0.06).clamp(0.5, 2.0);
    final scale = math.min(
      1.0,
      math.min(availableWidth / label.width, availableHeight / label.height),
    );
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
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
