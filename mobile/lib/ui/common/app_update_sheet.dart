import 'dart:async';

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
import 'app_info_disclosure.dart';
import 'app_theme.dart';
import 'course_surface.dart';
import 'visual_policy.dart';

final _openUpdateSheets = Expando<bool>('appUpdateSheetOpen');

bool isAppUpdateSheetOpen(BuildContext context) {
  final navigator = Navigator.maybeOf(context);
  return navigator != null && _openUpdateSheets[navigator] == true;
}

double? downloadProgressFraction(UpdateDownload download, int totalBytes) {
  if (totalBytes <= 0) return null;
  return (download.bytes / totalBytes).clamp(0.0, 1.0);
}

int downloadProgressPercent(UpdateDownload download, int totalBytes) {
  final fraction = downloadProgressFraction(download, totalBytes);
  if (fraction == null) return 0;
  return (fraction * 100).floor().clamp(0, 100);
}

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
  final manifest = state.manifest;
  if (state.status == UpdateStatus.available &&
      manifest != null &&
      state.download.active) {
    final percent = downloadProgressPercent(state.download, manifest.size);
    return switch (state.download.phase) {
      DownloadPhase.downloading => '正在下载 ${manifest.versionName}（$percent%）',
      DownloadPhase.paused => '下载已暂停（$percent%）',
      DownloadPhase.verifying => '正在校验安装包…',
      DownloadPhase.ready => switch (state.install) {
        InstallPhase.idle => '安装包已校验，可确认安装（${manifest.versionName}）',
        InstallPhase.checking => '正在复验安装包…',
        InstallPhase.needsPermission => '需要系统安装授权（${manifest.versionName}）',
        InstallPhase.authorizing => '正在前往系统授权…',
        InstallPhase.denied => '未授予安装权限（${manifest.versionName}）',
        InstallPhase.authorized => '已获授权，待确认安装（${manifest.versionName}）',
        InstallPhase.installing => '正在打开系统安装器…',
        InstallPhase.cancelled => '安装未完成，可继续安装（${manifest.versionName}）',
        InstallPhase.unavailable => '系统安装暂不可用',
      },
      DownloadPhase.networkError =>
        state.download.bytes > 0 ? '下载中断，可继续（$percent%）' : '下载中断，可重试',
      DownloadPhase.storageError => '下载失败（存储异常）',
      DownloadPhase.invalid => '安装包校验失败，需重下',
      DownloadPhase.idle => '发现新版本 ${manifest.versionName}',
    };
  }
  if (state.hasBadge && manifest != null) {
    return '发现新版本 ${manifest.versionName}';
  }
  return switch (state.status) {
    UpdateStatus.loading => '版本信息与更新',
    UpdateStatus.unconfigured => '未启用应用内更新',
    UpdateStatus.idle => '版本信息与更新',
    UpdateStatus.checking => '正在检查更新',
    UpdateStatus.current => '已是最新版本',
    UpdateStatus.available =>
      state.skipped
          ? '已跳过 ${state.skippedName ?? manifest?.versionName ?? '新版本'}'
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
  final wasActiveOnOpen = initial.download.active;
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
        !wasActiveOnOpen &&
        !restoredInSheet) {
      final latest = container.read(appUpdateProvider);
      if (latest.status == UpdateStatus.available &&
          !latest.download.active &&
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
  bool _pauseRequested = false;
  DownloadPhase? _startRequestedPhase;
  InstallPhase? _installRequestedPhase;
  InstallPhase? _authorizeRequestedPhase;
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

  void _startDownload() {
    final current = ref.read(appUpdateProvider);
    if (_busy || !_isCurrentTarget(current)) return;
    final phase = current.download.phase;
    if (phase == DownloadPhase.downloading ||
        phase == DownloadPhase.verifying ||
        phase == DownloadPhase.ready ||
        _startRequestedPhase == phase) {
      return;
    }
    widget.onExplicitAction();
    setState(() {
      _startRequestedPhase = phase;
      _pauseRequested = false;
      _inlineError = null;
    });
    unawaited(() async {
      try {
        await ref.read(appUpdateProvider.notifier).startDownload();
      } catch (_) {
        // Download errors are published via AppUpdateState.download.phase.
      } finally {
        if (mounted && _startRequestedPhase == phase) {
          setState(() => _startRequestedPhase = null);
        }
      }
    }());
  }

  void _pauseDownload() {
    final current = ref.read(appUpdateProvider);
    if (_busy ||
        _pauseRequested ||
        !_isCurrentTarget(current) ||
        current.download.phase != DownloadPhase.downloading) {
      return;
    }
    widget.onExplicitAction();
    setState(() {
      _pauseRequested = true;
      _inlineError = null;
    });
    ref.read(appUpdateProvider.notifier).pauseDownload();
  }

  void _installUpdate() {
    final current = ref.read(appUpdateProvider);
    if (_busy ||
        !_isCurrentTarget(current) ||
        current.download.phase != DownloadPhase.ready) {
      return;
    }
    final install = current.install;
    if (install.busy ||
        install == InstallPhase.needsPermission ||
        install == InstallPhase.denied ||
        _installRequestedPhase == install) {
      return;
    }
    widget.onExplicitAction();
    setState(() {
      _installRequestedPhase = install;
      _inlineError = null;
    });
    unawaited(() async {
      try {
        await ref.read(appUpdateProvider.notifier).installUpdate();
      } catch (_) {
        // Install results are published via AppUpdateState.install / download.
      } finally {
        if (mounted && _installRequestedPhase == install) {
          setState(() => _installRequestedPhase = null);
        }
      }
    }());
  }

  void _openInstallSettings() {
    final current = ref.read(appUpdateProvider);
    if (_busy ||
        !_isCurrentTarget(current) ||
        current.download.phase != DownloadPhase.ready) {
      return;
    }
    final install = current.install;
    if ((install != InstallPhase.needsPermission &&
            install != InstallPhase.denied) ||
        _authorizeRequestedPhase == install) {
      return;
    }
    widget.onExplicitAction();
    setState(() {
      _authorizeRequestedPhase = install;
      _inlineError = null;
    });
    unawaited(() async {
      try {
        await ref.read(appUpdateProvider.notifier).openInstallSettings();
      } catch (_) {
        // Authorization results are published via AppUpdateState.install.
      } finally {
        if (mounted && _authorizeRequestedPhase == install) {
          setState(() => _authorizeRequestedPhase = null);
        }
      }
    }());
  }

  Future<void> _cancelDownload({bool cleanup = false}) async {
    final current = ref.read(appUpdateProvider);
    if (_busy ||
        !_isCurrentTarget(current) ||
        !current.download.active ||
        (current.download.phase == DownloadPhase.ready &&
            current.install.busy)) {
      return;
    }
    setState(() {
      _busy = true;
      _inlineError = null;
    });
    try {
      await ref.read(appUpdateProvider.notifier).cancelDownload();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _inlineError = cleanup ? '未能清理已下载的安装包，请重试。' : '未能取消下载，请重试。';
        });
      }
      return;
    }
    if (!mounted) return;
    widget.onExplicitAction();
    setState(() {
      _busy = false;
      _startRequestedPhase = null;
      _installRequestedPhase = null;
      _authorizeRequestedPhase = null;
      _pauseRequested = false;
    });
    if (cleanup) {
      _notifyParent('已清理已下载的安装包');
    }
  }

  Future<void> _openRelease() async {
    final current = ref.read(appUpdateProvider);
    if (_busy ||
        !_isCurrentTarget(current) ||
        (current.download.phase == DownloadPhase.ready &&
            current.install.busy)) {
      return;
    }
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
    final current = ref.read(appUpdateProvider);
    if (_busy || !_isCurrentTarget(current) || current.download.active) return;
    widget.onExplicitAction();
    ref.read(appUpdateProvider.notifier).later();
    Navigator.of(context).pop();
  }

  Future<void> _skipVersion(UpdateManifest manifest) async {
    final current = ref.read(appUpdateProvider);
    if (_busy || !_isCurrentTarget(current) || current.download.active) return;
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
    final current = ref.read(appUpdateProvider);
    if (_busy || !_isCurrentTarget(current) || current.download.active) return;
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
    final download = matchesManifest ? update.download : const UpdateDownload();
    final phase = download.phase;
    final install = matchesManifest && phase == DownloadPhase.ready
        ? update.install
        : InstallPhase.idle;
    final installBusy = phase == DownloadPhase.ready && install.busy;
    if (phase != DownloadPhase.downloading && _pauseRequested) {
      _pauseRequested = false;
    }
    if (_startRequestedPhase != null && phase != _startRequestedPhase) {
      _startRequestedPhase = null;
    }
    if (_installRequestedPhase != null &&
        (phase != DownloadPhase.ready || install != _installRequestedPhase)) {
      _installRequestedPhase = null;
    }
    if (_authorizeRequestedPhase != null &&
        (phase != DownloadPhase.ready || install != _authorizeRequestedPhase)) {
      _authorizeRequestedPhase = null;
    }
    final canAct = !_busy && !stale && !checkingSame;
    final canStart = canAct && _startRequestedPhase != phase;
    final canPause = canAct && !_pauseRequested;
    final canInstall =
        canAct && !installBusy && _installRequestedPhase != install;
    final canAuthorize =
        canAct && !installBusy && _authorizeRequestedPhase != install;
    final canCleanup = canAct && !installBusy;
    final canBrowser = canAct && !installBusy;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screen = MediaQuery.sizeOf(context);
    final maxHeight = screen.height * 0.86;
    final compactHeight = screen.height < 520;
    final compactTitle =
        screen.width <= 360 &&
        MediaQuery.textScalerOf(context).scale(AppType.title) >= 25.5;
    final helperColor = policy.highContrast
        ? colors.onSurface
        : colors.onSurfaceVariant;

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

    Widget buildPair(Widget first, Widget second, bool stack) {
      if (stack) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            const SizedBox(height: AppSpace.sm),
            second,
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: first),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: second),
        ],
      );
    }

    Widget buildActions() => LayoutBuilder(
      builder: (context, constraints) {
        final scaledLabel = MediaQuery.textScalerOf(
          context,
        ).scale(AppType.label);
        final stackSecondary = constraints.maxWidth < 320 || scaledLabel > 18;

        switch (phase) {
          case DownloadPhase.idle:
            final laterButton = AppActionButton(
              key: const ValueKey('update-sheet-later'),
              label: '稍后提醒',
              icon: AppIcons.clock,
              outlined: true,
              expand: true,
              onPressed: canAct ? _deferLater : null,
            );
            final restore = update.skipped && matchesManifest;
            final secondaryStyle = TextButton.styleFrom(
              minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
              foregroundColor: helperColor,
            );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buildPair(
                  AppActionButton(
                    key: const ValueKey('update-sheet-start-download'),
                    label: '下载更新',
                    icon: AppIcons.download,
                    prominent: true,
                    expand: true,
                    onPressed: canStart ? _startDownload : null,
                  ),
                  laterButton,
                  stackSecondary,
                ),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  children: [
                    TextButton(
                      key: const ValueKey('update-sheet-download'),
                      style: secondaryStyle,
                      onPressed: canAct ? _openRelease : null,
                      child: const Text('浏览器下载'),
                    ),
                    TextButton(
                      key: ValueKey(
                        restore ? 'update-sheet-restore' : 'update-sheet-skip',
                      ),
                      style: secondaryStyle,
                      onPressed: !canAct
                          ? null
                          : restore
                          ? () => _restoreVersion(manifest)
                          : () => _skipVersion(manifest),
                      child: Text(restore ? '恢复此版本提醒' : '跳过此版本'),
                    ),
                  ],
                ),
              ],
            );
          case DownloadPhase.downloading:
            return buildPair(
              AppActionButton(
                key: const ValueKey('update-sheet-pause'),
                label: '暂停下载',
                icon: AppIcons.pause,
                expand: true,
                onPressed: canPause ? _pauseDownload : null,
              ),
              AppActionButton(
                key: const ValueKey('update-sheet-cancel'),
                label: '取消下载',
                icon: AppIcons.close,
                outlined: true,
                expand: true,
                onPressed: canAct ? () => _cancelDownload() : null,
              ),
              stackSecondary,
            );
          case DownloadPhase.paused:
            return buildPair(
              AppActionButton(
                key: const ValueKey('update-sheet-resume'),
                label: '继续下载',
                icon: AppIcons.play,
                prominent: true,
                expand: true,
                onPressed: canStart ? _startDownload : null,
              ),
              AppActionButton(
                key: const ValueKey('update-sheet-cancel'),
                label: '取消下载',
                icon: AppIcons.close,
                outlined: true,
                expand: true,
                onPressed: canAct ? () => _cancelDownload() : null,
              ),
              stackSecondary,
            );
          case DownloadPhase.verifying:
            return AppActionButton(
              key: const ValueKey('update-sheet-cancel'),
              label: '取消下载',
              icon: AppIcons.close,
              outlined: true,
              expand: true,
              onPressed: canAct ? () => _cancelDownload() : null,
            );
          case DownloadPhase.ready:
            final closeButton = AppActionButton(
              key: const ValueKey('update-sheet-done-close'),
              label: '关闭',
              icon: AppIcons.close,
              outlined: true,
              expand: true,
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            );
            final cleanupButton = AppActionButton(
              key: const ValueKey('update-sheet-cleanup'),
              label: '清理安装包',
              icon: AppIcons.trash,
              outlined: true,
              expand: true,
              onPressed: canCleanup
                  ? () => _cancelDownload(cleanup: true)
                  : null,
            );
            if (installBusy) {
              final busyButton = switch (install) {
                InstallPhase.checking => AppActionButton(
                  key: const ValueKey('update-sheet-install'),
                  label: '正在复验…',
                  icon: AppIcons.check,
                  prominent: true,
                  expand: true,
                  onPressed: null,
                ),
                InstallPhase.authorizing => AppActionButton(
                  key: const ValueKey('update-sheet-authorize'),
                  label: '等待系统授权…',
                  icon: AppIcons.sliders,
                  prominent: true,
                  expand: true,
                  onPressed: null,
                ),
                InstallPhase.installing => AppActionButton(
                  key: const ValueKey('update-sheet-install'),
                  label: '系统安装中…',
                  icon: AppIcons.download,
                  prominent: true,
                  expand: true,
                  onPressed: null,
                ),
                _ => AppActionButton(
                  key: const ValueKey('update-sheet-install'),
                  label: '确认安装',
                  icon: AppIcons.check,
                  prominent: true,
                  expand: true,
                  onPressed: null,
                ),
              };
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  busyButton,
                  const SizedBox(height: AppSpace.sm),
                  buildPair(cleanupButton, closeButton, stackSecondary),
                ],
              );
            }
            final needsAuthAction =
                install == InstallPhase.needsPermission ||
                install == InstallPhase.denied;
            final primaryAction = needsAuthAction
                ? AppActionButton(
                    key: const ValueKey('update-sheet-authorize'),
                    label: '前往系统授权',
                    icon: AppIcons.sliders,
                    prominent: true,
                    expand: true,
                    onPressed: canAuthorize ? _openInstallSettings : null,
                  )
                : AppActionButton(
                    key: const ValueKey('update-sheet-install'),
                    label: switch (install) {
                      InstallPhase.cancelled => '继续安装',
                      InstallPhase.unavailable => '重试安装',
                      _ => '确认安装',
                    },
                    icon: switch (install) {
                      InstallPhase.unavailable => AppIcons.refresh,
                      _ => AppIcons.check,
                    },
                    prominent: true,
                    expand: true,
                    onPressed: canInstall ? _installUpdate : null,
                  );
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                primaryAction,
                const SizedBox(height: AppSpace.sm),
                AppActionButton(
                  key: const ValueKey('update-sheet-download'),
                  label: '前往浏览器下载',
                  icon: AppIcons.globe,
                  expand: true,
                  onPressed: canBrowser ? _openRelease : null,
                ),
                const SizedBox(height: AppSpace.sm),
                buildPair(cleanupButton, closeButton, stackSecondary),
              ],
            );
          case DownloadPhase.networkError:
          case DownloadPhase.invalid:
          case DownloadPhase.storageError:
            final retryLabel = switch (phase) {
              DownloadPhase.networkError =>
                download.bytes > 0 ? '继续重试' : '重试下载',
              DownloadPhase.invalid => '重新下载',
              DownloadPhase.storageError => '重试下载',
              _ => '重试下载',
            };
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppActionButton(
                  key: const ValueKey('update-sheet-retry'),
                  label: retryLabel,
                  icon: AppIcons.refresh,
                  prominent: true,
                  expand: true,
                  onPressed: canStart ? _startDownload : null,
                ),
                const SizedBox(height: AppSpace.sm),
                buildPair(
                  AppActionButton(
                    key: const ValueKey('update-sheet-download'),
                    label: '前往浏览器下载',
                    icon: AppIcons.globe,
                    expand: true,
                    onPressed: canAct ? _openRelease : null,
                  ),
                  AppActionButton(
                    key: const ValueKey('update-sheet-cancel'),
                    label: '取消下载',
                    icon: AppIcons.close,
                    outlined: true,
                    expand: true,
                    onPressed: canAct ? () => _cancelDownload() : null,
                  ),
                  stackSecondary,
                ),
              ],
            );
        }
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
          text: '调试包 · 仅适用调试版更新',
          background: colors.secondaryContainer,
          foreground: colors.onSecondaryContainer,
          highContrast: policy.highContrast,
        ),
        const SizedBox(height: AppSpace.md),
      ],
      if (!stale && download.active) ...[
        _DownloadProgressCard(
          key: const ValueKey('update-sheet-download-card'),
          download: download,
          install: install,
          totalBytes: manifest.size,
          policy: policy,
          compactTitle: compactTitle,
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
              highContrast: policy.highContrast,
            ),
            if (update.currentVersion.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              _MetadataRow(
                label: '当前版本',
                value: update.currentVersion,
                highContrast: policy.highContrast,
              ),
            ],
            const SizedBox(height: AppSpace.sm),
            _MetadataRow(
              label: '发布时间',
              value: formatUpdateTime(manifest.publishedAt),
              tabular: true,
              highContrast: policy.highContrast,
            ),
            const SizedBox(height: AppSpace.sm),
            _MetadataRow(
              label: '安装包大小',
              value: formatUpdateSize(manifest.size),
              tabular: true,
              highContrast: policy.highContrast,
            ),
            const SizedBox(height: AppSpace.sm),
            _MetadataRow(
              label: '更新来源',
              value: formatUpdateSource(manifest),
              highContrast: policy.highContrast,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.lg),
      Text(
        '更新日志',
        style: theme.textTheme.titleSmall?.copyWith(color: helperColor),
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

    final sheetTitle = switch (phase) {
      DownloadPhase.downloading => compactTitle ? '正在下载' : '正在下载更新',
      DownloadPhase.paused => compactTitle ? '下载暂停' : '下载已暂停',
      DownloadPhase.verifying => compactTitle ? '正在校验' : '正在校验安装包',
      DownloadPhase.ready => switch (install) {
        InstallPhase.idle => compactTitle ? '已校验' : '安装包已校验',
        InstallPhase.checking => compactTitle ? '正在复验' : '正在复验安装包',
        InstallPhase.needsPermission => compactTitle ? '需要授权' : '需要安装授权',
        InstallPhase.authorizing => compactTitle ? '等待授权' : '等待系统授权',
        InstallPhase.denied => compactTitle ? '未获授权' : '未授予安装权限',
        InstallPhase.authorized => compactTitle ? '已获授权' : '已获安装授权',
        InstallPhase.installing => compactTitle ? '正在安装' : '正在打开安装器',
        InstallPhase.cancelled => compactTitle ? '安装取消' : '安装未完成',
        InstallPhase.unavailable => compactTitle ? '无法安装' : '系统安装不可用',
      },
      DownloadPhase.networkError ||
      DownloadPhase.storageError ||
      DownloadPhase.invalid => compactTitle ? '下载失败' : '下载未完成',
      DownloadPhase.idle =>
        update.skipped && matchesManifest
            ? (compactTitle ? '已跳过更新' : '新版本详情（已跳过）')
            : '发现新版本',
    };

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
                        Text(sheetTitle, style: theme.textTheme.titleLarge),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          '小杏er ${manifest.versionName}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: helperColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  const AppInfoDisclosure(
                    key: ValueKey('update-sheet-install-info'),
                    label: '安装说明',
                    content:
                        '安装包校验通过后，经本人确认再交由 Android 系统安装器升级。也可通过浏览器从官方发布页下载。',
                  ),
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
                const SizedBox(height: AppSpace.md),
                buildActions(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DownloadProgressCard extends StatelessWidget {
  const _DownloadProgressCard({
    super.key,
    required this.download,
    required this.install,
    required this.totalBytes,
    required this.policy,
    required this.compactTitle,
  });

  final UpdateDownload download;
  final InstallPhase install;
  final int totalBytes;
  final AppVisualPolicy policy;
  final bool compactTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final phase = download.phase;
    final fraction = downloadProgressFraction(download, totalBytes);
    final percent = downloadProgressPercent(download, totalBytes);
    final downloadedText = formatUpdateSize(download.bytes);
    final totalText = formatUpdateSize(totalBytes);
    final isReady = phase == DownloadPhase.ready;
    final installBusy = isReady && install.busy;
    final isInstallError =
        isReady &&
        (install == InstallPhase.denied || install == InstallPhase.unavailable);
    final isError =
        phase == DownloadPhase.networkError ||
        phase == DownloadPhase.storageError ||
        phase == DownloadPhase.invalid ||
        isInstallError;
    final isReadyAccent = isReady && !isError && !installBusy;

    final background = isError
        ? colors.errorContainer
        : colors.surfaceContainerHighest;
    final foreground = isError ? colors.onErrorContainer : colors.onSurface;
    final secondaryForeground = isError
        ? colors.onErrorContainer
        : (isReadyAccent || policy.highContrast)
        ? colors.onSurface
        : colors.onSurfaceVariant;
    final iconColor = isError
        ? colors.onErrorContainer
        : (isReady ||
              phase == DownloadPhase.downloading ||
              phase == DownloadPhase.verifying)
        ? colors.primary
        : foreground;
    final borderColor = isError
        ? (policy.highContrast
              ? colors.error
              : colors.error.withValues(alpha: 0.45))
        : isReadyAccent
        ? (policy.highContrast
              ? colors.primary
              : colors.primary.withValues(alpha: 0.55))
        : (policy.highContrast ? colors.outline : colors.outlineVariant);
    final borderWidth = policy.highContrast
        ? (isReadyAccent || isError ? 1.2 : 1.0)
        : (isReadyAccent || isError ? 0.9 : 0.6);

    final (icon, title, detail) = switch (phase) {
      DownloadPhase.downloading => (
        AppIcons.download,
        '下载进度',
        '可随时关闭此窗口，下载会继续进行；切到后台将自动暂停。',
      ),
      DownloadPhase.paused => (
        AppIcons.pause,
        compactTitle ? '已暂停' : '已保留下载进度',
        '可从当前进度继续下载，或取消并清理临时文件。',
      ),
      DownloadPhase.verifying => (
        AppIcons.check,
        compactTitle ? '核对文件' : '正在核对文件',
        '正在核对安装包大小、SHA-256 摘要与签名证书，请稍候…',
      ),
      DownloadPhase.ready => switch (install) {
        InstallPhase.idle => (
          AppIcons.check,
          '校验通过',
          compactTitle
              ? '可点「确认安装」升级，也可清理或稍后关闭。'
              : '已完成大小、摘要与证书校验。点击「确认安装」交由 Android 系统安装器升级，也可清理安装包或稍后关闭。',
        ),
        InstallPhase.checking => (
          AppIcons.check,
          compactTitle ? '复验文件' : '安装前复验',
          compactTitle
              ? '正在复验安装包，可随时关闭。'
              : '正在重新核对本地安装包的大小、摘要与签名，请稍候；此窗口可随时关闭。',
        ),
        InstallPhase.needsPermission => (
          AppIcons.sliders,
          compactTitle ? '安装授权' : '允许安装未知应用',
          compactTitle
              ? '仅用于安装小杏er更新，可取消或用浏览器。'
              : '仅用于调起 Android 系统安装器安装已校验的小杏er更新包。你可前往系统设置开启权限，也可取消并改用浏览器下载。',
        ),
        InstallPhase.authorizing => (
          AppIcons.sliders,
          compactTitle ? '系统授权中' : '正在前往系统设置',
          compactTitle
              ? '请在系统设置授权，返回后仍需确认安装。'
              : '请在系统设置中决定是否允许本应用安装更新，返回后仍需本人再次点击确认安装；可随时关闭此窗口。',
        ),
        InstallPhase.denied => (
          AppIcons.info,
          compactTitle ? '未授权' : '系统未授予权限',
          compactTitle
              ? '未获安装权限，可重试授权或改用浏览器。'
              : '未开启安装未知应用权限，未能拉起系统安装器。你可重试前往系统授权、改用浏览器下载或清理安装包。',
        ),
        InstallPhase.authorized => (
          AppIcons.check,
          compactTitle ? '权限就绪' : '安装权限已就绪',
          compactTitle
              ? '不会自动安装，请再次点「确认安装」升级。'
              : '系统安装权限已开启。出于安全原因不会自动安装，请再次点击「确认安装」由系统安装器完成升级。',
        ),
        InstallPhase.installing => (
          AppIcons.download,
          compactTitle ? '系统安装中' : '系统安装器处理中',
          compactTitle
              ? '已交由系统安装器处理，此窗口可随时关闭。'
              : '已将已校验的安装包交由 Android 系统安装器，请按系统提示确认；此窗口可随时关闭。',
        ),
        InstallPhase.cancelled => (
          AppIcons.info,
          compactTitle ? '文件已保留' : '已取消本次安装',
          compactTitle
              ? '安装未完成，可点「继续安装」或清理文件。'
              : '系统安装未完成，已校验的安装包仍保留在本地。你可点击「继续安装」，或清理安装包及关闭窗口。',
        ),
        InstallPhase.unavailable => (
          AppIcons.info,
          compactTitle ? '暂不可用' : '无法调起安装器',
          compactTitle
              ? '暂无法拉起安装器，可重试或改用浏览器。'
              : '当前系统环境暂无法拉起安装器。你可重试安装、改用浏览器打开官方发布页下载，或清理安装包。',
        ),
      },
      DownloadPhase.networkError => (
        AppIcons.info,
        compactTitle ? '网络中断' : '网络中断，下载暂停',
        download.bytes > 0
            ? '已保留进度 $downloadedText / $totalText（$percent%），重试后可断点续传，或改用浏览器下载。'
            : '未能连接更新源，请检查网络后重试，或改用浏览器下载。',
      ),
      DownloadPhase.invalid => (
        AppIcons.info,
        compactTitle ? '校验未通过' : '安装包校验未通过',
        '文件与签名清单不一致，重新下载将清除损坏文件并从头开始，也可改用浏览器下载。',
      ),
      DownloadPhase.storageError => (
        AppIcons.info,
        compactTitle ? '存储失败' : '存储写入失败',
        '请确认设备存储空间充足后重试，或取消并改用浏览器下载。',
      ),
      DownloadPhase.idle => (AppIcons.download, '', ''),
    };

    final showProgressBar =
        phase == DownloadPhase.downloading ||
        phase == DownloadPhase.paused ||
        phase == DownloadPhase.verifying ||
        installBusy;
    final indeterminateProgress =
        phase == DownloadPhase.verifying || installBusy;
    final showNumericReadout =
        phase == DownloadPhase.downloading ||
        phase == DownloadPhase.paused ||
        phase == DownloadPhase.ready;

    Widget progressBar(double? value) => LinearProgressIndicator(
      key: const ValueKey('update-sheet-progress-bar'),
      minHeight: 6,
      value: value,
      color: phase == DownloadPhase.paused
          ? (policy.highContrast ? colors.onSurface : colors.secondary)
          : colors.primary,
      backgroundColor: policy.highContrast
          ? colors.surface
          : colors.surfaceContainerLow,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.section),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AppIcon(icon, size: AppControl.icon, color: iconColor),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
                if (phase == DownloadPhase.downloading ||
                    phase == DownloadPhase.paused) ...[
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    '$percent%',
                    key: const ValueKey('update-sheet-download-percent'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontFeatures: tabularTime,
                    ),
                  ),
                ],
              ],
            ),
            if (showProgressBar) ...[
              const SizedBox(height: AppSpace.md),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpace.xs),
                  child: indeterminateProgress || fraction == null
                      ? progressBar(policy.reducedMotion ? 1.0 : null)
                      : TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: fraction),
                          duration: policy.reducedMotion
                              ? Duration.zero
                              : AppMotion.contentEnter,
                          curve: AppMotion.fluidCurve,
                          builder: (context, value, _) => progressBar(value),
                        ),
                ),
              ),
            ],
            if (showNumericReadout) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                phase == DownloadPhase.ready
                    ? '已校验 $totalText'
                    : '$downloadedText / $totalText',
                key: const ValueKey('update-sheet-download-bytes'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondaryForeground,
                  fontFeatures: tabularTime,
                ),
              ),
            ],
            const SizedBox(height: AppSpace.xs),
            Text(
              detail,
              key: const ValueKey('update-sheet-download-detail'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: secondaryForeground,
                height: 1.45,
                fontFeatures: tabularTime,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.label,
    required this.value,
    this.tabular = false,
    this.highContrast = false,
  });

  final String label;
  final String value;
  final bool tabular;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      color: highContrast ? colors.onSurface : colors.onSurfaceVariant,
    );
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurface,
      fontWeight: FontWeight.w500,
      fontFeatures: tabular ? tabularTime : null,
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
