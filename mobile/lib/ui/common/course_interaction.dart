import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide SpringDescription;
import 'package:flutter/physics.dart' show SpringDescription;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../design/app_tokens.dart';
import 'app_motion_primitives.dart';
import 'visual_policy.dart';

/// One accessible press primitive, including keyboard and cancellation. Idle
/// instances allocate their animation controller only on the first pointer
/// press with motion enabled.
class CoursePressable extends StatefulWidget {
  const CoursePressable({
    super.key,
    required this.onPressed,
    required this.child,
    this.radius = AppRadius.card,
    this.dense = false,
  });
  final VoidCallback onPressed;
  final Widget child;
  final double radius;
  final bool dense;
  @override
  State<CoursePressable> createState() => _CoursePressableState();
}

class _CoursePressableState extends State<CoursePressable>
    with SingleTickerProviderStateMixin {
  static const _pressDownSpring = SpringDescription(
    mass: 1,
    stiffness: 1100,
    damping: 62,
  );

  int? _pointer;
  Offset _origin = Offset.zero;
  bool _hovered = false;
  bool _focused = false;
  FluidSpring? _spring;
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  late BorderRadius _borderRadius;

  @override
  void initState() {
    super.initState();
    _borderRadius = BorderRadius.circular(widget.radius);
  }

  @override
  void didUpdateWidget(covariant CoursePressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.radius != widget.radius) {
      _borderRadius = BorderRadius.circular(widget.radius);
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _ensureTicking() {
    final ticker = _ticker ??= createTicker(_onTick);
    if (!ticker.isActive) {
      _lastElapsed = Duration.zero;
      ticker.start();
    }
  }

  void _stopTicker() {
    if (_ticker?.isActive == true) _ticker!.stop();
  }

  void _onTick(Duration elapsed) {
    final spring = _spring;
    if (spring == null) return;
    final dt = ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastElapsed = elapsed;
    final moved = spring.advance(dt);
    if (!spring.active) _stopTicker();
    if (moved) _tick.value++;
  }

  void _press(PointerDownEvent event) {
    if (_pointer != null || event.buttons != kPrimaryButton) return;
    _pointer = event.pointer;
    _origin = event.position;
    if (MediaQuery.disableAnimationsOf(context)) return;
    final spring = _spring ??= FluidSpring(
      0,
      spring: _pressDownSpring,
      positionTolerance: 2e-4,
      velocityTolerance: 2e-3,
    );
    if (spring.animateTo(1, _pressDownSpring)) _ensureTicking();
  }

  void _release() {
    _pointer = null;
    final spring = _spring;
    if (spring == null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      spring.snap(0);
      _stopTicker();
      _tick.value++;
      return;
    }
    if (spring.animateTo(0, AppMotion.snappySpring)) _ensureTicking();
  }

  void _endPointer(PointerEvent event) {
    if (event.pointer == _pointer) _release();
  }

  @override
  Widget build(BuildContext context) {
    final highlight = (_hovered ? .06 : 0.0) + (_focused ? .08 : 0.0);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final theme = Theme.of(context);
    final overlayColor = theme.brightness == Brightness.dark
        ? Colors.white
        : theme.colorScheme.primary;
    final borderRadius = _borderRadius;
    final minScale = widget.dense ? .99 : .98;

    Widget feedback(Widget child, double scale, double alpha) {
      return Transform.scale(
        scale: scale,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            // At rest (progress == 0 && highlight == 0) the overlay is skipped
            // entirely instead of rebuilding a transparent DecoratedBox. The
            // surrounding Transform/Stack stay mounted so the child subtree
            // keeps its element identity throughout a gesture.
            if (alpha > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: borderRadius,
                      color: overlayColor.withValues(alpha: alpha),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Semantics(
      button: true,
      enabled: true,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: Listener(
          // Provide feedback on contact while scroll/swipe can win the arena.
          onPointerDown: _press,
          onPointerMove: (event) {
            if (event.pointer == _pointer &&
                (event.position - _origin).distance > kTouchSlop) {
              _release();
            }
          },
          onPointerUp: _endPointer,
          onPointerCancel: _endPointer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapCancel: _release,
            onTap: widget.onPressed,
            // Always keep the ValueListenableBuilder/Transform/Stack mounted
            // so creating the spring on pointer down never reparents or
            // remounts the child (taps, Hero identity and ink stay stable).
            child: ValueListenableBuilder<int>(
              valueListenable: _tick,
              builder: (context, _, child) {
                final progress = reduced
                    ? 0.0
                    : (_spring?.value ?? 0.0).clamp(0.0, 1.0).toDouble();
                final scale = ui.lerpDouble(1.0, minScale, progress)!;
                final alpha = highlight + .10 * progress;
                return feedback(child!, scale, alpha);
              },
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class CourseCardLink extends StatefulWidget {
  const CourseCardLink({
    super.key,
    required this.onOpen,
    required this.child,
    this.radius = AppRadius.card,
  });
  final Future<void> Function(Object? tag) onOpen;
  final Widget child;
  final double radius;
  @override
  State<CourseCardLink> createState() => _CourseCardLinkState();
}

class _CourseCardLinkState extends State<CourseCardLink> {
  // Identity is local to this visual occurrence, not the course id. Repeated
  // segments and the focus card may legitimately show the same course.
  final tag = Object();
  bool opening = false;
  @override
  Widget build(BuildContext context) {
    final transitionTag = MediaQuery.disableAnimationsOf(context) ? null : tag;
    return CoursePressable(
      radius: widget.radius,
      onPressed: () async {
        if (opening) return;
        opening = true;
        try {
          await widget.onOpen(transitionTag);
        } finally {
          opening = false;
        }
      },
      child: CourseCardHero(tag: transitionTag, child: widget.child),
    );
  }
}

class CourseCardHero extends StatelessWidget {
  const CourseCardHero({super.key, required this.tag, required this.child});
  final Object? tag;
  final Widget child;
  @override
  Widget build(BuildContext context) => tag == null
      ? child
      : Hero(
          tag: tag!,
          transitionOnUserGestures: true,
          // Text-rich cards have different intrinsic heights. Keep the flying
          // destination vertically unconstrained and clip to the animated rect
          // rather than squeezing a Column into a short list-row rectangle.
          flightShuttleBuilder: (context, animation, direction, from, to) =>
              BackdropSuspensionScope(
                suspended: true,
                child: ClipRect(
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: (to.widget as Hero).child,
                  ),
                ),
              ),
          child: Material(type: MaterialType.transparency, child: child),
        );
}

/// Keep the configured Android predictive-back builder and native route
/// behavior; Hero supplies card continuity. Reduced motion has zero duration.
class CourseDetailsRoute extends MaterialPageRoute<void> {
  CourseDetailsRoute({required super.builder, required this.reducedMotion});
  final bool reducedMotion;
  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.routeEnter;
  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.routeExit;
}
