import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_update_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import '../common/app_update_sheet.dart';
import '../common/course_surface.dart';
import 'appearance_page.dart';
import 'privacy_data_page.dart';
import 'project_info_page.dart';
import 'settings_scaffold.dart';

/// Application appearance, data management, and project information.
class AppSettingsPage extends ConsumerWidget {
  const AppSettingsPage({
    super.key,
    required this.demo,
    required this.onScheduleCleared,
  });

  final bool demo;
  final VoidCallback onScheduleCleared;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final updateSummary = ref.watch(
      appUpdateProvider.select(
        (value) => (
          summary: appUpdateSettingsSummary(value),
          hasBadge: value.hasBadge,
        ),
      ),
    );
    return SettingsScaffold(
      title: '应用设置',
      children: [
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: EdgeInsets.zero,
          child: Column(
            children: [
              AppArrowPreference(
                key: const ValueKey('settings-appearance-entry'),
                title: '外观设置',
                summary: '主题、底栏与缩放',
                startAction: const AppIcon(AppIcons.palette),
                onClick: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AppearancePage(),
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 0.5,
                indent: AppSpace.comfortable,
                endIndent: AppSpace.comfortable,
                color: colors.outlineVariant,
              ),
              AppArrowPreference(
                key: const ValueKey('privacy-data-entry'),
                title: '隐私与数据',
                summary: '学校会话与本地课表',
                startAction: const AppIcon(AppIcons.sliders),
                onClick: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PrivacyDataPage(
                      demo: demo,
                      onScheduleCleared: onScheduleCleared,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: EdgeInsets.zero,
          child: AppArrowPreference(
            key: const ValueKey('project-info-entry'),
            title: '项目信息',
            summary: updateSummary.summary,
            startAction: AppUpdateBadgeIcon(
              icon: AppIcons.info,
              hasBadge: updateSummary.hasBadge,
              badgeKey: const ValueKey('settings-project-info-badge'),
            ),
            onClick: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProjectInfoPage()),
            ),
          ),
        ),
      ],
    );
  }
}
