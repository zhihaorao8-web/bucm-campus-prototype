import 'package:flutter/material.dart';

import '../../application/classroom_connection_status.dart';
import '../../application/classroom_import_progress.dart';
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
    required this.completedSourceCount,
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
  final int completedSourceCount;
  final GlobalKey completedTasksKey;
  final int pageCount;
  final bool busy;
  final bool loading;
  final ClassroomConnectionStatus connectionStatus;
  final VoidCallback openSchoolPage;
  final ValueChanged<Course> openCourse;
  final VoidCallback retryFailedImports;
  final VoidCallback retryCurrent;
  final VoidCallback skipFailedImport;

  @override
  Widget build(BuildContext context) {
    final repeatedInItems =
        message != null &&
        importProgress.items.any((item) => item.reason == message);
    return Scaffold(
      appBar: AppBar(title: const Text('统一导入录播')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.comfortable),
          children: [
            Text(
              localCourse.semester,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              importFinished
                  ? (importProgress.failures.isEmpty ? '导入完成' : '本轮处理结束')
                  : '当前课程：${localCourse.name}',
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: importFinished
                  ? 1
                  : importIndex / importProgress.items.length,
            ),
            const SizedBox(height: 12),
            Text(
              '已完成 ${importProgress.count(ImportTaskStatus.completed)} / 共 ${importProgress.items.length} 组同名课程 · 共 ${importProgress.totalLocalItems} 个课表项',
            ),
            Text(
              '已取得 $completedSourceCount 个学校来源 · 未匹配 ${importProgress.count(ImportTaskStatus.unmatched)} 组 · 失败 ${importProgress.failures.length} 组',
            ),
            if (importFinished &&
                importProgress.count(ImportTaskStatus.completed) > 0)
              TextButton(
                onPressed: () {
                  final target = completedTasksKey.currentContext;
                  if (target != null) {
                    Scrollable.ensureVisible(
                      target,
                      duration: const Duration(milliseconds: 200),
                    );
                  }
                },
                child: const Text('查看已导入课程'),
              ),
            if (!importFinished && pageCount > 0) Text('已取得 $pageCount 页录播'),
            if (!importFinished && (busy || loading)) ...[
              const SizedBox(height: 12),
              QuietCard(
                child: SchoolPageLoadingView(
                  compact: true,
                  icon: AppIcons.mediaLibrary,
                  title: connectionStatus.label,
                  subtitle: (message != null && !repeatedInItems)
                      ? message!
                      : '正在连接学校课程平台并读取录播…',
                  openSchoolButtonKey: const ValueKey(
                    'classroom-import-loading-open-school',
                  ),
                  onOpenSchoolPage: openSchoolPage,
                ),
              ),
            ] else if (message != null && !repeatedInItems)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
                child: Text(message!),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.lg),
              child: Text('同学期同名课程的回放全部汇总，教师仅用于展示来源。未匹配项请检查课程名称或学校学期。'),
            ),
            for (final status in [
              ImportTaskStatus.running,
              ImportTaskStatus.failed,
              ImportTaskStatus.unmatched,
              ImportTaskStatus.pending,
              ImportTaskStatus.completed,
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
                      '${item.courses.length}个课表项 · ${item.reason ?? (status == ImportTaskStatus.running && !busy ? '已暂停，可继续导入' : importTaskStatusLabel(status))}',
                    ),
                    trailing:
                        importFinished && status == ImportTaskStatus.completed
                        ? const AppIcon(AppIcons.chevronRight)
                        : null,
                    onTap:
                        !importFinished || status != ImportTaskStatus.completed
                        ? null
                        : () => openCourse(item.course),
                  ),
              ],
            if (importFinished && importProgress.failures.isNotEmpty)
              OutlinedButton(
                onPressed: retryFailedImports,
                child: const Text('只重试失败项'),
              ),
            if (importFinished &&
                importProgress.count(ImportTaskStatus.completed) > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpace.md),
                child: Text('点击上方已完成课程可查看已导入录播。'),
              ),
            if (importFinished)
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('完成'),
              )
            else ...[
              if (!busy)
                OutlinedButton(
                  onPressed: retryCurrent,
                  child: const Text('继续导入'),
                ),
              if (importProgress.items[importIndex].status ==
                  ImportTaskStatus.failed)
                TextButton(
                  onPressed: skipFailedImport,
                  child: const Text('保留失败项，继续其他课程'),
                ),
              if (!(busy || loading))
                TextButton(
                  onPressed: openSchoolPage,
                  child: const Text('打开学校页面'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('停止并返回'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
