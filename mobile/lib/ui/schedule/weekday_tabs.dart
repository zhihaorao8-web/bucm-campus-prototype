import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/acrylic_surface.dart';
import '../common/app_header_layout.dart';
import '../common/app_theme.dart';

class WeekdayTabs extends StatefulWidget {
  const WeekdayTabs({
    super.key,
    required this.day,
    required this.onSelected,
    required this.monday,
    required this.courseDays,
  }) : assert(day >= 1 && day <= 7);

  final int day;
  final ValueChanged<int> onSelected;
  final DateTime monday;
  final Set<int> courseDays;

  @override
  State<WeekdayTabs> createState() => _WeekdayTabsState();
}

class _WeekdayTabsState extends State<WeekdayTabs> {
  final _scroll = ScrollController(keepScrollOffset: false);
  (int, double, double)? _lastLayout;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // Recenter on selection and resize only. A clock tick must not cancel a drag.
  void _revealSelected(double width, double viewport, Duration duration) {
    final layout = (widget.day, width, viewport);
    if (_lastLayout == layout) return;
    final animate = _lastLayout?.$1 != null && _lastLayout?.$1 != widget.day;
    _lastLayout = layout;
    if (width * weekdays.length <= viewport) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _lastLayout != layout) return;
      final target = ((widget.day - .5) * width - viewport / 2)
          .clamp(0.0, _scroll.position.maxScrollExtent)
          .toDouble();
      if (animate && duration != Duration.zero) {
        _scroll.animateTo(
          target,
          duration: duration,
          curve: AppMotion.segmentCurve,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.segment;
    final weekdayStyle = theme.textTheme.labelMedium!.copyWith(
      fontSize: AppType.smallLabel,
      height: 1.4,
    );
    final numberStyle = theme.textTheme.titleMedium!.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      fontFeatures: tabularTime,
      height: 1.4,
    );
    final weekdaySize = AppHeaderLayout.measureText(
      context,
      '周一',
      weekdayStyle,
    );
    final numberSize = AppHeaderLayout.measureText(context, '28', numberStyle);
    final minWidth = math.max(
      AppLayout.minTap,
      math.max(weekdaySize.width, numberSize.width) + AppSpace.sm,
    );
    final height = math.max(
      68.0,
      weekdaySize.height + numberSize.height + AppSpace.xl,
    );
    return AcrylicSurface(
      radius: AppRadius.card,
      blurKey: const ValueKey('weekday-acrylic-blur'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Give up the inner gutter before making the week scrollable.
            final gutter =
                ((constraints.maxWidth - minWidth * weekdays.length) / 2).clamp(
                  0.0,
                  7.0,
                );
            final viewport = constraints.maxWidth - gutter * 2;
            final width = math.max(minWidth, viewport / weekdays.length);
            _revealSelected(width, viewport, duration);
            return SingleChildScrollView(
              key: const ValueKey('weekday-tabs'),
              padding: EdgeInsets.symmetric(horizontal: gutter),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width * weekdays.length,
                height: height,
                child: Stack(
                  children: [
                    AnimatedPositionedDirectional(
                      start: (widget.day - 1) * width + 3,
                      width: width - 6,
                      top: 0,
                      bottom: 0,
                      duration: duration,
                      curve: AppMotion.segmentCurve,
                      child: DecoratedBox(
                        key: const ValueKey('weekday-selection'),
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(
                            AppRadius.section,
                          ),
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 1; i <= weekdays.length; i++)
                          Expanded(
                            child: _day(i, colors, weekdayStyle, numberStyle),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _day(
    int day,
    ColorScheme colors,
    TextStyle weekday,
    TextStyle number,
  ) {
    final selected = day == widget.day;
    final date = calendarAdd(widget.monday, day - 1);
    final label = '周${weekdays[day - 1]}';
    final hasCourse = widget.courseDays.contains(day);
    final muted = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Semantics(
      key: ValueKey('weekday-$day'),
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '$label，${shortDate(date)}，${hasCourse ? '有课' : '无课'}',
      child: MiuixPressable(
        onPressed: () => widget.onSelected(day),
        borderRadius: BorderRadius.circular(AppRadius.section),
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label, maxLines: 1, style: weekday.copyWith(color: muted)),
              const SizedBox(height: AppSpace.xs),
              Text(
                '${date.day}',
                maxLines: 1,
                style: number.copyWith(
                  color: selected ? colors.onPrimary : colors.onSurface,
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              SizedBox.square(
                dimension: AppSpace.xs,
                child: hasCourse
                    ? DecoratedBox(
                        key: ValueKey('weekday-dot-$day'),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: muted,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
