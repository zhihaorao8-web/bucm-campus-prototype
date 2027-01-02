import 'dart:math' as math;

import '../common/app_controls.dart';
import '../../design/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../common/app_header_layout.dart';
import '../common/app_icons.dart';
import '../common/app_motion_primitives.dart';
import '../common/app_theme.dart';
import '../common/visual_policy.dart';

class ScheduleModeSwitch extends ConsumerWidget {
  static const width = 112.0;
  const ScheduleModeSwitch({
    super.key,
    required this.daily,
    required this.onChanged,
  });
  final bool daily;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, settings);
    final glass = policy.liquidGlass;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final large =
        MediaQuery.textScalerOf(context).scale(AppType.control) >= AppSpace.xl;
    final radius = large ? AppRadius.small : AppRadius.section;
    final outer = BorderRadius.circular(radius + AppSpace.xs);
    return Container(
      width: width,
      height: AppLayout.minTap + (large ? AppSpace.sm : 0),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      decoration: BoxDecoration(
        color: policy.opaque
            ? colors.surfaceContainerHighest
            : colors.surface.withValues(alpha: dark ? .66 : .54),
        borderRadius: outer,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: outer,
        border: policy.highContrast
            ? Border.all(color: colors.outline, width: 1)
            : glass
            ? Border.all(
                color: Colors.white.withValues(alpha: dark ? .12 : .45),
                width: .6,
              )
            : null,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Inset the lens only, keeping the full 48dp label hit target.
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
            child: AppSegmentIndicator(
              selected: daily ? 1 : 0,
              count: 2,
              indicatorKey: const ValueKey('schedule-mode-indicator'),
              liquidGlass: true,
              radius: radius,
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  width: policy.highContrast ? 1 : .6,
                  color: policy.highContrast
                      ? colors.outline
                      : colors.outlineVariant.withValues(alpha: .7),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (value, label) in [(false, '周'), (true, '日')])
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: value == daily,
                    label: '$label视图',
                    child: MiuixPressable(
                      onPressed: () {
                        if (value != daily) AppHaptics.selection();
                        onChanged(value);
                      },
                      borderRadius: BorderRadius.circular(radius),
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: AppType.control,
                            color: value == daily
                                ? (glass ? colors.primary : colors.onSurface)
                                : colors.onSurfaceVariant,
                            fontWeight: value == daily
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class WeekNavigation extends StatefulWidget {
  const WeekNavigation({
    super.key,
    required this.week,
    required this.range,
    required this.isCurrent,
    required this.onCurrent,
    this.onPrevious,
    this.onNext,
    required this.modeSwitch,
  });
  final int week;
  final String range;
  final bool isCurrent;
  final VoidCallback? onPrevious, onNext;
  final VoidCallback onCurrent;
  final ScheduleModeSwitch modeSwitch;
  @override
  State<WeekNavigation> createState() => _WeekNavigationState();
}

class _WeekNavigationState extends State<WeekNavigation> {
  double drag = 0;
  int? _lastWeek;
  double _direction = 1;

  @override
  void initState() {
    super.initState();
    _lastWeek = widget.week;
  }

  @override
  void didUpdateWidget(covariant WeekNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = _lastWeek ?? oldWidget.week;
    if (widget.week != previous) {
      _direction = widget.week > previous ? 1 : -1;
      _lastWeek = widget.week;
    }
  }

  void _flip(VoidCallback? callback) {
    if (callback == null) return;
    AppHaptics.selection();
    callback();
  }

  VoidCallback? _haptic(VoidCallback? callback) =>
      callback == null ? null : () => _flip(callback);

  @override
  Widget build(BuildContext context) {
    final motion = !MediaQuery.disableAnimationsOf(context);
    final colors = Theme.of(context).colorScheme;
    final modeSwitch = widget.modeSwitch;
    final titleStyle = Theme.of(context).textTheme.titleMedium!.copyWith(
      fontFeatures: tabularTime,
      fontSize: 19,
      fontWeight: FontWeight.w700,
    );
    final rangeStyle = Theme.of(context).textTheme.bodySmall!.copyWith(
      fontSize: AppType.smallLabel,
      color: colors.onSurfaceVariant,
      fontFeatures: tabularTime,
    );
    // Use the same box for every week so even a scaled-down caption has
    // constant height. Digits use tabular figures and weeks run from 1 to 30.
    final captionWidth = math.max(
      AppHeaderLayout.measureText(context, '第 28 周', titleStyle).width,
      AppHeaderLayout.measureText(context, '12/28–01/03', rangeStyle).width,
    );
    Widget weekTransition(Widget child, Animation<double> animation) {
      final incoming = child.key == ValueKey(widget.week);
      final slide = Offset((incoming ? _direction : -_direction) * .18, 0);
      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: slide, end: Offset.zero).animate(animation),
          child: child,
        ),
      );
    }

    final caption = RepaintBoundary(
      child: FittedBox(
        fit: BoxFit.scaleDown,
      child: SizedBox(
        width: captionWidth,
        child: AnimatedSwitcher(
          duration: motion ? AppMotion.segment : Duration.zero,
          switchInCurve: AppMotion.fluidCurve,
          switchOutCurve: AppMotion.fluidCurve,
          transitionBuilder: weekTransition,
          child: SizedBox(
            key: ValueKey(widget.week),
            width: captionWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('第 ${widget.week} 周', maxLines: 1, style: titleStyle),
                Text(widget.range, style: rangeStyle, maxLines: 1),
              ],
            ),
          ),
        ),
      ),
      ),
    );
    final buttonStyle = Theme.of(context).textTheme.labelLarge!;
    final currentWidth = math.max(
      AppLayout.minTap,
      AppHeaderLayout.measureText(context, '本周', buttonStyle).width +
          2 * AppSpace.sm,
    );
    final current = TextButton(
      style: TextButton.styleFrom(
        textStyle: buttonStyle,
        foregroundColor: colors.onPrimaryContainer,
        backgroundColor: colors.primaryContainer,
        minimumSize: const Size.square(AppLayout.minTap),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      ),
      onPressed: () {
        AppHaptics.selection();
        widget.onCurrent();
      },
      child: const Text('本周'),
    );
    final currentVisibility = FluidSpringValue(
      target: widget.isCurrent ? 0 : 1,
      spring: AppMotion.fluidSpring,
      reducedMotion: !motion,
      builder: (context, value, child) {
        final t = value.clamp(0.0, 1.0);
        if (t <= 0.001 && widget.isCurrent) {
          return const SizedBox(
            key: ValueKey('week-current-hidden'),
            width: 0,
            height: AppLayout.minTap,
          );
        }
        return SizedBox(
          key: const ValueKey('week-current-visibility'),
          width: currentWidth * t,
          height: AppLayout.minTap,
          child: ClipRect(
            child: OverflowBox(
              minWidth: currentWidth,
              maxWidth: currentWidth,
              alignment: Alignment.center,
              child: IgnorePointer(
                ignoring: widget.isCurrent,
                child: ExcludeFocus(
                  excluding: widget.isCurrent,
                  child: ExcludeSemantics(
                    excluding: widget.isCurrent,
                    child: (t <= 0.001 || t >= 0.999)
                        ? Transform.scale(
                            scale: 0.86 + 0.14 * t,
                            child: child,
                          )
                        : Opacity(
                            opacity: t,
                            child: Transform.scale(
                              scale: 0.86 + 0.14 * t,
                              child: child,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      // Pass the button as the cached child so the spring only rebuilds the
      // lightweight layout/opacity shell instead of the full TextButton.
      child: current,
    );
    Widget navigation({required bool inline}) => GestureDetector(
      key: const ValueKey('week-navigation'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => drag = 0,
      onHorizontalDragUpdate: (details) => drag += details.delta.dx,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (drag.abs() > 40 || velocity.abs() > 450) {
          final direction = drag.abs() > 12 ? drag : velocity;
          _flip(direction < 0 ? widget.onNext : widget.onPrevious);
        }
      },
      child: Row(
        children: [
          IconButton(
            tooltip: '上一周',
            onPressed: _haptic(widget.onPrevious),
            icon: const AppIcon(AppIcons.chevronLeft),
          ),
          Expanded(child: caption),
          if (inline) currentVisibility,
          IconButton(
            tooltip: '下一周',
            onPressed: _haptic(widget.onNext),
            icon: const AppIcon(AppIcons.chevronRight),
          ),
        ],
      ),
    );
    // Avoid wrapping ScheduleModeSwitch's LiquidGlassSurface in a
    // RepaintBoundary; the pure foreground caption stays isolated above.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Reserve the return action even on the current week.
        const actionsWidth =
            2 * AppLayout.minTap + AppSpace.xs + ScheduleModeSwitch.width;
        if (constraints.maxWidth < actionsWidth + currentWidth + captionWidth) {
          return Column(
            children: [
              navigation(inline: false),
              Row(
                children: [
                  currentVisibility,
                  const Spacer(),
                  modeSwitch,
                ],
              ),
            ],
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppLayout.minTap + AppSpace.xs,
          ),
          child: Row(
            children: [
              Expanded(child: navigation(inline: true)),
              const SizedBox(width: AppSpace.xs),
              modeSwitch,
            ],
          ),
        );
      },
    );
  }
}
