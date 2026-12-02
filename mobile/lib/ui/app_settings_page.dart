import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import 'app_icon_controls.dart';
import 'app_icons.dart';
import 'appearance_page.dart';
import 'course_surface.dart';
import 'privacy_data_page.dart';
import 'project_info_page.dart';
import 'settings_scaffold.dart';

/// Application appearance, data management, and project information.
class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({
    super.key,
    required this.demo,
    required this.onScheduleCleared,
  });

  final bool demo;
  final VoidCallback onScheduleCleared;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
                summary: '主题、颜色、底栏与界面缩放',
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
                summary: '退出学校会话、管理本地课表',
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
            summary: '应用版本、开发者与源代码',
            startAction: const AppIcon(AppIcons.info),
            onClick: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProjectInfoPage()),
            ),
          ),
        ),
      ],
    );
  }
}
