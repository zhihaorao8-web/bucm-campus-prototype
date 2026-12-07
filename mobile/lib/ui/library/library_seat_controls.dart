import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_seat_projection.dart';
import '../../domain/library_seats.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'library_floor_overview.dart';
import 'library_seat_palette.dart';
import 'library_seat_time.dart';

class LibrarySeatControls extends StatelessWidget {
  const LibrarySeatControls({
    super.key,
    required this.projection,
    required this.floorGroup,
    required this.seats,
    required this.hasFloorMap,
    required this.usingMap,
    required this.availableAreas,
    required this.start,
    required this.end,
    required this.today,
    required this.date,
    required this.activeZoneSlot,
    required this.busy,
    required this.area,
    required this.statusFilter,
    required this.selectSeatDate,
    required this.onMapChanged,
    required this.backToFloorMap,
    required this.chooseArea,
    required this.chooseDate,
    required this.chooseTimeSlot,
    required this.toggleStatusFilter,
  });
  final LibrarySeatListProjection projection;
  final LibraryFloorGroup? floorGroup;
  final List<LibrarySeat>? seats;
  final bool hasFloorMap;
  final bool usingMap;
  final List<LibraryArea>? availableAreas;
  final TimeOfDay? start;
  final TimeOfDay? end;
  final DateTime today;
  final DateTime date;
  final LibraryZoneSlot? activeZoneSlot;
  final bool busy;
  final LibraryArea? area;
  final LibrarySeatStatus? statusFilter;
  final Future<void> Function(DateTime) selectSeatDate;
  final ValueChanged<bool> onMapChanged;
  final VoidCallback backToFloorMap;
  final ValueChanged<List<LibraryArea>> chooseArea;
  final VoidCallback chooseDate;
  final VoidCallback chooseTimeSlot;
  final ValueChanged<LibrarySeatStatus> toggleStatusFilter;
  @override
  Widget build(BuildContext context) {
    final start = this.start, end = this.end;
    final floorGroup = this.floorGroup;
    final seats = this.seats;
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final List<LibraryArea> areas = availableAreas ?? const [];

    final invalidTimes =
        start != null &&
        end != null &&
        libraryTimeMinutes(start) >= libraryTimeMinutes(end);

    final tomorrow = calendarAdd(today, 1);
    final timeLabel = start != null && end != null
        ? '${formatLibraryTime(start)}–${formatLibraryTime(end)}'
        : '选择时段';
    final locatorSlots = floorGroup == null
        ? {?activeZoneSlot}
        : resolveFloorZones(floorGroup).mapped.keys.toSet();
    final surfaceColor = colors.surfaceContainerLow.withValues(
      alpha: highContrast ? 1.0 : .82,
    );
    final borderColor = highContrast ? colors.outline : colors.outlineVariant;
    final borderWidth = highContrast ? 1.0 : 0.7;

    Widget surfaceControlButton({
      required Key key,
      required String label,
      required AppIconData trailingIcon,
      required VoidCallback? onTap,
      AppIconData? leadingIcon,
      String? trailingLabel,
      double minHeight = 38,
      TextStyle? textStyle,
    }) {
      return Material(
        color: surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(width: borderWidth, color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppRadius.small),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: 7,
              ),
              child: Row(
                children: [
                  if (leadingIcon != null) ...[
                    AppIcon(leadingIcon, size: 16, color: colors.primary),
                    const SizedBox(width: AppSpace.xs),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          textStyle ??
                          theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabularTime,
                          ),
                    ),
                  ),
                  if (trailingLabel != null) ...[
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      trailingLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(width: AppSpace.xs),
                  AppIcon(
                    trailingIcon,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget daySegment({
      required String label,
      required bool selected,
      required VoidCallback? onTap,
    }) {
      return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.small - 2),
          onTap: onTap,
          child: AnimatedContainer(
            duration: reduced ? Duration.zero : AppMotion.segment,
            curve: AppMotion.segmentCurve,
            constraints: const BoxConstraints(minHeight: 34, minWidth: 52),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            decoration: BoxDecoration(
              color: selected
                  ? (highContrast
                        ? colors.primary
                        : colors.primaryContainer.withValues(alpha: 0.92))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.small - 2),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: selected
                    ? (highContrast ? colors.onPrimary : colors.primary)
                    : colors.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    Widget buildDayQuickSwitch({required bool expanded}) {
      final todayCell = daySegment(
        label: '今天',
        selected: date == today,
        onTap: busy ? null : () => unawaited(selectSeatDate(today)),
      );
      final tomorrowCell = daySegment(
        label: '明天',
        selected: date == tomorrow,
        onTap: busy ? null : () => unawaited(selectSeatDate(tomorrow)),
      );
      return Material(
        color: surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(width: borderWidth, color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Row(
            mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: expanded
                ? [
                    Expanded(child: todayCell),
                    const SizedBox(width: 2),
                    Expanded(child: tomorrowCell),
                  ]
                : [todayCell, const SizedBox(width: 2), tomorrowCell],
          ),
        ),
      );
    }

    Widget viewModeToggle() => CourseSurface(
      dense: true,
      radius: AppRadius.small,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: const ValueKey('library-view-map'),
            tooltip: hasFloorMap ? '平面选座图' : '当前区域暂无平面坐标',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: usingMap
                  ? colors.primaryContainer
                  : Colors.transparent,
              foregroundColor: usingMap
                  ? colors.primary
                  : colors.onSurfaceVariant,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.small - 2),
              ),
            ),
            onPressed: !busy && hasFloorMap ? () => onMapChanged(true) : null,
            icon: const AppIcon(AppIcons.map, size: AppControl.icon),
          ),
          IconButton(
            key: const ValueKey('library-view-grid'),
            tooltip: '紧凑网格',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: !usingMap
                  ? colors.primaryContainer
                  : Colors.transparent,
              foregroundColor: !usingMap
                  ? colors.primary
                  : colors.onSurfaceVariant,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.small - 2),
              ),
            ),
            onPressed: !busy ? () => onMapChanged(false) : null,
            icon: const AppIcon(AppIcons.grid, size: AppControl.icon),
          ),
        ],
      ),
    );

    Widget groupDivider() => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Divider(
        height: 1,
        thickness: 0.6,
        color: colors.outlineVariant.withValues(
          alpha: highContrast ? 0.85 : 0.42,
        ),
      ),
    );

    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Section 1: 空间定位与视图
            if (floorGroup != null) ...[
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  children: [
                    LibrarySpatialLocatorPill(
                      floorKind: floorGroup.kind,
                      activeSlots: locatorSlots,
                      activeSlot: activeZoneSlot,
                      busy: busy,
                      onBackToFloorMap: backToFloorMap,
                    ),
                    viewModeToggle(),
                  ],
                ),
              ),
              if (areas.isNotEmpty) const SizedBox(height: AppSpace.sm),
            ],
            if (areas.isNotEmpty) ...[
              if (floorGroup != null)
                surfaceControlButton(
                  key: const ValueKey('library-area-picker'),
                  label: area?.label ?? areas.first.label,
                  trailingIcon: AppIcons.chevronDown,
                  minHeight: 42,
                  textStyle: theme.textTheme.titleSmall,
                  onTap: busy ? null : () => chooseArea(areas),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: surfaceControlButton(
                        key: const ValueKey('library-area-picker'),
                        label: area?.label ?? areas.first.label,
                        trailingIcon: AppIcons.chevronDown,
                        minHeight: 42,
                        textStyle: theme.textTheme.titleSmall,
                        onTap: busy ? null : () => chooseArea(areas),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    viewModeToggle(),
                  ],
                ),
            ] else if (availableAreas?.isEmpty == true) ...[
              Text(
                '暂无座位区域',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            groupDivider(),
            // Section 2: 预约日期与时段（统一材质与高度）
            LayoutBuilder(
              builder: (context, constraints) {
                final stackDateRow =
                    constraints.maxWidth < 285 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19.5;
                final datePicker = surfaceControlButton(
                  key: const ValueKey('library-date-picker'),
                  leadingIcon: AppIcons.calendar,
                  label: isoDate(date),
                  trailingIcon: AppIcons.chevronDown,
                  onTap: busy ? null : chooseDate,
                );
                if (stackDateRow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      IntrinsicHeight(
                        child: buildDayQuickSwitch(expanded: true),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      datePicker,
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildDayQuickSwitch(expanded: false),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(child: datePicker),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpace.xs),
            surfaceControlButton(
              key: const ValueKey('library-time-picker'),
              leadingIcon: AppIcons.clock,
              label: timeLabel,
              trailingLabel: '调整',
              trailingIcon: AppIcons.chevronRight,
              onTap: busy ? null : () => chooseTimeSlot(),
            ),
            if (invalidTimes) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                '结束时间须晚于开始时间。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.error,
                ),
              ),
            ] else if (seats != null &&
                seats.isNotEmpty &&
                (start == null || end == null)) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                '所选日期暂无开放时段。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            if (seats?.isEmpty == true) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                '该日期暂无座位',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            if (seats != null && seats.isNotEmpty) ...[
              groupDivider(),
              // Section 3: 席位统计与筛选
              _statusLegend(
                context,
                total: seats.length,
                availableCount: projection.available,
                partialCount: projection.partial,
                occupiedCount: projection.occupied,
                unavailableCount: projection.inactive,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusLegend(
    BuildContext context, {
    required int total,
    required int availableCount,
    required int partialCount,
    required int occupiedCount,
    required int unavailableCount,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final onlyAvailable = statusFilter == LibrarySeatStatus.available;

    Widget pill({
      required LibrarySeatStatus status,
      required String text,
      VoidCallback? onTap,
      bool active = false,
    }) {
      final tone = LibrarySeatPalette.toneOf(context, status);
      return Semantics(
        button: onTap != null,
        selected: active,
        child: Material(
          color: active ? colors.primaryContainer : tone.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.small),
            side: BorderSide(
              width: active ? 1.2 : 0.7,
              color: active ? colors.primary : tone.border,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.small),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: 5,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tone.dot,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: active ? colors.primary : tone.foreground,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      fontFeatures: tabularTime,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final onlyAvailableToggle = Semantics(
      button: true,
      toggled: onlyAvailable,
      child: Material(
        color: onlyAvailable
            ? (highContrast ? colors.primary : colors.primaryContainer)
            : colors.surfaceContainerLow.withValues(
                alpha: highContrast ? 1.0 : .82,
              ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(
            width: onlyAvailable ? 1.2 : (highContrast ? 1.0 : 0.7),
            color: onlyAvailable
                ? colors.primary
                : (highContrast ? colors.outline : colors.outlineVariant),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('library-only-available-toggle'),
          borderRadius: BorderRadius.circular(AppRadius.small),
          onTap: busy
              ? null
              : () => toggleStatusFilter(LibrarySeatStatus.available),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm,
              vertical: 5,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onlyAvailable) ...[
                  AppIcon(
                    AppIcons.check,
                    size: 13,
                    color: highContrast ? colors.onPrimary : colors.primary,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '仅看空闲',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: onlyAvailable
                        ? (highContrast ? colors.onPrimary : colors.primary)
                        : colors.onSurfaceVariant,
                    fontWeight: onlyAvailable
                        ? FontWeight.w700
                        : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.sm,
        runSpacing: AppSpace.xs,
        children: [
          Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: AppSpace.xs),
                child: Text(
                  '共 $total 席',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: tabularTime,
                  ),
                ),
              ),
              pill(
                status: LibrarySeatStatus.available,
                text: '空闲 $availableCount',
                active: statusFilter == LibrarySeatStatus.available,
                onTap: () => toggleStatusFilter(LibrarySeatStatus.available),
              ),
              pill(
                status: LibrarySeatStatus.partial,
                text: '半空闲 $partialCount',
                active: statusFilter == LibrarySeatStatus.partial,
                onTap: () => toggleStatusFilter(LibrarySeatStatus.partial),
              ),
              if (occupiedCount > 0)
                pill(
                  status: LibrarySeatStatus.occupied,
                  text: '使用中 $occupiedCount',
                ),
              if (unavailableCount > 0)
                pill(
                  status: LibrarySeatStatus.closed,
                  text: '不可用 $unavailableCount',
                ),
            ],
          ),
          onlyAvailableToggle,
        ],
      ),
    );
  }
}

class LibrarySeatGridControls extends StatelessWidget {
  const LibrarySeatGridControls({
    super.key,
    required this.searchController,
    required this.query,
    required this.totalFilteredCount,
    required this.segmentIndex,
    required this.segmentCount,
    required this.segmentLabels,
    required this.onQueryChanged,
    required this.onSegmentSelected,
  });

  final TextEditingController searchController;
  final String query;
  final int totalFilteredCount;
  final int segmentIndex;
  final int segmentCount;
  final List<String> segmentLabels;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<int> onSegmentSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CourseSurface(
          dense: true,
          radius: AppRadius.input,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.minTap),
            child: TextField(
              key: const ValueKey('library-seat-search'),
              controller: searchController,
              onChanged: onQueryChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '搜索座位号，如 2N018',
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: AppSpace.md,
                ),
                prefixIcon: const Padding(
                  padding: EdgeInsets.all(12),
                  child: AppIcon(AppIcons.search, size: AppControl.icon),
                ),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空搜索',
                        icon: const AppIcon(
                          AppIcons.close,
                          size: AppControl.icon,
                        ),
                        onPressed: () {
                          searchController.clear();
                          onQueryChanged('');
                        },
                      ),
              ),
            ),
          ),
        ),
        if (query.isEmpty && segmentCount > 1) ...[
          const SizedBox(height: AppSpace.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpace.xs),
                  child: ChoiceChip(
                    label: Text('全部 ($totalFilteredCount)'),
                    selected: segmentIndex < 0,
                    onSelected: (_) => onSegmentSelected(-1),
                  ),
                ),
                for (var i = 0; i < segmentLabels.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpace.xs),
                    child: ChoiceChip(
                      label: Text(segmentLabels[i]),
                      selected: segmentIndex == i,
                      onSelected: (_) => onSegmentSelected(i),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
