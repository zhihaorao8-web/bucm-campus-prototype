import 'dart:math' as math;

import '../common/app_controls.dart';
import '../../design/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../common/app_header_layout.dart';
import '../common/app_icons.dart';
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
                      onPressed: () => onChanged(value),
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
    final label = AnimatedSwitcher(
      duration: motion ? AppMotion.segment : Duration.zero,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .2),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: Text(
        '第 ${widget.week} 周',
        key: ValueKey(widget.week),
        maxLines: 1,
        style: titleStyle,
      ),
    );
    // Use the same box for every week so even a scaled-down caption has
    // constant height. Digits use tabular figures and weeks run from 1 to 30.
    final captionWidth = math.max(
      AppHeaderLayout.measureText(context, '第 28 周', titleStyle).width,
      AppHeaderLayout.measureText(context, '12/28–01/03', rangeStyle).width,
    );
    final caption = FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: captionWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            label,
            Text(widget.range, style: rangeStyle, maxLines: 1),
          ],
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
      onPressed: widget.onCurrent,
      child: const Text('本周'),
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
          (direction < 0 ? widget.onNext : widget.onPrevious)?.call();
        }
      },
      child: Row(
        children: [
          IconButton(
            tooltip: '上一周',
            onPressed: widget.onPrevious,
            icon: const AppIcon(AppIcons.chevronLeft),
          ),
          Expanded(child: caption),
          if (inline && !widget.isCurrent)
            SizedBox(width: currentWidth, child: current),
          IconButton(
            tooltip: '下一周',
            onPressed: widget.onNext,
            icon: const AppIcon(AppIcons.chevronRight),
          ),
        ],
      ),
    );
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
                  if (!widget.isCurrent) current,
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
