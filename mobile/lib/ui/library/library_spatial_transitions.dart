import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';

enum _SpatialTransitionKind {
  floorEnter,
  floorExit,
  zoneDrillIn,
  zonePullOut,
  lateral,
}

/// GPU-composited spatial depth transition across Level 1 (floors), Level 2
/// (floor schematic), and Level 3 (zone seat map). Keeps active height unbound-safe
/// inside scrolling slivers and blocks all hit testing/focus/semantics on exit.
class LibrarySpatialLevelTransition extends StatefulWidget {
  const LibrarySpatialLevelTransition({
    super.key,
    required this.level,
    required this.contentKey,
    required this.focusAnchor,
    required this.child,
  });

  final int level;
  final Object contentKey;
  final Alignment focusAnchor;
  final Widget child;

  @override
  State<LibrarySpatialLevelTransition> createState() =>
      _LibrarySpatialLevelTransitionState();
}

class _LibrarySpatialLevelTransitionState
    extends State<LibrarySpatialLevelTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1.0,
  );
  Widget? _outgoing;
  late Object _currentKey = widget.contentKey;
  late int _currentLevel = widget.level;
  _SpatialTransitionKind _kind = _SpatialTransitionKind.lateral;
  Alignment _anchor = Alignment.center;
  int _outgoingToken = 0;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && _outgoing != null && mounted) {
        setState(() => _outgoing = null);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) &&
        (_outgoing != null || _controller.value < 1.0)) {
      _outgoing = null;
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant LibrarySpatialLevelTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.contentKey == _currentKey) {
      _currentLevel = widget.level;
      return;
    }

    final prevLevel = _currentLevel;
    final nextLevel = widget.level;
    _kind = switch ((prevLevel, nextLevel)) {
      (0, 1) => _SpatialTransitionKind.floorEnter,
      (1, 0) || (2, 0) => _SpatialTransitionKind.floorExit,
      (1, 2) || (0, 2) => _SpatialTransitionKind.zoneDrillIn,
      (2, 1) => _SpatialTransitionKind.zonePullOut,
      _ => _SpatialTransitionKind.lateral,
    };
    _anchor = widget.focusAnchor;
    _currentKey = widget.contentKey;
    _currentLevel = nextLevel;

    if (MediaQuery.disableAnimationsOf(context)) {
      _outgoing = null;
      _controller.value = 1.0;
      return;
    }

    _outgoingToken++;
    _outgoing = KeyedSubtree(
      key: ValueKey('library-spatial-outgoing-$_outgoingToken'),
      child: oldWidget.child,
    );
    final duration = switch (_kind) {
      _SpatialTransitionKind.floorEnter ||
      _SpatialTransitionKind.zoneDrillIn => AppMotion.routeEnter,
      _SpatialTransitionKind.floorExit ||
      _SpatialTransitionKind.zonePullOut => AppMotion.routeExit,
      _SpatialTransitionKind.lateral => AppMotion.segment,
    };
    _controller.duration = duration;
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final activeChild = KeyedSubtree(
      key: ValueKey('library-spatial-child-$_currentKey'),
      child: widget.child,
    );

    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        child: activeChild,
        builder: (context, incomingChild) {
          final raw = _controller.value;
          final animating = !reduced && _outgoing != null && raw < 1.0;
          final t = animating ? AppMotion.navigationCurve.transform(raw) : 1.0;

          final (
            double inScale,
            Offset inOffset,
            double inOpacity,
            Alignment inAlign,
            double outScale,
            Offset outOffset,
            double outOpacity,
            Alignment outAlign,
            bool outgoingOnTop,
          ) = switch (_kind) {
            _SpatialTransitionKind.floorEnter => (
              0.93 + 0.07 * t,
              Offset(0, 20.0 * (1 - t)),
              t.clamp(0.0, 1.0),
              Alignment.topCenter,
              1.0 - 0.06 * t,
              Offset(0, 12.0 * t),
              (1.0 - t * 1.18).clamp(0.0, 1.0),
              Alignment.topCenter,
              false,
            ),
            _SpatialTransitionKind.floorExit => (
              0.94 + 0.06 * t,
              Offset(0, -10.0 * (1 - t)),
              t.clamp(0.0, 1.0),
              Alignment.topCenter,
              1.0 - 0.06 * t,
              Offset(0, 16.0 * t),
              (1.0 - t * 1.22).clamp(0.0, 1.0),
              Alignment.topCenter,
              true,
            ),
            _SpatialTransitionKind.zoneDrillIn => (
              0.90 + 0.10 * t,
              Offset(_anchor.x * 16.0 * (1 - t), _anchor.y * 12.0 * (1 - t)),
              t.clamp(0.0, 1.0),
              _anchor,
              1.0 + 0.18 * t,
              Offset.zero,
              (1.0 - t * 1.25).clamp(0.0, 1.0),
              _anchor,
              false,
            ),
            _SpatialTransitionKind.zonePullOut => (
              1.14 - 0.14 * t,
              Offset.zero,
              t.clamp(0.0, 1.0),
              _anchor,
              1.0 - 0.09 * t,
              Offset(_anchor.x * 14.0 * t, _anchor.y * 10.0 * t),
              (1.0 - t * 1.25).clamp(0.0, 1.0),
              _anchor,
              true,
            ),
            _SpatialTransitionKind.lateral => (
              0.96 + 0.04 * t,
              Offset.zero,
              t.clamp(0.0, 1.0),
              Alignment.center,
              1.0 - 0.04 * t,
              Offset.zero,
              (1.0 - t * 1.15).clamp(0.0, 1.0),
              Alignment.center,
              false,
            ),
          };

          final incomingLayer = Opacity(
            key: ValueKey('library-spatial-active-$_currentKey'),
            opacity: animating ? inOpacity : 1.0,
            child: Transform.translate(
              offset: animating ? inOffset : Offset.zero,
              child: Transform.scale(
                scale: animating ? inScale : 1.0,
                alignment: animating ? inAlign : Alignment.center,
                child: incomingChild,
              ),
            ),
          );

          if (!animating) {
            return Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [incomingLayer],
            );
          }

          final outgoingLayer = Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: TickerMode(
              enabled: false,
              child: ExcludeSemantics(
                child: ExcludeFocus(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: outOpacity,
                      child: Transform.translate(
                        offset: outOffset,
                        child: Transform.scale(
                          scale: outScale,
                          alignment: outAlign,
                          child: _outgoing,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          return Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: outgoingOnTop
                ? [incomingLayer, outgoingLayer]
                : [outgoingLayer, incomingLayer],
          );
        },
      ),
    );
  }
}

/// Shared-axis planar-to-list depth transition for Level 3 (`平面选座图 <-> 紧凑网格`).
class LibrarySeatViewModeTransition extends StatefulWidget {
  const LibrarySeatViewModeTransition({
    super.key,
    required this.usingMap,
    required this.mapChild,
    required this.gridChild,
  });

  final bool usingMap;
  final Widget mapChild;
  final Widget gridChild;

  @override
  State<LibrarySeatViewModeTransition> createState() =>
      _LibrarySeatViewModeTransitionState();
}

class _LibrarySeatViewModeTransitionState
    extends State<LibrarySeatViewModeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1.0,
    duration: AppMotion.segment,
  );
  Widget? _outgoing;
  late bool _toGrid = !widget.usingMap;
  int _outgoingToken = 0;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && _outgoing != null && mounted) {
        setState(() => _outgoing = null);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) &&
        (_outgoing != null || _controller.value < 1.0)) {
      _outgoing = null;
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant LibrarySeatViewModeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.usingMap == oldWidget.usingMap) return;
    _toGrid = !widget.usingMap;
    if (MediaQuery.disableAnimationsOf(context)) {
      _outgoing = null;
      _controller.value = 1.0;
      return;
    }
    _outgoingToken++;
    _outgoing = KeyedSubtree(
      key: ValueKey('library-mode-outgoing-$_outgoingToken'),
      child: oldWidget.usingMap ? oldWidget.mapChild : oldWidget.gridChild,
    );
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final activeMode = KeyedSubtree(
      key: ValueKey('library-mode-${widget.usingMap ? 'map' : 'grid'}'),
      child: widget.usingMap ? widget.mapChild : widget.gridChild,
    );

    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        child: activeMode,
        builder: (context, incomingChild) {
          final raw = _controller.value;
          final animating = !reduced && _outgoing != null && raw < 1.0;
          final t = animating ? AppMotion.segmentCurve.transform(raw) : 1.0;
          final dir = _toGrid ? 1.0 : -1.0;

          final incomingLayer = Opacity(
            key: ValueKey(
              'library-mode-active-${widget.usingMap ? 'map' : 'grid'}',
            ),
            opacity: animating ? t.clamp(0.0, 1.0) : 1.0,
            child: Transform.translate(
              offset: animating ? Offset(dir * 14.0 * (1 - t), 0) : Offset.zero,
              child: Transform.scale(
                scale: animating ? (0.97 + 0.03 * t) : 1.0,
                alignment: Alignment.center,
                child: incomingChild,
              ),
            ),
          );

          if (!animating) {
            return Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [incomingLayer],
            );
          }

          final outgoingLayer = Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: TickerMode(
              enabled: false,
              child: ExcludeSemantics(
                child: ExcludeFocus(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: (1.0 - t * 1.2).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(-dir * 14.0 * t, 0),
                        child: Transform.scale(
                          scale: 1.0 - 0.04 * t,
                          alignment: Alignment.center,
                          child: _outgoing,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          return Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: [outgoingLayer, incomingLayer],
          );
        },
      ),
    );
  }
}
