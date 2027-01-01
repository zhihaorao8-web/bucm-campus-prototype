import 'app_header_layout.dart';
import '../../design/app_palette.dart';
import '../../design/app_tokens.dart';
import 'visual_policy.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';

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
    this.action,
    this.actionLabel,
  });
  final String title;
  final ScrollController scroll;
  final VoidCallback? action;
  final String? actionLabel;
  static final _blurFilter = ui.ImageFilter.blur(
    sigmaX: AppHeader.blur,
    sigmaY: AppHeader.blur,
    tileMode: ui.TileMode.clamp,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppearanceProvider);
    final opaque = AppVisualPolicy.of(context, settings).opaque;
    final text = Theme.of(context).textTheme;
    final bold = MediaQuery.boldTextOf(context);
    final style = bold
        ? text.titleLarge!.copyWith(fontWeight: FontWeight.bold)
        : text.titleLarge!;
    final hasBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final size = actionLabel == null
        ? Size.zero
        : AppHeaderLayout.measureText(context, actionLabel!, text.labelLarge!);
    final actionWidth = actionLabel == null
        ? 0.0
        : math.max(64.0, size.width + AppSpace.xl);
    final layout = AppHeaderLayout.measure(
      context,
      width:
          MediaQuery.sizeOf(context).width -
          MediaQuery.paddingOf(context).horizontal,
      title: title,
      expandedStyle: style,
      collapsedStyle: style,
      leadingWidth: hasBack ? AppLayout.minTap : 0,
      actionsWidth: actionWidth,
      actionHeight: math.max(AppLayout.minTap, size.height + AppSpace.lg),
    );
    final header = Semantics(header: true, child: Text(title, style: style));
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      excludeHeaderSemantics: true,
      toolbarHeight: layout.collapsedHeight,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: Stack(
        fit: StackFit.expand,
        children: [
          HeaderTintBuilder(
            scroll: scroll,
            builder: (context, tint) => BackdropTransitionBuilder(
              builder: (context, suspended) => ClipRect(
                child: BackdropFilter(
                  enabled: !opaque && !suspended,
                  filter: _blurFilter,
                  child: ColoredBox(
                    key: const ValueKey('quiet-appbar-scrim'),
                    color: Theme.of(
                      context,
                    ).colorScheme.surface.withValues(alpha: opaque ? 1 : tint),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: layout.rowHeight,
                    child: Row(
                      children: [
                        if (hasBack) const BackButton(),
                        if (layout.split)
                          const Spacer()
                        else
                          Expanded(child: header),
                        if (actionLabel != null)
                          SizedBox(
                            width: actionWidth,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size.square(
                                  AppLayout.minTap,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpace.sm,
                                ),
                              ),
                              onPressed: action,
                              child: Text(actionLabel!),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (layout.split) header,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// All visible, animation-enabled backdrops share a unified 1.0x continuous
/// ambient clock and full Today motion amplitude (`BackdropTheme.moons` stays
/// static). Tab switches trigger a smooth frame-integrated velocity boost
/// (`AppMotion.ambientBoost`, `AppMotion.ambientBoostMultiplier`) paired with
/// gentle palette/intensity adaptation via [AppMotion.ambientChange].
class QuietBackdrop extends ConsumerStatefulWidget {
  const QuietBackdrop({
    super.key,
    required this.tab,
    required this.child,
    this.pageTabs,
    this.positionListenable,
    this.positionResolver,
    this.scrubActiveListenable,
    this.theme,
  });
  final int tab;
  final Widget child;
  final List<int>? pageTabs;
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

  /// Offscreen rasterization probe: returns the latest low-resolution render
  /// target (`width`/`height` in physical pixels) and the linear [scale]
  /// rasterized for the current theme. Returns null when the theme paints
  /// directly at full resolution (e.g. the static `BackdropTheme.moons`).
  @visibleForTesting
  static ({int width, int height, double scale})? debugRasterSurface(
    Element element,
  ) {
    if (element is StatefulElement && element.state is _QuietBackdropState) {
      final state = element.state as _QuietBackdropState;
      final raster = state._activeRaster;
      final target = raster?.lastTarget;
      if (raster == null || target == null) return null;
      return (width: target.width, height: target.height, scale: raster.scale);
    }
    return null;
  }

  /// Returns the resident offscreen [ui.Image] texture owned by this backdrop,
  /// or null while painting directly at full resolution. Tests inspect
  /// [ui.Image.debugDisposed] on the returned image to verify lifecycle.
  @visibleForTesting
  static ui.Image? debugRasterImage(Element element) {
    if (element is StatefulElement && element.state is _QuietBackdropState) {
      final state = element.state as _QuietBackdropState;
      return state._backdropCache.image;
    }
    return null;
  }

  @visibleForTesting
  static FilterQuality get debugBlitFilterQuality =>
      _LowResRaster._blitPaint.filterQuality;

  @override
  ConsumerState<QuietBackdrop> createState() => _QuietBackdropState();
}

class _QuietBackdropState extends ConsumerState<QuietBackdrop>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const double _boostAttack = 0.15;
  static const double _scrubBoostThreshold = 0.02;

  late final Ticker _motionTicker;
  final ValueNotifier<int> _clockTick = ValueNotifier<int>(0);
  final _steadyClock = SteadyRepaintClock();
  final _lightPaperPainter = _PaperPainter(false);
  final _darkPaperPainter = _PaperPainter(true);
  late final AnimationController _tabTransition;
  late final AnimationController _scrubHandoff;
  BackdropTheme? _resolvedTheme;
  bool? _resolvedDark;
  BackdropStyleSpec? _fromSpec;
  BackdropStyleSpec? _toSpec;
  BackdropStyleSpec? _handoffSpec;
  bool _wasScrubbing = false;
  bool _instantMode = false;
  bool _clockAllowed = false;
  bool _boostActive = false;
  double _boostProgress = 1.0;
  double _boostFloor = 0.0;
  int _scrubOriginTab = 0;
  double _scrubStartPos = 0.0;
  bool _scrubBoostFired = false;
  Duration _motionStamp = Duration.zero;
  double _elapsedBase = 0;
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  bool _shaderFailed = false;
  bool foreground = true;
  final _backdropCache = _BackdropImageCache();
  _LowResRaster? _activeRaster;

  bool get _isScrubbing =>
      widget.positionResolver != null &&
      (widget.scrubActiveListenable == null ||
          widget.scrubActiveListenable!.value);

  /// Full-frame interaction sources that keep the vsync [Ticker] running.
  bool get _isInteractive =>
      _boostActive ||
      _isScrubbing ||
      _tabTransition.isAnimating ||
      _scrubHandoff.isAnimating;

  /// Any motion driver (steady [Timer] or interactive [Ticker]) is active.
  bool get _isMotionRunning => _motionTicker.isActive || _steadyClock.isRunning;

  /// Monotonic ambient phase in seconds. Steady mode settles exactly from the
  /// scheduler frame clock (fake-clock compatible in tests, vsync timestamps
  /// in production); interactive mode is advanced per ticker tick.
  double get _elapsedSeconds =>
      _elapsedBase +
      (_steadyClock.isRunning ? _steadyClock.elapsedMicros / 1e6 : 0.0);

  @override
  void initState() {
    super.initState();
    _motionTicker = createTicker(_onMotionTick);
    _tabTransition = AnimationController(
      vsync: this,
      duration: AppMotion.ambientChange,
      value: 1.0,
    )..addStatusListener(_onTransitionStatus);
    _scrubHandoff = AnimationController(
      vsync: this,
      duration: AppMotion.ambientHandoff,
      value: 1.0,
    )..addStatusListener(_onTransitionStatus);
    _wasScrubbing = _isScrubbing;
    _scrubOriginTab = widget.tab;
    _scrubStartPos = _resolvedPosition();
    widget.positionListenable?.addListener(_onPositionChanged);
    widget.scrubActiveListenable?.addListener(_onScrubChanged);
    foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  double _positionForTab(int tab) {
    final tabs = widget.pageTabs;
    if (tabs != null && tabs.isNotEmpty) {
      final index = tabs.indexOf(tab);
      if (index >= 0) return index.toDouble();
    }
    return tab.toDouble();
  }

  double _resolvedPosition() {
    final tabs = widget.pageTabs;
    final maxPos = tabs != null && tabs.isNotEmpty
        ? math.max(0.0, (tabs.length - 1).toDouble())
        : 3.0;
    return (widget.positionResolver?.call() ?? _positionForTab(widget.tab))
        .clamp(0.0, maxPos);
  }

  BackdropStyleSpec _specForPosition(
    BackdropTheme theme,
    bool dark,
    double pos,
  ) {
    final tabs = widget.pageTabs;
    if (tabs != null && tabs.isNotEmpty) {
      return BackdropStyleSpec.forSlotPosition(theme, dark, tabs, pos);
    }
    return BackdropStyleSpec.forPosition(theme, dark, pos);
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

  double get _currentSpeedMultiplier {
    if (!_clockAllowed || !_isMotionRunning) return 0.0;
    return ui.lerpDouble(
      1.0,
      AppMotion.ambientBoostMultiplier,
      _currentBoostLevel,
    )!;
  }

  void _startMotionTicker() {
    if (_motionTicker.isActive) return;
    _motionStamp = SchedulerBinding.instance.currentSystemFrameTimeStamp;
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
  }

  /// Starts the ~30 fps steady [Timer] driver; phase keeps advancing at 1.0x
  /// while `transientCallbackCount` stays 0.
  void _startSteadyClock() {
    if (_steadyClock.isRunning) return;
    _steadyClock.start(onTick: _onSteadyTick, reset: true);
  }

  /// Stops the steady [Timer] and folds its exact elapsed time into
  /// [_elapsedBase] so switching to the ticker never regresses or stalls the
  /// phase.
  void _stopSteadyClock() {
    if (!_steadyClock.isRunning) return;
    _elapsedBase += _steadyClock.elapsedMicros / 1e6;
    _steadyClock.stop();
  }

  /// Runs the correct driver for the current mode: full-frame vsync [Ticker]
  /// while a boost, scrub, or transition is active; the steady [Timer]
  /// otherwise; neither when the clock is disallowed (reduced motion,
  /// disabled [TickerMode], backgrounded, high contrast, hidden aurora).
  void _syncMotionDriver({bool clearBoostWhenDisallowed = false}) {
    if (!_clockAllowed) {
      _stopMotionTicker(clearBoost: clearBoostWhenDisallowed);
      _stopSteadyClock();
      return;
    }
    if (_isInteractive) {
      _stopSteadyClock();
      _startMotionTicker();
    } else {
      _stopMotionTicker(clearBoost: false);
      _startSteadyClock();
    }
  }

  void _onSteadyTick() {
    if (!_clockAllowed || _isInteractive) {
      _syncMotionDriver();
      return;
    }
    // The repaint listenable bump schedules the paint frame; the lazy
    // _elapsedSeconds settles the exact frame time when the frame paints.
    _clockTick.value++;
  }

  void _triggerBoost() {
    if (!_clockAllowed) return;
    final current = _currentBoostLevel;
    _boostFloor = current;
    _boostProgress = 0.0;
    _boostActive = true;
    _syncMotionDriver();
  }

  void _onMotionTick(Duration _) {
    if (!_clockAllowed) {
      _syncMotionDriver(clearBoostWhenDisallowed: true);
      return;
    }
    final stamp = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (stamp > _motionStamp) {
      if (_motionStamp != Duration.zero) {
        final dt = (stamp - _motionStamp).inMicroseconds / 1e6;
        final boostArea = _consumeBoostIntegral(dt);
        _elapsedBase +=
            dt + (AppMotion.ambientBoostMultiplier - 1.0) * boostArea;
        _clockTick.value++;
      }
      _motionStamp = stamp;
    }
    // Boost/transition finished this tick: hand back to the steady timer in
    // the same frame, with phase strictly continuous.
    if (!_isInteractive) {
      _syncMotionDriver();
    }
  }

  void _onTransitionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_motionTicker.isActive) return;
    // When a transition was retargeted, its ticker may finish after the
    // motion ticker already ran for this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isInteractive) _syncMotionDriver();
    });
  }

  void _onPositionChanged() {
    if (!_clockAllowed || !_isScrubbing || _scrubBoostFired) return;
    final pos = _resolvedPosition();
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
    _fromSpec = spec;
    _toSpec = spec;
    _handoffSpec = null;
    _tabTransition.value = 1.0;
    _scrubHandoff.value = 1.0;
  }

  BackdropStyleSpec _resolveSpec(BackdropTheme theme, bool dark) {
    _ensureResolvedStyle(theme, dark);
    if (_isScrubbing) {
      final pos = _resolvedPosition();
      final liveSpec = _specForPosition(theme, dark, pos);
      if (_handoffSpec != null && _scrubHandoff.value < 1.0) {
        final t = AppMotion.ambientChangeCurve.transform(_scrubHandoff.value);
        return BackdropStyleSpec.lerp(_handoffSpec!, liveSpec, t);
      }
      return liveSpec;
    }
    final t = AppMotion.ambientChangeCurve.transform(_tabTransition.value);
    return BackdropStyleSpec.lerp(_fromSpec!, _toSpec!, t);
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
      _scrubStartPos = _resolvedPosition();
      _scrubBoostFired = false;
      if (_tabTransition.isAnimating && !_instantMode) {
        final t = AppMotion.ambientChangeCurve.transform(_tabTransition.value);
        _handoffSpec = BackdropStyleSpec.lerp(_fromSpec!, _toSpec!, t);
        _tabTransition.value = 1.0;
        _scrubHandoff.forward(from: 0.0);
      } else {
        _handoffSpec = null;
        _tabTransition.value = 1.0;
        _scrubHandoff.value = 1.0;
      }
      _syncMotionDriver();
      return;
    }

    final pos = _resolvedPosition();
    var snapshotSpec = _specForPosition(theme, dark, pos);
    final handoffActive = _handoffSpec != null && _scrubHandoff.value < 1.0;
    if (handoffActive) {
      final t = AppMotion.ambientChangeCurve.transform(_scrubHandoff.value);
      snapshotSpec = BackdropStyleSpec.lerp(_handoffSpec!, snapshotSpec, t);
    }
    _handoffSpec = null;
    _scrubHandoff.value = 1.0;

    final targetSpec = BackdropStyleSpec.forTab(theme, dark, widget.tab);
    _toSpec = targetSpec;
    final expectedPos = _positionForTab(widget.tab);
    final reachedTarget =
        (!handoffActive && (pos - expectedPos).abs() < 0.005) ||
        _isSpecClose(snapshotSpec, targetSpec);
    if (_instantMode || reachedTarget) {
      _fromSpec = targetSpec;
      _tabTransition.value = 1.0;
    } else {
      _fromSpec = snapshotSpec;
      _tabTransition.forward(from: 0.0);
    }
    if (!_instantMode && !_scrubBoostFired && widget.tab != _scrubOriginTab) {
      _triggerBoost();
    }
    _scrubBoostFired = false;
    _syncMotionDriver();
  }

  @override
  void didUpdateWidget(QuietBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.positionListenable, widget.positionListenable)) {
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
      final current = _resolveSpec(theme, dark);
      final targetSpec = BackdropStyleSpec.forTab(theme, dark, widget.tab);
      _fromSpec = current;
      _toSpec = targetSpec;
      final instant =
          MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.valuesOf(context).enabled;
      if (instant) {
        _fromSpec = targetSpec;
        _tabTransition.value = 1.0;
        _stopMotionTicker(clearBoost: true);
        _stopSteadyClock();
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
      if (_tabTransition.isAnimating || _scrubHandoff.isAnimating) {
        _fromSpec = _toSpec;
        _handoffSpec = null;
        _tabTransition.value = 1.0;
        _scrubHandoff.value = 1.0;
      }
      _clockAllowed = false;
      _stopMotionTicker(clearBoost: true);
      _stopSteadyClock();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _backdropCache.dispose();
    _shader?.dispose();
    widget.positionListenable?.removeListener(_onPositionChanged);
    widget.scrubActiveListenable?.removeListener(_onScrubChanged);
    WidgetsBinding.instance.removeObserver(this);
    _scrubHandoff.dispose();
    _tabTransition.dispose();
    _motionTicker.dispose();
    _steadyClock.dispose();
    _clockTick.dispose();
    super.dispose();
  }

  /// Linear offscreen raster scale per theme: the static [BackdropTheme.moons]
  /// stays at a sharp 1.0x direct draw (single paint, crisp crescent edges),
  /// [BackdropTheme.emeraldNight] uses 0.5x so its sparse star field stays
  /// readable, and every other dynamic theme rasterizes at 0.25x (1/16 fill).
  static double _scaleForTheme(BackdropTheme theme) => switch (theme) {
    BackdropTheme.moons => 1.0,
    BackdropTheme.emeraldNight => 0.5,
    _ => 0.25,
  };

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
        activeTheme.animates &&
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
      _handoffSpec = null;
      _tabTransition.value = 1.0;
      _scrubHandoff.value = 1.0;
    }
    _syncMotionDriver(clearBoostWhenDisallowed: true);

    final useShader = _shader != null && !_shaderFailed;

    // Phase 1B: true low-resolution offscreen rasterization. Dynamic shader
    // and diffusion themes record into a scaled physical ui.Image
    // (PictureRecorder -> toImageSync) and blit it back with bilinear
    // filtering, so shaders and radial gradients fill 1/16th of the physical
    // pixels instead of every one. The texture is owned by this state, never
    // by the per-build painters.
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final scale = _scaleForTheme(activeTheme);
    final useLowResOffscreen = scale < 1.0;
    final raster = useLowResOffscreen
        ? _LowResRaster(
            cache: _backdropCache,
            scale: scale,
            dpr: dpr,
            theme: activeTheme,
            dark: dark,
            grainEnabled: settings.paperTexture,
            useShader: useShader,
          )
        : null;
    _activeRaster = raster;
    if (raster == null || contrast || !settings.aurora) {
      // Nothing renders offscreen this frame: release the resident texture
      // instead of holding it across direct-draw or disabled states.
      _backdropCache.invalidate();
    }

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
                            specResolver: () => _resolveSpec(activeTheme, dark),
                            timeResolver: () => _elapsedSeconds,
                            onShaderError: () {
                              if (!_shaderFailed && mounted) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) {
                                    setState(() => _shaderFailed = true);
                                  }
                                });
                              }
                            },
                            repaint: repaint,
                            raster: raster,
                          )
                        : _DiffusionBackdropPainter(
                            theme: activeTheme,
                            tab: widget.tab,
                            dark: dark,
                            timeResolver: () => _elapsedSeconds,
                            specResolver: () => _resolveSpec(activeTheme, dark),
                            repaint: repaint,
                            raster: raster,
                          ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        if (!contrast &&
            settings.aurora &&
            settings.paperTexture &&
            (!useShader || useLowResOffscreen))
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('paper-grain'),
                  painter: dark ? _darkPaperPainter : _lightPaperPainter,
                ),
              ),
            ),
          ),
        widget.child,
      ],
    );
  }
}

/// Immutable cache key for one low-resolution offscreen backdrop frame.
class _BackdropImageKey {
  const _BackdropImageKey({
    required this.width,
    required this.height,
    required this.theme,
    required this.dark,
    required this.time,
    required this.specSnapshot,
    required this.grainEnabled,
    required this.useShader,
  });

  final int width;
  final int height;
  final BackdropTheme theme;
  final bool dark;
  final double time;
  final List<Object> specSnapshot;
  final bool grainEnabled;
  final bool useShader;

  @override
  bool operator ==(Object other) =>
      other is _BackdropImageKey &&
      other.width == width &&
      other.height == height &&
      other.theme == theme &&
      other.dark == dark &&
      other.time == time &&
      other.grainEnabled == grainEnabled &&
      other.useShader == useShader &&
      listEquals(other.specSnapshot, specSnapshot);

  @override
  int get hashCode => Object.hash(
    width,
    height,
    theme,
    dark,
    time,
    grainEnabled,
    useShader,
    Object.hashAll(specSnapshot),
  );
}

/// Owns at most one resident offscreen [ui.Image]. The texture lives in the
/// [State] rather than in the per-build [CustomPainter], so it survives
/// rebuilds but is released on dispose or whenever the backdrop returns to
/// full-resolution rendering.
class _BackdropImageCache {
  _BackdropImageKey? _key;
  ui.Image? _image;

  ui.Image? get image => _image;

  bool hits(_BackdropImageKey key) =>
      _image != null && _key != null && _key == key;

  /// Stores [image], immediately disposing the previous resident texture so
  /// at most one offscreen texture is ever alive.
  void store(_BackdropImageKey key, ui.Image image) {
    _image?.dispose();
    _key = key;
    _image = image;
  }

  void invalidate() {
    _image?.dispose();
    _image = null;
    _key = null;
  }

  void dispose() => invalidate();
}

/// Drives true low-resolution offscreen rasterization: records the scene into
/// a [ui.PictureRecorder], snapshots it with [ui.Picture.toImageSync] at the
/// scaled physical size, then blits it onto the full-resolution canvas with
/// bilinear [FilterQuality.low]. A bare `canvas.scale` would still shade
/// every physical pixel; only a real reduced-size texture cuts fill rate.
class _LowResRaster {
  _LowResRaster({
    required this.cache,
    required this.scale,
    required this.dpr,
    required this.theme,
    required this.dark,
    required this.grainEnabled,
    required this.useShader,
  });

  // Upscaling only needs bilinear sampling. Low avoids Impeller generating
  // mipmaps for the offscreen image.
  static final Paint _blitPaint = Paint()..filterQuality = FilterQuality.low;

  final _BackdropImageCache cache;
  final double scale;
  final double dpr;
  final BackdropTheme theme;
  final bool dark;
  final bool grainEnabled;
  final bool useShader;

  /// Latest rasterized target in physical pixels, exposed to tests through
  /// [QuietBackdrop.debugRasterSurface].
  ({int width, int height})? lastTarget;

  /// Physical offscreen size for a logical [size] at [scale], protected
  /// against degenerate rounding and tiny thumbnails (`ThemePhonePreview`).
  ({int width, int height}) targetFor(Size size) {
    final fullW = math.max(1, (size.width * dpr).round());
    final fullH = math.max(1, (size.height * dpr).round());
    var width = (fullW * scale).round().clamp(1, fullW);
    var height = (fullH * scale).round().clamp(1, fullH);
    if (fullW > 64) width = math.max(width, math.min(fullW, 64));
    if (fullH > 64) height = math.max(height, math.min(fullH, 64));
    return (width: width, height: height);
  }

  /// Renders [paintScene] offscreen and blits it onto [canvas]; returns true.
  /// Returns false when offscreen rasterization is unsupported so the caller
  /// falls back to the full-resolution direct draw with its original grain.
  bool paint(
    Canvas canvas,
    Size size,
    double time,
    BackdropStyleSpec spec,
    void Function(Canvas canvas, Size sceneSize) paintScene,
  ) {
    final target = targetFor(size);
    lastTarget = target;
    final key = _BackdropImageKey(
      width: target.width,
      height: target.height,
      theme: theme,
      dark: dark,
      time: time,
      specSnapshot: _specSnapshot(spec),
      grainEnabled: grainEnabled,
      useShader: useShader,
    );
    if (cache.hits(key)) {
      _blit(canvas, cache.image!, size);
      return true;
    }
    ui.Picture? picture;
    try {
      final recorder = ui.PictureRecorder();
      final sceneCanvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, target.width.toDouble(), target.height.toDouble()),
      );
      paintScene(
        sceneCanvas,
        Size(target.width.toDouble(), target.height.toDouble()),
      );
      picture = recorder.endRecording();
      final image = picture.toImageSync(target.width, target.height);
      picture.dispose();
      picture = null;
      cache.store(key, image);
      _blit(canvas, image, size);
      return true;
    } on UnsupportedError {
      picture?.dispose();
      cache.invalidate();
      return false;
    } on StateError {
      picture?.dispose();
      cache.invalidate();
      return false;
    }
  }

  static List<Object> _specSnapshot(BackdropStyleSpec spec) => [
    spec.base.toARGB32(),
    for (final color in spec.colors) color.toARGB32(),
    spec.p0,
    spec.p1,
    spec.p2,
    spec.p3,
    spec.p4,
  ];

  static void _blit(Canvas canvas, ui.Image image, Size size) {
    final source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.drawImageRect(image, source, Offset.zero & size, _blitPaint);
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
    this.raster,
  }) : super(repaint: repaint);

  final BackdropTheme theme;
  final int tab;
  final ui.FragmentShader shader;
  final bool dark;
  final bool grainEnabled;
  final BackdropStyleSpec Function() specResolver;
  final double Function() timeResolver;
  final VoidCallback onShaderError;

  /// Non-null when this frame renders into a low-resolution offscreen texture.
  final _LowResRaster? raster;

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
    final raster = this.raster;
    if (raster != null &&
        raster.paint(
          canvas,
          size,
          time,
          spec,
          (sceneCanvas, sceneSize) =>
              _paintScene(sceneCanvas, sceneSize, spec, time, grainOn: false),
        )) {
      return;
    }
    _paintScene(canvas, size, spec, time, grainOn: grainEnabled);
  }

  void _paintScene(
    Canvas canvas,
    Size size,
    BackdropStyleSpec spec,
    double time, {
    required bool grainOn,
  }) {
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
            ..setFloat(9, grainOn ? 0.024 : 0.0);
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
            ..setFloat(9, grainOn ? 0.018 : 0.0);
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
            ..setFloat(6, grainOn ? 0.019 : 0.0);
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
            ..setFloat(5, grainOn ? grain : 0);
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
            ..setFloat(5, grainOn ? .019 : 0);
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
      old.grainEnabled != grainEnabled ||
      old.raster?.scale != raster?.scale ||
      old.raster?.dpr != raster?.dpr;
}

class _DiffusionBackdropPainter extends CustomPainter {
  _DiffusionBackdropPainter({
    required this.theme,
    required this.tab,
    required this.dark,
    required this.timeResolver,
    required this.specResolver,
    required Listenable repaint,
    this.raster,
  }) : super(repaint: repaint);

  final BackdropTheme theme;
  final int tab;
  final bool dark;
  final double Function() timeResolver;
  final BackdropStyleSpec Function() specResolver;

  /// Non-null when this frame renders into a low-resolution offscreen texture.
  final _LowResRaster? raster;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final spec = specResolver();
    final time = timeResolver();
    final raster = this.raster;
    if (raster != null &&
        raster.paint(
          canvas,
          size,
          time,
          spec,
          (sceneCanvas, sceneSize) =>
              _paintScene(sceneCanvas, sceneSize, spec, time),
        )) {
      return;
    }
    _paintScene(canvas, size, spec, time);
  }

  void _paintScene(
    Canvas canvas,
    Size size,
    BackdropStyleSpec spec,
    double time,
  ) {
    if (theme != BackdropTheme.diffusion) {
      _ShaderBackdropPainter._paintGradientFallback(
        canvas,
        size,
        spec,
        theme,
        dark,
      );
      return;
    }
    _paintDiffusion(canvas, size, spec, time);
  }

  // Broad elliptical fields overlap beyond the viewport: no visible orb edges.
  // Analytic falloff avoids adding a full-screen blur pass on every frame.
  void _paintDiffusion(
    Canvas canvas,
    Size size,
    BackdropStyleSpec spec,
    double time,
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
    final hues = spec.colors;
    final angle =
        (time / (AppMotion.ambient.inMilliseconds / 1000.0)) * math.pi * 2;
    for (var i = 0; i < hues.length; i++) {
      final orbit = angle + i * math.pi / 2;
      final nimble = !dark && i.isOdd;
      final baseX = dark
          ? const [.18, .82, .22, .78][i]
          : const [.42, .56, .58, .44][i];
      final baseY = dark
          ? const [.08, .32, .62, .92][i]
          : const [.18, .36, .64, .82][i];
      final dx = dark
          ? .30 * math.sin(orbit) + .09 * math.cos(2 * angle + i)
          : nimble
          ? .34 * math.sin(orbit) + .14 * math.sin(2 * angle + i)
          : .28 * math.sin(orbit) + .07 * math.cos(2 * angle + i);
      final dy = dark
          ? .14 * math.cos(orbit) + .05 * math.sin(2 * angle + i)
          : nimble
          ? .16 * math.cos(2 * angle + i * .8) + .06 * math.sin(orbit)
          : .13 * math.cos(orbit + i * .4) + .04 * math.sin(2 * angle + i);
      final center = Offset(
        size.width * (baseX + dx),
        size.height * (baseY + dy),
      );
      final baseAlpha = dark
          ? const [.24, .21, .14, .16][i]
          : const [.34, .32, .30, .28][i];
      final alpha = dark
          ? baseAlpha * (.84 + .22 * math.sin(2 * angle + i * 1.15))
          : baseAlpha * (.86 + .14 * math.sin(2 * angle + i * 1.2));
      final tilt =
          (i.isEven ? 1 : -1) *
          (dark ? .26 * math.sin(orbit) : .22 + .34 * math.sin(orbit));
      final sx =
          size.width *
          (dark
              ? .82 + .14 * math.cos(orbit)
              : nimble
              ? .58 + .16 * math.cos(2 * angle + i)
              : .78 + .12 * math.cos(orbit + i * .6));
      final sy =
          size.height *
          (dark
              ? .36 + .08 * math.sin(2 * angle + i)
              : nimble
              ? .25 + .07 * math.sin(orbit)
              : .33 + .06 * math.sin(2 * angle + i * .8));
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
      old.theme != theme ||
      old.tab != tab ||
      old.dark != dark ||
      old.raster?.scale != raster?.scale ||
      old.raster?.dpr != raster?.dpr;
}

class _PaperPainter extends CustomPainter {
  _PaperPainter(this.dark)
    : _paint = (Paint()
        ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .015)
        ..strokeWidth = .90
        ..strokeCap = StrokeCap.round);

  final bool dark;
  final Paint _paint;
  Size? _pointSize;
  Float32List? _points;

  @override
  void paint(Canvas canvas, Size size) {
    if (_pointSize != size) {
      final random = math.Random(17);
      final points = Float32List(2 * (size.width * size.height / 130).round());
      for (var i = 0; i < points.length; i += 2) {
        points[i] = random.nextDouble() * size.width;
        points[i + 1] = random.nextDouble() * size.height;
      }
      _points = points;
      _pointSize = size;
    }
    canvas.drawRawPoints(ui.PointMode.points, _points!, _paint);
  }

  @override
  bool shouldRepaint(_PaperPainter old) => old.dark != dark;
}
