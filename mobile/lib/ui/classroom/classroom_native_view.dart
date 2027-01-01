import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../application/classroom_connection_status.dart';
import '../../data/classroom_library.dart';
import '../../design/app_tokens.dart';
import '../../domain/classroom.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart' show tabularTime;
import 'classroom_connection_card.dart';
import 'classroom_live_panel.dart';
import 'classroom_recording_skeleton.dart';
import 'classroom_recording_timeline.dart';
import '../common/app_section_switch.dart';
import '../common/course_interaction.dart';
import '../common/course_information_sheet.dart';
import '../common/course_surface.dart';
import '../common/quiet_backdrop.dart';
import '../common/school_loading_view.dart';

class ClassroomNativeView extends StatelessWidget {
  const ClassroomNativeView({
    super.key,
    required this.localCourse,
    required this.catalog,
    required this.transitionTag,
    required this.date,
    required this.onDetails,
    required this.scroll,
    required this.section,
    required this.onSection,
    required this.livePanel,
    required this.synthetic,
    required this.busy,
    required this.loading,
    required this.recordings,
    required this.connectionStatus,
    required this.message,
    required this.openSchoolPage,
    required this.archive,
    required this.refreshRecordings,
    required this.retryCurrent,
    required this.changeCourse,
    required this.collecting,
    required this.sourceIndex,
    required this.matchCount,
    required this.timelinePage,
    required this.lessonPage,
    required this.onTimelinePage,
    required this.onLessonPage,
    required this.playNative,
    required this.changePage,
    required this.showSemesterSelector,
    required this.connect,
  });

  final Course localCourse;
  final List<ClassroomCourse>? catalog;
  final Object? transitionTag;
  final DateTime? date;
  final VoidCallback onDetails;
  final ScrollController scroll;
  final int section;
  final ValueChanged<int> onSection;
  final ClassroomLivePanel livePanel;
  final bool synthetic;
  final bool busy;
  final bool loading;
  final RecordingPage? recordings;
  final ClassroomConnectionStatus connectionStatus;
  final String? message;
  final VoidCallback openSchoolPage;
  final ClassroomArchive? archive;
  final VoidCallback refreshRecordings;
  final VoidCallback retryCurrent;
  final VoidCallback changeCourse;
  final bool collecting;
  final int sourceIndex;
  final int matchCount;
  final int timelinePage;
  final int lessonPage;
  final ValueChanged<int> onTimelinePage;
  final ValueChanged<int> onLessonPage;
  final void Function(
    ClassroomRecording, {
    String? sourceCourseId,
    GlobalKey? button,
  })
  playNative;
  int get displayPage => archive?.displayPage(recordings!) ?? recordings!.page;
  final ValueChanged<int> changePage;
  final VoidCallback showSemesterSelector;
  final VoidCallback connect;

  @override
  Widget build(BuildContext context) {
    final local = localCourse;
    final selectedDate = date;
    final hasLesson = selectedDate != null && local.occursOn(selectedDate);
    final candidates = (catalog ?? []).where((c) => c.matches(local)).toList()
      ..sort(
        (a, b) =>
            (b.matches(local) ? 1 : 0).compareTo(a.matches(local) ? 1 : 0),
      );
    final readingDirectory =
        archive == null &&
        recordings == null &&
        catalog == null &&
        !collecting &&
        (busy || loading) &&
        connectionStatus.phase == ClassroomConnectionPhase.reading;
    final showDirectory =
        archive != null &&
        recordings != null &&
        !busy &&
        !loading &&
        !collecting &&
        (connectionStatus.phase == ClassroomConnectionPhase.idle ||
            connectionStatus.phase == ClassroomConnectionPhase.updated);
    return QuietBackdrop(
      tab: 1,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CustomScrollView(
          key: const ValueKey('course-detail-list'),
          controller: scroll,
          slivers: [
            QuietSliverAppBar(
              scroll: scroll,
              title: '课程课堂',
              actionLabel: '完成',
              action: () => Navigator.pop(context),
            ),
            SliverSafeArea(
              top: false,
              sliver: SliverPadding(
                padding: const EdgeInsets.all(AppSpace.lg),
                sliver: SliverList.list(
                  children: [
                    CourseCardHero(
                      tag: transitionTag,
                      child: QuietCard(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                local.name,
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: AppSpace.sm),
                              if (hasLesson) ...[
                                Wrap(
                                  spacing: AppSpace.sm,
                                  runSpacing: AppSpace.xs,
                                  children: [
                                    Text(
                                      '${shortDate(selectedDate)} 周${weekdays[selectedDate.weekday - 1]}',
                                    ),
                                    for (final segment in local.segments)
                                      Text(
                                        '${segment.start}–${segment.end}',
                                        style: const TextStyle(
                                          fontFeatures: tabularTime,
                                        ),
                                      ),
                                  ],
                                ),
                                Text(
                                  courseLocation(local),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: AppSpace.xs),
                              ],
                              Wrap(
                                spacing: AppSpace.sm,
                                children: [
                                  Text(
                                    local.teacher.isEmpty
                                        ? '学校未提供教师'
                                        : local.teacher,
                                  ),
                                  Text(local.semester),
                                ],
                              ),
                              TextButton.icon(
                                onPressed: onDetails,
                                icon: const AppIcon(
                                  AppIcons.chevronRight,
                                  size: AppControl.icon,
                                ),
                                iconAlignment: IconAlignment.end,
                                label: const Text('周次与课程详情'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    AppSectionSwitch(
                      tabs: const ['录播', '直播'],
                      selectedIndex: section,
                      onSelected: onSection,
                    ),
                    const SizedBox(height: 16),
                    if (section == 1)
                      livePanel
                    else ...[
                      if (!synthetic)
                        if (readingDirectory)
                          ClassroomRecordingSkeleton(
                            date: date,
                            statusLabel: connectionStatus.label,
                            openSchoolPage: openSchoolPage,
                          )
                        else if (recordings == null && (busy || loading))
                          QuietCard(
                            child: SchoolPageLoadingView(
                              compact: true,
                              icon: AppIcons.mediaLibrary,
                              title: connectionStatus.label,
                              subtitle: message,
                              openSchoolButtonKey: const ValueKey(
                                'classroom-loading-open-school',
                              ),
                              onOpenSchoolPage: openSchoolPage,
                            ),
                          )
                        else
                          ClassroomConnectionCard(
                            status: connectionStatus,
                            compactDirectory: showDirectory,
                            directoryLabel: archive != null
                                ? '更新于 ${schoolTimestamp(archive!.importedAt)}'
                                : recordings != null
                                ? '本次读取的录播列表 · 尚未保存完整目录'
                                : '尚未导入录播目录',
                            busy: busy,
                            summaryLabel: recordings == null
                                ? null
                                : archive != null
                                ? (archive!.nameMatched
                                      ? '已按名称合并 ${archive!.courses.length} 门'
                                      : '旧目录 · 同名课程未汇总')
                                : '当前回放来源：${recordings!.course.name} · ${recordings!.course.teacher}',
                            dateHintLabel:
                                recordings != null &&
                                    date != null &&
                                    archive == null
                                ? (recordings!.records.any(
                                        (v) =>
                                            isoDate(v.date) == isoDate(date!),
                                      )
                                      ? '已标记 ${shortDate(date!)} 的授课记录'
                                      : '本页没有 ${shortDate(date!)} 的录播，可查看其他记录或翻页。')
                                : null,
                            onRetry: archive != null
                                ? refreshRecordings
                                : retryCurrent,
                            onOpenSchool: openSchoolPage,
                            onRefresh: recordings != null
                                ? refreshRecordings
                                : null,
                            onRematch: recordings != null ? changeCourse : null,
                          ),
                      if (synthetic && message != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpace.md,
                          ),
                          child: Text(message!),
                        ),
                      if (synthetic)
                        QuietCard(
                          cornerRadius: 20,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.lg,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                AppIcon(
                                  AppIcons.info,
                                  size: 18,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 10),
                                const Expanded(child: Text('示例模式不连接学校')),
                              ],
                            ),
                          ),
                        )
                      else if (collecting) ...[
                        const SizedBox(height: 12),
                        QuietCard(
                          cornerRadius: 20,
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpace.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const ClipRRect(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(4),
                                  ),
                                  child: LinearProgressIndicator(minHeight: 3),
                                ),
                                const SizedBox(height: 10),
                                Text('正在汇总同名课程：$sourceIndex / $matchCount'),
                                if (!busy) ...[
                                  const SizedBox(height: 10),
                                  FilledButton.tonalIcon(
                                    onPressed: retryCurrent,
                                    icon: const AppIcon(
                                      AppIcons.refresh,
                                      size: 17,
                                    ),
                                    label: const Text('继续导入'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (!synthetic && recordings != null) ...[
                        const SizedBox(height: 12),
                        if (archive != null)
                          ClassroomRecordingTimeline(
                            archive: archive!,
                            date: date,
                            busy: busy,
                            page: timelinePage,
                            lessonPage: lessonPage,
                            onPage: onTimelinePage,
                            onLessonPage: onLessonPage,
                            onPlay: (record, courseId, button) => playNative(
                              record,
                              sourceCourseId: courseId,
                              button: button,
                            ),
                          )
                        else ...[
                          if (recordings!.records.isEmpty)
                            QuietCard(
                              cornerRadius: 20,
                              child: Padding(
                                padding: const EdgeInsets.all(
                                  AppSpace.comfortable,
                                ),
                                child: Text(
                                  '学校当前没有可显示的录播记录。',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ),
                            ),
                          for (final record in recordings!.records)
                            ClassroomRecordingTile(
                              key: ValueKey((recordings!.course.id, record.id)),
                              selected:
                                  date != null &&
                                  isoDate(date!) == isoDate(record.date),
                              title: record.label,
                              placeLabel: record.place.isEmpty
                                  ? '学校未提供地点'
                                  : record.place,
                              published: record.published,
                              subtitle:
                                  '${record.place.isEmpty ? '学校未提供地点' : record.place}\n${record.published ? '已发布' : '未发布或暂不可观看'}',
                              onPlay: busy || !record.published
                                  ? null
                                  : (button) => playNative(
                                      record,
                                      sourceCourseId: recordings!.course.id,
                                      button: button,
                                    ),
                            ),
                          ClassroomPaginationBar(
                            currentPage: displayPage,
                            totalItems: archive?.total ?? recordings!.total,
                            previousLabel: '上一页',
                            nextLabel: '下一页',
                            onPrevious: busy || displayPage == 1
                                ? null
                                : () => changePage(displayPage - 1),
                            onNext:
                                busy ||
                                    (archive != null
                                        ? displayPage >= archive!.pages.length
                                        : !recordings!.hasNext)
                                ? null
                                : () => changePage(displayPage + 1),
                          ),
                        ],
                      ] else if (catalog != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          '选择匹配的学校课程',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '按同学期课程名称汇总全部回放，教师和班级仅用于显示来源。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 12),
                        for (final course in candidates)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpace.control,
                            ),
                            child: QuietCard(
                              cornerRadius: 22,
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(22),
                                  onTap: busy ? null : retryCurrent,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpace.lg,
                                      14,
                                      14,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                course.name,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                course.teacher.isEmpty
                                                    ? '学校未提供教师'
                                                    : course.teacher,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                              if (course.code.isNotEmpty ||
                                                  course.group.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  [
                                                    if (course.code.isNotEmpty)
                                                      course.code,
                                                    if (course.group.isNotEmpty)
                                                      course.group,
                                                  ].join(' · '),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        AppIcon(
                                          AppIcons.chevronRight,
                                          size: 20,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: busy ? null : showSemesterSelector,
                            icon: const AppIcon(AppIcons.arrowBack, size: 17),
                            label: const Text('返回官方页面切换学期'),
                          ),
                        ),
                      ] else if (!synthetic && !(busy || loading)) ...[
                        const SizedBox(height: 12),
                        MiuixButton(
                          onPressed: busy ? null : () => connect(),
                          child: const Text('重新获取学校录播'),
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
