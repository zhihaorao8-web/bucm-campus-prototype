import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide SpringDescription;
import 'package:flutter/physics.dart' show SpringDescription;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../design/app_tokens.dart';

/// Closed-form damped harmonic spring that preserves momentum across rapid
/// mid-flight retargets and settles cleanly to its exact target so idle
/// tickers stop with zero residual drift.
class FluidSpring {
  FluidSpring(
    this.value, {
    this.spring = AppMotion.fluidSpring,
    this.maxVelocity = 40.0,
    this.positionTolerance = 1e-4,
    this.velocityTolerance = 1e-3,
  }) : target = value;

  double value;
  double target;
  double velocity = 0;
  SpringDescription spring;
  final double maxVelocity;
  final double positionTolerance;
  final double velocityTolerance;
  bool active = false;

  bool get _nearTarget =>
      (value - target).abs() < positionTolerance &&
      velocity.abs() < velocityTolerance;

  bool snap(double next) {
    final changed = value != next || target != next || velocity != 0 || active;
    value = next;
    target = next;
    velocity = 0;
    active = false;
    return changed;
  }

  bool animateTo(double nextTarget, SpringDescription nextSpring) {
    target = nextTarget;
    spring = nextSpring;
    if (_nearTarget) {
      snap(target);
      return false;
    }
    active = true;
    return true;
  }

  bool advance(double dt) {
    if (!active || dt <= 0) return false;
    final previous = value;
    final k = spring.stiffness / spring.mass;
    final c = spring.damping / spring.mass;
    final half = c / 2;
    final discriminant = half * half - k;
    final x = value - target;
    final v = velocity.clamp(-maxVelocity, maxVelocity);

    if (discriminant.abs() < 1e-4) {
      final decay = math.exp(-half * dt);
      final b = v + half * x;
      value = target + decay * (x + b * dt);
      velocity = decay * (v - half * b * dt);
    } else if (discriminant > 0) {
      final root = math.sqrt(discriminant);
      final r1 = -half + root;
      final r2 = -half - root;
      final a = (v - r2 * x) / (r1 - r2);
      final b = x - a;
      final e1 = math.exp(r1 * dt);
      final e2 = math.exp(r2 * dt);
      value = target + a * e1 + b * e2;
      velocity = a * r1 * e1 + b * r2 * e2;
    } else {
      final omega = math.sqrt(-discriminant);
      final decay = math.exp(-half * dt);
      final cos = math.cos(omega * dt);
      final sin = math.sin(omega * dt);
      value = target + decay * (x * cos + ((v + half * x) / omega) * sin);
      velocity = decay * (v * cos - ((half * v + k * x) / omega) * sin);
    }

    velocity = velocity.clamp(-maxVelocity, maxVelocity);
    if (_nearTarget) snap(target);
    return value != previous || !active;
  }
}

/// Semantic lightweight haptics aligned with Apple HIG multi-sensory feedback.
abstract final class AppHaptics {
  static void selection() =>
      unawaited(HapticFeedback.selectionClick().catchError((_) {}));

  static void light() =>
      unawaited(HapticFeedback.lightImpact().catchError((_) {}));

  static void medium() =>
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
}

/// Drives a scalar value toward [target] using [FluidSpring], preserving
/// velocity when [target] changes mid-flight and snapping immediately under
/// reduced motion. Idle instances keep their ticker stopped.
class FluidSpringValue extends StatefulWidget {
  const FluidSpringValue({
    super.key,
    required this.target,
    required this.builder,
    this.spring = AppMotion.fluidSpring,
    this.reducedMotion,
    this.child,
  });

  final double target;
  final SpringDescription spring;
  final bool? reducedMotion;
  final Widget? child;
  final Widget Function(BuildContext context, double value, Widget? child)
  builder;

  @override
  State<FluidSpringValue> createState() => _FluidSpringValueState();
}

class _FluidSpringValueState extends State<FluidSpringValue>
    with SingleTickerProviderStateMixin {
  late final FluidSpring _spring = FluidSpring(
    widget.target,
    spring: widget.spring,
  );
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  final _tick = ValueNotifier<int>(0);

  bool get _reduced =>
      widget.reducedMotion ?? MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced && (_spring.active || _spring.value != widget.target)) {
      _snap(widget.target, notify: false);
    }
  }

  @override
  void didUpdateWidget(covariant FluidSpringValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_reduced) {
      _snap(widget.target, notify: false);
      return;
    }
    if (widget.target != _spring.target || widget.spring != _spring.spring) {
      final started = _spring.animateTo(widget.target, widget.spring);
      if (started) {
        _ensureTicking();
      } else {
        _stopTicker();
      }
    }
  }

  void _ensureTicking() {
    _ticker ??= createTicker(_onTick);
    if (!_ticker!.isActive) {
      _lastElapsed = Duration.zero;
      _ticker!.start();
    }
  }

  void _stopTicker() {
    if (_ticker?.isActive == true) _ticker!.stop();
  }

  void _snap(double next, {bool notify = true}) {
    final changed = _spring.snap(next);
    _stopTicker();
    if (notify && changed) _tick.value++;
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastElapsed = elapsed;
    final moved = _spring.advance(dt);
    if (!_spring.active) _stopTicker();
    if (moved) _tick.value++;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduced) {
      return widget.builder(context, widget.target, widget.child);
    }
    return ValueListenableBuilder<int>(
      valueListenable: _tick,
      child: widget.child,
      builder: (context, _, child) =>
          widget.builder(context, _spring.value, child),
    );
  }
}

/// Passive spring-scale press feedback for primary buttons and interactive
/// surfaces. Never competes in the gesture arena or alters child semantics,
/// and lazily starts its ticker only while pressed.
class AppPressableScale extends StatefulWidget {
  const AppPressableScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.975,
    this.haptic = false,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;
  final bool haptic;

  @override
  State<AppPressableScale> createState() => _AppPressableScaleState();
}

class _AppPressableScaleState extends State<AppPressableScale>
    with SingleTickerProviderStateMixin {
  static const _pressDownSpring = SpringDescription(
    mass: 1,
    stiffness: 1100,
    damping: 62,
  );

  final FluidSpring _scale = FluidSpring(
    1.0,
    spring: AppMotion.snappySpring,
    positionTolerance: 2e-4,
    velocityTolerance: 2e-3,
  );
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  final _tick = ValueNotifier<int>(0);
  int? _pointer;
  Offset _origin = Offset.zero;

  void _ensureTicking() {
    _ticker ??= createTicker(_onTick);
    if (!_ticker!.isActive) {
      _lastElapsed = Duration.zero;
      _ticker!.start();
    }
  }

  void _stopTicker() {
    if (_ticker?.isActive == true) _ticker!.stop();
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastElapsed = elapsed;
    final moved = _scale.advance(dt);
    if (!_scale.active) _stopTicker();
    if (moved) _tick.value++;
  }

  void _press(PointerDownEvent event) {
    if (!widget.enabled ||
        _pointer != null ||
        event.buttons != kPrimaryButton) {
      return;
    }
    _pointer = event.pointer;
    _origin = event.position;
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (_scale.animateTo(widget.pressedScale, _pressDownSpring)) {
      _ensureTicking();
    }
  }

  void _release({bool triggerHaptic = false}) {
    if (_pointer == null) return;
    _pointer = null;
    if (triggerHaptic && widget.haptic && widget.enabled) {
      AppHaptics.light();
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _scale.snap(1.0);
      _stopTicker();
      return;
    }
    if (_scale.animateTo(1.0, AppMotion.snappySpring)) {
      _ensureTicking();
    }
  }

  @override
  void didUpdateWidget(covariant AppPressableScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pointer != null) {
      _release();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) &&
        (_scale.active || _scale.value != 1.0)) {
      _scale.snap(1.0);
      _stopTicker();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!widget.enabled || reduced) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _press,
      onPointerMove: (event) {
        if (event.pointer == _pointer &&
            (event.position - _origin).distance > kTouchSlop) {
          _release();
        }
      },
      onPointerUp: (event) {
        if (event.pointer == _pointer) _release(triggerHaptic: true);
      },
      onPointerCancel: (event) {
        if (event.pointer == _pointer) _release();
      },
      child: ValueListenableBuilder<int>(
        valueListenable: _tick,
        child: widget.child,
        builder: (context, _, child) =>
            Transform.scale(scale: _scale.value, child: child),
      ),
    );
  }
}
