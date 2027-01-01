import 'package:flutter/material.dart';
import '../../design/app_palette.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';

class ScheduleSyncCard extends StatelessWidget {
  const ScheduleSyncCard({
    super.key,
    this.semester,
    this.updated,
    required this.demo,
    this.onImport,
    this.onImportClassroom,
    this.recordingsHint,
  });

  final String? semester;
  final DateTime? updated;
  final bool demo;
  final VoidCallback? onImport;
  final VoidCallback? onImportClassroom;
  final String? recordingsHint;

  static const _buttonPadding = EdgeInsets.symmetric(
    horizontal: 6,
    vertical: AppSpace.sm,
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final secondary = highContrast ? colors.onSurface : colors.onSurfaceVariant;
    final defaultLight =
        !highContrast &&
        colors.primaryContainer == AppPalette.primaryContainerLight;
    final syncInk = defaultLight
        ? AppPalette.moreSyncInk
        : highContrast ||
              colors.primaryContainer == AppPalette.primaryContainerDark
        ? AppColors.courseInk(context, 0)
        : colors.onPrimaryContainer;
    final status = demo
        ? '合成示例'
        : semester == null
        ? null
        : updated == null
        ? '更新时间未知'
        : '更新于 ${schoolTimestamp(updated!)}';
    final scheduleLabel = demo
        ? '退出示例后导入本人课表'
        : semester == null
        ? '从学校导入课表'
        : '刷新课表';
    final scheduleButton = FilledButton.tonalIcon(
      key: const ValueKey('settings-import-schedule'),
      style: _buttonStyle(
        context,
        defaultLight ? AppPalette.moreSync : colors.primaryContainer,
        syncInk,
      ),
      onPressed: demo ? null : onImport,
      icon: const AppIcon(AppIcons.sync, size: 20),
      label: Text(scheduleLabel),
    );
    final recordingsButton = FilledButton.tonalIcon(
      key: const ValueKey('settings-import-recordings'),
      style: _buttonStyle(
        context,
        colors.surfaceContainerHighest,
        colors.onSurface,
      ),
      onPressed: demo ? null : onImportClassroom,
      icon: const AppIcon(AppIcons.mediaLibrary, size: 20),
      label: const Text('导入录播', semanticsLabel: '导入本学期录播'),
    );
    return QuietCard(
      key: const ValueKey('schedule-sync-card'),
      insideMargin: const EdgeInsets.fromLTRB(18, 14, 18, AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              children: [
                const Text(
                  '教务课表',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                Text(
                  semester == null ? '尚未导入课表' : '$semester 学期',
                  style: TextStyle(
                    fontSize: AppType.label,
                    fontWeight: FontWeight.w500,
                    color: secondary,
                    height: 1.3,
                    fontFeatures: tabularTime,
                  ),
                ),
              ],
            ),
          ),
          if (status != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              status,
              style: TextStyle(
                color: secondary,
                fontSize: AppType.secondary,
                height: 22 / AppType.secondary,
                fontFeatures: tabularTime,
              ),
            ),
          ],
          const Divider(height: AppSpace.xl, thickness: .6),
          LayoutBuilder(
            builder: (context, bounds) {
              final fontSize = MediaQuery.textScalerOf(
                context,
              ).scale(AppType.control);
              final buttonWidth = (bounds.maxWidth - AppSpace.md) / 2;
              final requiredWidth =
                  20 +
                  AppSpace.sm +
                  _buttonPadding.horizontal +
                  scheduleLabel.length * fontSize;
              if (demo || buttonWidth < requiredWidth) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.sm,
                  children: [scheduleButton, recordingsButton],
                );
              }
              return Row(
                spacing: AppSpace.md,
                children: [
                  Expanded(child: scheduleButton),
                  Expanded(child: recordingsButton),
                ],
              );
            },
          ),
          if (recordingsHint != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              recordingsHint!,
              textAlign: TextAlign.end,
              style: TextStyle(color: secondary, fontSize: AppType.secondary),
            ),
          ],
        ],
      ),
    );
  }

  ButtonStyle _buttonStyle(BuildContext context, Color fill, Color ink) =>
      FilledButton.styleFrom(
        minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
        padding: _buttonPadding,
        backgroundColor: fill,
        foregroundColor: ink,
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w500,
          fontSize: AppType.control,
        ),
      );
}
