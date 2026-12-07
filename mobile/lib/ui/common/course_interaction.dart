import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/app_tokens.dart';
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
  int? _pointer;
  Offset _origin = Offset.zero;
  bool _hovered = false;
  bool _focused = false;
  AnimationController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _press(PointerDownEvent event) {
    if (_pointer != null || event.buttons != kPrimaryButton) return;
    _pointer = event.pointer;
    _origin = event.position;
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (_controller == null) {
      setState(() {
        _controller = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 90),
          reverseDuration: const Duration(milliseconds: 140),
        );
      });
    }
    _controller!.forward();
  }

  void _release() {
    _pointer = null;
    _controller?.reverse();
  }

  void _endPointer(PointerEvent event) {
    if (event.pointer == _pointer) _release();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final highlight = (_hovered ? .06 : 0.0) + (_focused ? .08 : 0.0);

    Widget feedback(Widget child, double scale, double alpha) {
      final theme = Theme.of(context);
      final overlayColor = theme.brightness == Brightness.dark
          ? Colors.white
          : theme.colorScheme.primary;
      return Transform.scale(
        scale: scale,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            if (alpha > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.radius),
                      color: overlayColor.withValues(alpha: alpha),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget content = widget.child;
    if (controller != null && !MediaQuery.disableAnimationsOf(context)) {
      content = AnimatedBuilder(
        animation: controller,
        child: widget.child,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(controller.value);
          final scale = ui.lerpDouble(1.0, widget.dense ? .99 : .98, t)!;
          return feedback(child!, scale, highlight + .10 * controller.value);
        },
      );
    } else if (highlight > 0) {
      content = feedback(widget.child, 1, highlight);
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
            child: content,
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
