import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart' hide SpringDescription;
import 'package:flutter/physics.dart' show SpringDescription;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_icons.dart';
import '../common/app_motion_primitives.dart';
import '../common/liquid_glass_surface.dart';
import '../common/visual_policy.dart';

@immutable
class GlassNavigationItem {
  const GlassNavigationItem({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final AppIconData icon;
}

/// A dock with a static glass shell and an optical lens during interaction.
class GlassNavigation extends ConsumerStatefulWidget {
  const GlassNavigation({
    super.key,
    required this.selected,
    required this.onSelect,
    this.position,
    this.items,
  });
  final int selected;
  final double? position;
  final ValueChanged<int> onSelect;
  final List<GlassNavigationItem>? items;

  static const defaultItems = [
    GlassNavigationItem(id: 'today', label: '今日', icon: AppIcons.sun),
    GlassNavigationItem(
      id: 'schedule',
      label: '课表',
      icon: AppIcons.calendarWeek,
    ),
    GlassNavigationItem(id: 'more', label: '更多', icon: AppIcons.grid),
  ];
  static const libraryItem = GlassNavigationItem(
    id: 'library',
    label: '图书馆',
    icon: AppIcons.book,
  );
  static const examItem = GlassNavigationItem(
    id: 'exam',
    label: '考试',
    icon: AppIcons.calendar,
  );
  static const gradeItem = GlassNavigationItem(
    id: 'grade',
    label: '成绩',
    icon: AppIcons.grade,
  );
  static const fitnessItem = GlassNavigationItem(
    id: 'fitness',
    label: '体测',
    icon: AppIcons.fitness,
  );

  static GlassNavigationItem? pinnedItemFor(PinnedDockFeature pinned) =>
      switch (pinned) {
        PinnedDockFeature.none => null,
        PinnedDockFeature.library => libraryItem,
        PinnedDockFeature.exam => examItem,
        PinnedDockFeature.grade => gradeItem,
        PinnedDockFeature.fitness => fitnessItem,
      };

  static List<GlassNavigationItem> itemsFor(PinnedDockFeature pinned) {
    final extra = pinnedItemFor(pinned);
    return [defaultItems[0], defaultItems[1], ?extra, defaultItems[2]];
  }

  static const labels = ['今日', '课表', '更多'];
  static const icons = [AppIcons.sun, AppIcons.calendarWeek, AppIcons.grid];
  static List<String> labelsFor(PinnedDockFeature pinned) => [
    for (final item in itemsFor(pinned)) item.label,
  ];

  @override
  ConsumerState<GlassNavigation> createState() => _GlassNavigationState();
}

class _GlassNavigationState extends ConsumerState<GlassNavigation>
    with SingleTickerProviderStateMixin {
  static final _dockBlurFilter = ui.ImageFilter.blur(
    sigmaX: AppSurface.dockBlur,
    sigmaY: AppSurface.dockBlur,
    tileMode: ui.TileMode.clamp,
  );
  static const _lensBorderRadius = BorderRadius.all(
    Radius.circular(AppLiquidGlass.dockLensRadius),
  );
  static const _heldReleaseBloomSeconds = 0.06;
  static final _holdSwitchSeconds =
      AppLiquidGlass.dockHoldSwitchDelay.inMicroseconds / 1e6;

  late final FluidSpring _xSpring;
  final _liftSpring = FluidSpring(0, spring: AppLiquidGlass.dockLiftSpring);
  final _shellScaleSpring = FluidSpring(
    1,
    spring: AppMotion.snappySpring,
    positionTolerance: 2e-4,
    velocityTolerance: 2e-3,
  );
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  late final ProviderSubscription<AppearanceSettings> _appearanceSubscription;
  final _pointerFractionX = ValueNotifier<double>(.5);
  final _previewIndex = ValueNotifier<int?>(null);
  final _lensMotion = ValueNotifier<int>(0);
  final _liftMotion = ValueNotifier<int>(0);
  final _shellScaleMotion = ValueNotifier<int>(0);
  late final _highlightMotion = Listenable.merge([
    _liftMotion,
    _pointerFractionX,
  ]);

  int? _activePointer;
  int? _shellPointer;
  bool _pressing = false;
  bool _dragging = false;
  bool _tapBloomActive = false;
  double _tapBloomRemaining = 0;
  double _pressHoldElapsed = 0;
  bool _holdSnapped = false;
  double _tapOriginPosition = 0;
  DockTransitionProfile _activeProfile = AppLiquidGlass.dockAdjacentProfile;
  bool _suppressNextPress = false;
  bool _motionEnabled = false;
  bool _shellPressEnabled = false;
  double _dragPosition = 0;
  double _trackWidth = 0;
  double _trackHeight = 0;
  late double _externalCurrent;
  late List<GlassNavigationItem> _items;
  int get _count => _items.length;

  bool get _interactive => _motionEnabled && _trackWidth > 0;
  double get _clampedLift => _liftSpring.value.clamp(0.0, 1.0);
  bool get _lifted => _clampedLift > AppLiquidGlass.dockLiftedActiveThreshold;
  bool get _manipulating =>
      _pressing || _dragging || _lifted || _tapBloomActive;

  double _currentFor(int count) =>
      (widget.position ?? widget.selected.toDouble()).clamp(
        0.0,
        (count - 1).toDouble(),
      );

  @override
  void initState() {
    super.initState();
    final settings = ref.read(currentAppearanceProvider);
    _items =
        widget.items ?? GlassNavigation.itemsFor(settings.pinnedDockFeature);
    _externalCurrent = _currentFor(_count);
    _xSpring = FluidSpring(
      _externalCurrent,
      spring: AppLiquidGlass.dockSlideSpring,
    );
    _ticker = createTicker(_onTick);
    _appearanceSubscription = ref.listenManual<AppearanceSettings>(
      currentAppearanceProvider,
      (_, next) {
        if (mounted) _syncFromState(next);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFromState(ref.read(currentAppearanceProvider), notify: false);
  }

  @override
  void didUpdateWidget(covariant GlassNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromState(ref.read(currentAppearanceProvider), notify: false);
    if (!_interactive) _updatePreview(null);
  }

  @override
  void dispose() {
    _appearanceSubscription.close();
    _ticker.dispose();
    _lensMotion.dispose();
    _liftMotion.dispose();
    _shellScaleMotion.dispose();
    _pointerFractionX.dispose();
    _previewIndex.dispose();
    super.dispose();
  }

  void _ensureTicking() {
    if (_xSpring.active ||
        _liftSpring.active ||
        _shellScaleSpring.active ||
        _tapBloomActive) {
      // Retargeting an active spring keeps its elapsed time and velocity.
      if (!_ticker.isActive) {
        _lastElapsed = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _clearTapBloom() {
    _tapBloomActive = false;
    _tapBloomRemaining = 0;
  }

  void _snap(FluidSpring spring, double target, {bool notify = true}) {
    final changed = spring.snap(target);
    _ensureTicking();
    if (notify && changed) {
      if (identical(spring, _shellScaleSpring)) {
        _shellScaleMotion.value++;
      } else {
        _lensMotion.value++;
        if (identical(spring, _liftSpring)) _liftMotion.value++;
      }
    }
  }

  void _springTo(
    FluidSpring spring,
    double target,
    SpringDescription description, {
    bool notify = true,
  }) {
    final previous = spring.value;
    final started = spring.animateTo(target, description);
    _ensureTicking();
    if (notify && !started && spring.value != previous) {
      if (identical(spring, _shellScaleSpring)) {
        _shellScaleMotion.value++;
      } else {
        _lensMotion.value++;
        if (identical(spring, _liftSpring)) _liftMotion.value++;
      }
    }
  }

  void _pressShell(int pointer) {
    if (!_shellPressEnabled || _shellPointer != null) return;
    _shellPointer = pointer;
    _springTo(
      _shellScaleSpring,
      AppLiquidGlass.dockPressScale,
      AppLiquidGlass.dockPressDownSpring,
    );
  }

  void _releaseShell([int? pointer]) {
    if (_shellPointer == null) return;
    if (pointer != null && pointer != _shellPointer) return;
    _shellPointer = null;
    if (!_shellPressEnabled) {
      _snap(_shellScaleSpring, 1);
      return;
    }
    _springTo(_shellScaleSpring, 1, AppMotion.snappySpring);
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastElapsed = elapsed;
    if (_pressing && !_dragging && !_holdSnapped) {
      _pressHoldElapsed += dt;
      if (_pressHoldElapsed >= _holdSwitchSeconds) {
        _holdSnapped = true;
        _xSpring.animateTo(_dragPosition, AppLiquidGlass.dockDragSlideSpring);
        _liftSpring.animateTo(1.0, AppLiquidGlass.dockDragLiftSpring);
      }
    }
    var xMoved = _xSpring.advance(dt);
    var liftMoved = _liftSpring.advance(dt);
    final shellMoved = _shellScaleSpring.advance(dt);
    if (_tapBloomActive) {
      _tapBloomRemaining = math.max(0.0, _tapBloomRemaining - dt);
      if (_tapBloomRemaining <= 0 &&
          (_liftSpring.value >= _activeProfile.peakThreshold ||
              !_liftSpring.active)) {
        _clearTapBloom();
        _liftSpring.animateTo(0, _activeProfile.liftDownSpring);
        liftMoved = true;
      }
    }
    if (!_pressing && !_dragging && _lifted && _count > 0) {
      _pointerFractionX.value = ((_xSpring.value + 0.5) / _count).clamp(
        0.0,
        1.0,
      );
    }
    if (!_xSpring.active &&
        !_liftSpring.active &&
        !_shellScaleSpring.active &&
        !_tapBloomActive) {
      _ticker.stop();
      if (_reconcileSettledPosition()) xMoved = true;
    }
    if (xMoved || liftMoved) _lensMotion.value++;
    if (liftMoved) _liftMotion.value++;
    if (shellMoved) _shellScaleMotion.value++;
  }

  void _syncFromState(AppearanceSettings settings, {bool notify = true}) {
    final activeItems =
        widget.items ?? GlassNavigation.itemsFor(settings.pinnedDockFeature);
    final policy = AppVisualPolicy.of(context, settings);
    final glass = settings.floating && policy.liquidGlass;
    _shellPressEnabled = settings.floating && !policy.reducedMotion;
    if (!_shellPressEnabled) {
      _shellPointer = null;
      _snap(_shellScaleSpring, 1, notify: notify);
    }
    _syncPosition(activeItems, glass && !policy.reducedMotion, notify: notify);
  }

  void _syncPosition(
    List<GlassNavigationItem> items,
    bool motionEnabled, {
    required bool notify,
  }) {
    final current = _currentFor(items.length);
    final selectionMoved = current != _externalCurrent;
    _externalCurrent = current;
    _motionEnabled = motionEnabled;
    // A slot can change destination without changing the number of tabs.
    final itemsChanged = !listEquals(_items, items);
    _items = items;
    if (itemsChanged || !motionEnabled) {
      _clearPointer();
      _clearTapBloom();
      _suppressNextPress = false;
      _snap(_liftSpring, 0, notify: notify);
      _snap(_xSpring, current, notify: notify);
      return;
    }
    if (_pressing || _dragging || _tapBloomActive) return;
    if (widget.position != null && !_lifted) {
      _snap(_xSpring, current, notify: notify);
    } else if (widget.position == null && selectionMoved) {
      _springTo(
        _xSpring,
        current,
        AppLiquidGlass.dockSlideSpring,
        notify: notify,
      );
    }
  }

  bool _reconcileSettledPosition() {
    if (_liftSpring.value == 0 &&
        !_liftSpring.active &&
        !_xSpring.active &&
        !_tapBloomActive &&
        !_pressing &&
        !_dragging &&
        (_xSpring.value - _externalCurrent).abs() > 1e-3) {
      _xSpring.snap(_externalCurrent);
      return true;
    }
    return false;
  }

  void _clearPointer() {
    _activePointer = null;
    _pressing = false;
    _dragging = false;
    _updatePreview(null);
  }

  void _updatePreview(int? next, {bool haptic = false}) {
    if (_previewIndex.value != next) {
      _previewIndex.value = next;
      if (haptic && next != null) AppHaptics.selection();
    }
  }

  void _trackPointer(double dx) {
    _pointerFractionX.value = (dx / _trackWidth).clamp(0.0, 1.0);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!_interactive || _activePointer != null) return;
    if (widget.position != null && !_manipulating) {
      _snap(_xSpring, _externalCurrent);
    }
    _clearTapBloom();
    _activePointer = event.pointer;
    _pressing = true;
    _pressHoldElapsed = 0;
    _holdSnapped = false;
    _suppressNextPress = false;
    final dx = event.localPosition.dx;
    _trackPointer(dx);
    _tapOriginPosition = _xSpring.value;
    _dragPosition = (dx / (_trackWidth / _count))
        .floor()
        .clamp(0, _count - 1)
        .toDouble();
    final span = (_dragPosition - _tapOriginPosition).abs().round();
    final profile = AppLiquidGlass.dockProfileForDistance(span);
    _activeProfile = profile;
    _updatePreview(_dragPosition.round().clamp(0, _count - 1));
    _springTo(_xSpring, _dragPosition, profile.slideSpring);
    _springTo(_liftSpring, profile.liftTarget, profile.liftUpSpring);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_interactive || event.pointer != _activePointer) return;
    final position = event.localPosition;
    if (_pressing && !_withinTrackHeight(position.dy)) {
      // The horizontal recognizer can still win after the tab tap rejects.
      _pressing = false;
      _dragging = false;
      _releaseShell(event.pointer);
      _clearTapBloom();
      _suppressNextPress = true;
      _updatePreview(null);
      _settle(_externalCurrent);
      return;
    }
    _trackPointer(position.dx);
  }

  bool _withinTrackHeight(double dy) =>
      _trackHeight > 0 && dy >= -24 && dy <= _trackHeight + 24;

  void _onPointerUp(PointerUpEvent event) {
    if (!_interactive || event.pointer != _activePointer) return;
    _activePointer = null;
    _pressing = false;
    _updatePreview(null);
    if (_dragging) return;
    if (_suppressNextPress) {
      _clearTapBloom();
      _endPressSuppression();
      return;
    }
    final dx = event.localPosition.dx;
    final dy = event.localPosition.dy;
    final inTrack =
        _trackWidth > 0 &&
        dx >= 0 &&
        dx <= _trackWidth &&
        _withinTrackHeight(dy);
    if (!inTrack) {
      _clearTapBloom();
      _settle(_externalCurrent);
      return;
    }
    _dragPosition = (dx / (_trackWidth / _count))
        .floor()
        .clamp(0, _count - 1)
        .toDouble();
    final span = (_dragPosition - _tapOriginPosition).abs().round();
    final profile = AppLiquidGlass.dockProfileForDistance(span);
    _activeProfile = profile;
    // Scale liquid glass bloom duration, glide spring and optical surge with
    // tab travel distance so adjacent and cross-bar switches feel distinct.
    if (profile.strongHaptic) {
      AppHaptics.light();
    } else {
      AppHaptics.selection();
    }
    _tapBloomActive = true;
    _tapBloomRemaining = _holdSnapped &&
            _liftSpring.value >= profile.peakThreshold
        ? _heldReleaseBloomSeconds
        : profile.bloomHold.inMicroseconds / 1e6;
    _springTo(_xSpring, _dragPosition, profile.slideSpring);
    _springTo(_liftSpring, profile.liftTarget, profile.liftUpSpring);
    _ensureTicking();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_interactive && event.pointer == _activePointer) _cancelInteraction();
  }

  void _scrubTo(double dx) {
    _trackPointer(dx);
    final slotWidth = _trackWidth / _count;
    _dragPosition = (dx / slotWidth - .5).clamp(0.0, (_count - 1).toDouble());
    _updatePreview(_dragPosition.round().clamp(0, _count - 1), haptic: true);
    _springTo(_xSpring, _dragPosition, AppLiquidGlass.dockDragSlideSpring);
  }

  void _onDragStart(DragStartDetails details) {
    if (!_interactive || !_pressing) return;
    _clearTapBloom();
    _releaseShell();
    _dragging = true;
    _holdSnapped = true;
    _activeProfile = AppLiquidGlass.dockAdjacentProfile;
    _suppressNextPress = true;
    _scrubTo(details.localPosition.dx);
    _springTo(_liftSpring, 1, AppLiquidGlass.dockDragLiftSpring);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_interactive && _dragging) _scrubTo(details.localPosition.dx);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_interactive || !_dragging) return;
    final target = _dragPosition.round().clamp(0, _count - 1);
    _clearPointer();
    _clearTapBloom();
    _activeProfile = AppLiquidGlass.dockAdjacentProfile;
    AppHaptics.light();
    _settle(target.toDouble());
    widget.onSelect(target);
    _endPressSuppression();
  }

  void _onDragCancel() {
    if (_interactive && _dragging) _cancelInteraction();
  }

  void _cancelInteraction() {
    _clearPointer();
    _clearTapBloom();
    _activeProfile = AppLiquidGlass.dockAdjacentProfile;
    _settle(_externalCurrent);
    _endPressSuppression();
  }

  void _settle(double position) {
    _clearTapBloom();
    _springTo(_xSpring, position, _activeProfile.slideSpring);
    _springTo(_liftSpring, 0, _activeProfile.liftDownSpring);
  }

  void _endPressSuppression() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_pressing && !_dragging) _suppressNextPress = false;
    });
  }

  Widget _dockShell({
    required bool glass,
    required bool dark,
    required bool opaque,
    required double radius,
  }) {
    final corners = BorderRadius.circular(radius);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: glass
            ? DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: corners,
                  border: Border.all(
                    color: AppLiquidGlass.dockHairline(dark),
                    width: .5,
                  ),
                ),
                child: LiquidGlassSurface(
                  blurKey: const ValueKey('dock-blur'),
                  radius: radius,
                  blur: AppLiquidGlass.dockBlur,
                  edgeDepth: AppLiquidGlass.dockEdgeDepth,
                  refraction: AppLiquidGlass.dockRefraction,
                  dispersion: AppLiquidGlass.dockDispersion,
                  saturation: AppLiquidGlass.dockSaturation(dark),
                  gain: AppLiquidGlass.dockGain(dark),
                  tint: AppLiquidGlass.dockTint(dark),
                  rimLineWidth: AppLiquidGlass.rimLineWidth,
                  rimShine: AppLiquidGlass.dockRimShine(dark),
                  rimGlowWidth: AppLiquidGlass.rimGlowWidth,
                  rimStyle: LiquidGlassRimStyle.alongTopBottom,
                  child: const SizedBox.expand(),
                ),
              )
            : BackdropTransitionBuilder(
                builder: (context, suspended) => ClipRRect(
                  borderRadius: corners,
                  child: BackdropFilter(
                    key: const ValueKey('dock-blur'),
                    enabled: !opaque && !suspended,
                    filter: _dockBlurFilter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: (dark ? AppSurface.dockDark : Colors.white)
                            .withValues(
                              alpha: AppSurface.dockAlpha(
                                dark,
                                glass: false,
                                opaque: opaque,
                              ),
                            ),
                        borderRadius: corners,
                        border: Border.all(
                          color: Colors.transparent,
                          width: .7,
                        ),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _pointerHighlight(BorderRadius corners) => IgnorePointer(
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _highlightMotion,
        builder: (context, _) {
          if (!_lifted) return const SizedBox.shrink();
          final lift = _clampedLift;
          return ClipRRect(
            borderRadius: corners,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(2 * _pointerFractionX.value - 1, 0),
                  colors: [
                    Colors.white.withValues(alpha: .09 * lift),
                    Colors.white.withValues(alpha: .045 * lift),
                    Colors.transparent,
                  ],
                  stops: const [0, .6, 1],
                ),
              ),
              child: const SizedBox.expand(),
            ),
          );
        },
      ),
    ),
  );

  Widget _restingSelection({
    required bool glass,
    required bool dark,
    required bool highContrast,
    required ColorScheme colors,
    required double lift,
  }) {
    if (glass) {
      final rest = AppLiquidGlass.dockRestingSelection(dark);
      final opacity = (1 - lift / AppLiquidGlass.dockLiftedUnderThreshold)
          .clamp(0.0, 1.0);
      return DecoratedBox(
        key: const ValueKey('dock-lens'),
        decoration: BoxDecoration(
          color: rest.withValues(alpha: rest.a * opacity),
          borderRadius: _lensBorderRadius,
        ),
      );
    }
    return DecoratedBox(
      key: const ValueKey('dock-lens-fallback'),
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(
          alpha: highContrast ? (dark ? .16 : .10) : (dark ? .12 : .065),
        ),
        borderRadius: _lensBorderRadius,
        border: highContrast
            ? Border.all(color: colors.outline, width: 1)
            : null,
      ),
    );
  }

  Widget _liftedLens({
    required bool dark,
    required double lift,
    required double position,
    required double slotWidth,
    required double trackHeight,
  }) {
    final profile = _activeProfile;
    final speedFactor =
        (_xSpring.velocity.abs() / AppLiquidGlass.dockVelocityStretchReference)
            .clamp(0.0, 1.0);
    final stretchX = profile.velocityStretchMaxX * speedFactor * lift;
    final squashY = profile.velocitySquashMaxY * speedFactor * lift;
    final width =
        slotWidth +
        (AppLiquidGlass.liftedLensGrowX + profile.extraGrowX) * lift +
        stretchX;
    final height =
        trackHeight + AppLiquidGlass.liftedLensGrowY * lift - squashY;
    final radius = height / 2;
    final corners = BorderRadius.circular(radius);
    const threshold = AppLiquidGlass.dockLiftedUnderThreshold;
    final under = ((lift - threshold) / (1 - threshold)).clamp(0.0, 1.0);
    final opticalMultiplier =
        1.0 + profile.opticalBoost * lift * (0.45 + 0.55 * speedFactor);
    const tint = AppLiquidGlass.liftedLensTint;
    return Positioned(
      left: (position + .5) * slotWidth - width / 2,
      top: (trackHeight - height) / 2,
      width: width,
      height: height,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: CustomPaint(
            key: const ValueKey('dock-lifted-lens'),
            painter: _OuterRRectShadowPainter(
              radius: radius,
              shadows: AppLiquidGlass.liftedLensShadows(dark, lift),
            ),
            child: LiquidGlassSurface(
              blurKey: const ValueKey('dock-lifted-lens-blur'),
              radius: radius,
              blur: AppLiquidGlass.dockLensBlur,
              edgeDepth: AppLiquidGlass.liftedLensEdgeDepth,
              refraction:
                  AppLiquidGlass.liftedLensRefraction *
                  lift *
                  opticalMultiplier,
              dispersion:
                  AppLiquidGlass.liftedLensDispersion *
                  lift *
                  opticalMultiplier,
              saturation: 1 + .15 * lift * opticalMultiplier,
              gain: 1,
              tint: tint.withValues(alpha: tint.a * under),
              rimLineWidth: AppLiquidGlass.rimLineWidth,
              rimShine: (AppLiquidGlass.liftedLensRimShine(dark) *
                      lift *
                      opticalMultiplier)
                  .clamp(0.0, 1.0),
              rimGlowWidth: AppLiquidGlass.rimGlowWidth,
              rimStyle: LiquidGlassRimStyle.liftedLens,
              zoom:
                  1 +
                  (AppLiquidGlass.liftedLensZoom - 1) *
                      lift *
                      opticalMultiplier,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: corners,
                  border: Border.all(
                    color: AppLiquidGlass.liftedLensBorder(dark, lift),
                    width: AppLiquidGlass.liftedLensBorderWidth,
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabRow(
    List<GlassNavigationItem> activeItems,
    ThemeData theme,
    int safeSelected, {
    required bool liftedGlass,
    required int? previewSelected,
  }) {
    final colors = theme.colorScheme;
    final activeColor = theme.brightness == Brightness.dark
        ? Color.lerp(colors.primary, Colors.white, .28)!
        : colors.primary;
    final visualSelected = (previewSelected ?? safeSelected).clamp(
      0,
      activeItems.length - 1,
    );
    return RepaintBoundary(
      child: Row(
        children: [
          for (var index = 0; index < activeItems.length; index++)
            Expanded(
              child: Semantics(
                key: ValueKey('tab-$index'),
                button: true,
                selected: safeSelected == index,
                label: activeItems[index].label,
                onTap: () => widget.onSelect(index),
                child: ExcludeSemantics(
                  child: _tabTarget(
                    activeItems[index],
                    index,
                    theme,
                    liftedGlass: liftedGlass,
                    selected: visualSelected == index,
                    color: visualSelected == index
                        ? activeColor
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tabTarget(
    GlassNavigationItem item,
    int index,
    ThemeData theme, {
    required bool liftedGlass,
    required bool selected,
    required Color color,
  }) {
    final key = ValueKey('dock-tab-${item.id}');
    final content = SizedBox.expand(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIcon(item.icon, size: 25, color: color),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                item.label,
                maxLines: 1,
                style: theme.textTheme.bodySmall!.copyWith(
                  fontSize: AppType.smallLabel,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    void onPressed() {
      if (_suppressNextPress) return;
      if (_lifted) {
        _springTo(_xSpring, index.toDouble(), _activeProfile.slideSpring);
      }
      widget.onSelect(index);
    }

    return liftedGlass
        ? _DockGlassTabTarget(
            key: key,
            onPressed: onPressed,
            borderRadius: _lensBorderRadius,
            child: content,
          )
        : MiuixPressable(
            key: key,
            onPressed: onPressed,
            borderRadius: _lensBorderRadius,
            feedbackType: MiuixPressFeedbackType.none,
            child: content,
          );
  }

  Widget _track({
    required int count,
    required bool glass,
    required bool dark,
    required AppVisualPolicy policy,
    required ColorScheme colors,
    required Widget tabs,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      _trackWidth = constraints.maxWidth;
      final slotWidth = _trackWidth / count;
      final trackHeight = constraints.maxHeight;
      _trackHeight = trackHeight;
      final interactive = _interactive;
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: interactive ? _onPointerDown : null,
        onPointerMove: interactive ? _onPointerMove : null,
        onPointerUp: interactive ? _onPointerUp : null,
        onPointerCancel: interactive ? _onPointerCancel : null,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          onHorizontalDragStart: interactive ? _onDragStart : null,
          onHorizontalDragUpdate: interactive ? _onDragUpdate : null,
          onHorizontalDragEnd: interactive ? _onDragEnd : null,
          onHorizontalDragCancel: interactive ? _onDragCancel : null,
          child: AnimatedBuilder(
            animation: _lensMotion,
            child: tabs,
            builder: (context, child) {
              final position = _manipulating || widget.position == null
                  ? _xSpring.value.clamp(0.0, (count - 1).toDouble())
                  : _externalCurrent;
              final lift = _clampedLift;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: position * slotWidth,
                    top: 0,
                    width: slotWidth,
                    height: trackHeight,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: _restingSelection(
                          glass: glass,
                          dark: dark,
                          highContrast: policy.highContrast,
                          colors: colors,
                          lift: lift,
                        ),
                      ),
                    ),
                  ),
                  child!,
                  // Keep both backdrop samples independent and the lens above
                  // the foreground while it is lifted.
                  if (glass && !policy.reducedMotion && _lifted)
                    _liftedLens(
                      dark: dark,
                      lift: lift,
                      position: position,
                      slotWidth: slotWidth,
                      trackHeight: trackHeight,
                    ),
                ],
              );
            },
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(currentAppearanceProvider);
    final activeItems =
        widget.items ?? GlassNavigation.itemsFor(settings.pinnedDockFeature);
    final count = activeItems.length;
    assert(count >= 2);
    final safeSelected = widget.selected.clamp(0, count - 1);
    final floating = settings.floating;
    final policy = AppVisualPolicy.of(context, settings);
    final glass = floating && policy.liquidGlass;
    final liftedGlass = glass && !policy.reducedMotion;
    final radius = floating ? 40.0 : 0.0;
    final corners = BorderRadius.circular(radius);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final opaque = !policy.dockBlur;
    final height = AppLiquidGlass.dockHeight(MediaQuery.textScalerOf(context));
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: floating ? AppSpace.comfortable : 0),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: floating && !policy.reducedMotion
            ? (event) => _pressShell(event.pointer)
            : null,
        onPointerUp: floating && !policy.reducedMotion
            ? (event) => _releaseShell(event.pointer)
            : null,
        onPointerCancel: floating && !policy.reducedMotion
            ? (event) => _releaseShell(event.pointer)
            : null,
        child: ValueListenableBuilder<int>(
          valueListenable: _shellScaleMotion,
          builder: (context, _, child) => Transform.scale(
            key: const ValueKey('dock-shell-scale'),
            scale: floating && !policy.reducedMotion
                ? _shellScaleSpring.value
                : 1.0,
            child: child,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              floating ? AppSpace.xl : 0,
              floating ? AppSpace.md : 0,
              floating ? AppSpace.xl : 0,
              0,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: floating ? 400 : double.infinity,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: corners,
                    boxShadow: [
                      if (floating && !opaque) ...[
                        if (!dark)
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .06),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? .32 : .10,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ],
                  ),
                  child: Stack(
                    fit: StackFit.passthrough,
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: _dockShell(
                          glass: glass,
                          dark: dark,
                          opaque: opaque,
                          radius: radius,
                        ),
                      ),
                      if (liftedGlass)
                        Positioned.fill(child: _pointerHighlight(corners)),
                      SizedBox(
                        height: height,
                        child: Padding(
                          padding: const EdgeInsets.all(
                            AppLiquidGlass.dockInnerInset,
                          ),
                          child: _track(
                            count: count,
                            glass: glass,
                            dark: dark,
                            policy: policy,
                            colors: theme.colorScheme,
                            tabs: TickerMode(
                              enabled: !policy.reducedMotion,
                              child: ValueListenableBuilder<int?>(
                                valueListenable: _previewIndex,
                                builder: (context, previewSelected, _) =>
                                    _tabRow(
                                      activeItems,
                                      theme,
                                      safeSelected,
                                      liftedGlass: liftedGlass,
                                      previewSelected: previewSelected,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _DockGlassTabTarget extends StatefulWidget {
  const _DockGlassTabTarget({
    super.key,
    required this.onPressed,
    required this.borderRadius,
    required this.child,
  });

  final VoidCallback? onPressed;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  State<_DockGlassTabTarget> createState() => _DockGlassTabTargetState();
}

class _DockGlassTabTargetState extends State<_DockGlassTabTarget> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    return FocusableActionDetector(
      enabled: onPressed != null,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onPressed?.call();
            return null;
          },
        ),
      },
      onShowFocusHighlight: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        cursor: onPressed != null
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: _focused
                ? BoxDecoration(
                    borderRadius: widget.borderRadius,
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: .36),
                    ),
                  )
                : const BoxDecoration(),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _OuterRRectShadowPainter extends CustomPainter {
  const _OuterRRectShadowPainter({required this.radius, required this.shadows});

  final double radius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    if (shadows.isEmpty) return;
    final rect = Offset.zero & size;
    final inner = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(64))
      ..addRRect(inner);
    canvas.save();
    canvas.clipPath(mask);
    for (final shadow in shadows) {
      final spread = shadow.spreadRadius;
      final target = spread == 0
          ? inner.shift(shadow.offset)
          : inner.inflate(spread).shift(shadow.offset);
      canvas.drawRRect(target, shadow.toPaint());
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OuterRRectShadowPainter oldDelegate) =>
      radius != oldDelegate.radius || !listEquals(shadows, oldDelegate.shadows);
}
