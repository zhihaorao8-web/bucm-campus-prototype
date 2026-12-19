import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../../domain/blackboard.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';

/// Explicit confirmation sheet shown before following a submitted attempt link.
Future<bool?> showBlackboardAttemptConfirmSheet(
  BuildContext context, {
  required BlackboardItem item,
}) => showQuietSheet<bool>(
  context,
  barrierLabel: '取消打开复查',
  builder: (_) => _BlackboardAttemptConfirmSheet(item: item),
);

class _BlackboardAttemptConfirmSheet extends ConsumerWidget {
  const _BlackboardAttemptConfirmSheet({required this.item});

  final BlackboardItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final scaledBody = MediaQuery.textScalerOf(context).scale(AppType.label);
    final detail = item.detail?.trim();

    return SafeArea(
      key: const ValueKey('blackboard-attempt-confirm-sheet'),
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.xl,
          AppSpace.md,
          AppSpace.xl,
          AppSpace.xl,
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
                  color: policy.highContrast
                      ? colors.outline
                      : colors.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                Expanded(
                  child: Text('确认打开已交复查', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: '关闭',
                  icon: const AppIcon(AppIcons.close),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: policy.highContrast
                    ? colors.surfaceContainerHighest
                    : colors.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.input),
                border: Border.all(
                  color: policy.highContrast
                      ? colors.outline
                      : colors.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (detail != null && detail.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        detail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: policy.highContrast
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              '仅继续打开已提交且学校允许反复查看的记录。若该测验尚未提交，或学校页面提示限时、一次性查看，请立即取消。进入官方页面后不会自动读取，须由本人核对后再点击「读取本页」。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: policy.highContrast
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            LayoutBuilder(
              builder: (context, constraints) {
                final cancelButton = AppActionButton(
                  key: const ValueKey('blackboard-attempt-cancel'),
                  label: '取消',
                  icon: AppIcons.close,
                  outlined: true,
                  expand: scaledBody > 22 || constraints.maxWidth < 300,
                  onPressed: () => Navigator.of(context).pop(false),
                );
                final confirmButton = AppActionButton(
                  key: const ValueKey('blackboard-attempt-confirm'),
                  label: '确认进入官方页',
                  icon: AppIcons.globe,
                  prominent: true,
                  expand: scaledBody > 22 || constraints.maxWidth < 300,
                  onPressed: () => Navigator.of(context).pop(true),
                );
                if (scaledBody > 22 || constraints.maxWidth < 300) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      confirmButton,
                      const SizedBox(height: AppSpace.sm),
                      cancelButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    cancelButton,
                    const SizedBox(width: AppSpace.sm),
                    Expanded(child: confirmButton),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Native list view for Blackboard courses, graded items, and attempt history.
class BlackboardListView extends ConsumerWidget {
  const BlackboardListView({
    super.key,
    required this.list,
    required this.enabled,
    required this.busy,
    required this.onSelectItem,
    required this.onShowOfficial,
    required this.onDisconnect,
  });

  final BlackboardList list;
  final bool enabled;
  final bool busy;
  final ValueChanged<BlackboardItem> onSelectItem;
  final VoidCallback onShowOfficial;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final isCatalog = list.kind == BlackboardListKind.catalog;
    final meta = _listMeta(list.kind, list.items.length);
    final hasValidTarget =
        !isCatalog && list.items.any((item) => item.destination != null);

    return Column(
      key: ValueKey('blackboard-list-${list.kind.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: policy.highContrast
                          ? colors.surfaceContainerHighest
                          : colors.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: policy.highContrast
                          ? Border.all(color: colors.outline)
                          : null,
                    ),
                    child: AppIcon(
                      meta.icon,
                      size: 20,
                      color: policy.highContrast
                          ? colors.onSurface
                          : colors.onPrimaryContainer,
                    ),
                  ),
                  Text(meta.title, style: theme.textTheme.titleMedium),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: policy.highContrast
                          ? colors.surfaceContainerHighest
                          : colors.secondaryContainer.withValues(alpha: .72),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: policy.highContrast
                          ? Border.all(color: colors.outline)
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.sm,
                        vertical: AppSpace.xs,
                      ),
                      child: Text(
                        meta.countLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: policy.highContrast
                              ? colors.onSurface
                              : colors.onSecondaryContainer,
                          fontFeatures: tabularTime,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Text(
                meta.guide,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: policy.highContrast
                      ? colors.onSurface
                      : colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (!isCatalog && list.items.isNotEmpty && !hasValidTarget) ...[
                const SizedBox(height: AppSpace.md),
                DecoratedBox(
                  key: const ValueKey('blackboard-list-no-targets'),
                  decoration: BoxDecoration(
                    color: policy.highContrast
                        ? colors.surfaceContainerHighest
                        : colors.surfaceContainerHighest.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    border: Border.all(
                      color: policy.highContrast
                          ? colors.outline
                          : colors.outlineVariant,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '当前列表无可直达目标',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          '这些条目缺少可校验的学校跳转地址，请在官方页面直接点击进入目标页后再读取。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: policy.highContrast
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: AppSpace.sm),
                        AppActionButton(
                          key: const ValueKey(
                            'blackboard-list-no-target-official',
                          ),
                          label: '返回官方页',
                          icon: AppIcons.globe,
                          onPressed: busy ? null : onShowOfficial,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        if (list.items.isEmpty)
          QuietCard(
            key: const ValueKey('blackboard-list-empty'),
            cornerRadius: AppRadius.card,
            insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('当前列表暂无内容', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpace.xs),
                Text(
                  '未读取到可显示的条目。请返回官方页面确认所在位置或筛选状态。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: policy.highContrast
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                AppActionButton(
                  key: const ValueKey('blackboard-list-empty-official'),
                  label: '返回官方页',
                  icon: AppIcons.globe,
                  onPressed: busy ? null : onShowOfficial,
                ),
              ],
            ),
          )
        else
          QuietCard(
            cornerRadius: AppRadius.card,
            insideMargin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < list.items.length; index++) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      indent: AppSpace.comfortable,
                      endIndent: AppSpace.comfortable,
                      color: policy.highContrast
                          ? colors.outline
                          : colors.outlineVariant,
                    ),
                  _BlackboardListRow(
                    index: index,
                    item: list.items[index],
                    kind: list.kind,
                    enabled: enabled,
                    highContrast: policy.highContrast,
                    onTap: () => onSelectItem(list.items[index]),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: AppSpace.lg),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            AppActionButton(
              key: const ValueKey('blackboard-list-official'),
              label: '返回官方页',
              icon: AppIcons.globe,
              outlined: true,
              onPressed: busy ? null : onShowOfficial,
            ),
            AppActionButton(
              key: const ValueKey('blackboard-list-disconnect'),
              label: '断开连接',
              icon: AppIcons.logOut,
              outlined: true,
              onPressed: onDisconnect,
            ),
          ],
        ),
      ],
    );
  }
}

class _BlackboardListRow extends StatelessWidget {
  const _BlackboardListRow({
    required this.index,
    required this.item,
    required this.kind,
    required this.enabled,
    required this.highContrast,
    required this.onTap,
  });

  final int index;
  final BlackboardItem item;
  final BlackboardListKind kind;
  final bool enabled;
  final bool highContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isCatalog = kind == BlackboardListKind.catalog;
    final clickable = !isCatalog && item.destination != null;
    final active = clickable && enabled;
    final detail = isCatalog ? null : item.detail?.trim();

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppLayout.minTap),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.comfortable,
          vertical: AppSpace.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: !isCatalog && !clickable && !highContrast
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ),
                  ),
                  if (detail != null && detail.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: highContrast
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                  if (!isCatalog && !clickable) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      '无直达地址 · 请在官方页查看',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: highContrast
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ] else if (kind == BlackboardListKind.attempts) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      '点击前确认已交且允许多次复查',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: highContrast ? colors.onSurface : colors.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (clickable) ...[
              const SizedBox(width: AppSpace.sm),
              AppIcon(
                AppIcons.chevronRight,
                size: 20,
                color: active
                    ? colors.onSurfaceVariant
                    : colors.onSurfaceVariant.withValues(alpha: .45),
              ),
            ],
          ],
        ),
      ),
    );

    if (!clickable) {
      return Semantics(
        key: ValueKey('blackboard-item-$index'),
        container: true,
        child: content,
      );
    }

    return Semantics(
      button: true,
      enabled: active,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('blackboard-item-$index'),
          onTap: active ? onTap : null,
          child: content,
        ),
      ),
    );
  }
}

({String title, String countLabel, String guide, AppIconData icon}) _listMeta(
  BlackboardListKind kind,
  int count,
) => switch (kind) {
  BlackboardListKind.courses => (
    title: '课程列表',
    countLabel: '$count 门课程',
    guide: '选择课程后将进入学校官方页面，请继续打开「我的成绩」查找已交记录，再手动点击「读取本页」。',
    icon: AppIcons.book,
  ),
  BlackboardListKind.graded => (
    title: '已评分项目',
    countLabel: '$count 项已评分',
    guide: '选择已评分项目进入历次记录页。仅选择已提交且允许多次复查的条目，不打开未交测验。',
    icon: AppIcons.calendarWeek,
  ),
  BlackboardListKind.attempts => (
    title: '历次提交记录',
    countLabel: '$count 条记录',
    guide: '点击复查入口前将弹出确认提示，仅打开已提交且允许反复查看的记录；遇限时或一次性提示请立即停止。',
    icon: AppIcons.clock,
  ),
  BlackboardListKind.catalog => (
    title: '测验目录（只读）',
    countLabel: '$count 项',
    guide: '目录不能证明是否已交。请从我的成绩复查已交记录，不要打开未做测验。',
    icon: AppIcons.info,
  ),
};
