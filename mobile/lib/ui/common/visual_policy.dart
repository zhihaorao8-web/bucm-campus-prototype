import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';

/// Signals steady decorative repaints about 30 times per second without a
/// transient frame callback. The timer requests a repaint and the painter
/// samples [elapsedMicros] after the new frame begins.
class SteadyRepaintClock {
  static const _step = Duration(milliseconds: 33);

  Timer? _timer;
  int _elapsedMicros = 0;
  Duration _lastStamp = Duration.zero;

  bool get isRunning => _timer != null;

  /// Elapsed time through the latest frame, excluding stopped intervals.
  int get elapsedMicros {
    if (isRunning) _sampleFrame();
    return _elapsedMicros;
  }

  void _sampleFrame() {
    // The raw stamp is available between frames and follows the widget test
    // clock as well as production vsync. A warm-up frame can have a zero
    // stamp, so anchor at the first real stamp in that case.
    final stamp = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (stamp <= _lastStamp) return;
    if (_lastStamp != Duration.zero) {
      _elapsedMicros += (stamp - _lastStamp).inMicroseconds;
    }
    _lastStamp = stamp;
  }

  /// Starts the timer and resumes elapsed time unless [reset] is requested.
  void start({required VoidCallback onTick, bool reset = false}) {
    if (isRunning) return;
    if (reset) _elapsedMicros = 0;
    _lastStamp = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    _timer = Timer.periodic(_step, (_) => onTick());
  }

  /// Cancels the timer and freezes elapsed time at the latest frame.
  void stop() {
    final timer = _timer;
    if (timer == null) return;
    _sampleFrame();
    timer.cancel();
    _timer = null;
  }

  void dispose() => stop();
}

/// Publishes only changes in the header scrim's quantized scroll tint.
class HeaderTintBuilder extends StatefulWidget {
  const HeaderTintBuilder({
    super.key,
    required this.scroll,
    required this.builder,
  });

  final ScrollController scroll;
  final Widget Function(BuildContext, double tint) builder;

  @override
  State<HeaderTintBuilder> createState() => _HeaderTintBuilderState();
}

class _HeaderTintBuilderState extends State<HeaderTintBuilder> {
  static const _steps = 32;
  late int _step;
  bool _syncScheduled = false;

  int _readStep() {
    final scroll = widget.scroll;
    final position = scroll.hasClients ? scroll.positions.last : null;
    final offset = position != null && position.hasPixels
        ? position.pixels
        : 0.0;
    return ((offset / AppHeader.fadeDistance).clamp(0.0, 1.0) * _steps).round();
  }

  @override
  void initState() {
    super.initState();
    _step = _readStep();
    widget.scroll.addListener(_syncTint);
    _syncAfterFrame();
  }

  @override
  void didUpdateWidget(covariant HeaderTintBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll == widget.scroll) return;
    oldWidget.scroll.removeListener(_syncTint);
    widget.scroll.addListener(_syncTint);
    _step = _readStep();
    _syncAfterFrame();
  }

  void _syncAfterFrame() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) _syncTint();
    });
  }

  void _syncTint() {
    final next = _readStep();
    if (next == _step) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _syncAfterFrame();
      return;
    }
    setState(() => _step = next);
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_syncTint);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    AppHeader.tint(AppHeader.fadeDistance * _step / _steps),
  );
}

/// Shared system/user accessibility decisions. Background animation still owns
/// foreground/TickerMode checks; reduced motion does not remove static material.
class AppVisualPolicy {
  AppVisualPolicy.of(BuildContext context, this.settings)
    : highContrast =
          MediaQuery.highContrastOf(context) || settings.contrast > 0,
      reducedMotion = MediaQuery.disableAnimationsOf(context);

  final AppearanceSettings settings;
  final bool highContrast, reducedMotion;
  bool get translucent => !highContrast && settings.blur && settings.glass;
  bool get opaque => !translucent;
  bool get liquidGlass => translucent;
  // The existing dock can retain plain blur with glass highlights switched off.
  bool get dockBlur => !highContrast && settings.blur && settings.floating;
}

/// True while [animation] is actively moving or held at an intermediate value.
/// Settled endpoints and zero-duration reduced-motion routes remain inactive.
bool isBackdropAnimationActive(Animation<double>? animation) {
  if (animation == null) return false;
  final status = animation.status;
  if (status == AnimationStatus.forward || status == AnimationStatus.reverse) {
    return true;
  }
  final value = animation.value;
  return value > 0.0 && value < 1.0;
}

/// Monotonically suspends descendant [BackdropFilter] and shader passes
/// inside transient offscreen layers (Hero flight shuttles, opacity fades).
class BackdropSuspensionScope extends InheritedWidget {
  const BackdropSuspensionScope({
    super.key,
    required this.suspended,
    required super.child,
  });

  final bool suspended;

  static bool maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BackdropSuspensionScope>()
          ?.suspended ??
      false;

  @override
  bool updateShouldNotify(BackdropSuspensionScope oldWidget) =>
      suspended != oldWidget.suspended;
}

mixin _AnimationSuspensionMixin<T extends StatefulWidget> on State<T> {
  final List<Animation<double>> _watched = [];
  bool _animating = false;
  bool _syncScheduled = false;

  bool get isAnimating => _animating;

  void attachAnimations(Iterable<Animation<double>?> animations) {
    final next = [for (final a in animations) ?a];
    var same = _watched.length == next.length;
    if (same) {
      for (var i = 0; i < next.length; i++) {
        if (!identical(_watched[i], next[i])) {
          same = false;
          break;
        }
      }
    }
    if (!same) {
      detachAnimations();
      for (final a in next) {
        a
          ..addListener(_syncAnimating)
          ..addStatusListener(_onStatus);
        _watched.add(a);
      }
    }
    _animating = _computeAnimating();
  }

  void detachAnimations() {
    for (final a in _watched) {
      a
        ..removeListener(_syncAnimating)
        ..removeStatusListener(_onStatus);
    }
    _watched.clear();
  }

  bool _computeAnimating() => _watched.any(isBackdropAnimationActive);

  void _onStatus(AnimationStatus _) => _syncAnimating();

  void _syncAnimating() {
    final next = _computeAnimating();
    if (next == _animating || !mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_syncScheduled) return;
      _syncScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncScheduled = false;
        if (!mounted) return;
        final settled = _computeAnimating();
        if (settled != _animating) {
          setState(() => _animating = settled);
        }
      });
      return;
    }
    setState(() => _animating = next);
  }

  @override
  void dispose() {
    detachAnimations();
    super.dispose();
  }
}

/// Publishes [BackdropSuspensionScope] while [animation] is active without
/// rebuilding descendants on every animation tick.
class BackdropSuspensionAnimation extends StatefulWidget {
  const BackdropSuspensionAnimation({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  State<BackdropSuspensionAnimation> createState() =>
      _BackdropSuspensionAnimationState();
}

class _BackdropSuspensionAnimationState
    extends State<BackdropSuspensionAnimation>
    with _AnimationSuspensionMixin {
  @override
  void initState() {
    super.initState();
    attachAnimations([widget.animation]);
  }

  @override
  void didUpdateWidget(BackdropSuspensionAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) {
      attachAnimations([widget.animation]);
    }
  }

  @override
  Widget build(BuildContext context) => BackdropSuspensionScope(
    suspended: isAnimating || BackdropSuspensionScope.maybeOf(context),
    child: widget.child,
  );
}

/// Supplies `suspended == true` while the enclosing route or an ancestor
/// [BackdropSuspensionScope] is actively transitioning, keeping per-frame
/// animation rebuilds out of blur surfaces.
class BackdropTransitionBuilder extends StatefulWidget {
  const BackdropTransitionBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool suspended) builder;

  @override
  State<BackdropTransitionBuilder> createState() =>
      _BackdropTransitionBuilderState();
}

class _BackdropTransitionBuilderState extends State<BackdropTransitionBuilder>
    with _AnimationSuspensionMixin {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    attachAnimations([route?.animation, route?.secondaryAnimation]);
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    isAnimating || BackdropSuspensionScope.maybeOf(context),
  );
}
