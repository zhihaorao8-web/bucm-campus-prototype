import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../domain/library_seats.dart';
import '../../domain/schedule.dart';
import '../common/course_surface.dart';
import '../../design/app_semantic_colors.dart';
import '../common/app_inline_alert.dart';
import '../common/app_key_value_row.dart';
import '../common/app_sheet_header.dart';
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
    barrierLabel: '核对预约信息',
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .86,
    ),
    headerBuilder: (sheetContext) => AppSheetHeader(
      title: '核对预约信息',
      showDragHandle: true,
      closeLabel: '关闭预约核对',
      onClose: () => Navigator.pop(sheetContext, false),
    ),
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
    final cancelMinutes = seat.rule?.cancelMinutes;
    final checkIn = cancelMinutes != null && cancelMinutes > 0
        ? '生效后 ${formatLibraryDuration(cancelMinutes)}内须签到，逾期记违约 1 次'
        : '须按校方规定签到，逾期按校方规则记违约';
    final media = MediaQuery.of(context);
    final scrollActions =
        media.size.height - media.padding.vertical - media.viewInsets.bottom <
            560 ||
        media.textScaler.scale(AppType.body) > AppType.body * 1.3;
    final actions = LibraryResponsiveSheetActions(
      secondaryLabel: '取消',
      onSecondary: () => Navigator.pop(context, false),
      primaryLabel: '提交预约',
      onPrimary: blockingReason != null
          ? null
          : () {
              if (confirmed) return;
              confirmed = true;
              Navigator.pop(context, true);
            },
    );
    return Padding(
      key: const ValueKey('library-confirm-reservation-sheet'),
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppKeyValueGroup(
                    rows: [
                      AppKeyValueRow(
                        label: '座位',
                        value: areaLabel.isEmpty
                            ? seat.label
                            : '$areaLabel · ${seat.label}',
                        tabular: true,
                      ),
                      AppKeyValueRow(
                        label: '日期',
                        value: isoDate(date),
                        tabular: true,
                      ),
                      AppKeyValueRow(
                        label: '起止时间',
                        value:
                            '${formatClockMinutes(startMin)}–${formatClockMinutes(endMin)}',
                        tabular: true,
                      ),
                      AppKeyValueRow(
                        label: '总时长',
                        value: durationText,
                        tabular: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.md),
                  AppInlineAlert(
                    tone: AppTone.warning,
                    title: '签到与违约',
                    message: checkIn,
                  ),
                  if (blockingReason != null) ...[
                    const SizedBox(height: AppSpace.md),
                    AppInlineAlert(
                      tone: AppTone.danger,
                      message: blockingReason,
                    ),
                  ],
                  if (ruleLines.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.lg),
                    Text('适用规则', style: theme.textTheme.titleSmall),
                    for (final line in ruleLines) ...[
                      const SizedBox(height: AppSpace.xs),
                      Text(line, style: theme.textTheme.bodyMedium),
                    ],
                  ],
                  if (scrollActions) ...[
                    const SizedBox(height: AppSpace.md),
                    actions,
                  ],
                ],
              ),
            ),
          ),
          if (!scrollActions) ...[const SizedBox(height: AppSpace.md), actions],
        ],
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
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .86,
    ),
    headerBuilder: (sheetContext) => AppSheetHeader(
      title: '确认取消预约',
      closeLabel: '关闭取消确认',
      onClose: () => Navigator.pop(sheetContext, false),
    ),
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
    final actions = LibraryResponsiveSheetActions(
      secondaryLabel: '保留预约',
      onSecondary: () => Navigator.of(context).pop(false),
      primaryLabel: '确认取消',
      destructive: true,
      onPrimary: () {
        if (confirmed) return;
        confirmed = true;
        Navigator.of(context).pop(true);
      },
    );
    return Padding(
      key: const ValueKey('library-confirm-cancel-sheet'),
      padding: const EdgeInsets.all(AppSpace.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scrollActions = constraints.maxHeight < 320;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppKeyValueGroup(
                        rows: [
                          AppKeyValueRow(
                            label: '座位',
                            value: place,
                            tabular: true,
                          ),
                          AppKeyValueRow(
                            label: '起始时间',
                            value: booking.begin,
                            tabular: true,
                          ),
                          AppKeyValueRow(
                            label: '结束时间',
                            value: booking.end,
                            tabular: true,
                          ),
                          AppKeyValueRow(
                            label: '预约编号',
                            value: booking.id.toString(),
                            tabular: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.md),
                      const AppInlineAlert(
                        tone: AppTone.warning,
                        compact: true,
                        message: '校方确认取消后释放座位',
                      ),
                      if (scrollActions) ...[
                        const SizedBox(height: AppSpace.md),
                        actions,
                      ],
                    ],
                  ),
                ),
              ),
              if (!scrollActions) ...[
                const SizedBox(height: AppSpace.md),
                actions,
              ],
            ],
          );
        },
      ),
    );
  }
}

Future<bool?> showLibraryCancelBookingSheet(
  BuildContext context, {
  required LibraryBooking booking,
}) => showLibraryConfirmCancelSheet(context, booking: booking);
