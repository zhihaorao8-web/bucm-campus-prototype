import '../design/app_palette.dart';
import '../design/app_tokens.dart';
import 'visual_policy.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase, Ticker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../application/appearance_controller.dart';

/// Injectable clock policy for deterministic screenshots; production animates.
final ambientMotionEnabledProvider = Provider<bool>((ref) => true);

/// Allows tests to simulate environments where custom backdrop shaders are disabled.
final backdropShadersEnabledProvider = Provider<bool>((ref) => true);

/// Loads and caches the compiled [ui.FragmentProgram] for each shader-backed [BackdropTheme].
final backdropProgramProvider =
    FutureProvider.family<ui.FragmentProgram, BackdropTheme>((ref, theme) {
      final asset = theme.shaderAsset;
      if (asset == null) {
        return Future<ui.FragmentProgram>.error(
          StateError('Diffusion theme does not use a fragment shader'),
        );
      }
      return ui.FragmentProgram.fromAsset(asset);
    });

/// Pinned so reveal and focus traversal treat the bar as obstruction.
class QuietSliverAppBar extends ConsumerWidget {
  const QuietSliverAppBar({
    super.key,
    required this.title,
    required this.scroll,
    this.actions,
  });
  final Widget title;
  final ScrollController scroll;
  final List<Widget>? actions;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppearanceProvider);
    final opaque = AppVisualPolicy.of(context, settings).opaque;
    return SliverAppBar(
      pinned: true,
      title: title,
      actions: actions,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: ListenableBuilder(
        listenable: scroll,
        builder: (context, _) => BackdropTransitionBuilder(
          builder: (context, suspended) => ClipRect(
            child: BackdropFilter(
              enabled: !opaque && !suspended,
              filter: ui.ImageFilter.blur(
                sigmaX: AppHeader.blur,
                sigmaY: AppHeader.blur,
                tileMode: ui.TileMode.clamp,
              ),
              child: ColoredBox(
                key: const ValueKey('quiet-appbar-scrim'),
                color: Theme.of(context).colorScheme.surface.withValues(
                  alpha: AppHeader.tint(
                    scroll.hasClients ? scroll.offset : 0,
                    opaque: opaque,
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

/// Only Today uses a continuous ambient clock; reading pages stay still after
/// completing any short page-switch speed boost. Tab switches trigger a smooth
/// frame-integrated boost (`AppMotion.ambientBoost`, `AppMotion.ambientBoostMultiplier`)
/// paired with gentle palette/intensity adaptation via [AppMotion.ambientChange].
class QuietBackdrop extends ConsumerStatefulWidget {
  const QuietBackdrop({
    super.key,
    required this.tab,
    required this.child,
    this.positionListenable,
    this.positionResolver,
    this.scrubActiveListenable,
    this.theme,
  });
  final int tab;
  final Widget child;
  final Listenable? positionListenable;
  final double Function()? positionResolver;
  final ValueListenable<bool>? scrubActiveListenable;
  final BackdropTheme? theme;

  @visibleForTesting
  static ({double elapsedSeconds, double speedMultiplier, bool boostActive})?
  debugMotionSnapshot(Element element) {
    if (element is StatefulElement && element.state is _QuietBackdropState) {
      final state = element.state as _QuietBackdropState;
      return (
        elapsedSeconds: state._elapsedSeconds,
        speedMultiplier: state._currentSpeedMultiplier,
        boostActive: state._boostActive,
      );
    }
    return null;
  }

  @override
  ConsumerState<QuietBackdrop> createState() => _QuietBackdropState();
}

class _QuietBackdropState extends ConsumerState<QuietBackdrop>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const double _boostAttack = 0.15;
  static const double _scrubBoostThreshold = 0.02;

  late final Ticker _motionTicker;
  final ValueNotifier<int> _clockTick = ValueNotifier<int>(0);
  late final AnimationController _tabTransition;
  late final AnimationController _scrubHandoff;
  BackdropTheme? _resolvedTheme;
  bool? _resolvedDark;
  BackdropStyleSpec? _fromSpec;
  BackdropStyleSpec? _toSpec;
  BackdropStyleSpec? _handoffSpec;
  double _fromMotionWeight = 0;
  double _toMotionWeight = 0;
  double _handoffMotionWeight = 0;
  bool _wasScrubbing = false;
  bool _instantMode = false;
  bool _clockAllowed = false;
  bool _boostActive = false;
  double _boostProgress = 1.0;
  double _boostFloor = 0.0;
  int _scrubOriginTab = 0;
  double _scrubStartPos = 0.0;
  bool _scrubBoostFired = false;
  Duration? _lastTickElapsed;
  double _elapsedSeconds = 0;
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  bool _shaderFailed = false;
  bool foreground = true;

  bool get _isScrubbing =>
      widget.positionResolver != null &&
      (widget.scrubActiveListenable == null ||
          widget.scrubActiveListenable!.value);

  @override
  void initState() {
    super.initState();
    _motionTicker = createTicker(_onMotionTick);
    _tabTransition = AnimationController(
      vsync: this,
      duration: AppMotion.ambientChange,
      value: 1.0,
    )..addStatusListener((_) => _syncMotionTicker());
    _scrubHandoff = AnimationController(
      vsync: this,
      duration: AppMotion.ambientHandoff,
      value: 1.0,
    )..addStatusListener((_) => _syncMotionTicker());
    _wasScrubbing = _isScrubbing;
    _scrubOriginTab = widget.tab;
    _scrubStartPos = (widget.positionResolver?.call() ?? widget.tab.toDouble())
        .clamp(0.0, 3.0);
    widget.positionListenable?.addListener(_onPositionChanged);
    widget.scrubActiveListenable?.addListener(_onScrubChanged);
    foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  double get _currentBoostLevel {
    if (!_boostActive || _boostProgress >= 1.0) return 0.0;
    final u = _boostProgress.clamp(0.0, 1.0);
    if (u <= _boostAttack) {
      return 0.5 * (1.0 + _boostFloor) -
          0.5 * (1.0 - _boostFloor) * math.cos(math.pi * u / _boostAttack);
    }
    return 0.5 *
        (1.0 + math.cos(math.pi * (u - _boostAttack) / (1.0 - _boostAttack)));
  }

  static double _boostAntiderivative(double u, double floor) {
    final clamped = u.clamp(0.0, 1.0);
    if (clamped <= _boostAttack) {
      return 0.5 * (1.0 + floor) * clamped -
          (1.0 - floor) *
              _boostAttack /
              (2.0 * math.pi) *
              math.sin(math.pi * clamped / _boostAttack);
    }
    final attackEnd = 0.5 * (1.0 + floor) * _boostAttack;
    final decaySpan = 1.0 - _boostAttack;
    final tail = clamped - _boostAttack;
    return attackEnd +
        0.5 * tail +
        decaySpan / (2.0 * math.pi) * math.sin(math.pi * tail / decaySpan);
  }

  double _consumeBoostIntegral(double dt) {
    if (!_boostActive || dt <= 0) return 0.0;
    final durationSec = AppMotion.ambientBoost.inMicroseconds / 1e6;
    if (durationSec <= 0) {
      _boostActive = false;
      _boostProgress = 1.0;
      _boostFloor = 0.0;
      return 0.0;
    }
    final u0 = _boostProgress.clamp(0.0, 1.0);
    final u1 = (u0 + dt / durationSec).clamp(0.0, 1.0);
    final integral =
        (_boostAntiderivative(u1, _boostFloor) -
            _boostAntiderivative(u0, _boostFloor)) *
        durationSec;
    _boostProgress = u1;
    if (u1 >= 1.0) {
      _boostActive = false;
      _boostFloor = 0.0;
    }
    return integral;
  }

  double _currentBaseSpeed() {
    if (!_clockAllowed || _resolvedTheme == null || _resolvedDark == null) {
      return 0.0;
    }
    return _resolveVisualState(_resolvedTheme!, _resolvedDark!).motionWeight;
  }

  double get _currentSpeedMultiplier {
    if (!_clockAllowed) return 0.0;
    final baseSpeed = _currentBaseSpeed();
    return ui.lerpDouble(
      baseSpeed,
      AppMotion.ambientBoostMultiplier,
      _currentBoostLevel,
    )!;
  }

  bool get _shouldRunMotionTicker {
    if (!_clockAllowed) return false;
    final ambientOnToday = widget.tab == 0 ||
        _tabTransition.isAnimating ||
        _scrubHandoff.isAnimating ||
        _isScrubbing;
    return _boostActive || ambientOnToday;
  }

  void _startMotionTicker() {
    if (_motionTicker.isActive) return;
    final phase = WidgetsBinding.instance.schedulerPhase;
    final inFrame =
        phase.index > SchedulerPhase.idle.index &&
        phase.index < SchedulerPhase.postFrameCallbacks.index;
    _lastTickElapsed = inFrame ? Duration.zero : null;
    _motionTicker.start();
  }

  void _stopMotionTicker({required bool clearBoost}) {
    if (clearBoost) {
      _boostActive = false;
      _boostProgress = 1.0;
      _boostFloor = 0.0;
    }
    if (_motionTicker.isActive) {
      _motionTicker.stop();
    }
    _lastTickElapsed = null;
  }

  void _syncMotionTicker({bool clearBoostWhenDisallowed = false}) {
    if (!_clockAllowed) {
      _stopMotionTicker(clearBoost: clearBoostWhenDisallowed);
      return;
    }
    if (_shouldRunMotionTicker) {
      _startMotionTicker();
    } else {
      _stopMotionTicker(clearBoost: false);
    }
  }

  void _triggerBoost() {
    if (!_clockAllowed) return;
    final current = _currentBoostLevel;
    _boostFloor = current;
    _boostProgress = 0.0;
    _boostActive = true;
    _syncMotionTicker();
  }

  void _onMotionTick(Duration elapsed) {
    if (!_clockAllowed) {
      _stopMotionTicker(clearBoost: true);
      return;
    }
    final previous = _lastTickElapsed;
    _lastTickElapsed = elapsed;
    if (previous == null) return;
    final dt = (elapsed - previous).inMicroseconds / 1e6;
    if (dt <= 0) return;

    final baseSpeed = _currentBaseSpeed();
    final boostArea = _consumeBoostIntegral(dt);
    final scaledDelta =
        baseSpeed * dt +
        (AppMotion.ambientBoostMultiplier - baseSpeed) * boostArea;
    if (scaledDelta > 0) {
      _elapsedSeconds += scaledDelta;
      _clockTick.value++;
    } else if (_boostActive) {
      _clockTick.value++;
    }
    if (!_shouldRunMotionTicker) {
      _stopMotionTicker(clearBoost: false);
    }
  }

  void _onPositionChanged() {
    if (!_clockAllowed || !_isScrubbing || _scrubBoostFired) return;
    final pos = (widget.positionResolver?.call() ?? widget.tab.toDouble()).clamp(
      0.0,
      3.0,
    );
    if ((pos - _scrubStartPos).abs() >= _scrubBoostThreshold) {
      _scrubBoostFired = true;
      _triggerBoost();
    }
  }

  void _ensureResolvedStyle(BackdropTheme theme, bool dark) {
    if (_resolvedTheme == theme && _resolvedDark == dark && _fromSpec != null) {
      return;
    }
    _resolvedTheme = theme;
    _resolvedDark = dark;
    final spec = BackdropStyleSpec.forTab(theme, dark, widget.tab);
    final weight = widget.tab == 0 ? 1.0 : 0.0;
    _fromSpec = spec;
    _toSpec = spec;
    _handoffSpec = null;
    _fromMotionWeight = weight;
    _toMotionWeight = weight;
    _handoffMotionWeight = weight;
    _tabTransition.value = 1.0;
    _scrubHandoff.value = 1.0;
  }

  ({BackdropStyleSpec spec, double motionWeight}) _resolveVisualState(
    BackdropTheme theme,
    bool dark,
  ) {
    _ensureResolvedStyle(theme, dark);
    if (_isScrubbing) {
      final pos = widget.positionResolver!().clamp(0.0, 3.0);
      final liveSpec = BackdropStyleSpec.forPosition(theme, dark, pos);
      final liveWeight = (1.0 - pos).clamp(0.0, 1.0);
      if (_handoffSpec != null && _scrubHandoff.value < 1.0) {
        final t = AppMotion.ambientChangeCurve.transform(_scrubHandoff.value);
        return (
          spec: BackdropStyleSpec.lerp(_handoffSpec!, liveSpec, t),
          motionWeight: ui.lerpDouble(_handoffMotionWeight, liveWeight, t)!,
        );
      }
      return (spec: liveSpec, motionWeight: liveWeight);
    }
    final t = AppMotion.ambientChangeCurve.transform(_tabTransition.value);
    return (
      spec: BackdropStyleSpec.lerp(_fromSpec!, _toSpec!, t),
      motionWeight: ui.lerpDouble(_fromMotionWeight, _toMotionWeight, t)!,
    );
  }

  static bool _isColorClose(Color a, Color b) =>
      (a.a - b.a).abs() < 0.002 &&
      (a.r - b.r).abs() < 0.002 &&
      (a.g - b.g).abs() < 0.002 &&
      (a.b - b.b).abs() < 0.002;

  static bool _isSpecClose(BackdropStyleSpec a, BackdropStyleSpec b) {
    if (a.colors.length != b.colors.length || !_isColorClose(a.base, b.base)) {
      return false;
    }
    for (var i = 0; i < a.colors.length; i++) {
      if (!_isColorClose(a.colors[i], b.colors[i])) return false;
    }
    return (a.p0 - b.p0).abs() < 0.005 &&
        (a.p1 - b.p1).abs() < 0.005 &&
        (a.p2 - b.p2).abs() < 0.005 &&
        (a.p3 - b.p3).abs() < 0.005 &&
        (a.p4 - b.p4).abs() < 0.005;
  }

  void _onScrubChanged() {
    final theme = _resolvedTheme;
    final dark = _resolvedDark;
    if (theme == null || dark == null) return;
    final nowScrubbing = _isScrubbing;
    if (nowScrubbing == _wasScrubbing) return;
    _wasScrubbing = nowScrubbing;
    if (nowScrubbing) {
      _scrubOriginTab = widget.tab;
      _scrubStartPos = (widget.positionResolver?.call() ?? widget.tab.toDouble())
          .clamp(0.0, 3.0);
      _scrubBoostFired = false;
      if (_tabTransition.isAnimating && !_instantMode) {
        final t = AppMotion.ambientChangeCurve.transform(_tabTransition.value);
        _handoffSpec = BackdropStyleSpec.lerp(_fromSpec!, _toSpec!, t);
        _handoffMotionWeight = ui.lerpDouble(
          _fromMotionWeight,
          _toMotionWeight,
          t,
        )!;
        _tabTransition.value = 1.0;
        _scrubHandoff.forward(from: 0.0);
      } else {
        _handoffSpec = null;
        _tabTransition.value = 1.0;
        _scrubHandoff.value = 1.0;
      }
      _syncMotionTicker();
      return;
    }

    final pos = (widget.positionResolver?.call() ?? widget.tab.toDouble()).clamp(
      0.0,
      3.0,
    );
    var snapshotSpec = BackdropStyleSpec.forPosition(theme, dark, pos);
    var snapshotWeight = (1.0 - pos).clamp(0.0, 1.0);
    final handoffActive = _handoffSpec != null && _scrubHandoff.value < 1.0;
    if (handoffActive) {
      final t = AppMotion.ambientChangeCurve.transform(_scrubHandoff.value);
      snapshotSpec = BackdropStyleSpec.lerp(_handoffSpec!, snapshotSpec, t);
      snapshotWeight = ui.lerpDouble(_handoffMotionWeight, snapshotWeight, t)!;
    }
    _handoffSpec = null;
    _scrubHandoff.value = 1.0;

    final targetSpec = BackdropStyleSpec.forTab(theme, dark, widget.tab);
    final targetWeight = widget.tab == 0 ? 1.0 : 0.0;
    _toSpec = targetSpec;
    _toMotionWeight = targetWeight;
    final reachedTarget =
        (!handoffActive && (pos - widget.tab).abs() < 0.005) ||
        (_isSpecClose(snapshotSpec, targetSpec) &&
            (snapshotWeight - targetWeight).abs() < 0.005);
    if (_instantMode || reachedTarget) {
      _fromSpec = targetSpec;
      _fromMotionWeight = targetWeight;
      _tabTransition.value = 1.0;
    } else {
      _fromSpec = snapshotSpec;
      _fromMotionWeight = snapshotWeight;
      _tabTransition.forward(from: 0.0);
    }
    if (!_instantMode && !_scrubBoostFired && widget.tab != _scrubOriginTab) {
      _triggerBoost();
    }
    _scrubBoostFired = false;
    _syncMotionTicker();
  }

  @override
  void didUpdateWidget(QuietBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(
      oldWidget.positionListenable,
      widget.positionListenable,
    )) {
      oldWidget.positionListenable?.removeListener(_onPositionChanged);
      widget.positionListenable?.addListener(_onPositionChanged);
    }
    if (!identical(
      oldWidget.scrubActiveListenable,
      widget.scrubActiveListenable,
    )) {
      oldWidget.scrubActiveListenable?.removeListener(_onScrubChanged);
      widget.scrubActiveListenable?.addListener(_onScrubChanged);
      _wasScrubbing = _isScrubbing;
    }
    if (_isScrubbing) {
      return;
    }
    if (widget.tab != oldWidget.tab &&
        _resolvedTheme != null &&
        _resolvedDark != null) {
      final theme = _resolvedTheme!;
      final dark = _resolvedDark!;
      final current = _resolveVisualState(theme, dark);
      final targetSpec = BackdropStyleSpec.forTab(theme, dark, widget.tab);
      final targetWeight = widget.tab == 0 ? 1.0 : 0.0;
      _fromSpec = current.spec;
      _fromMotionWeight = current.motionWeight;
      _toSpec = targetSpec;
      _toMotionWeight = targetWeight;
      final instant =
          MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.valuesOf(context).enabled;
      if (instant) {
        _fromSpec = targetSpec;
        _fromMotionWeight = targetWeight;
        _tabTransition.value = 1.0;
        _stopMotionTicker(clearBoost: true);
      } else {
        _tabTransition.forward(from: 0.0);
        _triggerBoost();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      _clockAllowed = false;
      _stopMotionTicker(clearBoost: true);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _shader?.dispose();
    widget.positionListenable?.removeListener(_onPositionChanged);
    widget.scrubActiveListenable?.removeListener(_onScrubChanged);
    WidgetsBinding.instance.removeObserver(this);
    _scrubHandoff.dispose();
    _tabTransition.dispose();
    _motionTicker.dispose();
    _clockTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, settings);
    final contrast = policy.highContrast;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeTheme =
        widget.theme?.forBrightness(dark) ??
        settings.backdropForBrightness(dark);
    _ensureResolvedStyle(activeTheme, dark);
    _instantMode =
        policy.reducedMotion || !TickerMode.valuesOf(context).enabled;
    _clockAllowed =
        activeTheme.animatesOnToday &&
        settings.aurora &&
        !contrast &&
        !_instantMode &&
        foreground &&
        ref.watch(ambientMotionEnabledProvider);

    final shadersEnabled = ref.watch(backdropShadersEnabledProvider);
    final programAsync =
        activeTheme != BackdropTheme.diffusion &&
            !contrast &&
            settings.aurora &&
            shadersEnabled
        ? ref.watch(backdropProgramProvider(activeTheme))
        : null;
    final program = programAsync?.asData?.value;
    if (!identical(_program, program)) {
      _shader?.dispose();
      _program = program;
      _shader = program?.fragmentShader();
      _shaderFailed = false;
    }

    if (_instantMode &&
        (_tabTransition.isAnimating || _scrubHandoff.isAnimating)) {
      _fromSpec = _toSpec;
      _fromMotionWeight = _toMotionWeight;
      _handoffSpec = null;
      _tabTransition.value = 1.0;
      _scrubHandoff.value = 1.0;
    }
    _syncMotionTicker(clearBoostWhenDisallowed: true);

    final useShader = _shader != null && !_shaderFailed;
    final repaint = Listenable.merge([
      _clockTick,
      _tabTransition,
      _scrubHandoff,
      if (widget.positionListenable != null) widget.positionListenable!,
      if (widget.scrubActiveListenable != null) widget.scrubActiveListenable!,
    ]);

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: !dark && !contrast && settings.aurora
              ? (activeTheme == BackdropTheme.diffusion
                    ? AppPalette.ambientSurface
                    : BackdropStyleSpec.forTab(
                        activeTheme,
                        dark,
                        widget.tab,
                      ).base)
              : Theme.of(context).colorScheme.surface,
        ),
        if (!contrast && settings.aurora)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: ValueKey('aurora-${widget.tab}'),
                    painter: useShader
                        ? _ShaderBackdropPainter(
                            theme: activeTheme,
                            tab: widget.tab,
                            shader: _shader!,
                            dark: dark,
                            grainEnabled: settings.paperTexture,
                            specResolver: () =>
                                _resolveVisualState(activeTheme, dark).spec,
                            timeResolver: () => _elapsedSeconds,
                            onShaderError: () {
                              if (!_shaderFailed && mounted) {
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (mounted) setState(() => _shaderFailed = true);
                                });
                              }
                            },
                            repaint: repaint,
                          )
                        : _DiffusionBackdropPainter(
                            theme: activeTheme,
                            tab: widget.tab,
                            dark: dark,
                            timeResolver: () => _elapsedSeconds,
                            boostResolver: () => _currentBoostLevel,
                            visualResolver: () =>
                                _resolveVisualState(activeTheme, dark),
                            repaint: repaint,
                          ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        if (!contrast && settings.paperTexture && !useShader)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('paper-grain'),
                  painter: _PaperPainter(dark),
                ),
              ),
            ),
          ),
        widget.child,
      ],
    );
  }
}

class _ShaderBackdropPainter extends CustomPainter {
  _ShaderBackdropPainter({
    required this.theme,
    required this.tab,
    required this.shader,
    required this.dark,
    required this.grainEnabled,
    required this.specResolver,
    required this.timeResolver,
    required this.onShaderError,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final BackdropTheme theme;
  final int tab;
  final ui.FragmentShader shader;
  final bool dark;
  final bool grainEnabled;
  final BackdropStyleSpec Function() specResolver;
  final double Function() timeResolver;
  final VoidCallback onShaderError;

  static void _setColor(ui.FragmentShader s, int start, Color c) {
    final lab = BackdropStyleSpec.colorToOklab(c);
    s
      ..setFloat(start, lab.l)
      ..setFloat(start + 1, lab.a)
      ..setFloat(start + 2, lab.b);
  }

  static void _setSrgbColor(ui.FragmentShader s, int start, Color c) {
    s
      ..setFloat(start, c.r)
      ..setFloat(start + 1, c.g)
      ..setFloat(start + 2, c.b);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final spec = specResolver();
    final time = timeResolver();
    try {
      switch (theme) {
        case BackdropTheme.grainGradient:
          shader
            ..setFloat(0, size.width)
            ..setFloat(1, size.height)
            ..setFloat(2, time)
            ..setFloat(3, spec.p0)
            ..setFloat(4, spec.p1)
            ..setFloat(5, spec.p2)
            ..setFloat(6, spec.p3)
            ..setFloat(7, spec.p4)
            ..setFloat(8, dark ? 0.30 : 0.12)
            ..setFloat(9, grainEnabled ? 0.024 : 0.0);
          for (var i = 0; i < 5; i++) {
            _setColor(shader, 10 + i * 3, spec.colors[i]);
          }
        case BackdropTheme.aurora:
          shader
            ..setFloat(0, size.width)
            ..setFloat(1, size.height)
            ..setFloat(2, time)
            ..setFloat(3, dark ? 1.0 : 0.0)
            ..setFloat(4, spec.p0)
            ..setFloat(5, spec.p1)
            ..setFloat(6, spec.p2)
            ..setFloat(7, spec.p3)
            ..setFloat(8, spec.p4)
            ..setFloat(9, grainEnabled ? 0.018 : 0.0);
          _setColor(shader, 10, spec.base);
          for (var i = 0; i < 4; i++) {
            _setColor(shader, 13 + i * 3, spec.colors[i]);
          }
        case BackdropTheme.horizonGradient:
          shader
            ..setFloat(0, size.width)
            ..setFloat(1, size.height)
            ..setFloat(2, time)
            ..setFloat(3, spec.p0)
            ..setFloat(4, spec.p1)
            ..setFloat(5, spec.p2)
            ..setFloat(6, grainEnabled ? 0.019 : 0.0);
          for (var i = 0; i < 5; i++) {
            _setColor(shader, 7 + i * 3, spec.colors[i]);
          }
        case BackdropTheme.wisteriaHaze ||
            BackdropTheme.lagoon ||
            BackdropTheme.peachSorbet ||
            BackdropTheme.blueSky:
          final grain = switch (theme) {
            BackdropTheme.lagoon => .032,
            BackdropTheme.peachSorbet => .017,
            BackdropTheme.blueSky => .009,
            _ => .007,
          };
          shader
            ..setFloat(0, size.width)
            ..setFloat(1, size.height)
            ..setFloat(2, spec.p0)
            ..setFloat(3, spec.p1)
            ..setFloat(4, spec.p2)
            ..setFloat(5, grainEnabled ? grain : 0);
          for (var i = 0; i < spec.colors.length; i++) {
            _setSrgbColor(shader, 6 + i * 3, spec.colors[i]);
          }
          if (theme == BackdropTheme.lagoon ||
              theme == BackdropTheme.peachSorbet) {
            shader.setFloat(18, time * spec.p4);
            _setSrgbColor(shader, 19, spec.base);
            shader.setFloat(22, spec.p3);
          } else if (theme == BackdropTheme.wisteriaHaze ||
              theme == BackdropTheme.blueSky) {
            shader.setFloat(18, time);
          }
        case BackdropTheme.moons ||
            BackdropTheme.deepSea ||
            BackdropTheme.emeraldNight ||
            BackdropTheme.inkOrbit:
          shader
            ..setFloat(0, size.width)
            ..setFloat(1, size.height)
            ..setFloat(2, spec.p0)
            ..setFloat(3, spec.p1)
            ..setFloat(4, spec.p2)
            ..setFloat(5, grainEnabled ? .019 : 0);
          for (var i = 0; i < 6; i++) {
            final color = i < spec.colors.length ? spec.colors[i] : spec.base;
            _setSrgbColor(shader, 6 + i * 3, color);
          }
          shader
            ..setFloat(24, spec.p3)
            ..setFloat(28, time);
          _setSrgbColor(shader, 25, spec.base);
        case BackdropTheme.diffusion:
          return;
      }
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    } on UnsupportedError {
      onShaderError();
      _paintGradientFallback(canvas, size, spec, theme, dark);
    } on StateError {
      onShaderError();
      _paintGradientFallback(canvas, size, spec, theme, dark);
    }
  }

  static void _paintGradientFallback(
    Canvas canvas,
    Size size,
    BackdropStyleSpec spec,
    BackdropTheme theme,
    bool dark,
  ) {
    final bounds = Offset.zero & size;
    final colors = theme.supportsBrightness(!dark)
        ? spec.colors
        : [
            for (final color in spec.colors)
              Color.lerp(spec.base, color, dark ? .28 : .44)!,
          ];
    canvas.drawRect(bounds, Paint()..color = spec.base);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_ShaderBackdropPainter old) =>
      old.theme != theme ||
      old.tab != tab ||
      old.shader != shader ||
      old.dark != dark ||
      old.grainEnabled != grainEnabled;
}

class _DiffusionBackdropPainter extends CustomPainter {
  _DiffusionBackdropPainter({
    required this.theme,
    required this.tab,
    required this.dark,
    required this.timeResolver,
    required this.boostResolver,
    required this.visualResolver,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final BackdropTheme theme;
  final int tab;
  final bool dark;
  final double Function() timeResolver;
  final double Function() boostResolver;
  final ({BackdropStyleSpec spec, double motionWeight}) Function()
  visualResolver;

  @override
  void paint(Canvas canvas, Size size) {
    final visual = visualResolver();
    if (theme != BackdropTheme.diffusion) {
      _ShaderBackdropPainter._paintGradientFallback(
        canvas,
        size,
        visual.spec,
        theme,
        dark,
      );
      return;
    }
    _paintDiffusion(canvas, size, visual);
  }

  // Broad elliptical fields overlap beyond the viewport: no visible orb edges.
  // Analytic falloff avoids adding a full-screen blur pass on every frame.
  void _paintDiffusion(
    Canvas canvas,
    Size size,
    ({BackdropStyleSpec spec, double motionWeight}) visual,
  ) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? AppPalette.ambientBaseDark
              : AppPalette.ambientBaseLight,
        ).createShader(bounds),
    );
    final hues = visual.spec.colors;
    final motionWeight = math.max(visual.motionWeight, boostResolver() * 0.34);
    final angle =
        (timeResolver() / (AppMotion.ambient.inMilliseconds / 1000.0)) *
        math.pi *
        2;
    for (var i = 0; i < hues.length; i++) {
      final orbit = angle + i * math.pi / 2;
      final nimble = !dark && i.isOdd;
      final baseX = dark
          ? ui.lerpDouble(
              const [-.06, 1.00, .06, .96][i],
              const [.18, .82, .22, .78][i],
              motionWeight,
            )!
          : ui.lerpDouble(
              const [.20, .82, .78, .22][i],
              const [.42, .56, .58, .44][i],
              motionWeight,
            )!;
      final baseY = dark
          ? const [.08, .32, .62, .92][i]
          : ui.lerpDouble(
              const [.16, .34, .74, .84][i],
              const [.18, .36, .64, .82][i],
              motionWeight,
            )!;
      final dx =
          motionWeight *
          (dark
              ? .30 * math.sin(orbit) + .09 * math.cos(2 * angle + i)
              : nimble
              ? .34 * math.sin(orbit) + .14 * math.sin(2 * angle + i)
              : .28 * math.sin(orbit) + .07 * math.cos(2 * angle + i));
      final dy =
          motionWeight *
          (dark
              ? .14 * math.cos(orbit) + .05 * math.sin(2 * angle + i)
              : nimble
              ? .16 * math.cos(2 * angle + i * .8) + .06 * math.sin(orbit)
              : .13 * math.cos(orbit + i * .4) + .04 * math.sin(2 * angle + i));
      final center = Offset(
        size.width * (baseX + dx),
        size.height * (baseY + dy),
      );
      final baseAlpha = dark
          ? const [.24, .21, .14, .16][i]
          : const [.34, .32, .30, .28][i];
      final alpha = dark
          ? baseAlpha *
                ui.lerpDouble(
                  1.0,
                  .84 + .22 * math.sin(2 * angle + i * 1.15),
                  motionWeight,
                )!
          : baseAlpha *
                ui.lerpDouble(
                  1.0,
                  .86 + .14 * math.sin(2 * angle + i * 1.2),
                  motionWeight,
                )!;
      final tilt =
          motionWeight *
          (i.isEven ? 1 : -1) *
          (dark ? .26 * math.sin(orbit) : .22 + .34 * math.sin(orbit));
      final sx =
          size.width *
          (dark
              ? ui.lerpDouble(
                  .96,
                  .82 + .14 * math.cos(orbit),
                  motionWeight,
                )!
              : ui.lerpDouble(
                  .80,
                  nimble
                      ? .58 + .16 * math.cos(2 * angle + i)
                      : .78 + .12 * math.cos(orbit + i * .6),
                  motionWeight,
                )!);
      final sy =
          size.height *
          (dark
              ? ui.lerpDouble(
                  .40,
                  .36 + .08 * math.sin(2 * angle + i),
                  motionWeight,
                )!
              : ui.lerpDouble(
                  .36,
                  nimble
                      ? .25 + .07 * math.sin(orbit)
                      : .33 + .06 * math.sin(2 * angle + i * .8),
                  motionWeight,
                )!);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      if (tilt != 0) canvas.rotate(tilt);
      canvas.scale(sx, sy);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            stops: dark ? const [0, .22, .58, 1] : const [0, .24, .62, 1],
            colors: [
              hues[i].withValues(alpha: alpha),
              hues[i].withValues(alpha: alpha * (dark ? .84 : .82)),
              hues[i].withValues(alpha: alpha * (dark ? .30 : .32)),
              hues[i].withValues(alpha: 0),
            ],
          ).createShader(const Rect.fromLTWH(-1, -1, 2, 2)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DiffusionBackdropPainter old) =>
      old.theme != theme || old.tab != tab || old.dark != dark;
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.dark);
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(17);
    final paint = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .015);
    for (var i = 0; i < (size.width * size.height / 130).round(); i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        .45,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PaperPainter old) => old.dark != dark;
}
