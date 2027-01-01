import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_update_controller.dart';
import '../../application/appearance_controller.dart';
import '../../config/runtime_config.dart';
import '../../design/app_tokens.dart';
import '../../platform/app_platform.dart';
import '../../platform/test_diagnostics.dart';
import '../common/course_surface.dart';
import '../common/app_controls.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import '../common/app_update_sheet.dart';
import '../common/visual_policy.dart';
import 'settings_scaffold.dart';
import 'test_diagnostics_page.dart';

const developerName = 'Muzhi';
const developerLogin = 'zhihaorao8-web';

class ProjectInfoPage extends ConsumerStatefulWidget {
  const ProjectInfoPage({super.key});

  @override
  ConsumerState<ProjectInfoPage> createState() => _ProjectInfoPageState();
}

class _ProjectInfoPageState extends ConsumerState<ProjectInfoPage> {
  int _manualCheckToken = 0;
  bool _actionBusy = false;

  @override
  void dispose() {
    _manualCheckToken++;
    super.dispose();
  }

  Future<void> _open(String target) async {
    try {
      await openProjectLink(target);
    } catch (_) {
      if (mounted) showAppNotice(context, '无法打开链接');
    }
  }

  Future<void> _onUpdateCheckTap(AppUpdateState update) async {
    if (_actionBusy) return;
    if (update.status == UpdateStatus.loading ||
        update.status == UpdateStatus.unconfigured ||
        update.status == UpdateStatus.checking) {
      return;
    }
    if ((update.hasBadge || update.download.active) &&
        update.manifest != null) {
      await showAppUpdateSheet(context);
      return;
    }
    final token = ++_manualCheckToken;
    setState(() => _actionBusy = true);
    bool shouldShow;
    try {
      shouldShow = await ref
          .read(appUpdateProvider.notifier)
          .check(automatic: false);
    } catch (_) {
      if (mounted) {
        setState(() => _actionBusy = false);
        showAppNotice(context, '检查更新失败，请稍后重试');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _actionBusy = false);
    if (token != _manualCheckToken) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    final next = ref.read(appUpdateProvider);
    if (shouldShow && next.manifest != null) {
      await showAppUpdateSheet(context);
      return;
    }
    switch (next.status) {
      case UpdateStatus.current:
        showAppNotice(context, '当前已是最新版本', success: true);
      case UpdateStatus.incompatible:
        final minSdk = next.manifest?.minSdk;
        showAppNotice(
          context,
          minSdk == null
              ? '发现新版本，但当前系统版本暂不兼容'
              : '新版本需要 Android API $minSdk 及以上，当前设备不兼容',
        );
      case UpdateStatus.networkError:
        showAppNotice(context, '检查更新失败，请检查网络后重试');
      case UpdateStatus.invalid:
        showAppNotice(context, '更新清单校验未通过，已忽略本次结果');
      case UpdateStatus.storageError:
        showAppNotice(context, '更新状态读写失败，请稍后重试');
      case UpdateStatus.unconfigured:
        showAppNotice(context, '当前构建未启用应用内更新');
      case UpdateStatus.available:
      case UpdateStatus.loading:
      case UpdateStatus.idle:
      case UpdateStatus.checking:
        break;
    }
  }

  Future<void> _setAutoUpdate(bool value) async {
    final update = ref.read(appUpdateProvider);
    if (_actionBusy ||
        update.status == UpdateStatus.loading ||
        update.status == UpdateStatus.unconfigured) {
      return;
    }
    setState(() => _actionBusy = true);
    var ok = false;
    try {
      ok = await ref.read(appUpdateProvider.notifier).setAuto(value);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _actionBusy = false);
    if (!ok) {
      showAppNotice(context, '未能保存自动检查设置，请重试');
    }
  }

  Future<void> _restoreSkipped() async {
    if (_actionBusy) return;
    setState(() => _actionBusy = true);
    var ok = false;
    try {
      ok = await ref.read(appUpdateProvider.notifier).restore();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _actionBusy = false);
    if (ok) {
      showAppNotice(context, '已恢复更新提醒', success: true);
    } else {
      showAppNotice(context, '未能恢复更新提醒，请重试');
    }
  }

  Future<void> _openArchive() async {
    if (_actionBusy) return;
    setState(() => _actionBusy = true);
    var ok = false;
    try {
      ok = await ref.read(appUpdateProvider.notifier).openArchive();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _actionBusy = false);
    if (!ok) {
      showAppNotice(context, '无法打开 GitHub 发布页，请稍后重试');
    }
  }

  String _checkTitle(AppUpdateState update) {
    final manifest = update.manifest;
    if (update.status == UpdateStatus.available &&
        manifest != null &&
        update.download.active) {
      return switch (update.download.phase) {
        DownloadPhase.downloading => '正在下载 ${manifest.versionName}',
        DownloadPhase.paused => '下载已暂停 · ${manifest.versionName}',
        DownloadPhase.verifying => '正在校验 ${manifest.versionName}',
        DownloadPhase.ready => switch (update.install) {
          InstallPhase.idle => '安装包已校验 · ${manifest.versionName}',
          InstallPhase.checking => '正在复验 · ${manifest.versionName}',
          InstallPhase.needsPermission => '需要安装授权 · ${manifest.versionName}',
          InstallPhase.authorizing => '等待系统授权 · ${manifest.versionName}',
          InstallPhase.denied => '未授予安装权限 · ${manifest.versionName}',
          InstallPhase.authorized => '已获安装授权 · ${manifest.versionName}',
          InstallPhase.installing => '正在安装 · ${manifest.versionName}',
          InstallPhase.cancelled => '安装未完成 · ${manifest.versionName}',
          InstallPhase.unavailable => '系统安装不可用 · ${manifest.versionName}',
        },
        DownloadPhase.networkError => '下载中断 · ${manifest.versionName}',
        DownloadPhase.invalid => '安装包校验失败 · ${manifest.versionName}',
        DownloadPhase.storageError => '下载存储失败 · ${manifest.versionName}',
        DownloadPhase.idle => '发现新版本 ${manifest.versionName}',
      };
    }
    if (update.hasBadge && manifest != null) {
      return '发现新版本 ${manifest.versionName}';
    }
    return switch (update.status) {
      UpdateStatus.checking => '正在检查更新',
      UpdateStatus.networkError ||
      UpdateStatus.invalid ||
      UpdateStatus.storageError => '重新检查更新',
      _ => '检查更新',
    };
  }

  String? _checkSummary(AppUpdateState update) {
    final manifest = update.manifest;
    if (update.status == UpdateStatus.available &&
        manifest != null &&
        update.download.active) {
      final percent = downloadProgressPercent(update.download, manifest.size);
      final downloaded = formatUpdateSize(update.download.bytes);
      final total = formatUpdateSize(manifest.size);
      return switch (update.download.phase) {
        DownloadPhase.downloading => '已下载 $downloaded / $total（$percent%）',
        DownloadPhase.paused => '已暂停在 $downloaded / $total（$percent%）',
        DownloadPhase.verifying => '核对安装包完整性',
        DownloadPhase.ready => switch (update.install) {
          InstallPhase.idle => '确认安装或清理',
          InstallPhase.checking => '安装前复验',
          InstallPhase.needsPermission => '需系统安装授权',
          InstallPhase.authorizing => null,
          InstallPhase.denied => '重试授权或浏览器下载',
          InstallPhase.authorized => '需本人再次确认安装',
          InstallPhase.installing => '已交由系统安装器处理',
          InstallPhase.cancelled => '安装包已保留 · 可继续',
          InstallPhase.unavailable => '重试或浏览器下载',
        },
        DownloadPhase.networkError =>
          update.download.bytes > 0
              ? '网络中断（已下载 $percent%） · 可继续'
              : '网络异常 · 可重试',
        DownloadPhase.invalid => '需重新下载',
        DownloadPhase.storageError => '写入失败 · 可重试',
        DownloadPhase.idle => '更新详情与下载',
      };
    }
    final last = update.lastCheck;
    final checkedSuffix = last == null
        ? ''
        : ' · 上次检查 ${formatUpdateTime(last)}';
    if (update.hasBadge && manifest != null) {
      return '更新详情与下载';
    }
    return switch (update.status) {
      UpdateStatus.loading => '正在读取更新状态…',
      UpdateStatus.unconfigured => '当前构建未启用应用内更新',
      UpdateStatus.idle =>
        last == null ? null : '上次检查 ${formatUpdateTime(last)}',
      UpdateStatus.checking => '核对更新清单',
      UpdateStatus.current => '当前已是最新版本$checkedSuffix',
      UpdateStatus.available => update.skipped ? null : '更新详情',
      UpdateStatus.networkError => '网络异常$checkedSuffix',
      UpdateStatus.invalid => '更新清单校验未通过',
      UpdateStatus.incompatible =>
        update.manifest == null
            ? '发现新版本，但当前系统版本暂不兼容'
            : '新版本 ${update.manifest!.versionName} 需要 Android API ${update.manifest!.minSdk}（当前 API ${update.sdk}）',
      UpdateStatus.storageError => '更新记录读写失败',
    };
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider);
    final update = ref.watch(appUpdateProvider);
    final appearance = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, appearance);
    final colors = Theme.of(context).colorScheme;
    final downloadActive =
        update.status == UpdateStatus.available &&
        update.manifest != null &&
        update.download.active;
    final downloadPhase = downloadActive
        ? update.download.phase
        : DownloadPhase.idle;
    final installPhase = downloadPhase == DownloadPhase.ready
        ? update.install
        : InstallPhase.idle;
    final installBusy =
        downloadPhase == DownloadPhase.ready && installPhase.busy;
    final isDownloadError =
        downloadPhase == DownloadPhase.networkError ||
        downloadPhase == DownloadPhase.invalid ||
        downloadPhase == DownloadPhase.storageError ||
        (downloadPhase == DownloadPhase.ready &&
            (installPhase == InstallPhase.denied ||
                installPhase == InstallPhase.unavailable));
    final canCheck =
        !_actionBusy &&
        (downloadActive ||
            (update.status != UpdateStatus.loading &&
                update.status != UpdateStatus.unconfigured &&
                update.status != UpdateStatus.checking));
    final canToggleAuto =
        !_actionBusy &&
        update.status != UpdateStatus.loading &&
        update.status != UpdateStatus.unconfigured;
    final autoValue = update.status == UpdateStatus.unconfigured
        ? false
        : update.autoEnabled;
    final autoSummary = update.status == UpdateStatus.unconfigured
        ? null
        : autoValue
        ? '前台启动或恢复时检查'
        : '仅手动检查';
    final showRestore =
        !downloadActive &&
        update.status != UpdateStatus.loading &&
        update.status != UpdateStatus.unconfigured &&
        (update.skipped || update.skippedCode != null);
    final skippedLabel =
        update.skippedName ??
        update.manifest?.versionName ??
        (update.skippedCode == null ? '' : '${update.skippedCode}');
    final showArchive =
        update.status == UpdateStatus.unconfigured ||
        update.status == UpdateStatus.networkError ||
        update.status == UpdateStatus.invalid ||
        update.status == UpdateStatus.incompatible;
    final isErrorStatus =
        update.status == UpdateStatus.networkError ||
        update.status == UpdateStatus.invalid ||
        update.status == UpdateStatus.storageError;
    const rowInsets = EdgeInsets.symmetric(
      horizontal: 18,
      vertical: AppSpace.sm,
    );
    final accent = policy.highContrast
        ? colors.onSurface
        : AppSurface.textAccent(colors);
    final secondary = policy.highContrast
        ? colors.onSurface
        : colors.onSurfaceVariant;
    final theme = MiuixTheme.of(context);
    final margin = AppLayout.pageHorizontalInset(
      MediaQuery.sizeOf(context).width,
    );
    Widget rowDivider() => Divider(
      height: 0,
      thickness: 0.5,
      indent: 53,
      endIndent: 18,
      color: colors.outlineVariant,
    );
    Widget leading(Widget child) => SizedBox(
      width: 27,
      child: Align(alignment: Alignment.centerLeft, child: child),
    );
    Widget heading(String text) => Semantics(
      header: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        alignment: Alignment.centerLeft,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
    final checkIcon =
        update.status == UpdateStatus.checking ||
            downloadPhase == DownloadPhase.downloading ||
            downloadPhase == DownloadPhase.verifying ||
            installBusy
        ? (policy.reducedMotion
              ? AppUpdateBadgeIcon(
                  size: 22,
                  icon: downloadActive ? AppIcons.download : AppIcons.refresh,
                  hasBadge: downloadActive,
                  color: accent,
                )
              : ExcludeSemantics(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: downloadPhase == DownloadPhase.downloading
                            ? downloadProgressFraction(
                                update.download,
                                update.manifest!.size,
                              )
                            : null,
                      ),
                    ),
                  ),
                ))
        : AppUpdateBadgeIcon(
            size: 22,
            icon: switch (downloadPhase) {
              DownloadPhase.paused => AppIcons.pause,
              DownloadPhase.ready => switch (installPhase) {
                InstallPhase.needsPermission => AppIcons.sliders,
                InstallPhase.denied ||
                InstallPhase.unavailable => AppIcons.info,
                InstallPhase.cancelled => AppIcons.download,
                _ => AppIcons.check,
              },
              DownloadPhase.networkError ||
              DownloadPhase.invalid ||
              DownloadPhase.storageError => AppIcons.download,
              _ => update.hasBadge ? AppIcons.download : AppIcons.refresh,
            },
            hasBadge: update.hasBadge,
            color: !canCheck
                ? colors.onSurfaceVariant
                : (isErrorStatus || isDownloadError)
                ? colors.error
                : accent,
          );
    return SettingsScaffold(
      title: '项目信息',
      compactHeader: true,
      contentPadding: EdgeInsets.fromLTRB(
        margin,
        AppSpace.sm,
        margin,
        AppSpace.lg,
      ),
      children: [
        Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: Image.asset(
                AppAssets.appIcon,
                key: const ValueKey('project-app-icon'),
                width: 92,
                height: 92,
                cacheWidth: 276,
                semanticLabel: '应用图标',
              ),
            ),
            const SizedBox(height: 9),
            Text(
              info.asData?.value.name ?? AppIdentity.displayName,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                fontSize: 27,
                height: 36 / 27,
              ),
            ),
            const SizedBox(height: 3),
            info.when(
              data: (value) => Text(
                '版本 ${value.version} (${value.build})',
                key: const ValueKey('project-version'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppType.control,
                  height: 1.4,
                  color: secondary,
                ),
              ),
              loading: () => const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(appInfoProvider),
                child: const Text('重新读取版本信息'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.comfortable),
        heading('应用更新'),
        const SizedBox(height: 10),
        QuietCard(
          key: const ValueKey('project-card-updates'),
          child: MiuixTheme(
            data: theme.copyWith(
              textStyles: theme.textStyles.copy(
                headline1: theme.textStyles.headline1.copyWith(
                  fontSize: AppType.body,
                ),
                body2: theme.textStyles.body2.copyWith(
                  fontSize: AppType.secondary,
                ),
              ),
            ),
            child: Column(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 58),
                  child: AppArrowPreference(
                    key: const ValueKey('project-update-check'),
                    title: _checkTitle(update),
                    summary: _checkSummary(update),
                    insideMargin: rowInsets,
                    enabled: canCheck,
                    startAction: leading(checkIcon),
                    onClick: canCheck ? () => _onUpdateCheckTap(update) : null,
                  ),
                ),
                rowDivider(),
                Semantics(
                  container: true,
                  excludeSemantics: true,
                  label: autoSummary == null
                      ? '自动检查更新'
                      : '自动检查更新\n$autoSummary',
                  toggled: autoValue,
                  enabled: canToggleAuto,
                  onTap: canToggleAuto
                      ? () => _setAutoUpdate(!autoValue)
                      : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 72),
                    child: MiuixSwitchPreference(
                      key: const ValueKey('project-update-auto'),
                      insideMargin: rowInsets,
                      title: '自动检查更新',
                      summary: autoSummary,
                      startAction: leading(
                        AppIcon(
                          AppIcons.sync,
                          size: 22,
                          color: canToggleAuto
                              ? accent
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      value: autoValue,
                      enabled: canToggleAuto,
                      onChanged: _setAutoUpdate,
                    ),
                  ),
                ),
                if (showRestore) ...[
                  rowDivider(),
                  AppArrowPreference(
                    insideMargin: rowInsets,
                    key: const ValueKey('project-update-restore'),
                    title: '恢复已跳过版本提醒',
                    summary: skippedLabel.isEmpty
                        ? '重新接收已跳过版本的更新提醒'
                        : '版本 $skippedLabel',
                    enabled:
                        !_actionBusy && update.status != UpdateStatus.checking,
                    startAction: leading(
                      const AppIcon(AppIcons.refresh, size: 22),
                    ),
                    onClick:
                        !_actionBusy && update.status != UpdateStatus.checking
                        ? _restoreSkipped
                        : null,
                  ),
                ],
                if (showArchive) ...[
                  rowDivider(),
                  AppArrowPreference(
                    insideMargin: rowInsets,
                    key: const ValueKey('project-update-archive'),
                    title: '打开 GitHub 发布页',
                    summary: '历史版本与发布说明',
                    enabled: !_actionBusy,
                    startAction: leading(
                      const AppIcon(AppIcons.globe, size: 22),
                    ),
                    onClick: !_actionBusy ? _openArchive : null,
                  ),
                ],
                if (update.debug) ...[
                  rowDivider(),
                  Padding(
                    key: const ValueKey('project-update-debug-notice'),
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        border: Border.all(
                          color: policy.highContrast
                              ? colors.outline
                              : colors.outlineVariant,
                          width: policy.highContrast ? 1 : 0.6,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: AppIcon(
                                AppIcons.info,
                                size: AppControl.icon,
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Text(
                                '调试包 · 仅适用调试版更新',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: colors.onSecondaryContainer,
                                      height: 1.4,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (info.asData case final data?) ...[
                  rowDivider(),
                  Material(
                    type: MaterialType.transparency,
                    child: ExpansionTileTheme(
                      data: const ExpansionTileThemeData(
                        shape: Border(),
                        collapsedShape: Border(),
                      ),
                      child: ListTileTheme.merge(
                        minTileHeight: 58,
                        child: AppExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                          ),
                          title: Row(
                            children: [
                              AppIcon(
                                AppIcons.code,
                                size: 22,
                                color: secondary,
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Text(
                                  '构建信息',
                                  style: TextStyle(
                                    color: colors.onSurface,
                                    fontSize: AppType.body,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(AppSpace.lg),
                              child: Text(
                                '${data.value.buildType}\n${data.value.sourceLabel}',
                                key: const ValueKey('project-build-identity'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: secondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        if (TestDiagnostics.available) ...[
          heading('测试工具'),
          const SizedBox(height: AppSpace.xs),
          settingsGroup([
            AppArrowPreference(
              title: '测试诊断',
              summary: '导入与播放准备记录',
              onClick: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TestDiagnosticsPage(),
                ),
              ),
            ),
          ]),
        ],
        heading('开发者信息'),
        const SizedBox(height: AppSpace.xs),
        _ProjectLink(
          id: 'developer',
          title: developerName,
          subtitle: '@$developerLogin',
          icon: ClipOval(
            child: Image.asset(
              AppAssets.developerAvatar,
              key: const ValueKey('developer-avatar'),
              width: 40,
              height: 40,
              cacheWidth: 120,
              excludeFromSemantics: true,
            ),
          ),
          onTap: () => _open('developer'),
        ),
        const SizedBox(height: AppSpace.sm),
        const _ToolGrid(),
        const SizedBox(height: AppSpace.sm),
        heading('项目仓库'),
        const SizedBox(height: AppSpace.xs),
        _ProjectLink(
          id: 'repository',
          title: 'bucm-campus-prototype',
          subtitle: 'GitHub',
          icon: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.small),
            ),
            child: AppIcon(
              AppIcons.globe,
              color: policy.highContrast
                  ? colors.onSurface
                  : AppSurface.textAccent(colors, onContainer: true),
            ),
          ),
          onTap: () => _open('repository'),
        ),
        const SizedBox(height: 6),
        Text(
          '非官方校园课表应用',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppType.secondary,
            height: 24 / AppType.secondary,
            color: secondary,
          ),
        ),
      ],
    );
  }
}

class _ProjectLink extends StatelessWidget {
  const _ProjectLink({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String id, title, subtitle;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final secondary = MediaQuery.highContrastOf(context)
        ? colors.onSurface
        : colors.onSurfaceVariant;
    return QuietCard(
      key: ValueKey('project-card-$id'),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: AppSpace.sm,
            ),
            child: Row(
              children: [
                icon,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 1,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: id == 'developer'
                              ? AppType.title
                              : AppType.control,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: AppType.label,
                          height: 1.3,
                          color: secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                AppIcon(
                  AppIcons.chevronRight,
                  size: AppControl.icon,
                  color: secondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolGrid extends StatelessWidget {
  const _ToolGrid();

  @override
  Widget build(BuildContext context) {
    final fontSize = MediaQuery.textScalerOf(context).scale(AppType.body);
    return LayoutBuilder(
      builder: (context, bounds) {
        final half = (bounds.maxWidth - AppSpace.md) / 2;
        // Allow for the widest wordmark, its logo and horizontal insets.
        final width = half >= 76 + 5 * fontSize ? half : bounds.maxWidth;
        return Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          children: [
            for (final (id, title, asset, size) in const [
              ('chatgpt', 'ChatGPT', AppAssets.chatGptIcon, 28.0),
              ('gemini', 'Gemini', AppAssets.geminiIcon, 28.0),
              ('deepseek', 'DeepSeek', AppAssets.deepSeekIcon, 30.0),
              ('minimax', 'MiniMax', AppAssets.miniMaxIcon, 28.0),
            ])
              SizedBox(
                width: width,
                child: QuietCard(
                  key: ValueKey('project-card-$id'),
                  cornerRadius: 18,
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: AppLayout.minTap,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: AppSpace.sm,
                    ),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 30,
                          child: Center(
                            child: Image.asset(
                              asset,
                              width: size,
                              height: size,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: AppType.body,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
