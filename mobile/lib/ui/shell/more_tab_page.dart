import 'package:flutter/material.dart';
import '../../data/appearance_repository.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
import 'glass_navigation.dart';
import '../schedule/schedule_sync_card.dart';
import 'shell_common.dart';

class MoreTabPage extends StatelessWidget {
  const MoreTabPage({
    super.key,
    required this.data,
    required this.insets,
    required this.appearance,
    required this.scrollController,
    required this.selectedSemester,
    required this.busy,
    required this.demo,
    required this.onOpenDockCustomization,
    required this.onOpenLibraryPage,
    required this.onOpenTeachingExam,
    required this.onOpenTeachingGrade,
    required this.onOpenTeachingFitness,
    required this.onCampusLogin,
    required this.onOpenImport,
    required this.onImportClassroom,
  });

  final ScheduleData data;
  final EdgeInsets insets;
  final AppearanceSettings appearance;
  final ScrollController scrollController;
  final String? selectedSemester;
  final bool busy;
  final bool demo;
  final VoidCallback onOpenDockCustomization;
  final VoidCallback onOpenLibraryPage;
  final VoidCallback onOpenTeachingExam;
  final VoidCallback onOpenTeachingGrade;
  final VoidCallback onOpenTeachingFitness;
  final VoidCallback onCampusLogin;
  final VoidCallback onOpenImport;
  final VoidCallback onImportClassroom;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final semester = data.semesters.contains(selectedSemester)
        ? selectedSemester
        : data.semesters.firstOrNull;
    final pinned = appearance.pinnedDockFeature;
    final pinnedItem = GlassNavigation.pinnedItemFor(pinned);
    final accountEnabled = !busy && !demo;
    return FocusTraversalGroup(
      child: CustomScrollView(
        key: const PageStorageKey('more-page'),
        controller: scrollController,
        slivers: [
          // The externally painted bar must count as viewport obstruction.
          PinnedHeaderSliver(child: SizedBox(height: insets.top)),
          SliverPadding(
            padding: shellPagePadding(insets.copyWith(top: 0)),
            sliver: SliverList.list(
              children: [
                _sectionLabel(context, '底栏定制'),
                QuietCard(
                  key: const ValueKey('more-dock-customization-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: AppArrowPreference(
                    key: const ValueKey('more-dock-customization'),
                    title: '底栏常用入口',
                    summary: pinnedItem != null
                        ? '当前 4 席 · 已固定「${pinnedItem.label}」，点击更换或移除'
                        : '当前 3 席 · 可选 1 项固定到「课表」与「更多」之间',
                    startAction: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: AppIcon(
                        AppIcons.dock,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                    onClick: onOpenDockCustomization,
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                _sectionLabel(context, '校园服务与教务查询'),
                QuietCard(
                  key: const ValueKey('teaching-exam-entry-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      AppArrowPreference(
                        key: const ValueKey('more-library-seat'),
                        title: '图书馆座位预约',
                        summary: demo
                            ? '退出示例后可预约图书馆座位'
                            : pinned == PinnedDockFeature.library
                            ? '已固定到底栏「图书馆」，仍可在此打开独立页'
                            : '选座与我的预约 · 需校园网直连',
                        startAction: const AppIcon(AppIcons.book),
                        enabled: accountEnabled,
                        onClick: onOpenLibraryPage,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('settings-teaching-exam'),
                        title: '考试安排查询',
                        summary: demo
                            ? '退出示例后可查询本人考试安排'
                            : pinned == PinnedDockFeature.exam
                            ? '已固定到底栏「考试」，仍可在此打开独立页'
                            : '查看本科教务系统考试安排',
                        startAction: const AppIcon(AppIcons.calendarWeek),
                        enabled: accountEnabled,
                        onClick: onOpenTeachingExam,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('settings-teaching-grade'),
                        title: '课程成绩查询',
                        summary: demo
                            ? '退出示例后可查询本人课程成绩'
                            : pinned == PinnedDockFeature.grade
                            ? '已固定到底栏「成绩」，仍可在此打开独立页'
                            : '查看本科教务系统课程成绩',
                        startAction: const AppIcon(AppIcons.book),
                        enabled: accountEnabled,
                        onClick: onOpenTeachingGrade,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('settings-teaching-fitness'),
                        title: '体测成绩查询',
                        summary: demo
                            ? '退出示例后可查询本人体测成绩'
                            : pinned == PinnedDockFeature.fitness
                            ? '已固定到底栏「体测」，仍可在此打开独立页'
                            : '查看本科教务系统体测成绩',
                        startAction: const AppIcon(AppIcons.clock),
                        enabled: accountEnabled,
                        onClick: onOpenTeachingFitness,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                _sectionLabel(context, '账号与课表维护'),
                QuietCard(
                  key: const ValueKey('more-campus-account-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: AppArrowPreference(
                    key: const ValueKey('more-campus-login'),
                    title: '登录校园账号',
                    summary: demo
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
                    onClick: onCampusLogin,
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                ScheduleSyncCard(
                  semester: semester,
                  updated: semester == null
                      ? null
                      : data.lastImportFor(semester),
                  demo: demo,
                  onImport: busy ? null : onOpenImport,
                  footer: AppArrowPreference(
                    key: const ValueKey('settings-import-recordings'),
                    title: '导入本学期录播',
                    summary: demo
                        ? '退出示例后可导入本学期录播'
                        : data.courses.isEmpty
                        ? '请先导入本学期课表'
                        : '汇总当前学期课程的轻新课堂录播',
                    startAction: const AppIcon(AppIcons.mediaLibrary),
                    enabled: !busy && !demo && data.courses.isNotEmpty,
                    onClick: onImportClassroom,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(left: AppSpace.sm, bottom: AppSpace.md),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
