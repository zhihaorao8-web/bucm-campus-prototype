import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../platform/campus_login_navigation.dart';
import '../common/app_controls.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import 'appearance_page.dart';
import '../auth/campus_login_page.dart';
import '../common/course_surface.dart';
import 'privacy_data_page.dart';
import 'project_info_page.dart';
import 'settings_scaffold.dart';

/// Secondary application configuration page hosting account sign-in,
/// appearance, privacy/data management, and project info.
class AppSettingsPage extends StatefulWidget {
  const AppSettingsPage({
    super.key,
    required this.demo,
    required this.onScheduleCleared,
  });

  final bool demo;
  final VoidCallback onScheduleCleared;

  @override
  State<AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends State<AppSettingsPage> {
  bool _busy = false;

  Future<void> _openCampusLogin() async {
    if (_busy || widget.demo) return;
    setState(() => _busy = true);
    try {
      final opened = await openCampusLogin(
        context,
        target: CampusLoginTarget.teaching,
        reason: '登录后返回设置',
      );
      if (mounted && opened) {
        showAppNotice(context, '校园账号登录成功，教务系统已可访问', success: true);
      }
    } catch (_) {
      if (mounted) {
        showAppNotice(context, '操作未完成，原有数据保留，请重试');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accountEnabled = !_busy && !widget.demo;
    return SettingsScaffold(
      title: '应用设置',
      children: [
        QuietCard(
          key: const ValueKey('settings-campus-account-card'),
          cornerRadius: AppRadius.card,
          insideMargin: EdgeInsets.zero,
          child: AppArrowPreference(
            key: const ValueKey('settings-campus-login'),
            title: '登录校园账号',
            summary: widget.demo
                ? '退出示例后可通过学校官方页面登录'
                : '北京中医药大学统一身份认证 · 官方页面登录',
            enabled: accountEnabled,
            startAction: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
              child: AppIcon(
                AppIcons.globe,
                size: 20,
                color: accountEnabled
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
            ),
            onClick: _openCampusLogin,
          ),
        ),
        const SizedBox(height: AppSpace.lg),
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
                      demo: widget.demo,
                      onScheduleCleared: widget.onScheduleCleared,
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
