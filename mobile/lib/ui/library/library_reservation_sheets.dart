import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_seats.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'library_seat_map.dart';
import 'library_sheet_primitives.dart';

Future<bool?> showLibraryConfirmReservationSheet(
  BuildContext context, {
  required LibrarySeat seat,
  required String areaLabel,
  required DateTime date,
  required TimeOfDay start,
  required TimeOfDay end,
  required List<String> ruleLines,
  required String? blockingReason,
}) {
  return showQuietSheet<bool>(
    context,
    barrierLabel: '确认预约座位',
    builder: (_) => _LibraryConfirmReservationSheet(
      seat: seat,
      areaLabel: areaLabel,
      date: date,
      start: start,
      end: end,
      ruleLines: ruleLines,
      blockingReason: blockingReason,
    ),
  );
}

class _LibraryConfirmReservationSheet extends StatefulWidget {
  const _LibraryConfirmReservationSheet({
    required this.seat,
    required this.areaLabel,
    required this.date,
    required this.start,
    required this.end,
    required this.ruleLines,
    required this.blockingReason,
  });
  final LibrarySeat seat;
  final String areaLabel;
  final DateTime date;
  final TimeOfDay start;
  final TimeOfDay end;
  final List<String> ruleLines;
  final String? blockingReason;
  @override
  State<_LibraryConfirmReservationSheet> createState() =>
      _LibraryConfirmReservationSheetState();
}

class _LibraryConfirmReservationSheetState
    extends State<_LibraryConfirmReservationSheet> {
  bool confirmed = false;
  @override
  Widget build(BuildContext context) {
    final seat = widget.seat;
    final areaLabel = widget.areaLabel;
    final date = widget.date;
    final start = widget.start;
    final end = widget.end;
    final ruleLines = widget.ruleLines;
    final blockingReason = widget.blockingReason;
    final startMin = start.hour * 60 + start.minute;
    final endMin = end.hour * 60 + end.minute;
    final durationText = formatLibraryDuration(endMin - startMin);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final partialTone = LibrarySeatPalette.toneOf(
      context,
      LibrarySeatStatus.partial,
    );
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return SafeArea(
      key: const ValueKey('library-confirm-reservation-sheet'),
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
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
              LibrarySheetHeader(
                title: '确认预约座位',
                closeTooltip: '关闭预约确认',
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: AppSpace.sm),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CourseSurface(
                        dense: true,
                        radius: AppRadius.inset,
                        color: highContrast
                            ? colors.surface
                            : colors.primaryContainer.withValues(
                                alpha: dark ? 0.45 : 0.72,
                              ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LayoutBuilder(
                                builder: (context, heroConstraints) {
                                  final compactHero =
                                      MediaQuery.textScalerOf(
                                            context,
                                          ).scale(14) >
                                          20 ||
                                      heroConstraints.maxWidth < 280;
                                  final durationPill = endMin > startMin
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpace.sm,
                                            vertical: AppSpace.xs,
                                          ),
                                          decoration: BoxDecoration(
                                            color: highContrast
                                                ? colors.surface
                                                : colors.surface.withValues(
                                                    alpha: dark ? 0.65 : 0.85,
                                                  ),
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.small,
                                            ),
                                            border: Border.all(
                                              color: highContrast
                                                  ? colors.outline
                                                  : colors.primary.withValues(
                                                      alpha: 0.28,
                                                    ),
                                            ),
                                          ),
                                          child: Text(
                                            durationText,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: colors.primary,
                                                  fontWeight: FontWeight.w600,
                                                  fontFeatures: tabularTime,
                                                ),
                                          ),
                                        )
                                      : null;
                                  final titleRow = Row(
                                    children: [
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: highContrast
                                              ? colors.surface
                                              : colors.primary.withValues(
                                                  alpha: dark ? 0.25 : 0.14,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.small,
                                          ),
                                          border: highContrast
                                              ? Border.all(
                                                  color: colors.outline,
                                                )
                                              : null,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(
                                            AppSpace.sm,
                                          ),
                                          child: AppIcon(
                                            AppIcons.book,
                                            size: AppControl.icon,
                                            color: colors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpace.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              seat.label,
                                              style: theme.textTheme.titleLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    fontFeatures: tabularTime,
                                                  ),
                                            ),
                                            if (areaLabel.isNotEmpty)
                                              Text(
                                                areaLabel,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (!compactHero &&
                                          durationPill != null) ...[
                                        const SizedBox(width: AppSpace.sm),
                                        durationPill,
                                      ],
                                    ],
                                  );
                                  if (!compactHero || durationPill == null) {
                                    return titleRow;
                                  }
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      titleRow,
                                      const SizedBox(height: AppSpace.xs),
                                      durationPill,
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: AppSpace.sm),
                              Text(
                                '日期：${isoDate(date)}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontFeatures: tabularTime,
                                ),
                              ),
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                '时段：${formatClockMinutes(startMin)}–${formatClockMinutes(endMin)}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontFeatures: tabularTime,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                      CourseSurface(
                        dense: true,
                        radius: AppRadius.inset,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('适用规则', style: theme.textTheme.titleSmall),
                              const SizedBox(height: AppSpace.sm),
                              for (final line in ruleLines)
                                if (line.startsWith('签到提示：'))
                                  Container(
                                    margin: const EdgeInsets.only(
                                      bottom: AppSpace.xs,
                                    ),
                                    padding: const EdgeInsets.all(AppSpace.sm),
                                    decoration: BoxDecoration(
                                      color: partialTone.background,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.small,
                                      ),
                                      border: Border.all(
                                        color: partialTone.border,
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 1,
                                          ),
                                          child: AppIcon(
                                            AppIcons.info,
                                            size: 16,
                                            color: partialTone.foreground,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpace.xs),
                                        Expanded(
                                          child: Text(
                                            line,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: partialTone.foreground,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: AppSpace.xs,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                          ),
                                          child: AppIcon(
                                            line.startsWith('当日开放：') ||
                                                    line.startsWith('允许时长：')
                                                ? AppIcons.clock
                                                : AppIcons.info,
                                            size: 15,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpace.xs),
                                        Expanded(
                                          child: Text(
                                            line,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      if (blockingReason != null) ...[
                        const SizedBox(height: AppSpace.sm),
                        Container(
                          padding: const EdgeInsets.all(AppSpace.sm),
                          decoration: BoxDecoration(
                            color: highContrast
                                ? colors.surface
                                : colors.errorContainer.withValues(
                                    alpha: dark ? 0.45 : 0.70,
                                  ),
                            borderRadius: BorderRadius.circular(
                              AppRadius.small,
                            ),
                            border: Border.all(
                              color: highContrast
                                  ? colors.outline
                                  : colors.error.withValues(alpha: 0.40),
                            ),
                          ),
                          child: Text(
                            blockingReason,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpace.sm),
                      Text(
                        '确认后将向学校平台发送一次预约申请，并在“我的预约”中回查结果。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              LibraryResponsiveSheetActions(
                secondaryLabel: '取消',
                onSecondary: () => Navigator.of(context).pop(false),
                primaryLabel: '确认提交预约',
                onPrimary: blockingReason != null
                    ? null
                    : () {
                        if (confirmed) return;
                        confirmed = true;
                        Navigator.of(context).pop(true);
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> showLibraryConfirmCancelSheet(
  BuildContext context, {
  required LibraryBooking booking,
}) {
  return showQuietSheet<bool>(
    context,
    barrierLabel: '确认取消预约',
    builder: (_) => _LibraryCancelBookingSheet(booking: booking),
  );
}

class _LibraryCancelBookingSheet extends StatefulWidget {
  const _LibraryCancelBookingSheet({required this.booking});
  final LibraryBooking booking;
  @override
  State<_LibraryCancelBookingSheet> createState() =>
      _LibraryCancelBookingSheetState();
}

class _LibraryCancelBookingSheetState
    extends State<_LibraryCancelBookingSheet> {
  bool confirmed = false;
  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final place = booking.room.isEmpty
        ? booking.seat
        : '${booking.room} · ${booking.seat}';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return SafeArea(
      key: const ValueKey('library-confirm-cancel-sheet'),
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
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
              LibrarySheetHeader(
                title: '确认取消预约',
                closeTooltip: '关闭取消确认',
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: AppSpace.sm),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CourseSurface(
                        dense: true,
                        radius: AppRadius.inset,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(place, style: theme.textTheme.titleMedium),
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                '${booking.begin} 至 ${booking.end}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontFeatures: tabularTime,
                                ),
                              ),
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                '预约编号 ${booking.id}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontFeatures: tabularTime,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                      Container(
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: BoxDecoration(
                          color: highContrast
                              ? colors.surface
                              : colors.errorContainer.withValues(
                                  alpha: dark ? 0.40 : 0.60,
                                ),
                          borderRadius: BorderRadius.circular(AppRadius.inset),
                          border: Border.all(
                            color: highContrast
                                ? colors.outline
                                : colors.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: AppIcon(
                                AppIcons.info,
                                size: AppControl.icon,
                                color: colors.error,
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Text(
                                '学校接受取消后，这笔预约将释放。取消资格由学校平台确认。',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              LibraryResponsiveSheetActions(
                secondaryLabel: '保留预约',
                onSecondary: () => Navigator.of(context).pop(false),
                primaryLabel: '确认取消',
                destructive: true,
                onPrimary: () {
                  if (confirmed) return;
                  confirmed = true;
                  Navigator.of(context).pop(true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool?> showLibraryCancelBookingSheet(
  BuildContext context, {
  required LibraryBooking booking,
}) => showLibraryConfirmCancelSheet(context, booking: booking);
