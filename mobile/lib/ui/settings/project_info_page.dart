import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/runtime_config.dart';
import '../../design/app_tokens.dart';
import '../../platform/app_platform.dart';
import '../../platform/test_diagnostics.dart';
import '../common/acrylic_surface.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import 'settings_scaffold.dart';
import 'test_diagnostics_page.dart';

const developerName = 'Muzhi';
const developerLogin = 'zhihaorao8-web';

class ProjectInfoPage extends ConsumerWidget {
  const ProjectInfoPage({super.key});
  Future<void> open(BuildContext context, String target) async {
    try {
      await openProjectLink(target);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法打开链接')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(appInfoProvider);
    final colors = Theme.of(context).colorScheme;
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
          onTap: () => open(context, 'developer'),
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
          onTap: () => open(context, 'repository'),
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
