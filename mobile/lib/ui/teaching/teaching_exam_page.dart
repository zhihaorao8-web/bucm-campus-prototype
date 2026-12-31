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
import '../common/app_key_value_row.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_skeleton.dart';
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
  loadingQueryTitle: (termLabel) => '正在查询 $termLabel 考试安排',
  idleTitle: '准备考试安排查询',
  idleDetail: '连接后仅获取可选学期。查询须由本人发起，结果不保存在本机。',
  readyTitle: (termLabel) =>
      termLabel == null ? '已获取可选学期' : '已就绪 · $termLabel 学期',
  loginDetail: (targetLabel) =>
      '当前$targetLabel会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起考试查询。',
  emptyTitle: '没有考试安排',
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
      sliverQueryLoadingBuilder: _buildExamLoading,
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

    final detail = [
      if (emptySources.isNotEmpty) "${emptySources.join('、')}无记录",
      failedSummary,
    ].join(' · ');
    final targetLabel = teachingTargetLabel(target);

    if (hasLoginFailure) {
      return TeachingQueryCustomNotice(
        includesOfficialAction: true,
        requiresLogin: true,
        child: TeachingQueryNoticeCard(
          cardKey: _examKeys.loginCard,
          icon: AppIcons.info,
          errorTone: true,
          title: '需要登录校园账号',
          detail: '$targetLabel · $detail',
          infoDisclosure: AppInfoDisclosure(
            label: '登录说明',
            content: _examCopy.loginDetail(targetLabel),
          ),
          actions: [
            AppActionButton(
              key: _examKeys.loginButton,
              label: '登录校园账号',
              icon: AppIcons.globe,
              prominent: true,
              expand: true,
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
          title: '暂不支持解析此页面',
          detail: '$detail · 请打开学校页面查看',
          actions: [
            AppActionButton(
              key: _examKeys.openOfficial,
              label: '打开学校页面',
              icon: AppIcons.globe,
              prominent: true,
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
        title: canRetryQuery ? '本次查询未完成' : '连接失败',
        detail: '$targetLabel · $detail',
        actions: [
          if (canRetryQuery)
            AppActionButton(
              key: _examKeys.retryQuery,
              label: '重试查询',
              icon: AppIcons.refresh,
              prominent: true,
              onPressed: isBusy ? null : onQuery,
            ),
          AppActionButton(
            key: _examKeys.reconnect,
            label: '重新连接',
            icon: AppIcons.sync,
            outlined: canRetryQuery,
            prominent: !canRetryQuery,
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

  TeachingQuerySliverResults _buildExamLoading(
    BuildContext context, {
    required String selectedTerm,
    required AppVisualPolicy policy,
  }) => (
    semanticChildCount: 0,
    slivers: [
      SliverToBoxAdapter(
        child: Semantics(
          container: true,
          liveRegion: true,
          excludeSemantics: true,
          label: _examCopy.loadingQueryTitle(selectedTerm),
          child: _buildResultsHeader(context, term: selectedTerm, count: null),
        ),
      ),
      AppSkeletonScope(
        reducedMotion: policy.reducedMotion,
        child: _examList(
          count: appSkeletonCount(context),
          highContrast: policy.highContrast,
        ),
      ),
    ],
  );

  Widget _examList({
    required int count,
    required bool highContrast,
    List<TeachingExam>? records,
    VoidCallback? onOpenOfficial,
  }) {
    SliverList buildList({required bool stacked}) => SliverList.builder(
      itemCount: count,
      addSemanticIndexes: records != null,
      itemBuilder: (context, i) => Padding(
        padding: EdgeInsets.only(bottom: i < count - 1 ? AppSpace.md : 0),
        child: records == null
            ? ExcludeSemantics(
                child: IgnorePointer(
                  child: _ExamSkeletonCard(
                    key: ValueKey('teaching-exam-skeleton-$i'),
                    highContrast: highContrast,
                    stacked: stacked,
                  ),
                ),
              )
            : _ExamRecordCard(
                key: ValueKey('teaching-exam-card-$i'),
                index: i,
                exam: records[i],
                onOpenOfficial: onOpenOfficial,
                highContrast: highContrast,
                stacked: stacked,
              ),
      ),
    );
    late final stackedList = buildList(stacked: true);
    late final inlineList = buildList(stacked: false);
    return SliverPadding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1.0);
          final innerWidth =
              constraints.crossAxisExtent - AppLayout.compactCardInset * 2;
          return innerWidth < 260 || scale > 1.4 ? stackedList : inlineList;
        },
      ),
    );
  }

  TeachingQuerySliverResults _buildExamResults(
    BuildContext context, {
    required TeachingQueryResult<TeachingExam> result,
    required AppVisualPolicy policy,
    required VoidCallback? onOpenOfficial,
  }) {
    final records = result.records;
    final statuses = result.sourceStatuses;
    final failedSources = _failedExamSources(result);
    final emptySources = [
      for (final category in TeachingExamCategory.values)
        if (statuses[category] == TeachingExamStatus.empty)
          _examCategoryLabel(category),
    ];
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
        _examList(
          count: records.length,
          highContrast: policy.highContrast,
          records: records,
          onOpenOfficial: onOpenOfficial,
        ),
      ],
    );
  }

  Widget _buildResultsHeader(
    BuildContext context, {
    required String term,
    required int? count,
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
                count == null ? '正在读取…' : '共 $count 条安排',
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
      detail: '$failedText · 仅显示$availableText',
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
    required this.onOpenOfficial,
    required this.highContrast,
    required this.stacked,
  });

  final int index;
  final TeachingExam exam;
  final VoidCallback? onOpenOfficial;
  final bool highContrast;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timeText = exam.time.trim().isEmpty ? '时间未提供' : exam.time;
    final details = <(String label, String? value)>[
      ('考场', exam.room.trim().isEmpty ? null : exam.room),
      if (exam.campus.trim().isNotEmpty) ('校区', exam.campus),
      if (exam.examiner.trim().isNotEmpty) ('主考', exam.examiner),
      if (exam.note.trim().isNotEmpty) ('备注', exam.note),
    ];

    final categoryBadge = _ExamCategoryBadge(
      key: ValueKey('teaching-exam-category-$index'),
      category: exam.category,
      highContrast: highContrast,
    );

    return _ExamCardShell(
      stacked: stacked,
      highContrast: highContrast,
      course: Text(exam.course, style: theme.textTheme.titleMedium),
      categoryBadge: categoryBadge,
      time: Row(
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
      details: AppKeyValueGroup(
        rows: [
          for (final (label, value) in details)
            AppKeyValueRow(label: label, value: value),
        ],
      ),
      action: exam.room.trim().isEmpty || exam.time.trim().isEmpty
          ? Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: ValueKey('exam-check-official-$index'),
                icon: const AppIcon(AppIcons.globe, size: AppControl.icon),
                label: const Text('去学校页面核对'),
                onPressed: onOpenOfficial,
              ),
            )
          : null,
    );
  }
}

class _ExamSkeletonCard extends StatelessWidget {
  const _ExamSkeletonCard({
    super.key,
    required this.stacked,
    required this.highContrast,
  });

  final bool stacked;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final tint = appSkeletonTint(context, highContrast: highContrast);
    final badgeStyle = text.labelSmall?.copyWith(fontWeight: FontWeight.w600);
    final badgeWidth = scaler.scale(badgeStyle?.fontSize ?? AppType.label) * 4;
    return _ExamCardShell(
      stacked: stacked,
      highContrast: highContrast,
      skeleton: true,
      course: AppSkeletonMask(
        child: AppSkeletonLine(
          fraction: .64,
          style: text.titleMedium,
          tint: tint,
        ),
      ),
      categoryBadge: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: .52,
          ),
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(
            width: highContrast ? 1 : .7,
            color: highContrast
                ? theme.colorScheme.outline
                : theme.colorScheme.outlineVariant,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: 3,
          ),
          child: SizedBox(
            width: badgeWidth,
            child: AppSkeletonMask(
              child: AppSkeletonLine(
                fraction: .84,
                alignment: Alignment.center,
                style: badgeStyle,
                tint: tint,
              ),
            ),
          ),
        ),
      ),
      time: AppSkeletonMask(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: DecoratedBox(
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                child: const SizedBox.square(dimension: AppControl.icon),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: AppSkeletonText(
                expectedEm: 9.1,
                fraction: .74,
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                tint: tint,
              ),
            ),
          ],
        ),
      ),
      // Only the room row is guaranteed. The remaining details are optional.
      details: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final em = scaler.scale(AppType.body);
          final labelWidth =
              scaler.scale(text.bodyMedium?.fontSize ?? AppType.label) * 2;
          final vertical =
              width < 260 ||
              (width <= 320 && em >= 24) ||
              width - labelWidth - AppSpace.md < 6 * em;
          final label = SizedBox(
            width: labelWidth,
            child: AppSkeletonLine(
              fraction: .9,
              style: text.bodyMedium,
              tint: tint,
            ),
          );
          final room = AppSkeletonLine(
            fraction: .47,
            style: text.bodyLarge,
            tint: tint,
          );
          return AppSkeletonMask(
            child: vertical
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label,
                      const SizedBox(height: AppSpace.xs),
                      room,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label,
                      const SizedBox(width: AppSpace.md),
                      Expanded(child: room),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _ExamCardShell extends StatelessWidget {
  const _ExamCardShell({
    required this.stacked,
    required this.highContrast,
    required this.course,
    required this.categoryBadge,
    required this.time,
    required this.details,
    this.skeleton = false,
    this.action,
  });

  final bool stacked;
  final bool highContrast;
  final bool skeleton;
  final Widget course;
  final Widget categoryBadge;
  final Widget time;
  final Widget details;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
              course,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: course),
                  const SizedBox(width: AppSpace.sm),
                  categoryBadge,
                ],
              ),
            const SizedBox(height: AppSpace.sm),
            DecoratedBox(
              decoration: BoxDecoration(
                color: highContrast
                    ? colors.surfaceContainerHighest
                    : skeleton
                    ? colors.surfaceContainerLow.withValues(alpha: .65)
                    : colors.primaryContainer.withValues(alpha: .58),
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  width: highContrast ? 1 : .7,
                  color: highContrast
                      ? colors.outline
                      : skeleton
                      ? colors.outlineVariant
                      : colors.primary.withValues(alpha: .22),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: AppSpace.sm,
                ),
                child: time,
              ),
            ),
            const SizedBox(height: AppSpace.md),
            details,
            ?action,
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
