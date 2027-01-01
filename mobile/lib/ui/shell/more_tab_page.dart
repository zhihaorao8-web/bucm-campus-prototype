import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import '../../data/appearance_repository.dart';
import '../../design/app_shape.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../schedule/schedule_sync_card.dart';
import 'more_account_card.dart';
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
    required this.signedIn,
    required this.onCampusLogin,
    required this.onCampusLogout,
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
  final bool signedIn;
  final VoidCallback onCampusLogin;
  final VoidCallback onCampusLogout;
  final VoidCallback onOpenImport;
  final VoidCallback onImportClassroom;

  @override
  Widget build(BuildContext context) {
    final semester = data.semesters.contains(selectedSemester)
        ? selectedSemester
        : data.semesters.firstOrNull;
    final enabled = !busy && !demo;
    final loggedIn = signedIn && !demo;
    return FocusTraversalGroup(
      child: CustomScrollView(
        key: const PageStorageKey('more-page'),
        controller: scrollController,
        slivers: [
          // The externally painted bar must count as viewport obstruction.
          PinnedHeaderSliver(child: SizedBox(height: insets.top)),
          SliverPadding(
            padding: shellPagePadding(context, insets).copyWith(top: 0),
            sliver: SliverList.list(
              children: [
                MoreAccountCard(
                  key: const ValueKey('more-campus-account-card'),
                  signedIn: loggedIn,
                  onPressed: !enabled
                      ? null
                      : loggedIn
                      ? onCampusLogout
                      : onCampusLogin,
                ),
                const SizedBox(height: AppSpace.sm),
                _sectionLabel(context, '校园服务与教务查询', showInfo: !demo),
                if (demo)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpace.xs,
                      bottom: AppSpace.md,
                    ),
                    child: Text(
                      '示例模式 · 校园服务不可用',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                _services(context, enabled),
                const SizedBox(height: AppSpace.sm),
                _sectionLabel(context, '课表与录播'),
                ScheduleSyncCard(
                  semester: semester,
                  updated: semester == null
                      ? null
                      : data.lastImportFor(semester),
                  demo: demo,
                  onImport: busy || demo ? null : onOpenImport,
                  onImportClassroom: enabled && data.courses.isNotEmpty
                      ? onImportClassroom
                      : null,
                  recordingsHint: demo
                      ? '请先退出示例'
                      : data.courses.isEmpty
                      ? '请先导入本学期课表'
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(
    BuildContext context,
    String text, {
    bool showInfo = false,
  }) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: AppLayout.minTap),
    child: Row(
      children: [
        const SizedBox(width: AppSpace.xs),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        if (showInfo)
          const AppInfoDisclosure(
            label: '固定到底栏',
            content: '打开服务后，点右上角图钉固定到底栏。再次点击即可移除。',
          ),
      ],
    ),
  );

  Widget _services(BuildContext context, bool enabled) {
    final pinned = appearance.pinnedDockFeature;
    final tiles = [
      _service(
        context,
        'more-library-seat',
        '图书馆座位预约',
        AppIcons.book,
        0,
        enabled ? onOpenLibraryPage : null,
        summary: demo
            ? null
            : pinned == PinnedDockFeature.library
            ? '已固定 · 需校园网直连'
            : '需校园网直连',
      ),
      _service(
        context,
        'settings-teaching-exam',
        '考试安排',
        AppIcons.calendarWeek,
        1,
        enabled ? onOpenTeachingExam : null,
        summary: pinned == PinnedDockFeature.exam ? '已固定' : null,
      ),
      _service(
        context,
        'settings-teaching-grade',
        '课程成绩',
        AppIcons.grade,
        4,
        enabled ? onOpenTeachingGrade : null,
        summary: pinned == PinnedDockFeature.grade ? '已固定' : null,
        compact: true,
      ),
      _service(
        context,
        'settings-teaching-fitness',
        '体测成绩',
        AppIcons.fitness,
        2,
        enabled ? onOpenTeachingFitness : null,
        summary: pinned == PinnedDockFeature.fitness ? '已固定' : null,
        compact: true,
      ),
    ];
    return LayoutBuilder(
      key: const ValueKey('teaching-exam-entry-card'),
      builder: (context, bounds) {
        final labelSize = MediaQuery.textScalerOf(context).scale(AppType.body);
        final singleColumn =
            bounds.maxWidth <
            2 * (7 * labelSize + 2 * AppSpace.lg) + AppSpace.md;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: singleColumn
              ? tiles
              : [
                  for (var i = 0; i < tiles.length; i += 2)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpace.md,
                        children: [
                          Expanded(child: tiles[i]),
                          Expanded(child: tiles[i + 1]),
                        ],
                      ),
                    ),
                ],
        );
      },
    );
  }

  Widget _service(
    BuildContext context,
    String id,
    String title,
    AppIconData icon,
    int tint,
    VoidCallback? onPressed, {
    String? summary,
    bool compact = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final secondary = highContrast ? colors.onSurface : colors.onSurfaceVariant;
    final ink = onPressed == null
        ? secondary
        : AppColors.courseInk(context, tint);
    final tileColor = highContrast || onPressed == null
        ? colors.surfaceContainerHighest
        : Color.lerp(AppColors.courseAt(context, tint), ink, .06);
    return MiuixPressable(
      key: ValueKey(id),
      enabled: onPressed != null,
      onPressed: onPressed,
      shape: AppShape.rounded(AppRadius.card),
      child: QuietCard(
        insideMargin: EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: compact ? 11 : AppSpace.md,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 74 : 84),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tileColor,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: AppIcon(icon, size: 21, color: ink),
                  ),
                  AppIcon(AppIcons.chevronRight, size: 17, color: secondary),
                ],
              ),
              SizedBox(height: compact ? AppSpace.sm : AppSpace.xs),
              Text(
                title,
                style: TextStyle(
                  fontSize: AppType.body,
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                  color: onPressed == null ? secondary : colors.onSurface,
                ),
              ),
              if (summary != null)
                Text(
                  summary,
                  style: TextStyle(
                    fontSize: AppType.smallLabel,
                    height: 1.5,
                    color: secondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
