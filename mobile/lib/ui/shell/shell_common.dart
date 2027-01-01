import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';

EdgeInsets shellPagePadding(
  BuildContext context,
  EdgeInsets insets, {
  double? horizontal,
}) {
  horizontal ??= AppLayout.pageHorizontalInset(
    MediaQuery.sizeOf(context).width - insets.horizontal,
  );
  return EdgeInsets.fromLTRB(
    horizontal + insets.left,
    insets.top + AppSpace.md,
    horizontal + insets.right,
    insets.bottom + AppSpace.xxl,
  );
}

class ShellDemoNotice extends StatelessWidget {
  const ShellDemoNotice({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: compact ? AppSpace.sm : AppSpace.lg),
    child: Text(
      compact ? '合成示例 · 非本人课表' : '合成示例，仅用于体验界面，不是本人课表',
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class ShellTermSelector extends StatelessWidget {
  const ShellTermSelector({
    super.key,
    required this.data,
    required this.semester,
    required this.onChanged,
    this.compact = false,
  });

  final ScheduleData data;
  final String semester;
  final ValueChanged<String?> onChanged;
  final bool compact;

  static String _shortLabel(String term) {
    final parts = RegExp(r'^(\d{4})-(\d{4})-([12])$').firstMatch(term);
    if (parts == null) return term;
    return '${parts[1]}–${parts[2]} ${parts[3] == '1' ? '秋' : '春'}';
  }

  @override
  Widget build(BuildContext context) => DropdownButtonHideUnderline(
    child: DropdownButton<String>(
      key: const ValueKey('schedule-select-term'),
      value: semester,
      isExpanded: true,
      menuWidth: compact ? 232 : null,
      icon: AppIcon(AppIcons.chevronDown, size: compact ? 16 : 24),
      selectedItemBuilder: compact
          ? (context) => [
              for (final term in data.semesters)
                Align(
                  alignment: Alignment.center,
                  child: Text(
                    _shortLabel(term),
                    semanticsLabel: '切换学期，当前 $term',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ]
          : null,
      items: data.semesters
          .map(
            (s) => DropdownMenuItem(
              value: s,
              child: Text(
                '$s 学期',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
    ),
  );
}

class ScheduleLoadErrorView extends StatelessWidget {
  const ScheduleLoadErrorView({
    super.key,
    required this.onImport,
    required this.onRetry,
    required this.onRestoreBackup,
    required this.onMessage,
  });

  final VoidCallback onImport;
  final VoidCallback onRetry;
  final Future<void> Function() onRestoreBackup;
  final ValueChanged<String> onMessage;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpace.xl),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text('本地课表暂时无法读取，原文件已保留。重新导入成功后将替换无法读取的课表；也可在更多操作中恢复备份。'),
        const SizedBox(height: 16),
        MiuixButton(
          colors: MiuixButtonDefaults.buttonColorsPrimary(context),
          onPressed: onImport,
          child: const Text('重新导入'),
        ),
        PopupMenuButton<String>(
          tooltip: '更多恢复操作',
          onSelected: (action) async {
            if (action == 'retry') {
              onRetry();
              return;
            }
            if (!await _confirm(context, '恢复备份', '将使用上一份有效备份替换当前课表，原文件仍保留。')) {
              return;
            }
            try {
              await onRestoreBackup();
              onMessage('已恢复备份课表');
            } catch (_) {
              onMessage('没有可恢复的备份，或恢复未成功。原文件已保留，请重新导入。');
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'backup', child: Text('恢复备份')),
            PopupMenuItem(value: 'retry', child: Text('重新读取')),
          ],
          child: const Padding(
            padding: EdgeInsets.all(AppSpace.lg),
            child: Text('更多操作'),
          ),
        ),
      ],
    ),
  );

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String detail,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
}
