import 'package:flutter/material.dart';
import '../../data/appearance_repository.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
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
    required this.onOpenLibraryPage,
    required this.onOpenTeachingExam,
    required this.onOpenTeachingGrade,
    required this.onOpenTeachingFitness,
    required this.onOpenBlackboard,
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
  final VoidCallback onOpenLibraryPage;
  final VoidCallback onOpenTeachingExam;
  final VoidCallback onOpenTeachingGrade;
  final VoidCallback onOpenTeachingFitness;
  final VoidCallback onOpenBlackboard;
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
                QuietCard(
                  key: const ValueKey('more-campus-account-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: AppArrowPreference(
                    key: const ValueKey('more-campus-login'),
                    title: '登录校园账号',
                    summary: demo ? '退出示例后可通过学校官方页面登录' : null,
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
                            ? null
                            : pinned == PinnedDockFeature.library
                            ? '已固定 · 需校园网直连'
                            : '需校园网直连',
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
                        summary: pinned == PinnedDockFeature.exam
                            ? '已固定'
                            : null,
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
                        summary: pinned == PinnedDockFeature.grade
                            ? '已固定'
                            : null,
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
                        summary: pinned == PinnedDockFeature.fitness
                            ? '已固定'
                            : null,
                        startAction: const AppIcon(AppIcons.clock),
                        enabled: accountEnabled,
                        onClick: onOpenTeachingFitness,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('more-blackboard'),
                        title: '刷题',
                        summary: 'Blackboard 已交复习',
                        startAction: const AppIcon(AppIcons.book),
                        enabled: accountEnabled,
                        onClick: onOpenBlackboard,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                _sectionLabel(context, '课表与录播'),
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
                        ? '请先退出示例'
                        : data.courses.isEmpty
                        ? '请先导入本学期课表'
                        : null,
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
