import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_motion_primitives.dart';

class DockPinButton extends ConsumerStatefulWidget {
  const DockPinButton(this.feature, {super.key})
    : assert(feature != PinnedDockFeature.none);

  static const double pinnedAngle = 0;
  static const double unpinnedAngle = 0.55;

  final PinnedDockFeature feature;

  @override
  ConsumerState<DockPinButton> createState() => _DockPinButtonState();
}

class _DockPinButtonState extends ConsumerState<DockPinButton>
    with SingleTickerProviderStateMixin {
  bool _saving = false;
  final FluidSpring _pulse = FluidSpring(
    1,
    spring: AppMotion.snappySpring,
    positionTolerance: 2e-4,
    velocityTolerance: 2e-3,
  );
  final ValueNotifier<int> _pulseTick = ValueNotifier(0);
  Ticker? _pulseTicker;
  Duration _pulseElapsed = Duration.zero;

  @override
  void dispose() {
    _pulseTicker?.dispose();
    _pulseTick.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _settlePulse();
  }

  void _settlePulse() {
    _pulseTicker?.stop();
    if (_pulse.active || _pulse.value != 1) _pulse.snap(1);
  }

  void _kickPulse() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _pulse
      ..snap(0.88)
      ..animateTo(1, AppMotion.snappySpring);
    _pulseTick.value++;
    final ticker = _pulseTicker ??= createTicker(_onPulseTick);
    if (!ticker.isActive) {
      _pulseElapsed = Duration.zero;
      ticker.start();
    }
  }

  void _onPulseTick(Duration elapsed) {
    final seconds = ((elapsed - _pulseElapsed).inMicroseconds / 1e6).clamp(
      0.0,
      0.1,
    );
    _pulseElapsed = elapsed;
    final moved = _pulse.advance(seconds);
    if (!_pulse.active) _pulseTicker?.stop();
    if (moved) _pulseTick.value++;
  }

  Future<void> _onPressed(bool pinned) {
    AppHaptics.selection();
    _kickPulse();
    return _toggle(pinned);
  }

  Future<void> _toggle(bool pinned) async {
    if (_saving) return;
    final feature = widget.feature;
    setState(() => _saving = true);
    try {
      await ref.read(appearanceProvider.notifier).change((settings) {
        if (pinned && settings.pinnedDockFeature != feature) return settings;
        return settings.copyWith(
          pinnedDockFeature: pinned ? PinnedDockFeature.none : feature,
        );
      });
    } catch (_) {
      if (mounted) showAppNotice(context, '未能保存固定项，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appearanceProvider).asData?.value;
    final pinned = settings?.pinnedDockFeature == widget.feature;
    final colors = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final enabled = !_saving && settings != null;
    final rotationKey = ValueKey('dock-pin-rotation-${widget.feature.name}');
    final pulseKey = ValueKey('dock-pin-pulse-${widget.feature.name}');

    Widget glyph(double angle) {
      final pulse = ValueListenableBuilder<int>(
        valueListenable: _pulseTick,
        child: const AppIcon(AppIcons.pin),
        builder: (context, _, child) => Transform.scale(
          key: pulseKey,
          scale: reduced ? 1 : _pulse.value,
          child: Transform.rotate(
            key: rotationKey,
            angle: angle,
            child: child,
          ),
        ),
      );
      return pulse;
    }

    return FluidSpringValue(
      target: pinned ? DockPinButton.pinnedAngle : DockPinButton.unpinnedAngle,
      spring: AppMotion.snappySpring,
      reducedMotion: reduced,
      builder: (context, angle, _) {
        final progress = reduced
            ? (pinned ? 1.0 : 0.0)
            : (1 -
                      angle /
                          (DockPinButton.unpinnedAngle -
                              DockPinButton.pinnedAngle))
                  .clamp(0.0, 1.0);
        final background = progress <= 0
            ? null
            : progress >= 1
            ? colors.primaryContainer
            : Color.lerp(
                colors.primaryContainer.withValues(alpha: 0),
                colors.primaryContainer,
                progress,
              );
        final foreground = progress <= 0
            ? colors.onSurfaceVariant
            : progress >= 1
            ? colors.onPrimaryContainer
            : Color.lerp(
                colors.onSurfaceVariant,
                colors.onPrimaryContainer,
                progress,
              )!;
        final icon = glyph(angle);
        return IconButton(
          key: ValueKey('dock-pin-${widget.feature.name}'),
          tooltip: pinned ? '从底栏移除' : '固定到底栏',
          isSelected: pinned,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(AppLayout.minTap),
            tapTargetSize: MaterialTapTargetSize.padded,
            backgroundColor: background,
            foregroundColor: foreground,
          ),
          onPressed: enabled ? () => _onPressed(pinned) : null,
          icon: icon,
          selectedIcon: glyph(angle),
        );
      },
    );
  }
}
