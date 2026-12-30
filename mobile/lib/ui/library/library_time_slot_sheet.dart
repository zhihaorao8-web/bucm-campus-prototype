import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/app_semantic_colors.dart';
import '../../application/appearance_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../common/visual_policy.dart';
import '../../design/app_tokens.dart';
import '../../domain/library_seats.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'library_seat_map.dart';
import 'library_seat_time.dart';
import 'library_sheet_primitives.dart';

Future<LibraryTimeSlotSelection?> showLibraryTimeSlotSheet(
  BuildContext context, {
  required DateTime date,
  required DateTime currentSchoolNow,
  required TimeOfDay? initialStart,
  required TimeOfDay? initialEnd,
  required List<LibraryHours> openHours,
  LibrarySeat? focusSeat,
  LibrarySeatRule? rule,
}) {
  return showQuietSheet<LibraryTimeSlotSelection>(
    context,
    builder: (_) => _LibraryTimeSlotSheet(
      date: date,
      currentSchoolNow: currentSchoolNow,
      initialStart: initialStart,
      initialEnd: initialEnd,
      openHours: openHours,
      focusSeat: focusSeat,
      rule: rule,
    ),
  );
}

class _LibraryTimeSlotSheet extends ConsumerStatefulWidget {
  const _LibraryTimeSlotSheet({
    required this.date,
    required this.currentSchoolNow,
    required this.initialStart,
    required this.initialEnd,
    required this.openHours,
    required this.focusSeat,
    required this.rule,
  });
  final DateTime date;
  final DateTime currentSchoolNow;
  final TimeOfDay? initialStart;
  final TimeOfDay? initialEnd;
  final List<LibraryHours> openHours;
  final LibrarySeat? focusSeat;
  final LibrarySeatRule? rule;
  @override
  ConsumerState<_LibraryTimeSlotSheet> createState() =>
      _LibraryTimeSlotSheetState();
}

class _LibraryTimeSlotSheetState extends ConsumerState<_LibraryTimeSlotSheet> {
  late final List<LibraryHours> normalizedHours;
  late final int windowStart;
  late final int windowEnd;
  late final LibrarySeatRule? effectiveRule;
  late final List<LibraryHours> booked;
  late final bool isToday;
  late final int nowMinutes;
  late int startMinutes;
  late int endMinutes;
  late final List<({String label, int start, int end})> quickPresets;
  @override
  void initState() {
    super.initState();
    final date = widget.date;
    final currentSchoolNow = widget.currentSchoolNow;
    final initialStart = widget.initialStart;
    final initialEnd = widget.initialEnd;
    final openHours = widget.openHours;
    final focusSeat = widget.focusSeat;
    final rule = widget.rule;
    normalizedHours = normalizeLibraryHours(
      focusSeat != null && focusSeat.hours.isNotEmpty
          ? focusSeat.hours
          : openHours,
    );
    windowStart = normalizedHours.first.$1;
    windowEnd = normalizedHours.last.$2;
    effectiveRule = focusSeat?.rule ?? rule;
    final minDuration = math.max(10, effectiveRule?.minMinutes ?? 30);

    booked = libraryBookedIntervalsOnDate(
      focusSeat,
      date,
      windowStart,
      windowEnd,
    );
    final freeGaps = focusSeat == null
        ? const <LibraryHours>[]
        : libraryFreeGapsOnDate(
            normalizedHours,
            booked,
            minDuration: minDuration,
          );

    isToday = dateOnly(date) == dateOnly(currentSchoolNow);
    nowMinutes = currentSchoolNow.hour * 60 + currentSchoolNow.minute;

    startMinutes = initialStart != null
        ? libraryTimeMinutes(initialStart)
        : windowStart;
    endMinutes = initialEnd != null
        ? libraryTimeMinutes(initialEnd)
        : windowEnd;

    // When opening from a partial seat and current window overlaps booked time,
    // default to the first practical available gap on that seat.
    if (focusSeat != null && freeGaps.isNotEmpty) {
      final overlapsCurrent = booked.any(
        (b) => startMinutes < b.$2 && endMinutes > b.$1,
      );
      if (overlapsCurrent) {
        final candidate = freeGaps.firstWhere(
          (g) => !isToday || g.$2 - math.max(g.$1, nowMinutes) >= minDuration,
          orElse: () => freeGaps.first,
        );
        startMinutes = isToday
            ? math.max(candidate.$1, ((nowMinutes + 9) ~/ 10) * 10)
            : candidate.$1;
        endMinutes = candidate.$2;
        if (startMinutes >= endMinutes) {
          startMinutes = candidate.$1;
        }
      }
    }

    quickPresets = <({String label, int start, int end})>[];
    if (focusSeat != null) {
      for (final gap in freeGaps) {
        final effectiveStart = isToday ? math.max(gap.$1, nowMinutes) : gap.$1;
        if (gap.$2 - effectiveStart >= minDuration) {
          quickPresets.add((
            label:
                '${formatClockMinutes(effectiveStart)}–${formatClockMinutes(gap.$2)}',
            start: effectiveStart,
            end: gap.$2,
          ));
        } else if (!isToday && gap.$2 - gap.$1 >= minDuration) {
          quickPresets.add((
            label:
                '${formatClockMinutes(gap.$1)}–${formatClockMinutes(gap.$2)}',
            start: gap.$1,
            end: gap.$2,
          ));
        }
      }
    } else {
      void addPreset(String label, int s, int e) {
        final clampedS = math.max(windowStart, s);
        final clampedE = math.min(windowEnd, e);
        if (clampedE - clampedS < minDuration) return;
        if (isToday && clampedS < nowMinutes) return;
        if (!normalizedHours.any((h) => h.$1 <= clampedS && h.$2 >= clampedE)) {
          return;
        }
        if (quickPresets.any((p) => p.start == clampedS && p.end == clampedE)) {
          return;
        }
        quickPresets.add((label: label, start: clampedS, end: clampedE));
      }

      if (isToday) {
        final roundedNow = math.max(windowStart, ((nowMinutes + 9) ~/ 10) * 10);
        addPreset('现在起 2 小时', roundedNow, roundedNow + 120);
        addPreset('现在起 4 小时', roundedNow, roundedNow + 240);
      }
      addPreset('上午 08:30–12:00', 510, 720);
      addPreset('下午 13:30–17:30', 810, 1050);
      addPreset('晚间 18:00–22:00', 1080, 1320);
      addPreset(
        '全天 ${formatClockMinutes(windowStart)}–${formatClockMinutes(windowEnd)}',
        windowStart,
        windowEnd,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final focusSeat = widget.focusSeat;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final successInk = appToneOf(context, AppTone.success, policy).accent;
    final availableTone = LibrarySeatPalette.toneOf(
      context,
      LibrarySeatStatus.available,
    );
    final partialTone = LibrarySeatPalette.toneOf(
      context,
      LibrarySeatStatus.partial,
    );
    final occupiedTone = LibrarySeatPalette.toneOf(
      context,
      LibrarySeatStatus.occupied,
    );
    final closedTone = LibrarySeatPalette.toneOf(
      context,
      LibrarySeatStatus.closed,
    );

    final overlapsSeat = booked.any(
      (b) => startMinutes < b.$2 && endMinutes > b.$1,
    );
    final outsideOpen =
        startMinutes < endMinutes &&
        !normalizedHours.any((h) => h.$1 <= startMinutes && h.$2 >= endMinutes);
    final pastToday = isToday && startMinutes < nowMinutes;
    final ruleError = effectiveRule?.durationViolation(
      startMinutes,
      endMinutes,
    );

    String? validationError;
    if (startMinutes >= endMinutes) {
      validationError = '结束时间须晚于开始时间。';
    } else if (pastToday) {
      validationError = '开始时间早于当前时间，请先调整。';
    } else if (outsideOpen) {
      validationError = '所选时段不在当日开放时间内。';
    } else if (overlapsSeat) {
      validationError = '所选时段与该座位已有预约重叠。';
    } else if (ruleError != null) {
      validationError = ruleError;
    }

    final startTod = libraryTimeOfDay(startMinutes.clamp(0, 1439));
    final endTod = libraryTimeOfDay(endMinutes.clamp(0, 1439));
    final durationText = startMinutes < endMinutes
        ? formatLibraryDuration(endMinutes - startMinutes)
        : '0 分钟';

    Future<void> pickClock(bool pickStart) async {
      final picked = await showTimePicker(
        context: context,
        initialTime: pickStart ? startTod : endTod,
        helpText: pickStart ? '选择开始时间' : '选择结束时间',
      );
      if (picked == null || !context.mounted) return;
      setState(() {
        if (pickStart) {
          startMinutes = libraryTimeMinutes(picked);
        } else {
          endMinutes = libraryTimeMinutes(picked);
        }
      });
    }

    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(AppSheetHandle.radius),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          focusSeat == null ? '选择预约时段' : '查看可约空档',
                          style: theme.textTheme.titleLarge,
                        ),
                        if (focusSeat != null) ...[
                          const SizedBox(height: AppSpace.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.control,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: partialTone.background,
                              borderRadius: BorderRadius.circular(
                                AppRadius.small,
                              ),
                              border: Border.all(
                                width: 0.7,
                                color: partialTone.border,
                              ),
                            ),
                            child: Text(
                              '${focusSeat.label} · 半空闲',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: partialTone.foreground,
                                fontWeight: FontWeight.w600,
                                fontFeatures: tabularTime,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭时段选择',
                    icon: const AppIcon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              CourseSurface(
                dense: true,
                radius: AppRadius.input,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.xs,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '开放 ${formatClockMinutes(windowStart)}–${formatClockMinutes(windowEnd)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: tabularTime,
                            ),
                          ),
                          Text(
                            durationText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.sm),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final totalSpan = math.max(
                            1,
                            windowEnd - windowStart,
                          );
                          final trackWidth = constraints.maxWidth;
                          double xFor(int minute) =>
                              ((minute - windowStart).clamp(0, totalSpan) /
                                  totalSpan) *
                              trackWidth;

                          final selStart = startMinutes.clamp(
                            windowStart,
                            windowEnd,
                          );
                          final selEnd = endMinutes.clamp(
                            windowStart,
                            windowEnd,
                          );
                          final selLeft = xFor(selStart);
                          final selRight = xFor(selEnd);

                          final closedSegments = <LibraryHours>[];
                          for (var i = 0; i < normalizedHours.length - 1; i++) {
                            closedSegments.add((
                              normalizedHours[i].$2,
                              normalizedHours[i + 1].$1,
                            ));
                          }

                          return ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            child: SizedBox(
                              key: const ValueKey('library-timeline-track'),
                              height: 22,
                              width: trackWidth,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: availableTone.background,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.xs,
                                        ),
                                        border: Border.all(
                                          width: 0.7,
                                          color: availableTone.border,
                                        ),
                                      ),
                                    ),
                                  ),
                                  for (final gap in closedSegments)
                                    Positioned(
                                      left: xFor(gap.$1),
                                      width: math.max(
                                        2,
                                        xFor(gap.$2) - xFor(gap.$1),
                                      ),
                                      top: 0,
                                      bottom: 0,
                                      child: ColoredBox(
                                        color: closedTone.background,
                                      ),
                                    ),
                                  for (final block in booked)
                                    Positioned(
                                      left: xFor(block.$1),
                                      width: math.max(
                                        3,
                                        xFor(block.$2) - xFor(block.$1),
                                      ),
                                      top: 0,
                                      bottom: 0,
                                      child: ColoredBox(
                                        color: occupiedTone.dot.withValues(
                                          alpha: .72,
                                        ),
                                      ),
                                    ),
                                  if (selRight > selLeft)
                                    Positioned(
                                      left: selLeft,
                                      width: math.max(4, selRight - selLeft),
                                      top: 0,
                                      bottom: 0,
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color:
                                              (validationError == null
                                                      ? colors.primary
                                                      : colors.error)
                                                  .withValues(alpha: .82),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final (alignment, tick) in [
                            (Alignment.centerLeft, windowStart),
                            (Alignment.center, (windowStart + windowEnd) ~/ 2),
                            (Alignment.centerRight, windowEnd),
                          ])
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: alignment,
                                  child: Text(
                                    formatClockMinutes(tick),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: AppType.caption,
                                      color: colors.onSurfaceVariant,
                                      fontFeatures: tabularTime,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (booked.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          '已约 ${booked.map((b) => '${formatClockMinutes(b.$1)}–${formatClockMinutes(b.$2)}').join('、')}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFeatures: tabularTime,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (quickPresets.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                Text(
                  focusSeat == null ? '快捷时段' : '可用空档',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    for (final preset in quickPresets)
                      ChoiceChip(
                        label: Text(
                          preset.label,
                          style: const TextStyle(fontFeatures: tabularTime),
                        ),
                        selected:
                            startMinutes == preset.start &&
                            endMinutes == preset.end,
                        onSelected: (_) => setState(() {
                          startMinutes = preset.start;
                          endMinutes = preset.end;
                        }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.md),
              Row(
                children: [
                  Expanded(
                    child: _ClockPickerTile(
                      label: '开始时间',
                      value: formatLibraryTime(startTod),
                      onTap: () => pickClock(true),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpace.sm),
                    child: Text('至'),
                  ),
                  Expanded(
                    child: _ClockPickerTile(
                      label: '结束时间',
                      value: formatLibraryTime(endTod),
                      onTap: () => pickClock(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                children: [
                  for (final hours in [1, 2, 4])
                    ActionChip(
                      label: Text('+$hours 小时'),
                      onPressed: () {
                        final nextEnd = math.min(
                          windowEnd,
                          startMinutes + hours * 60,
                        );
                        if (nextEnd > startMinutes) {
                          setState(() => endMinutes = nextEnd);
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (validationError == null) ...[
                    AppIcon(
                      AppIcons.check,
                      size: AppControl.icon,
                      color: successInk,
                    ),
                    const SizedBox(width: AppSpace.xs),
                  ],
                  Expanded(
                    child: Text(
                      validationError ?? '时段可用 · 共 $durationText',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: validationError == null
                            ? successInk
                            : colors.error,
                        fontWeight: FontWeight.w500,
                        fontFeatures: tabularTime,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              FilledButton(
                onPressed: validationError != null
                    ? null
                    : () => Navigator.of(context).pop((
                        start: startTod,
                        end: endTod,
                        selectSeat: focusSeat != null,
                      )),
                child: Text(
                  focusSeat == null ? '应用此时段' : '采用此时段并选中 ${focusSeat.label}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClockPickerTile extends StatelessWidget {
  const _ClockPickerTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontFeatures: tabularTime,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
