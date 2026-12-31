import 'package:flutter/material.dart';

import '../../application/teaching_query_controller.dart';
import '../../data/appearance_repository.dart';
import '../../design/app_tokens.dart';
import '../../domain/teaching_fitness_result.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/teaching_fitness_session.dart';
import '../common/app_icons.dart';
import '../common/app_key_value_row.dart';
import '../common/app_skeleton.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'teaching_query_view.dart';
import '../common/visual_policy.dart';

export 'teaching_query_view.dart' show TeachingQueryTabController;

typedef TeachingFitnessSessionFactory = TeachingFitnessSession Function();
typedef TeachingFitnessLoginOpener = TeachingQueryLoginOpener;
typedef TeachingFitnessOfficialPageBuilder =
    TeachingQueryOfficialPageBuilder<TeachingFitnessSession>;

const _fitnessKeys = TeachingQueryKeys('teaching-fitness');

final _fitnessCopy = TeachingQueryCopy(
  pageTitle: '体测成绩查询',
  cardTitle: '本科体测成绩',
  cardSubtitle: '仅本人点击查询，不保存在本机；保留学校原文与原有单位',
  demoDetail: '退出示例后可查询本人体测成绩。',
  platformDetail: '体测成绩查询目前仅支持 Android。',
  termFieldLabel: '学年学期',
  termSheetTitle: '选择学年学期',
  termUnreadyPlaceholder: '连接后获取学校可选学期',
  queryLabel: '查询体测成绩',
  queryingLabel: '正在查询体测成绩',
  loginReason: '登录后返回体测成绩查询',
  loginCancelledNotice: '已取消登录，未发起体测查询',
  loginSuccessNotice: '校园账号登录成功，正在准备可选学期',
  loadingQueryTitle: (termLabel) => '正在查询 $termLabel 体测成绩',
  idleTitle: '准备体测成绩查询',
  idleDetail: '连接后仅获取可选学期。查询须由本人发起，结果不保存在本机。',
  readyTitle: (termLabel) =>
      termLabel == null ? '已获取可选学期' : '已就绪 · $termLabel 学期',
  loginDetail: (targetLabel) =>
      '当前$targetLabel会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起体测查询。',
  emptyTitle: '未查询到体测成绩',
);

/// Read-only undergraduate physical fitness query page backed by
/// [TeachingFitnessSession]. Never triggers automatic queries or invents units.
class TeachingFitnessPage extends StatelessWidget {
  const TeachingFitnessPage({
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
  final TeachingFitnessSessionFactory? sessionFactory;
  final TeachingFitnessLoginOpener? loginOpener;
  final TeachingFitnessOfficialPageBuilder? officialPageBuilder;
  final bool autoConnect;
  final bool embedded;
  final bool active;
  final ScrollController? scrollController;
  final EdgeInsets? contentInsets;
  final TeachingQueryTabController? tabController;

  @override
  Widget build(BuildContext context) {
    return TeachingQueryView<TeachingFitnessResult, TeachingFitnessSession>(
      demo: demo,
      onExitDemo: onExitDemo,
      autoConnect: embedded ? false : autoConnect,
      purpose: TeachingQueryPurpose.fitness,
      embedded: embedded,
      active: active,
      scrollController: scrollController,
      contentInsets: contentInsets,
      tabController: tabController,
      icon: AppIcons.fitness,
      keys: _fitnessKeys,
      copy: _fitnessCopy,
      sessionFactory: sessionFactory ?? TeachingFitnessSession.new,
      hasCustomSessionFactory: sessionFactory != null,
      dockFeature: PinnedDockFeature.fitness,
      loginOpener: loginOpener,
      officialPageBuilder: officialPageBuilder,
      sliverResultsBuilder: _buildFitnessResults,
      sliverQueryLoadingBuilder: _buildFitnessLoading,
    );
  }

  TeachingQuerySliverResults _buildFitnessLoading(
    BuildContext context, {
    required String selectedTerm,
    required AppVisualPolicy policy,
  }) => _fitnessSection(context, term: selectedTerm, policy: policy);

  TeachingQuerySliverResults _buildFitnessResults(
    BuildContext context, {
    required TeachingQueryResult<TeachingFitnessResult> result,
    required AppVisualPolicy policy,
    required VoidCallback? onOpenOfficial,
  }) => _fitnessSection(
    context,
    term: result.term,
    records: result.records,
    policy: policy,
  );

  TeachingQuerySliverResults _fitnessSection(
    BuildContext context, {
    required String term,
    required AppVisualPolicy policy,
    List<TeachingFitnessResult>? records,
  }) {
    final theme = Theme.of(context);
    final loading = records == null;
    final count = records?.length ?? appSkeletonCount(context);
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        0,
        AppSpace.xs,
        AppSpace.md,
      ),
      child: Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            header: true,
            child: Text('$term 体测成绩', style: theme.textTheme.titleMedium),
          ),
          Text(
            loading ? '正在读取…' : '共 $count 条记录',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
              fontFeatures: tabularTime,
            ),
          ),
        ],
      ),
    );

    SliverList buildList({required bool stacked}) => SliverList.builder(
      itemCount: count,
      addSemanticIndexes: !loading,
      itemBuilder: (context, i) {
        final card = _FitnessResultCard(
          key: loading
              ? ValueKey('teaching-fitness-skeleton-$i')
              : ValueKey('teaching-fitness-card-$i'),
          result: records?[i],
          highContrast: policy.highContrast,
          stacked: stacked,
        );
        return Padding(
          padding: EdgeInsets.only(bottom: i < count - 1 ? AppSpace.md : 0),
          child: loading
              ? ExcludeSemantics(child: IgnorePointer(child: card))
              : card,
        );
      },
    );
    // Scrolling changes sliver constraints even on the same layout branch.
    late final stackedList = buildList(stacked: true);
    late final inlineList = buildList(stacked: false);
    final list = SliverLayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        final innerWidth =
            constraints.crossAxisExtent - AppLayout.compactCardInset * 2;
        return innerWidth < 260 || scale > 1.4 ? stackedList : inlineList;
      },
    );
    return (
      semanticChildCount: records?.length ?? 0,
      slivers: [
        SliverToBoxAdapter(
          child: loading
              ? Semantics(
                  container: true,
                  liveRegion: true,
                  excludeSemantics: true,
                  label: _fitnessCopy.loadingQueryTitle(term),
                  child: header,
                )
              : header,
        ),
        if (loading)
          AppSkeletonScope(reducedMotion: policy.reducedMotion, child: list)
        else
          list,
      ],
    );
  }
}

class _FitnessResultCard extends StatelessWidget {
  const _FitnessResultCard({
    super.key,
    required this.result,
    required this.highContrast,
    required this.stacked,
  });

  final TeachingFitnessResult? result;
  final bool highContrast;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final record = result;
    final tint = record == null
        ? appSkeletonTint(context, highContrast: highContrast)
        : null;
    final visibleItems = record?.items.entries
        .where((e) => e.key.trim().isNotEmpty && e.value.trim().isNotEmpty)
        .toList(growable: false);

    final scoreTile = _FitnessSummaryTile(
      label: '总成绩',
      value: record?.score,
      emphasize: true,
      highContrast: highContrast,
      tint: tint,
    );
    final levelTile = _FitnessSummaryTile(
      label: '等级',
      value: record?.level,
      emphasize: false,
      highContrast: highContrast,
      tint: tint,
    );

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (record != null)
          Text(record.plan, style: theme.textTheme.titleMedium)
        else
          AppSkeletonText(
            expectedEm: 8,
            fraction: .62,
            style: theme.textTheme.titleMedium,
            tint: tint!,
          ),
        const SizedBox(height: AppSpace.xs),
        Row(
          children: [
            if (tint == null)
              AppIcon(
                AppIcons.calendar,
                size: 14,
                color: colors.onSurfaceVariant,
              )
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const SizedBox.square(dimension: 14),
              ),
            const SizedBox(width: AppSpace.xs),
            if (record != null)
              Flexible(
                child: Text(
                  record.term,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontFeatures: tabularTime,
                  ),
                ),
              )
            else
              Expanded(
                child: AppSkeletonLine(
                  fraction: .38,
                  style: theme.textTheme.bodySmall,
                  tint: tint!,
                ),
              ),
          ],
        ),
      ],
    );

    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (record != null) heading else AppSkeletonMask(child: heading),
            const SizedBox(height: AppSpace.md),
            if (stacked) ...[
              scoreTile,
              const SizedBox(height: AppSpace.sm),
              levelTile,
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: scoreTile),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(child: levelTile),
                ],
              ),
            const SizedBox(height: AppSpace.md),
            if (visibleItems != null && visibleItems.isEmpty)
              _FitnessEmptyItemsNotice(highContrast: highContrast)
            else
              _FitnessItemsList(
                items: visibleItems,
                tint: tint,
                highContrast: highContrast,
              ),
          ],
        ),
      ),
    );
  }
}

class _FitnessSummaryTile extends StatelessWidget {
  const _FitnessSummaryTile({
    required this.label,
    required this.value,
    required this.tint,
    required this.emphasize,
    required this.highContrast,
  });

  final String label;
  final String? value;
  final Color? tint;
  final bool emphasize;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final placeholder = tint;
    final hasValue = value?.trim().isNotEmpty == true;
    final displayValue = hasValue ? value! : '未填写';
    final usePrimaryTint = emphasize && hasValue;
    final bg = usePrimaryTint
        ? (highContrast
              ? colors.surfaceContainerHighest
              : colors.primaryContainer.withValues(alpha: .72))
        : (highContrast
              ? colors.surfaceContainerHighest
              : colors.surfaceContainerLow.withValues(alpha: .65));
    final border = usePrimaryTint
        ? (highContrast
              ? colors.outline
              : colors.primary.withValues(alpha: .28))
        : (highContrast ? colors.outline : colors.outlineVariant);
    final fg = usePrimaryTint
        ? (highContrast ? colors.onSurface : colors.onPrimaryContainer)
        : (hasValue ? colors.onSurface : colors.onSurfaceVariant);

    return Semantics(
      label: placeholder == null ? '$label：$displayValue' : null,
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
          child: placeholder != null
              ? AppSkeletonMask(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSkeletonLine(
                        fraction: emphasize ? .38 : .28,
                        style: theme.textTheme.labelSmall,
                        tint: placeholder,
                      ),
                      const SizedBox(height: 2),
                      AppSkeletonLine(
                        fraction: emphasize ? .52 : .40,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        tint: placeholder,
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: usePrimaryTint ? fg : colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      displayValue,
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
    );
  }
}

class _FitnessEmptyItemsNotice extends StatelessWidget {
  const _FitnessEmptyItemsNotice({required this.highContrast});

  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerLow.withValues(alpha: .55);
    final border = highContrast ? colors.outline : colors.outlineVariant;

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
        child: Row(
          children: [
            AppIcon(AppIcons.info, size: 16, color: colors.onSurfaceVariant),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                '学校未提供单项成绩',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FitnessItemsList extends StatelessWidget {
  const _FitnessItemsList({
    required this.items,
    required this.highContrast,
    required this.tint,
  });

  final List<MapEntry<String, String>>? items;
  final Color? tint;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerLow.withValues(alpha: .65);
    final border = highContrast ? colors.outline : colors.outlineVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tint != null)
          AppSkeletonMask(
            child: AppSkeletonLine(
              fraction: .23,
              style: theme.textTheme.labelMedium,
              tint: tint!,
            ),
          )
        else
          Text(
            '单项成绩',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: AppSpace.xs),
        DecoratedBox(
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
            child: items == null
                ? AppSkeletonMask(child: _FitnessItemPlaceholders(tint: tint!))
                : AppKeyValueGroup(
                    rows: [
                      for (final item in items!)
                        AppKeyValueRow(
                          label: item.key,
                          value: item.value,
                          tabular: true,
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// A neutral detail area, with room for a few label/value pairs. Avoid
/// inferring test types, units, or quantities from any previous result.
class _FitnessItemPlaceholders extends StatelessWidget {
  const _FitnessItemPlaceholders({required this.tint});

  final Color tint;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final em = MediaQuery.textScalerOf(context).scale(AppType.body);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final stacked = width < 260 || (width <= 320 && em >= 24);
        const widths = [(.71, .41), (.57, .32), (.90, .39)];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, pair) in widths.indexed) ...[
              if (i > 0) SizedBox(height: stacked ? AppSpace.md : AppSpace.sm),
              if (stacked) ...[
                AppSkeletonLine(
                  fraction: pair.$1 * .55,
                  style: styles.bodyMedium,
                  tint: tint,
                ),
                const SizedBox(height: AppSpace.xs),
                AppSkeletonLine(
                  fraction: pair.$2 * .78,
                  style: styles.bodyLarge,
                  tint: tint,
                ),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: em * 4.5,
                      child: AppSkeletonLine(
                        fraction: pair.$1,
                        style: styles.bodyMedium,
                        tint: tint,
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: AppSkeletonLine(
                        fraction: pair.$2,
                        style: styles.bodyLarge,
                        tint: tint,
                      ),
                    ),
                  ],
                ),
            ],
          ],
        );
      },
    );
  }
}
