import '../../design/app_tokens.dart';
import '../common/app_icons.dart';
import '../common/app_motion_primitives.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

/// Per-playback layout only; no media, course identity or persistent storage.
class ClassroomSmallWindowPlacement {
  Offset alignment = const Offset(1, 1);
  double? widthFraction;
  static const ratio = 16 / 9;

  Rect bounds(Size viewport, double reservedTop) => Rect.fromLTRB(
    12,
    math.max(12, reservedTop),
    math.max(12, viewport.width - 12),
    math.max(math.max(12, reservedTop), viewport.height - 12),
  );

  double maximumWidth(Size viewport, double reservedTop) {
    final area = bounds(viewport, reservedTop);
    return math
        .max(
          0,
          math.min(
            420,
            math.min(
              viewport.width * .7,
              math.min(area.width, area.height * ratio),
            ),
          ),
        )
        .toDouble();
  }

  Rect? resolve(Size viewport, double reservedTop) {
    final area = bounds(viewport, reservedTop);
    final maximum = maximumWidth(viewport, reservedTop);
    // A full 48px close target must fit. Keep preferences when space is scarce.
    if (maximum < 48 * ratio) return null;
    final requested = widthFraction == null
        ? math.min(200.0, viewport.width * .34)
        : viewport.width * widthFraction!;
    final width = requested.clamp(math.min(96, maximum), maximum).toDouble();
    return Rect.fromLTWH(
      area.left + (area.width - width) * alignment.dx,
      area.top + (area.height - width / ratio) * alignment.dy,
      width,
      width / ratio,
    );
  }

  void update(
    Size viewport,
    double reservedTop,
    Offset center,
    double width, {
    required bool resize,
  }) {
    final maximum = maximumWidth(viewport, reservedTop);
    if (maximum < 48 * ratio) return;
    width = width.clamp(math.min(96, maximum), maximum).toDouble();
    if (resize) widthFraction = width / viewport.width;
    final area = bounds(viewport, reservedTop);
    final travelX = area.width - width;
    final travelY = area.height - width / ratio;
    alignment = Offset(
      travelX > 0
          ? ((center.dx - width / 2 - area.left) / travelX)
                .clamp(0, 1)
                .toDouble()
          : alignment.dx,
      travelY > 0
          ? ((center.dy - width / ratio / 2 - area.top) / travelY)
                .clamp(0, 1)
                .toDouble()
          : alignment.dy,
    );
  }
}

class ClassroomSmallWindow extends StatefulWidget {
  const ClassroomSmallWindow({
    super.key,
    required this.placement,
    required this.viewport,
    required this.reservedTop,
    required this.label,
    required this.picture,
    required this.onSwap,
    required this.onClose,
    required this.onInteraction,
    this.showControls = true,
  });
  final ClassroomSmallWindowPlacement placement;
  final Size viewport;
  final double reservedTop;
  final String label;
  final Widget picture;
  final VoidCallback onSwap, onClose, onInteraction;
  final bool showControls;

  @override
  State<ClassroomSmallWindow> createState() => _ClassroomSmallWindowState();
}

class _ClassroomSmallWindowState extends State<ClassroomSmallWindow>
    with SingleTickerProviderStateMixin {
  Rect? startRect;
  Offset startFocal = Offset.zero;
  double startScale = 1;
  int pointerCount = 0;
  int _touches = 0;
  bool _pinched = false;
  final _snap = FluidSpring(0);
  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  Offset _from = Offset.zero, _target = Offset.zero;
  Rect? get rect =>
      widget.placement.resolve(widget.viewport, widget.reservedTop);

  void _interrupt() {
    _ticker?.stop();
    _snap.snap(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && _snap.active) {
      _interrupt();
      widget.placement.alignment = _target;
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  void _advance(Duration elapsed) {
    final dt = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastTick = elapsed;
    if (_snap.advance(dt)) {
      // Interpolate in normalized space so rotation and controls can change
      // the safe rectangle in flight.
      setState(
        () => widget.placement.alignment = Offset.lerp(
          _from,
          _target,
          _snap.value,
        )!,
      );
    }
    if (!_snap.active) _ticker!.stop();
  }

  void _release(ScaleEndDetails details) {
    final dragged = startRect != null && pointerCount == 1 && !_pinched;
    startRect = null;
    final current = rect;
    if (!dragged || details.pointerCount != 0 || current == null) return;
    final area = widget.placement.bounds(widget.viewport, widget.reservedTop);
    final velocity = details.velocity.pixelsPerSecond;
    _from = widget.placement.alignment;
    // Project 120 ms, limiting a fast flick to one third of the travel.
    double project(double start, double speed, double travel) =>
        travel <= 0 ? start : start + (speed * .12 / travel).clamp(-.33, .33);
    final x = project(_from.dx, velocity.dx, area.width - current.width);
    final y = project(_from.dy, velocity.dy, area.height - current.height);
    final edge = x < .5 ? 0.0 : 1.0;
    final height = y < .12
        ? 0.0
        : y > .88
        ? 1.0
        : y;
    _target = Offset(edge.clamp(0.0, 1.0), height.clamp(0.0, 1.0));
    if (_from == _target) return;
    AppHaptics.selection();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => widget.placement.alignment = _target);
      return;
    }
    _snap.snap(0);
    _snap.animateTo(1, AppMotion.smoothSpring);
    _lastTick = Duration.zero;
    (_ticker ??= createTicker(_advance)).start();
  }

  void adjust(Offset delta, double scale) {
    _interrupt();
    final current = rect;
    if (current == null) return;
    widget.onInteraction();
    setState(
      () => widget.placement.update(
        widget.viewport,
        widget.reservedTop,
        current.center + delta,
        current.width * scale,
        resize: scale != 1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = rect;
    if (current == null) {
      return Semantics(
        label: '视频区域空间不足，小窗将在空间恢复后显示',
        child: const SizedBox.shrink(),
      );
    }
    return Positioned.fromRect(
      rect: current,
      child: Listener(
        onPointerDown: (_) {
          _interrupt();
          _pinched = ++_touches > 1;
        },
        onPointerUp: (_) => _touches--,
        onPointerCancel: (_) {
          _pinched = true;
          _touches--;
        },
        child: GestureDetector(
          key: const ValueKey('classroom-small-window'),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.onSwap,
          onScaleStart: (details) {
            _interrupt();
            if (details.pointerCount > 1) _pinched = true;
            startRect = rect;
            startFocal = details.focalPoint;
            startScale = 1;
            pointerCount = details.pointerCount;
            widget.onInteraction();
          },
          onScaleUpdate: (details) {
            if (details.pointerCount > 1) _pinched = true;
            if (pointerCount != details.pointerCount) {
              startRect = rect;
              startFocal = details.focalPoint;
              startScale = details.scale;
              pointerCount = details.pointerCount;
            }
            final initial = startRect;
            if (initial == null) return;
            setState(
              () => widget.placement.update(
                widget.viewport,
                widget.reservedTop,
                initial.center + details.focalPoint - startFocal,
                initial.width * details.scale / startScale,
                resize: details.pointerCount > 1,
              ),
            );
          },
          onScaleEnd: _release,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.small),
            child: DecoratedBox(
              key: const ValueKey('classroom-small-window-frame'),
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  color: MediaQuery.highContrastOf(context)
                      ? Colors.white.withValues(alpha: .85)
                      : Colors.white.withValues(alpha: .36),
                  width: 1.5,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(
                    button: true,
                    label: '${widget.label}小窗，点击交换主画面',
                    hint: '单指拖动，双指缩放',
                    onTap: widget.onSwap,
                    onIncrease: () => adjust(Offset.zero, 1.15),
                    onDecrease: () => adjust(Offset.zero, 1 / 1.15),
                    customSemanticsActions: {
                      CustomSemanticsAction(label: '向左移动小窗'): () =>
                          adjust(const Offset(-24, 0), 1),
                      CustomSemanticsAction(label: '向右移动小窗'): () =>
                          adjust(const Offset(24, 0), 1),
                      CustomSemanticsAction(label: '向上移动小窗'): () =>
                          adjust(const Offset(0, -24), 1),
                      CustomSemanticsAction(label: '向下移动小窗'): () =>
                          adjust(const Offset(0, 24), 1),
                    },
                    child: widget.picture,
                  ),
                  if (widget.showControls)
                    Positioned(
                      left: 8,
                      top: 0,
                      height: AppLayout.minTap,
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                widget.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: AppType.smallLabel,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.showControls)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                        tooltip: '关闭小窗',
                        onPressed: widget.onClose,
                        color: Colors.white,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                        ),
                        icon: const AppIcon(AppIcons.close, size: 18),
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
