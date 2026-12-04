import 'package:flutter/material.dart';

import '../../data/appearance_repository.dart';
import '../../design/app_tokens.dart';
import '../../domain/teaching_grade.dart';
import '../../platform/teaching_grade_session.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'teaching_query_view.dart';
import '../common/visual_policy.dart';

export 'teaching_query_view.dart' show TeachingQueryTabController;

typedef TeachingGradeSessionFactory = TeachingGradeSession Function();
typedef TeachingGradeLoginOpener = TeachingQueryLoginOpener;
typedef TeachingGradeOfficialPageBuilder =
    TeachingQueryOfficialPageBuilder<TeachingGradeSession>;

/// Formats a school course-grade term option. Empty string represents official
/// "all terms" (`全部学期`), whereas null in session state means unprepared.
String formatTeachingGradeTerm(String term) => term.isEmpty ? '全部学期' : term;

const _gradeKeys = TeachingQueryKeys('teaching-grade');

final _gradeCopy = TeachingQueryCopy(
  pageTitle: '课程成绩查询',
  cardTitle: '本科课程成绩',
  cardSubtitle: '仅本人点击查询，不保存在本机；不自动换算 GPA',
  demoDetail: '退出示例后可查询本人课程成绩。',
  platformDetail: '课程成绩查询目前仅支持 Android。',
  termFieldLabel: '开课学期',
  termSheetTitle: '选择开课学期',
  termUnreadyPlaceholder: '连接后获取学校可选学期',
  queryLabel: '查询课程成绩',
  queryingLabel: '正在查询课程成绩',
  loginReason: '登录后返回课程成绩查询',
  loginCancelledNotice: '已取消登录，未发起成绩查询',
  loginSuccessNotice: '校园账号登录成功，正在准备可选学期',
  loadingConnectSubtitle: '正在准备学校可选学期，不会自动提交成绩查询。',
  loadingQuerySubtitle: '正在读取学校官方课程成绩记录，请稍候。',
  loadingQueryTitle: (termLabel) =>
      termLabel == '全部学期' ? '正在查询全部学期课程成绩' : '正在查询 $termLabel 课程成绩',
  idleTitle: '准备课程成绩查询',
  idleDetail: '默认使用校园网直连，校外可在右上角切换学校 WebVPN。连接后仅获取学校可选学期，点击「查询课程成绩」后才会读取成绩。',
  readyTitle: (termLabel) => termLabel == null
      ? '已获取可选学期'
      : (termLabel == '全部学期' ? '已就绪 · 全部学期' : '已就绪 · $termLabel 学期'),
  readyDetail: (targetLabel, termCount) =>
      '已从$targetLabel获取 $termCount 个可选学期，点击「查询课程成绩」读取学校记录。',
  loginDetail: (targetLabel) =>
      '当前$targetLabel会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起成绩查询。',
  emptyTitle: '未查询到课程成绩',
  emptyDetail: (termLabel) =>
      '${termLabel == '全部学期' ? '全部学期' : '$termLabel 学期'}在学校页面返回空记录。如需核对，可切换其他学期后重新查询，或打开学校页面确认。',
  unavailableDetail: (targetLabel) =>
      '连接$targetLabel失败或响应超时，请检查网络连接；校外可在右上角切换学校 WebVPN 后重试。',
  unsupportedTitle: '暂时无法完整读取该学校页面',
  unsupportedDetail:
      '当前学校页面结构、表头或分页状态无法可靠完整读取，已停止自动解析，不会展示部分样本。请打开学校页面直接查看学校原始课程成绩。',
  formatTerm: formatTeachingGradeTerm,
);

/// Read-only undergraduate course grade query page backed by [TeachingGradeSession].
/// Never triggers automatic queries, persists school records, or infers GPA.
class TeachingGradePage extends StatelessWidget {
  const TeachingGradePage({
    super.key,
    this.demo = false,
    this.onExitDemo,
    this.sessionFactory,
    this.loginOpener,
    this.officialPageBuilder,
    this.autoConnect = true,
    this.embedded = false,
    this.active = true,
    this.scrollController,
    this.contentInsets,
    this.tabController,
  });

  final bool demo;
  final VoidCallback? onExitDemo;
  final TeachingGradeSessionFactory? sessionFactory;
  final TeachingGradeLoginOpener? loginOpener;
  final TeachingGradeOfficialPageBuilder? officialPageBuilder;
  final bool autoConnect;
  final bool embedded;
  final bool active;
  final ScrollController? scrollController;
  final EdgeInsets? contentInsets;
  final TeachingQueryTabController? tabController;

  @override
  Widget build(BuildContext context) {
    return TeachingQueryView<TeachingGrade, TeachingGradeSession>(
      demo: demo,
      onExitDemo: onExitDemo,
      autoConnect: embedded ? false : autoConnect,
      embedded: embedded,
      active: active,
      scrollController: scrollController,
      contentInsets: contentInsets,
      tabController: tabController,
      icon: AppIcons.book,
      keys: _gradeKeys,
      copy: _gradeCopy,
      sessionFactory: sessionFactory ?? TeachingGradeSession.new,
      hasCustomSessionFactory: sessionFactory != null,
      dockFeature: PinnedDockFeature.grade,
      loginOpener: loginOpener,
      officialPageBuilder: officialPageBuilder,
      sliverResultsBuilder: _buildGradeResults,
    );
  }

  TeachingQuerySliverResults _buildGradeResults(
    BuildContext context, {
    required TeachingGradeSession session,
    required String selectedTerm,
    required AppVisualPolicy policy,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filterLabel = formatTeachingGradeTerm(selectedTerm);
    final headerTitle = selectedTerm.isEmpty
        ? '全部学期课程成绩'
        : '$selectedTerm 课程成绩';
    final records = session.records;

    return (
      semanticChildCount: records.length,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xs,
              0,
              AppSpace.xs,
              AppSpace.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        headerTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '共 ${records.length} 条记录',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabularTime,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '本次筛选：$filterLabel',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: tabularTime,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: records.length,
          itemBuilder: (context, i) => Padding(
            padding: EdgeInsets.only(
              bottom: i < records.length - 1 ? AppSpace.md : 0,
            ),
            child: _GradeRecordCard(
              key: ValueKey('teaching-grade-card-$i'),
              grade: records[i],
              highContrast: policy.highContrast,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xs,
              AppSpace.md,
              AppSpace.xs,
              0,
            ),
            child: Text(
              '以上成绩读取自学校教务页面，分数、绩点与标识均保留学校原文，不自动推算 GPA；离开页面后不留存本机记录。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GradeRecordCard extends StatelessWidget {
  const _GradeRecordCard({
    super.key,
    required this.grade,
    required this.highContrast,
  });

  static const _emptySchoolValue = '未填写';

  final TeachingGrade grade;
  final bool highContrast;

  String _rawOrMissing(String value) =>
      value.trim().isEmpty ? _emptySchoolValue : value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasScore = grade.score.trim().isNotEmpty;
    final hasNature = grade.examNature.trim().isNotEmpty;
    final hasMark = grade.mark.trim().isNotEmpty;
    final hasRetake = grade.retakeTerm.trim().isNotEmpty;

    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1.0);
            final stacked = constraints.maxWidth < 260 || scale > 1.4;

            final headerInfo = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(grade.course, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          AppIcons.calendar,
                          size: 14,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(
                          child: Text(
                            grade.term,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (hasNature)
                      _GradeTagPill(
                        label: grade.examNature,
                        background: highContrast
                            ? colors.surfaceContainerHighest
                            : colors.surfaceContainerHigh,
                        borderColor: highContrast
                            ? colors.outline
                            : colors.outlineVariant,
                        foreground: highContrast
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        highContrast: highContrast,
                      ),
                    if (hasMark)
                      _GradeMarkPill(
                        mark: grade.mark,
                        highContrast: highContrast,
                      ),
                  ],
                ),
              ],
            );

            final scoreBox = _GradeScoreBox(
              value: _rawOrMissing(grade.score),
              hasValue: hasScore,
              highContrast: highContrast,
              fullWidth: stacked,
            );

            final metricsStrip = _GradeMetricsStrip(
              originalScore: _rawOrMissing(grade.originalScore),
              credit: _rawOrMissing(grade.credit),
              gradePoint: _rawOrMissing(grade.gradePoint),
              stacked: stacked,
              highContrast: highContrast,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stacked) ...[
                  headerInfo,
                  const SizedBox(height: AppSpace.sm),
                  scoreBox,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: headerInfo),
                      const SizedBox(width: AppSpace.md),
                      scoreBox,
                    ],
                  ),
                const SizedBox(height: AppSpace.md),
                metricsStrip,
                if (hasRetake) ...[
                  const SizedBox(height: AppSpace.sm),
                  _GradeRetakeRow(
                    retakeTerm: grade.retakeTerm,
                    stacked: stacked,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GradeScoreBox extends StatelessWidget {
  const _GradeScoreBox({
    required this.value,
    required this.hasValue,
    required this.highContrast,
    required this.fullWidth,
  });

  final String value;
  final bool hasValue;
  final bool highContrast;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = hasValue
        ? (highContrast
              ? colors.surfaceContainerHighest
              : colors.primaryContainer.withValues(alpha: .72))
        : colors.surfaceContainerHighest.withValues(
            alpha: highContrast ? 1 : .6,
          );
    final border = hasValue
        ? (highContrast
              ? colors.outline
              : colors.primary.withValues(alpha: .28))
        : (highContrast ? colors.outline : colors.outlineVariant);
    final fg = hasValue
        ? (highContrast ? colors.onSurface : colors.onPrimaryContainer)
        : colors.onSurfaceVariant;

    return Semantics(
      label: '最终成绩：$value',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(width: highContrast ? 1.1 : .7, color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: fullWidth
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '最终成绩',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: hasValue ? fg : colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style:
                            (hasValue
                                    ? theme.textTheme.titleLarge
                                    : theme.textTheme.bodyMedium)
                                ?.copyWith(
                                  color: fg,
                                  fontWeight: hasValue
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontFeatures: tabularTime,
                                ),
                      ),
                    ),
                  ],
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 72),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '最终成绩',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: hasValue ? fg : colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        style:
                            (hasValue
                                    ? theme.textTheme.titleLarge
                                    : theme.textTheme.bodyMedium)
                                ?.copyWith(
                                  color: fg,
                                  fontWeight: hasValue
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontFeatures: tabularTime,
                                ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _GradeTagPill extends StatelessWidget {
  const _GradeTagPill({
    required this.label,
    required this.background,
    required this.borderColor,
    required this.foreground,
    required this.highContrast,
  });

  final String label;
  final Color background;
  final Color borderColor;
  final Color foreground;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(width: highContrast ? 1 : .6, color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: 2,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _GradeMarkPill extends StatelessWidget {
  const _GradeMarkPill({required this.mark, required this.highContrast});

  final String mark;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = highContrast
        ? colors.surfaceContainerHighest
        : colors.tertiaryContainer.withValues(alpha: .78);
    final fg = highContrast ? colors.onSurface : colors.onTertiaryContainer;
    final border = highContrast
        ? colors.outline
        : colors.tertiary.withValues(alpha: .35);

    return Semantics(
      label: '成绩标识：$mark',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(width: highContrast ? 1 : .7, color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '成绩标识',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fg.withValues(alpha: .82),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Flexible(
                child: Text(
                  mark,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GradeMetricsStrip extends StatelessWidget {
  const _GradeMetricsStrip({
    required this.originalScore,
    required this.credit,
    required this.gradePoint,
    required this.stacked,
    required this.highContrast,
  });

  final String originalScore;
  final String credit;
  final String gradePoint;
  final bool stacked;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerLow.withValues(alpha: .65);
    final border = highContrast ? colors.outline : colors.outlineVariant;
    final items = [('原始成绩', originalScore), ('学分', credit), ('绩点', gradePoint)];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(width: highContrast ? 1 : .6, color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(
                            items[i].$1,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          flex: 3,
                          child: Text(
                            items[i].$2,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (i < items.length - 1)
                      const SizedBox(height: AppSpace.xs),
                  ],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            items[i].$1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            items[i].$2,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (i < items.length - 1)
                      const SizedBox(width: AppSpace.sm),
                  ],
                ],
              ),
      ),
    );
  }
}

class _GradeRetakeRow extends StatelessWidget {
  const _GradeRetakeRow({required this.retakeTerm, required this.stacked});

  final String retakeTerm;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: tabularTime,
    );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('补重学期', style: labelStyle),
          Text(retakeTerm, style: valueStyle),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 64, child: Text('补重学期', style: labelStyle)),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(retakeTerm, style: valueStyle)),
      ],
    );
  }
}
