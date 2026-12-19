import 'package:flutter/material.dart';

import '../../application/teaching_query_controller.dart';
import '../../data/appearance_repository.dart';
import '../../design/app_tokens.dart';
import '../../domain/teaching_exam.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/teaching_exam_session.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'teaching_query_view.dart';

export 'teaching_query_view.dart'
    show
        TeachingExamOfficialPage,
        TeachingQueryNoticeCard,
        TeachingQueryOfficialPage,
        TeachingQueryTabController,
        TeachingTermSelector,
        showTeachingAnchoredMenu,
        showTeachingTermPopover;

typedef TeachingExamSessionFactory = TeachingExamSession Function();
typedef TeachingExamLoginOpener = TeachingQueryLoginOpener;
typedef TeachingExamOfficialPageBuilder =
    TeachingQueryOfficialPageBuilder<TeachingExamSession>;

const _examKeys = TeachingQueryKeys('teaching-exam');

final _examCopy = TeachingQueryCopy(
  pageTitle: '考试安排查询',
  cardTitle: '本科考试安排',
  cardSubtitle: '仅本人点击查询，不保存在本机；包含提前与期末考试',
  demoDetail: '退出示例后可查询本人考试安排。',
  platformDetail: '考试安排查询目前仅支持 Android。',
  termFieldLabel: '学年学期',
  termSheetTitle: '选择学年学期',
  termUnreadyPlaceholder: '连接后获取学校可选学期',
  queryLabel: '查询考试安排',
  queryingLabel: '正在查询考试安排',
  loginReason: '登录后返回考试安排查询',
  loginCancelledNotice: '已取消登录，未发起考试查询',
  loginSuccessNotice: '校园账号登录成功，正在准备可选学期',
  loadingConnectSubtitle: '正在准备学校可选学期，不会自动提交考试查询。',
  loadingQuerySubtitle: '正在读取学校官方考试安排，请稍候。',
  loadingQueryTitle: (termLabel) => '正在查询 $termLabel 考试安排',
  idleTitle: '准备考试安排查询',
  idleDetail: '默认使用校园网直连，校外可在右上角切换学校 WebVPN。连接后仅获取学校可选学期，点击「查询考试安排」后才会读取考试安排。',
  readyTitle: (termLabel) =>
      termLabel == null ? '已获取可选学期' : '已就绪 · $termLabel 学期',
  readyDetail: (targetLabel, termCount) =>
      '已从$targetLabel获取 $termCount 个可选学期，点击「查询考试安排」读取学校安排。',
  loginDetail: (targetLabel) =>
      '当前$targetLabel会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起考试查询。',
  emptyTitle: '没有考试安排',
  emptyDetail: (termLabel) =>
      '$termLabel 学期未查询到提前考试或期末考试安排。如需核对，可切换其他学期后重新查询，或打开学校页面确认。',
  unavailableDetail: (targetLabel) =>
      '连接$targetLabel失败或响应超时，请检查网络连接；校外可在右上角切换学校 WebVPN 后重试。',
  unsupportedTitle: '暂时无法读取该学校页面',
  unsupportedDetail: '当前学校页面结构、表头或分页状态无法完整读取，已停止自动解析。请打开学校页面直接查看学校原始考试安排。',
);

String _examCategoryLabel(TeachingExamCategory category) => switch (category) {
  TeachingExamCategory.early => '提前考试',
  TeachingExamCategory.finalExam => '期末考试',
};

String _examFailureReason(TeachingExamStatus status) => switch (status) {
  TeachingExamStatus.unavailable => '暂时无法连接',
  TeachingExamStatus.unsupported => '页面暂无法读取',
  TeachingExamStatus.login => '需要登录认证',
  _ => '未能读取',
};

List<(TeachingExamCategory, TeachingExamStatus)> _failedExamSources(
  TeachingQueryResult<TeachingExam> result,
) {
  final statuses = result.sourceStatuses;
  return [
    for (final category in TeachingExamCategory.values)
      if (statuses[category] == TeachingExamStatus.unavailable ||
          statuses[category] == TeachingExamStatus.unsupported ||
          statuses[category] == TeachingExamStatus.login)
        (category, statuses[category]!),
  ];
}

/// Read-only undergraduate exam query page backed by [TeachingExamSession].
/// Never triggers automatic queries or persists school records.
class TeachingExamPage extends StatelessWidget {
  const TeachingExamPage({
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
  final TeachingExamSessionFactory? sessionFactory;
  final TeachingExamLoginOpener? loginOpener;
  final TeachingExamOfficialPageBuilder? officialPageBuilder;
  final bool autoConnect;
  final bool embedded;
  final bool active;
  final ScrollController? scrollController;
  final EdgeInsets? contentInsets;
  final TeachingQueryTabController? tabController;

  @override
  Widget build(BuildContext context) {
    return TeachingQueryView<TeachingExam, TeachingExamSession>(
      demo: demo,
      onExitDemo: onExitDemo,
      autoConnect: embedded ? false : autoConnect,
      purpose: TeachingQueryPurpose.exam,
      embedded: embedded,
      active: active,
      scrollController: scrollController,
      contentInsets: contentInsets,
      tabController: tabController,
      icon: AppIcons.calendarWeek,
      keys: _examKeys,
      copy: _examCopy,
      sessionFactory: sessionFactory ?? TeachingExamSession.new,
      hasCustomSessionFactory: sessionFactory != null,
      dockFeature: PinnedDockFeature.exam,
      loginOpener: loginOpener,
      officialPageBuilder: officialPageBuilder,
      statusNoticeBuilder: _buildExamStatusNotice,
      sliverResultsBuilder: _buildExamResults,
    );
  }

  TeachingQueryCustomNotice? _buildExamStatusNotice(
    BuildContext context, {
    required TeachingQueryResult<TeachingExam>? result,
    required TeachingExamStatus status,
    required CampusLoginTarget target,
    required bool isBusy,
    required bool canRetryQuery,
    required VoidCallback onQuery,
    required VoidCallback onReconnect,
    required VoidCallback onLogin,
    required VoidCallback? onOpenOfficial,
  }) {
    if (result == null) return null;
    final failedSources = _failedExamSources(result);
    if (failedSources.isEmpty) return null;
    if (status == TeachingExamStatus.results) {
      final records = result.records;
      return TeachingQueryCustomNotice(
        includesOfficialAction: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildResultsHeader(
              context,
              term: result.term,
              count: records.length,
            ),
            const SizedBox(height: AppSpace.md),
            _buildPartialFailureCard(
              failedSources: failedSources,
              availableCategories: {
                for (final record in records)
                  _examCategoryLabel(record.category),
              },
              onOpenOfficial: onOpenOfficial,
              onOpenLogin: isBusy ? null : onLogin,
            ),
          ],
        ),
      );
    }
    if (status != TeachingExamStatus.unavailable &&
        status != TeachingExamStatus.unsupported &&
        status != TeachingExamStatus.login &&
        status != TeachingExamStatus.empty) {
      return null;
    }

    final statuses = result.sourceStatuses;
    final emptySources = [
      for (final category in TeachingExamCategory.values)
        if (statuses[category] == TeachingExamStatus.empty)
          _examCategoryLabel(category),
    ];
    final failedSummary = failedSources
        .map(
          (entry) =>
              '${_examCategoryLabel(entry.$1)}（${_examFailureReason(entry.$2)}）',
        )
        .join('、');

    final hasLoginFailure =
        status == TeachingExamStatus.login ||
        failedSources.any((entry) => entry.$2 == TeachingExamStatus.login);
    final hasUnsupportedFailure =
        status == TeachingExamStatus.unsupported ||
        failedSources.any(
          (entry) => entry.$2 == TeachingExamStatus.unsupported,
        );

    final String detail;
    if (emptySources.isNotEmpty) {
      detail =
          '${emptySources.join('、')}返回空记录，但$failedSummary，结果不完整，无法确认本学期考试情况。请打开学校页面确认或稍后重试。';
    } else {
      detail = '$failedSummary，本次未能读取到可用考试安排。请打开学校页面确认或重试。';
    }

    if (hasLoginFailure) {
      return TeachingQueryCustomNotice(
        includesOfficialAction: true,
        child: TeachingQueryNoticeCard(
          cardKey: _examKeys.loginCard,
          icon: AppIcons.info,
          errorTone: true,
          title: '部分或全部考试来源需要登录',
          detail: detail,
          actions: [
            AppActionButton(
              key: _examKeys.loginButton,
              label: '登录校园账号',
              icon: AppIcons.globe,
              onPressed: isBusy ? null : onLogin,
            ),
            AppActionButton(
              key: _examKeys.openOfficial,
              label: '打开学校页面',
              icon: AppIcons.globe,
              outlined: true,
              onPressed: onOpenOfficial,
            ),
          ],
        ),
      );
    }

    if (hasUnsupportedFailure) {
      return TeachingQueryCustomNotice(
        includesOfficialAction: true,
        child: TeachingQueryNoticeCard(
          cardKey: _examKeys.unsupportedCard,
          icon: AppIcons.info,
          errorTone: true,
          title: '部分或全部考试页面暂无法读取',
          detail: detail,
          actions: [
            AppActionButton(
              key: _examKeys.openOfficial,
              label: '打开学校页面',
              icon: AppIcons.globe,
              outlined: false,
              onPressed: onOpenOfficial,
            ),
            AppActionButton(
              key: _examKeys.reconnect,
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: true,
              onPressed: isBusy ? null : onReconnect,
            ),
          ],
        ),
      );
    }

    return TeachingQueryCustomNotice(
      includesOfficialAction: true,
      child: TeachingQueryNoticeCard(
        cardKey: _examKeys.unavailableCard,
        icon: AppIcons.info,
        errorTone: true,
        title: '未能完整读取考试安排',
        detail: detail,
        actions: [
          if (canRetryQuery)
            AppActionButton(
              key: _examKeys.retryQuery,
              label: '重试查询',
              icon: AppIcons.refresh,
              onPressed: isBusy ? null : onQuery,
            ),
          AppActionButton(
            key: _examKeys.reconnect,
            label: '重新连接',
            icon: AppIcons.sync,
            outlined: canRetryQuery,
            onPressed: isBusy ? null : onReconnect,
          ),
          AppActionButton(
            key: _examKeys.openOfficial,
            label: '打开学校页面',
            icon: AppIcons.globe,
            outlined: true,
            onPressed: onOpenOfficial,
          ),
        ],
      ),
    );
  }

  TeachingQuerySliverResults _buildExamResults(
    BuildContext context, {
    required TeachingQueryResult<TeachingExam> result,
    required AppVisualPolicy policy,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final records = result.records;
    final statuses = result.sourceStatuses;
    final failedSources = _failedExamSources(result);
    final emptySources = [
      for (final category in TeachingExamCategory.values)
        if (statuses[category] == TeachingExamStatus.empty)
          _examCategoryLabel(category),
    ];
    SliverList buildList({required bool stacked}) => SliverList.builder(
      itemCount: records.length,
      itemBuilder: (context, i) => Padding(
        padding: EdgeInsets.only(
          bottom: i < records.length - 1 ? AppSpace.md : 0,
        ),
        child: _ExamRecordCard(
          key: ValueKey('teaching-exam-card-$i'),
          index: i,
          exam: records[i],
          highContrast: policy.highContrast,
          stacked: stacked,
        ),
      ),
    );
    // Scrolling changes sliver constraints even on the same layout branch.
    late final stackedList = buildList(stacked: true);
    late final inlineList = buildList(stacked: false);

    return (
      semanticChildCount: records.length,
      slivers: [
        if (failedSources.isEmpty)
          SliverToBoxAdapter(
            child: _buildResultsHeader(
              context,
              term: result.term,
              count: records.length,
              emptySources: emptySources,
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.only(top: AppSpace.md),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(1.0);
              final innerWidth =
                  constraints.crossAxisExtent - AppLayout.compactCardInset * 2;
              final stacked = innerWidth < 260 || scale > 1.4;
              return stacked ? stackedList : inlineList;
            },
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
              '以上安排读取自学校教务页面，时间保留学校原文；离开页面后不留存本机记录。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultsHeader(
    BuildContext context, {
    required String term,
    required int count,
    List<String> emptySources = const [],
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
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
                child: Text('$term 考试安排', style: theme.textTheme.titleMedium),
              ),
              Text(
                '共 $count 条安排',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabularTime,
                ),
              ),
            ],
          ),
          if (emptySources.isNotEmpty &&
              emptySources.length < TeachingExamCategory.values.length) ...[
            const SizedBox(height: 2),
            Text(
              '${emptySources.join('、')}无安排',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPartialFailureCard({
    required List<(TeachingExamCategory, TeachingExamStatus)> failedSources,
    required Set<String> availableCategories,
    required VoidCallback? onOpenOfficial,
    required VoidCallback? onOpenLogin,
  }) {
    final failedText = failedSources
        .map(
          (entry) =>
              '${_examCategoryLabel(entry.$1)}（${_examFailureReason(entry.$2)}）',
        )
        .join('、');
    final availableText = availableCategories.isEmpty
        ? '已读取到的安排'
        : availableCategories.join('、');
    final needsLogin = failedSources.any(
      (entry) => entry.$2 == TeachingExamStatus.login,
    );

    return TeachingQueryNoticeCard(
      cardKey: const ValueKey('teaching-exam-partial-failure'),
      icon: AppIcons.info,
      errorTone: true,
      title: '部分考试安排未能读取',
      detail: '$failedText未读取成功，下方仅展示已获取的$availableText。请打开学校页面核对完整考试安排。',
      actions: [
        if (needsLogin)
          AppActionButton(
            key: _examKeys.loginButton,
            label: '登录校园账号',
            icon: AppIcons.globe,
            onPressed: onOpenLogin,
          ),
        AppActionButton(
          key: _examKeys.openOfficial,
          label: '打开学校页面',
          icon: AppIcons.globe,
          outlined: needsLogin,
          onPressed: onOpenOfficial,
        ),
      ],
    );
  }
}

class _ExamRecordCard extends StatelessWidget {
  const _ExamRecordCard({
    super.key,
    required this.index,
    required this.exam,
    required this.highContrast,
    required this.stacked,
  });

  final int index;
  final TeachingExam exam;
  final bool highContrast;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timeText = exam.time.trim().isEmpty ? '时间待学校补充' : exam.time;
    final details = <(String label, String value)>[
      if (exam.campus.trim().isNotEmpty) ('校区', exam.campus),
      if (exam.room.trim().isNotEmpty) ('考场', exam.room),
      if (exam.examiner.trim().isNotEmpty) ('主考', exam.examiner),
      if (exam.note.trim().isNotEmpty) ('备注', exam.note),
    ];

    final categoryBadge = _ExamCategoryBadge(
      key: ValueKey('teaching-exam-category-$index'),
      category: exam.category,
      highContrast: highContrast,
    );

    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stacked) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: categoryBadge,
              ),
              const SizedBox(height: AppSpace.xs),
              Text(exam.course, style: theme.textTheme.titleMedium),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      exam.course,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  categoryBadge,
                ],
              ),
            const SizedBox(height: AppSpace.sm),
            DecoratedBox(
              decoration: BoxDecoration(
                color: highContrast
                    ? colors.surfaceContainerHighest
                    : colors.primaryContainer.withValues(alpha: .58),
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  width: highContrast ? 1 : .7,
                  color: highContrast
                      ? colors.outline
                      : colors.primary.withValues(alpha: .22),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: AppSpace.sm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: AppIcon(
                        AppIcons.clock,
                        size: AppControl.icon,
                        color: highContrast ? colors.onSurface : colors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        timeText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: highContrast
                              ? colors.onSurface
                              : colors.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabularTime,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              for (var i = 0; i < details.length; i++) ...[
                _ExamFieldRow(
                  label: details[i].$1,
                  value: details[i].$2,
                  stacked: stacked,
                ),
                if (i < details.length - 1) const SizedBox(height: AppSpace.xs),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ExamCategoryBadge extends StatelessWidget {
  const _ExamCategoryBadge({
    super.key,
    required this.category,
    required this.highContrast,
  });

  final TeachingExamCategory category;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = _examCategoryLabel(category);
    final isEarly = category == TeachingExamCategory.early;

    final bg = highContrast
        ? colors.surfaceContainerHighest
        : (isEarly
              ? colors.tertiaryContainer.withValues(alpha: .82)
              : colors.secondaryContainer.withValues(alpha: .78));
    final fg = highContrast
        ? colors.onSurface
        : (isEarly ? colors.onTertiaryContainer : colors.onSecondaryContainer);
    final border = highContrast
        ? colors.outline
        : (isEarly
              ? colors.tertiary.withValues(alpha: .32)
              : colors.secondary.withValues(alpha: .28));

    return Semantics(
      label: '考试类型：$label',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(width: highContrast ? 1 : .7, color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: 3,
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExamFieldRow extends StatelessWidget {
  const _ExamFieldRow({
    required this.label,
    required this.value,
    required this.stacked,
  });

  final String label;
  final String value;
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
          Text(label, style: labelStyle),
          Text(value, style: valueStyle),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 56, child: Text(label, style: labelStyle)),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(value, style: valueStyle)),
      ],
    );
  }
}
