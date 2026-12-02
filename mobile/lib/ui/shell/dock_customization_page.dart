import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
import 'glass_navigation.dart';
import '../settings/settings_scaffold.dart';
import '../common/visual_policy.dart';

/// Draft-based manager for pinning at most one quick feature
/// (library, exam, grade, or fitness) between Schedule and More.
class DockCustomizationPage extends ConsumerStatefulWidget {
  const DockCustomizationPage({super.key});

  @override
  ConsumerState<DockCustomizationPage> createState() =>
      _DockCustomizationPageState();
}

class _DockCustomizationPageState extends ConsumerState<DockCustomizationPage> {
  late PinnedDockFeature _draft;
  bool _dirty = false;
  bool _saving = false;
  String? _errorMessage;
  PinnedDockFeature? _failedTarget;
  ProviderSubscription<AsyncValue<AppearanceSettings>>? _appearanceSub;

  @override
  void initState() {
    super.initState();
    _draft = ref.read(currentAppearanceProvider).pinnedDockFeature;
    _appearanceSub = ref.listenManual(appearanceProvider, (_, next) {
      if (!_dirty && next.hasValue && mounted) {
        setState(() {
          _draft = next.requireValue.pinnedDockFeature;
        });
      }
    });
  }

  @override
  void dispose() {
    _appearanceSub?.close();
    super.dispose();
  }

  void _selectDraft(PinnedDockFeature feature) {
    if (_saving) return;
    setState(() {
      _dirty = true;
      _draft = feature;
      _errorMessage = null;
      _failedTarget = null;
    });
  }

  Future<void> _commit(PinnedDockFeature target) async {
    if (_saving) return;
    final appearanceState = ref.read(appearanceProvider);
    if (!appearanceState.hasValue) return;
    final previous = appearanceState.requireValue.pinnedDockFeature;
    if (target == previous) {
      Navigator.of(context).pop<PinnedDockFeature?>(null);
      return;
    }
    setState(() {
      _dirty = true;
      _saving = true;
      _errorMessage = null;
      _failedTarget = null;
    });
    try {
      await ref
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: target));
      if (!mounted) return;
      Navigator.of(context).pop<PinnedDockFeature?>(target);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = '底栏设置未能保存，原有设置已保留，请重试。';
        _failedTarget = target;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appearanceState = ref.watch(appearanceProvider);
    final current = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, current);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ready = appearanceState.hasValue;
    final savedPinned = current.pinnedDockFeature;
    final draftItem = GlassNavigation.pinnedItemFor(_draft);
    final savedItem = GlassNavigation.pinnedItemFor(savedPinned);
    final previewItems = GlassNavigation.itemsFor(_draft);
    final previewSlots = previewItems.length;

    return PopScope(
      canPop: !_saving,
      child: SettingsScaffold(
        title: '管理底栏常用入口',
        children: [
          if (appearanceState.hasError) ...[
            Text('外观设置暂时无法读取，原文件已保留。', style: theme.textTheme.bodyMedium),
            TextButton(
              onPressed: _saving
                  ? null
                  : () => ref.invalidate(appearanceProvider),
              child: const Text('重新读取'),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          QuietCard(
            key: const ValueKey('dock-draft-preview'),
            cornerRadius: AppRadius.card,
            insideMargin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    draftItem != null
                        ? '草稿预览：$previewSlots 席（第 3 席为「${draftItem.label}」，应用后生效）'
                        : '草稿预览：$previewSlots 席（默认 3 席，应用后生效）',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  if (_draft != savedPinned) ...[
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      savedItem != null
                          ? '当前已生效：4 席（第 3 席为「${savedItem.label}」）'
                          : '当前已生效：默认 3 席',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpace.md),
                  Semantics(
                    label:
                        '草稿预览：${previewItems.map((item) => item.label).join('、')}',
                    excludeSemantics: true,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpace.xs),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer.withValues(
                          alpha: policy.opaque ? 1 : .82,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(
                          color: policy.highContrast
                              ? colors.outline
                              : colors.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          for (final item in previewItems)
                            Expanded(
                              child: _PreviewSlotPill(
                                key: ValueKey('dock-preview-slot-${item.id}'),
                                item: item,
                                highlighted:
                                    draftItem != null &&
                                    item.id == draftItem.id,
                                highContrast: policy.highContrast,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpace.sm,
              bottom: AppSpace.md,
            ),
            child: Text(
              '选择要固定到底栏的常用入口（最多 1 项）',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: '可选底栏常用入口',
            child: QuietCard(
              cornerRadius: AppRadius.card,
              insideMargin: EdgeInsets.zero,
              child: Column(
                children: [
                  _DockChoiceTile(
                    optionKey: const ValueKey('dock-option-none'),
                    title: '不固定（保持 3 席）',
                    subtitle: '底栏仅常驻 今日 / 课表 / 更多，无空位占位',
                    selected: _draft == PinnedDockFeature.none,
                    enabled: ready && !_saving,
                    highContrast: policy.highContrast,
                    onSelect: () => _selectDraft(PinnedDockFeature.none),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: AppSpace.comfortable,
                    endIndent: AppSpace.comfortable,
                    color: colors.outlineVariant,
                  ),
                  _DockChoiceTile(
                    optionKey: const ValueKey('dock-option-library'),
                    title: '图书馆座位预约（底栏名：图书馆）',
                    subtitle: '作为第 3 席嵌入式一级页，切入后按需加载，需校园网直连',
                    selected: _draft == PinnedDockFeature.library,
                    enabled: ready && !_saving,
                    highContrast: policy.highContrast,
                    onSelect: () => _selectDraft(PinnedDockFeature.library),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: AppSpace.comfortable,
                    endIndent: AppSpace.comfortable,
                    color: colors.outlineVariant,
                  ),
                  _DockChoiceTile(
                    optionKey: const ValueKey('dock-option-exam'),
                    title: '考试安排查询（底栏名：考试）',
                    subtitle: '作为第 3 席嵌入式一级页，切入不自动联网或查询，需本人点击连接与查询',
                    selected: _draft == PinnedDockFeature.exam,
                    enabled: ready && !_saving,
                    highContrast: policy.highContrast,
                    onSelect: () => _selectDraft(PinnedDockFeature.exam),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: AppSpace.comfortable,
                    endIndent: AppSpace.comfortable,
                    color: colors.outlineVariant,
                  ),
                  _DockChoiceTile(
                    optionKey: const ValueKey('dock-option-grade'),
                    title: '课程成绩查询（底栏名：成绩）',
                    subtitle: '作为第 3 席嵌入式一级页，切入不自动联网或查询，需本人点击连接与查询',
                    selected: _draft == PinnedDockFeature.grade,
                    enabled: ready && !_saving,
                    highContrast: policy.highContrast,
                    onSelect: () => _selectDraft(PinnedDockFeature.grade),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: AppSpace.comfortable,
                    endIndent: AppSpace.comfortable,
                    color: colors.outlineVariant,
                  ),
                  _DockChoiceTile(
                    optionKey: const ValueKey('dock-option-fitness'),
                    title: '体测成绩查询（底栏名：体测）',
                    subtitle: '作为第 3 席嵌入式一级页，切入不自动联网或查询，需本人点击连接与查询',
                    selected: _draft == PinnedDockFeature.fitness,
                    enabled: ready && !_saving,
                    highContrast: policy.highContrast,
                    onSelect: () => _selectDraft(PinnedDockFeature.fitness),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
            child: Text(
              '「应用设置」保持独立配置页面，不可固定到底栏；固定后仍可在「更多」打开独立页，取消或返回不会更改当前底栏。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: AppSpace.md),
            QuietCard(
              key: const ValueKey('dock-manage-error'),
              cornerRadius: AppRadius.card,
              insideMargin: EdgeInsets.zero,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  color: colors.errorContainer.withValues(
                    alpha: policy.highContrast ? 1 : .68,
                  ),
                  border: Border.all(
                    color: colors.error.withValues(
                      alpha: policy.highContrast ? 1 : .45,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _errorMessage!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppActionButton(
                        key: const ValueKey('dock-manage-retry'),
                        label: '重试保存',
                        icon: AppIcons.refresh,
                        outlined: true,
                        expand: true,
                        onPressed: ready && !_saving
                            ? () => _commit(_failedTarget ?? _draft)
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          AppActionButton(
            key: const ValueKey('dock-manage-apply'),
            label: _saving ? '正在保存…' : '应用到底栏',
            icon: AppIcons.check,
            prominent: true,
            expand: true,
            onPressed: ready && !_saving ? () => _commit(_draft) : null,
          ),
          const SizedBox(height: AppSpace.sm),
          AppActionButton(
            key: const ValueKey('dock-manage-cancel'),
            label: '取消',
            icon: AppIcons.close,
            outlined: true,
            expand: true,
            onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
          ),
          if (savedPinned != PinnedDockFeature.none) ...[
            const SizedBox(height: AppSpace.sm),
            AppActionButton(
              key: const ValueKey('dock-manage-remove'),
              label: '移除底栏常用入口（恢复 3 席）',
              icon: AppIcons.trash,
              outlined: true,
              destructive: true,
              expand: true,
              onPressed: ready && !_saving
                  ? () {
                      setState(() {
                        _dirty = true;
                        _draft = PinnedDockFeature.none;
                      });
                      unawaited(_commit(PinnedDockFeature.none));
                    }
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewSlotPill extends StatelessWidget {
  const _PreviewSlotPill({
    super.key,
    required this.item,
    required this.highlighted,
    required this.highContrast,
  });

  final GlassNavigationItem item;
  final bool highlighted;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = highlighted ? colors.primary : colors.onSurfaceVariant;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.xs,
        vertical: AppSpace.compact,
      ),
      decoration: BoxDecoration(
        color: highlighted
            ? colors.primaryContainer.withValues(alpha: highContrast ? 1 : .85)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.inset),
        border: highlighted
            ? Border.all(
                color: colors.primary.withValues(alpha: highContrast ? 1 : .45),
              )
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(item.icon, size: 16, color: foreground),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.label,
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockChoiceTile extends StatelessWidget {
  const _DockChoiceTile({
    required this.optionKey,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.highContrast,
    required this.onSelect,
  });

  final Key optionKey;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final bool highContrast;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final borderColor = selected
        ? colors.primary
        : (highContrast ? colors.outline : colors.outlineVariant);
    return Semantics(
      key: optionKey,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      selected: selected,
      enabled: enabled,
      button: true,
      label: '$title\n$subtitle',
      onTap: enabled ? onSelect : null,
      child: ExcludeSemantics(
        child: Material(
          color: selected
              ? colors.primaryContainer.withValues(
                  alpha: highContrast ? .42 : .32,
                )
              : Colors.transparent,
          child: InkWell(
            onTap: enabled ? onSelect : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppLayout.minTap),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: AppSpace.md,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: enabled
                                ? borderColor
                                : colors.onSurfaceVariant.withValues(alpha: .4),
                            width: 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: selected
                            ? Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: enabled
                                      ? colors.primary
                                      : colors.onSurfaceVariant.withValues(
                                          alpha: .4,
                                        ),
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: enabled
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
