import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_update_controller.dart';
import '../../application/appearance_controller.dart';
import '../../config/runtime_config.dart';
import '../../design/app_tokens.dart';
import '../../platform/app_platform.dart';
import '../../platform/test_diagnostics.dart';
import '../common/acrylic_surface.dart';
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

  String _checkSummary(AppUpdateState update) {
    final manifest = update.manifest;
    if (update.status == UpdateStatus.available &&
        manifest != null &&
        update.download.active) {
      final percent = downloadProgressPercent(update.download, manifest.size);
      final downloaded = formatUpdateSize(update.download.bytes);
      final total = formatUpdateSize(manifest.size);
      return switch (update.download.phase) {
        DownloadPhase.downloading =>
          '已下载 $downloaded / $total（$percent%），轻点查看进度',
        DownloadPhase.paused => '已暂停在 $downloaded / $total（$percent%），轻点继续或取消',
        DownloadPhase.verifying => '正在核对安装包完整性，轻点查看状态',
        DownloadPhase.ready => switch (update.install) {
          InstallPhase.idle => '安装包已校验完成，轻点确认安装或清理',
          InstallPhase.checking => '正在安装前复验安装包完整性，轻点查看状态',
          InstallPhase.needsPermission => '需在系统设置允许本应用安装更新，轻点查看说明并授权',
          InstallPhase.authorizing => '正在系统设置处理安装权限，轻点查看状态',
          InstallPhase.denied => '尚未获得系统安装权限，轻点重试授权或改用浏览器下载',
          InstallPhase.authorized => '已授予系统安装权限，轻点打开并再次确认安装',
          InstallPhase.installing => '已交由系统安装器处理，轻点查看状态',
          InstallPhase.cancelled => '上次安装未完成，已下载安装包仍保留，轻点继续安装',
          InstallPhase.unavailable => '当前无法调起系统安装器，轻点重试或使用浏览器下载',
        },
        DownloadPhase.networkError =>
          update.download.bytes > 0
              ? '网络中断（已下载 $percent%），轻点打开并继续重试'
              : '网络连接中断，轻点打开重试或改用浏览器下载',
        DownloadPhase.invalid => '安装包校验未通过，轻点打开并重新下载',
        DownloadPhase.storageError => '本地存储写入失败，轻点查看详情并重试',
        DownloadPhase.idle => '轻点查看更新详情与下载方式',
      };
    }
    final last = update.lastCheck;
    final checkedSuffix = last == null
        ? ''
        : ' · 上次检查 ${formatUpdateTime(last)}';
    if (update.hasBadge && manifest != null) {
      return '轻点查看更新详情与下载方式';
    }
    return switch (update.status) {
      UpdateStatus.loading => '正在读取更新状态…',
      UpdateStatus.unconfigured => '当前构建未启用应用内更新，可前往下方 GitHub 发布页查看',
      UpdateStatus.idle =>
        last == null ? '轻点手动检查新版本' : '上次检查 ${formatUpdateTime(last)}',
      UpdateStatus.checking => '正在核对更新清单，请稍候…',
      UpdateStatus.current => '当前已是最新版本$checkedSuffix',
      UpdateStatus.available =>
        update.skipped
            ? '已跳过版本 ${update.skippedName ?? update.manifest?.versionName ?? ''}，轻点重新检查'
            : '轻点查看更新详情',
      UpdateStatus.networkError => '检查失败（网络异常），轻点重试$checkedSuffix',
      UpdateStatus.invalid => '更新清单校验未通过，轻点重试',
      UpdateStatus.incompatible =>
        update.manifest == null
            ? '发现新版本，但当前系统版本暂不兼容'
            : '新版本 ${update.manifest!.versionName} 需要 Android API ${update.manifest!.minSdk}（当前 API ${update.sdk}）',
      UpdateStatus.storageError => '本地更新记录读写失败，轻点重试',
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
        ? '当前构建未启用应用内更新'
        : autoValue
        ? '前台启动或恢复时自动检查（异常静默）'
        : '仅在手动点击检查更新时联网核对';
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
    Widget rowDivider() => Divider(
      height: 1,
      thickness: 0.5,
      indent: AppSpace.comfortable,
      endIndent: AppSpace.comfortable,
      color: colors.outlineVariant,
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.sm,
        AppSpace.sm,
        AppSpace.sm,
        AppSpace.control,
      ),
      child: Text(text, style: TextStyle(color: colors.onSurfaceVariant)),
    );
    Widget brandLogo(String asset) =>
        Image.asset(asset, width: 28, height: 28, excludeFromSemantics: true);
    return SettingsScaffold(
      title: '项目信息',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset(
                  AppAssets.appIcon,
                  key: const ValueKey('project-app-icon'),
                  width: 112,
                  height: 112,
                  cacheWidth: 336,
                  semanticLabel: '应用图标',
                ),
              ),
              const SizedBox(height: 20),
              Text(
                info.asData?.value.name ?? AppIdentity.displayName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              if (info.asData case final data?)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.xl,
                    vertical: AppSpace.xs,
                  ),
                  child: Text(
                    '${data.value.buildType}\n${data.value.sourceLabel}',
                    key: const ValueKey('project-build-identity'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
              info.when(
                data: (value) => Text(
                  '版本 ${value.version} (${value.build})',
                  key: const ValueKey('project-version'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                loading: () => const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(appInfoProvider),
                  child: const Text('重新读取版本信息'),
                ),
              ),
            ],
          ),
        ),
        heading('应用更新'),
        settingsGroup([
          AppArrowPreference(
            key: const ValueKey('project-update-check'),
            title: _checkTitle(update),
            summary: _checkSummary(update),
            enabled: canCheck,
            startAction:
                update.status == UpdateStatus.checking ||
                    downloadPhase == DownloadPhase.downloading ||
                    downloadPhase == DownloadPhase.verifying ||
                    installBusy
                ? (policy.reducedMotion
                      ? AppUpdateBadgeIcon(
                          icon: downloadActive
                              ? AppIcons.download
                              : AppIcons.refresh,
                          hasBadge: downloadActive,
                          color: colors.primary,
                        )
                      : ExcludeSemantics(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value:
                                    downloadPhase == DownloadPhase.downloading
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
                      _ =>
                        update.hasBadge ? AppIcons.download : AppIcons.refresh,
                    },
                    hasBadge: update.hasBadge,
                    color: !canCheck
                        ? colors.onSurfaceVariant
                        : (isErrorStatus || isDownloadError)
                        ? colors.error
                        : update.hasBadge
                        ? colors.primary
                        : null,
                  ),
            onClick: canCheck ? () => _onUpdateCheckTap(update) : null,
          ),
          rowDivider(),
          Semantics(
            container: true,
            excludeSemantics: true,
            label: '自动检查更新\n$autoSummary',
            toggled: autoValue,
            enabled: canToggleAuto,
            onTap: canToggleAuto ? () => _setAutoUpdate(!autoValue) : null,
            child: MiuixSwitchPreference(
              key: const ValueKey('project-update-auto'),
              title: '自动检查更新',
              summary: autoSummary,
              startAction: AppIcon(
                AppIcons.sync,
                color: canToggleAuto ? null : colors.onSurfaceVariant,
              ),
              value: autoValue,
              enabled: canToggleAuto,
              onChanged: _setAutoUpdate,
            ),
          ),
          if (showRestore) ...[
            rowDivider(),
            AppArrowPreference(
              key: const ValueKey('project-update-restore'),
              title: '恢复已跳过版本提醒',
              summary: skippedLabel.isEmpty
                  ? '重新接收已跳过版本的更新提醒'
                  : '已跳过 $skippedLabel，轻点恢复提醒',
              enabled: !_actionBusy && update.status != UpdateStatus.checking,
              startAction: const AppIcon(AppIcons.refresh),
              onClick: !_actionBusy && update.status != UpdateStatus.checking
                  ? _restoreSkipped
                  : null,
            ),
          ],
          if (showArchive) ...[
            rowDivider(),
            AppArrowPreference(
              key: const ValueKey('project-update-archive'),
              title: '打开 GitHub 发布页',
              summary: update.status == UpdateStatus.unconfigured
                  ? '当前构建未启用更新，可前往浏览器查看公开发布'
                  : '在浏览器查看历史版本与发布说明',
              enabled: !_actionBusy,
              startAction: const AppIcon(AppIcons.globe),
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
                          '调试构建提醒：当前为调试包，仅检查调试构建更新，与正式发布包相互独立。',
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
        ]),
        if (TestDiagnostics.available) heading('测试工具'),
        if (TestDiagnostics.available)
          settingsGroup([
            AppArrowPreference(
              title: '测试诊断',
              summary: '查看、复制或清空本次导入记录',
              onClick: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TestDiagnosticsPage(),
                ),
              ),
            ),
          ]),
        heading('开发者信息'),
        _ProjectCard(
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
        _ProjectCard(
          id: 'chatgpt',
          title: 'ChatGPT',
          icon: brandLogo(AppAssets.chatGptIcon),
        ),
        const SizedBox(height: AppSpace.sm),
        _ProjectCard(
          id: 'gemini',
          title: 'Gemini',
          icon: brandLogo(AppAssets.geminiIcon),
        ),
        const SizedBox(height: AppSpace.md),
        heading('项目仓库'),
        _ProjectCard(
          id: 'repository',
          title: 'bucm-campus-prototype',
          subtitle: 'GitHub',
          icon: const AppIcon(AppIcons.globe),
          onTap: () => _open('repository'),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: AppSpace.lg,
          ),
          child: Text('非官方校园课表应用', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.id,
    required this.title,
    required this.icon,
    this.subtitle,
    this.onTap,
  });

  final String id, title;
  final String? subtitle;
  final Widget icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AcrylicSurface(
      key: ValueKey('project-card-$id'),
      radius: AppRadius.card,
      blurKey: ValueKey('project-card-blur-$id'),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minTileHeight: AppLayout.minTap,
          minVerticalPadding: AppSpace.sm,
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
          leading: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.small),
            ),
            child: IconTheme.merge(
              data: IconThemeData(color: colors.onPrimaryContainer),
              child: icon,
            ),
          ),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle!),
          trailing: onTap == null ? null : const AppIcon(AppIcons.chevronRight),
          onTap: onTap,
        ),
      ),
    );
  }
}
