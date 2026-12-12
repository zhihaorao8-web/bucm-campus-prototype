import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_update_controller.dart';
import '../../application/appearance_controller.dart';
import '../../config/update_config.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../../domain/update/update_manifest.dart';
import 'app_controls.dart';
import 'app_icons.dart';
import 'course_surface.dart';
import 'visual_policy.dart';

final _openUpdateSheets = Expando<bool>('appUpdateSheetOpen');

String formatUpdateSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatUpdateTime(DateTime instant) => schoolTimestamp(instant);

String formatUpdateSource(UpdateManifest manifest) {
  final env = manifest.environment == UpdateEnvironment.production
      ? 'CNB 官方源'
      : 'CNB 测试源';
  final build = manifest.build == UpdateBuild.debug ? '调试构建' : '发布构建';
  return '$env · $build';
}

String appUpdateSettingsSummary(AppUpdateState state) {
  if (state.hasBadge && state.manifest != null) {
    return '发现新版本 ${state.manifest!.versionName}';
  }
  return switch (state.status) {
    UpdateStatus.loading => '版本信息与更新',
    UpdateStatus.unconfigured => '未启用应用内更新',
    UpdateStatus.idle => '版本信息与更新',
    UpdateStatus.checking => '正在检查更新',
    UpdateStatus.current => '已是最新版本',
    UpdateStatus.available =>
      state.skipped
          ? '已跳过 ${state.skippedName ?? state.manifest?.versionName ?? '新版本'}'
          : '发现新版本',
    UpdateStatus.incompatible => '新版本需要更高系统版本',
    UpdateStatus.networkError ||
    UpdateStatus.invalid ||
    UpdateStatus.storageError => '上次检查未完成',
  };
}

class AppUpdateBadgeIcon extends StatelessWidget {
  const AppUpdateBadgeIcon({
    super.key,
    required this.icon,
    required this.hasBadge,
    this.badgeKey,
    this.size,
    this.color,
  });

  final AppIconData icon;
  final bool hasBadge;
  final Key? badgeKey;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final base = AppIcon(icon, size: size, color: color);
    if (!hasBadge) return base;
    final colors = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        base,
        Positioned(
          top: -2,
          right: -2,
          child: ExcludeSemantics(
            child: Container(
              key: badgeKey,
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: colors.error,
                shape: BoxShape.circle,
                border: Border.all(color: colors.surface, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

bool _sameManifest(UpdateManifest? a, UpdateManifest? b) =>
    a != null &&
    b != null &&
    a.environment == b.environment &&
    a.build == b.build &&
    a.sequence == b.sequence &&
    a.versionCode == b.versionCode &&
    a.payloadBase64 == b.payloadBase64;

Future<void> showAppUpdateSheet(
  BuildContext context, {
  double noticeBottomInset = 0,
}) async {
  final navigator = Navigator.maybeOf(context);
  if (navigator == null || _openUpdateSheets[navigator] == true) return;
  final container = ProviderScope.containerOf(context, listen: false);
  final initial = container.read(appUpdateProvider);
  final openedManifest = initial.manifest;
  if (openedManifest == null) return;
  final wasSkippedOnOpen = initial.skipped;
  var explicitlyHandled = false;
  var restoredInSheet = false;
  _openUpdateSheets[navigator] = true;
  try {
    await showQuietSheet<void>(
      context,
      barrierLabel: '关闭更新详情',
      builder: (_) => _AppUpdateSheet(
        parentContext: context,
        openedManifest: openedManifest,
        noticeBottomInset: noticeBottomInset,
        onExplicitAction: () => explicitlyHandled = true,
        onRestored: () => restoredInSheet = true,
      ),
    );
    if (context.mounted &&
        !explicitlyHandled &&
        !wasSkippedOnOpen &&
        !restoredInSheet) {
      final latest = container.read(appUpdateProvider);
      if (latest.status == UpdateStatus.available &&
          _sameManifest(latest.manifest, openedManifest)) {
        container.read(appUpdateProvider.notifier).later();
      }
    }
  } finally {
    _openUpdateSheets[navigator] = false;
  }
}

class _AppUpdateSheet extends ConsumerStatefulWidget {
  const _AppUpdateSheet({
    required this.parentContext,
    required this.openedManifest,
    required this.noticeBottomInset,
    required this.onExplicitAction,
    required this.onRestored,
  });

  final BuildContext parentContext;
  final UpdateManifest openedManifest;
  final double noticeBottomInset;
  final VoidCallback onExplicitAction;
  final VoidCallback onRestored;

  @override
  ConsumerState<_AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends ConsumerState<_AppUpdateSheet> {
  bool _busy = false;
  String? _inlineError;

  bool _isCurrentTarget(AppUpdateState state) =>
      state.status == UpdateStatus.available &&
      _sameManifest(state.manifest, widget.openedManifest);

  void _notifyParent(String text, {bool success = false}) {
    if (!widget.parentContext.mounted) return;
    showAppNotice(
      widget.parentContext,
      text,
      success: success,
      bottomInset: widget.noticeBottomInset,
    );
  }

  Future<void> _openRelease() async {
    if (_busy || !_isCurrentTarget(ref.read(appUpdateProvider))) return;
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    var ok = false;
    try {
      ok = await ref.read(appUpdateProvider.notifier).openRelease();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      widget.onExplicitAction();
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _inlineError = '未能打开外部浏览器，请稍后重试。';
    });
    _notifyParent('无法打开下载页面，请稍后重试');
  }

  void _deferLater() {
    if (_busy || !_isCurrentTarget(ref.read(appUpdateProvider))) return;
    widget.onExplicitAction();
    ref.read(appUpdateProvider.notifier).later();
    Navigator.of(context).pop();
  }

  Future<void> _skipVersion(UpdateManifest manifest) async {
    if (_busy || !_isCurrentTarget(ref.read(appUpdateProvider))) return;
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    var ok = false;
    try {
      ok = await ref.read(appUpdateProvider.notifier).skip();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      widget.onExplicitAction();
      Navigator.of(context).pop();
      _notifyParent('已跳过版本 ${manifest.versionName}');
      return;
    }
    setState(() {
      _busy = false;
      _inlineError = '未能保存跳过状态，请重试。';
    });
    _notifyParent('未能保存跳过此版本，请重试');
  }

  Future<void> _restoreVersion(UpdateManifest manifest) async {
    if (_busy || !_isCurrentTarget(ref.read(appUpdateProvider))) return;
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    var ok = false;
    try {
      ok = await ref.read(appUpdateProvider.notifier).restore();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!ok) _inlineError = '未能恢复提醒设置，请重试。';
    });
    if (ok) {
      widget.onRestored();
      _notifyParent('已恢复版本 ${manifest.versionName} 提醒', success: true);
    } else {
      _notifyParent('未能恢复此版本提醒，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(appUpdateProvider);
    final appearance = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, appearance);
    final manifest = widget.openedManifest;
    final matchesManifest = _sameManifest(update.manifest, manifest);
    final checkingSame =
        update.status == UpdateStatus.checking && matchesManifest;
    final stale =
        !matchesManifest ||
        (!checkingSame && update.status != UpdateStatus.available);
    final canAct = !_busy && !stale && !checkingSame;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screen = MediaQuery.sizeOf(context);
    final maxHeight = screen.height * 0.86;
    final compactHeight = screen.height < 480;

    final showDebugNotice = update.debug || manifest.build == UpdateBuild.debug;
    final changelogSections = <(String, List<String>)>[
      for (final (key, label) in const [
        ('features', '新增功能'),
        ('improvements', '优化与改进'),
        ('fixes', '问题修复'),
      ])
        if ((manifest.changelog[key] ?? const <String>[]).isNotEmpty)
          (label, manifest.changelog[key]!),
    ];

    Widget buildActions() => LayoutBuilder(
      builder: (context, constraints) {
        final scaledLabel = MediaQuery.textScalerOf(
          context,
        ).scale(AppType.label);
        final stackSecondary = constraints.maxWidth < 320 || scaledLabel > 18;
        final laterButton = AppActionButton(
          key: const ValueKey('update-sheet-later'),
          label: '稍后提醒',
          icon: AppIcons.clock,
          outlined: true,
          expand: true,
          onPressed: canAct ? _deferLater : null,
        );
        final skipOrRestore = update.skipped && matchesManifest
            ? AppActionButton(
                key: const ValueKey('update-sheet-restore'),
                label: '恢复此版本提醒',
                icon: AppIcons.refresh,
                expand: true,
                onPressed: canAct ? () => _restoreVersion(manifest) : null,
              )
            : AppActionButton(
                key: const ValueKey('update-sheet-skip'),
                label: '跳过此版本',
                icon: AppIcons.close,
                outlined: true,
                expand: true,
                onPressed: canAct ? () => _skipVersion(manifest) : null,
              );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppActionButton(
              key: const ValueKey('update-sheet-download'),
              label: '前往浏览器下载',
              icon: AppIcons.download,
              prominent: true,
              expand: true,
              onPressed: canAct ? _openRelease : null,
            ),
            const SizedBox(height: AppSpace.sm),
            if (stackSecondary) ...[
              laterButton,
              const SizedBox(height: AppSpace.sm),
              skipOrRestore,
            ] else
              Row(
                children: [
                  Expanded(child: laterButton),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(child: skipOrRestore),
                ],
              ),
          ],
        );
      },
    );

    final bodyChildren = <Widget>[
      if (stale) ...[
        _NoticeStrip(
          key: const ValueKey('update-sheet-stale-notice'),
          icon: AppIcons.info,
          text: '更新信息已刷新，当前窗口对应旧版本，请关闭后重新查看。',
          background: colors.errorContainer,
          foreground: colors.onErrorContainer,
          highContrast: policy.highContrast,
        ),
        const SizedBox(height: AppSpace.md),
      ],
      if (showDebugNotice) ...[
        _NoticeStrip(
          key: const ValueKey('update-sheet-debug-notice'),
          icon: AppIcons.info,
          text: '调试构建提醒：当前为调试包，仅接收同类型调试更新，与正式发布包相互独立。',
          background: colors.secondaryContainer,
          foreground: colors.onSecondaryContainer,
          highContrast: policy.highContrast,
        ),
        const SizedBox(height: AppSpace.md),
      ],
      QuietCard(
        cornerRadius: AppRadius.section,
        insideMargin: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MetadataRow(
              label: '目标版本',
              value: 'v${manifest.versionName} (${manifest.versionCode})',
            ),
            if (update.currentVersion.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              _MetadataRow(label: '当前版本', value: update.currentVersion),
            ],
            const SizedBox(height: AppSpace.sm),
            _MetadataRow(
              label: '发布时间',
              value: formatUpdateTime(manifest.publishedAt),
            ),
            const SizedBox(height: AppSpace.sm),
            _MetadataRow(
              label: '安装包大小',
              value: formatUpdateSize(manifest.size),
            ),
            const SizedBox(height: AppSpace.sm),
            _MetadataRow(label: '更新来源', value: formatUpdateSource(manifest)),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        '更新日志',
        style: theme.textTheme.titleSmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: AppSpace.sm),
      QuietCard(
        key: const ValueKey('update-sheet-changelog'),
        cornerRadius: AppRadius.section,
        insideMargin: const EdgeInsets.all(AppSpace.lg),
        child: changelogSections.isEmpty
            ? Text(
                '本次更新未提供详细说明。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < changelogSections.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpace.md),
                    Text(
                      changelogSections[i].$1,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    for (final line in changelogSections[i].$2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '• ',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                line,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
      ),
      const SizedBox(height: AppSpace.md),
      Text(
        '将通过系统浏览器打开官方发布页下载安装包，应用内不直接下载或安装。',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
          height: 1.45,
        ),
      ),
      if (_inlineError case final error?) ...[
        const SizedBox(height: AppSpace.md),
        _NoticeStrip(
          key: const ValueKey('update-sheet-inline-error'),
          icon: AppIcons.info,
          text: error,
          background: colors.errorContainer,
          foreground: colors.onErrorContainer,
          highContrast: policy.highContrast,
        ),
      ],
      if (compactHeight) ...[
        const SizedBox(height: AppSpace.lg),
        buildActions(),
      ],
    ];

    return SafeArea(
      key: const ValueKey('app-update-sheet'),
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          update.skipped ? '新版本详情（已跳过）' : '发现新版本',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          '小杏er ${manifest.versionName}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  IconButton(
                    key: const ValueKey('update-sheet-close'),
                    tooltip: '关闭',
                    constraints: const BoxConstraints(
                      minWidth: AppLayout.minTap,
                      minHeight: AppLayout.minTap,
                    ),
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: const AppIcon(AppIcons.close),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: bodyChildren,
                  ),
                ),
              ),
              if (!compactHeight) ...[
                const SizedBox(height: AppSpace.lg),
                buildActions(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w500,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(AppType.label);
        if (scaled > 18 || constraints.maxWidth < 260) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: labelStyle),
              const SizedBox(height: AppSpace.xs),
              Text(value, style: valueStyle),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 88, child: Text(label, style: labelStyle)),
            const SizedBox(width: AppSpace.md),
            Expanded(child: Text(value, style: valueStyle)),
          ],
        );
      },
    );
  }
}

class _NoticeStrip extends StatelessWidget {
  const _NoticeStrip({
    super.key,
    required this.icon,
    required this.text,
    required this.background,
    required this.foreground,
    required this.highContrast,
  });

  final AppIconData icon;
  final String text;
  final Color background;
  final Color foreground;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(
          color: highContrast ? colors.outline : colors.outlineVariant,
          width: highContrast ? 1 : 0.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: AppIcon(icon, size: AppControl.icon, color: foreground),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: foreground, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
