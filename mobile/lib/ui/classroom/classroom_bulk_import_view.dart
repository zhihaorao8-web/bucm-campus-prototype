import 'package:flutter/material.dart';

import '../../application/classroom_connection_status.dart';
import '../../application/classroom_import_progress.dart';
import '../../design/app_semantic_colors.dart';
import '../common/app_controls.dart';
import '../common/app_inline_alert.dart';
import '../common/app_key_value_row.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
import '../common/school_loading_view.dart';

class ClassroomBulkImportView extends StatelessWidget {
  const ClassroomBulkImportView({
    super.key,
    required this.message,
    required this.localCourse,
    required this.importProgress,
    required this.importFinished,
    required this.importIndex,
    required this.completedTasksKey,
    required this.pageCount,
    required this.busy,
    required this.loading,
    required this.connectionStatus,
    required this.openSchoolPage,
    required this.openCourse,
    required this.retryFailedImports,
    required this.retryCurrent,
    required this.skipFailedImport,
  });

  final String? message;
  final Course localCourse;
  final ClassroomImportProgress importProgress;
  final bool importFinished;
  final int importIndex;
  final GlobalKey completedTasksKey;
  final int pageCount;
  final bool busy;
  final bool loading;
  final ClassroomConnectionStatus connectionStatus;
  final VoidCallback openSchoolPage;
  final ValueChanged<Course> openCourse;
  final VoidCallback retryFailedImports;
  final VoidCallback retryCurrent;
  final VoidCallback? skipFailedImport;

  @override
  Widget build(BuildContext context) {
    final total = importProgress.items.length;
    final success = importProgress.count(ImportTaskStatus.completed);
    final unmatched = importProgress.count(ImportTaskStatus.unmatched);
    final failed = importProgress.count(ImportTaskStatus.failed);
    final cancelled = importProgress.count(ImportTaskStatus.cancelled);
    // A retry can visit a sparse subset of the original indices.
    final processed = success + unmatched + failed;
    final working = busy || loading;
    final auth =
        connectionStatus.phase == ClassroomConnectionPhase.authentication;
    final current = importFinished ? null : importProgress.items[importIndex];
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('统一导入录播')),
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey(importFinished),
          padding: EdgeInsets.symmetric(
            horizontal: AppLayout.pageHorizontalInset(
              MediaQuery.sizeOf(context).width,
            ),
            vertical: AppSpace.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                localCourse.semester,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpace.md),
              if (importFinished) ...[
                _resultNotice(success, failed, cancelled),
                const SizedBox(height: AppSpace.md),
                QuietCard(
                  insideMargin: const EdgeInsets.all(AppSpace.lg),
                  child: AppKeyValueGroup(
                    rows: [
                      AppKeyValueRow(
                        label: '已处理',
                        value: '$processed / $total 组',
                        tabular: true,
                      ),
                      AppKeyValueRow(
                        label: '成功',
                        value: '$success 组',
                        tabular: true,
                      ),
                      AppKeyValueRow(
                        label: '未匹配',
                        value: '$unmatched 组',
                        tabular: true,
                      ),
                      AppKeyValueRow(
                        label: '失败',
                        value: '$failed 组',
                        tabular: true,
                      ),
                      if (cancelled > 0)
                        AppKeyValueRow(
                          label: '已取消',
                          value: '$cancelled 组',
                          tabular: true,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                if (failed > 0) ...[
                  AppActionButton(
                    label: '只重试失败项',
                    icon: AppIcons.refresh,
                    prominent: true,
                    onPressed: working ? null : retryFailedImports,
                  ),
                  const SizedBox(height: AppSpace.sm),
                ],
                OutlinedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('返回'),
                ),
                if (success > 0)
                  TextButton(
                    onPressed: () {
                      final target = completedTasksKey.currentContext;
                      if (target != null) {
                        Scrollable.ensureVisible(
                          target,
                          duration: reduceMotion
                              ? Duration.zero
                              : AppMotion.segment,
                        );
                      }
                    },
                    child: const Text('查看已导入课程'),
                  ),
              ] else ...[
                Text(
                  '当前课程：${localCourse.name}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('已处理 $processed / $total 组'),
                if (pageCount > 0) Text('已取得 $pageCount 页录播'),
                const SizedBox(height: AppSpace.md),
                if (working)
                  QuietCard(
                    child: SchoolPageLoadingView(
                      compact: true,
                      animate: !reduceMotion,
                      icon: AppIcons.mediaLibrary,
                      title: connectionStatus.label,
                      subtitle: message ?? '正在读取录播目录…',
                      openSchoolButtonKey: const ValueKey(
                        'classroom-import-loading-open-school',
                      ),
                      onOpenSchoolPage: openSchoolPage,
                    ),
                  )
                else ...[
                  AppInlineAlert(
                    tone: auth ? AppTone.info : AppTone.warning,
                    message: message ?? current?.reason ?? '本门课程已暂停。',
                  ),
                  const SizedBox(height: AppSpace.md),
                  if (!auth) ...[
                    AppActionButton(
                      label: '重试这门课',
                      icon: AppIcons.refresh,
                      onPressed: retryCurrent,
                    ),
                    if (current?.status == ImportTaskStatus.failed &&
                        skipFailedImport != null) ...[
                      const SizedBox(height: AppSpace.sm),
                      AppActionButton(
                        label: '跳过，继续下一门',
                        icon: AppIcons.chevronRight,
                        outlined: true,
                        onPressed: skipFailedImport,
                      ),
                    ],
                  ],
                  TextButton(
                    onPressed: openSchoolPage,
                    child: const Text('打开学校页面'),
                  ),
                ],
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('停止并返回'),
                ),
              ],
              for (final status in [
                ImportTaskStatus.running,
                ImportTaskStatus.failed,
                ImportTaskStatus.unmatched,
                ImportTaskStatus.pending,
                ImportTaskStatus.completed,
                ImportTaskStatus.cancelled,
              ])
                if (importProgress.count(status) > 0) ...[
                  Padding(
                    key: status == ImportTaskStatus.completed
                        ? completedTasksKey
                        : null,
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
                    child: Text(
                      '${importTaskStatusLabel(status)}（${importProgress.count(status)}）',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  for (final item in importProgress.items.where(
                    (item) => item.status == status,
                  ))
                    ListTile(
                      title: Text(item.course.name),
                      subtitle: Text(
                        '${item.courses.length} 个课表项 · ${item == current ? (working ? connectionStatus.label : '已暂停') : item.reason ?? importTaskStatusLabel(status)}',
                      ),
                      trailing:
                          importFinished && status == ImportTaskStatus.completed
                          ? const AppIcon(AppIcons.chevronRight)
                          : null,
                      onTap:
                          !importFinished ||
                              status != ImportTaskStatus.completed
                          ? null
                          : () => openCourse(item.course),
                    ),
                ],
            ],
          ),
        ),
      ),
    );
  }

  AppInlineAlert _resultNotice(int success, int failed, int cancelled) {
    final allSuccessful = success > 0 && success == importProgress.items.length;
    final firstFailure = importProgress.items
        .where((item) => item.status == ImportTaskStatus.failed)
        .firstOrNull;
    final title = switch ((cancelled, success, failed)) {
      (> 0, _, _) => '导入已停止',
      (0, 0, 0) => '未找到匹配课程',
      (0, 0, _) => '本轮未导入课程',
      _ => allSuccessful ? '导入完成' : '部分课程已导入',
    };
    return AppInlineAlert(
      liveRegion: true,
      tone: allSuccessful
          ? AppTone.success
          : success == 0 && failed > 0
          ? AppTone.danger
          : AppTone.warning,
      title: title,
      message: cancelled > 0
          ? '已导入课程保留'
          : firstFailure != null
          ? '${firstFailure.course.name} · ${firstFailure.reason ?? '读取失败'}'
          : allSuccessful
          ? '共 $success 组'
          : '请核对学期与课程名称',
    );
  }
}
