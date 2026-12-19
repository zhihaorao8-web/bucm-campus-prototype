import 'package:flutter/material.dart';

import '../../application/teaching_query_controller.dart';
import '../../data/appearance_repository.dart';
import '../../design/app_tokens.dart';
import '../../domain/teaching_fitness_result.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/teaching_fitness_session.dart';
import '../common/app_icons.dart';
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
  loadingConnectSubtitle: '正在准备学校可选学期，不会自动提交体测查询。',
  loadingQuerySubtitle: '正在读取学校官方体测成绩记录，请稍候。',
  loadingQueryTitle: (termLabel) => '正在查询 $termLabel 体测成绩',
  idleTitle: '准备体测成绩查询',
  idleDetail: '默认使用校园网直连，校外可在右上角切换学校 WebVPN。连接后仅获取学校可选学期，点击「查询体测成绩」后才会读取体测记录。',
  readyTitle: (termLabel) =>
      termLabel == null ? '已获取可选学期' : '已就绪 · $termLabel 学期',
  readyDetail: (targetLabel, termCount) =>
      '已从$targetLabel获取 $termCount 个可选学期，点击「查询体测成绩」读取学校记录。',
  loginDetail: (targetLabel) =>
      '当前$targetLabel会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起体测查询。',
  emptyTitle: '未查询到体测成绩',
  emptyDetail: (termLabel) =>
      '$termLabel 学期在学校页面返回空记录。如需核对，可切换其他学期后重新查询，或打开学校页面确认。',
  unavailableDetail: (targetLabel) =>
      '连接$targetLabel失败或响应超时，请检查网络连接；校外可在右上角切换学校 WebVPN 后重试。',
  unsupportedTitle: '暂时无法完整读取该学校页面',
  unsupportedDetail:
      '当前学校页面结构、表头或状态无法可靠完整读取，已停止自动解析，不会展示部分样本。请打开学校页面直接查看学校原始体测成绩。',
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
      icon: AppIcons.clock,
      keys: _fitnessKeys,
      copy: _fitnessCopy,
      sessionFactory: sessionFactory ?? TeachingFitnessSession.new,
      hasCustomSessionFactory: sessionFactory != null,
      dockFeature: PinnedDockFeature.fitness,
      loginOpener: loginOpener,
      officialPageBuilder: officialPageBuilder,
      sliverResultsBuilder: _buildFitnessResults,
    );
  }

  TeachingQuerySliverResults _buildFitnessResults(
    BuildContext context, {
    required TeachingQueryResult<TeachingFitnessResult> result,
    required AppVisualPolicy policy,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final records = result.records;

    SliverList buildList({required bool stacked}) => SliverList.builder(
      itemCount: records.length,
      itemBuilder: (context, i) => Padding(
        padding: EdgeInsets.only(
          bottom: i < records.length - 1 ? AppSpace.md : 0,
        ),
        child: _FitnessResultCard(
          key: ValueKey('teaching-fitness-card-$i'),
          result: records[i],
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
        SliverToBoxAdapter(
          child: Padding(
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
                  child: Text(
                    '${result.term} 体测成绩',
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
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1.0);
            final innerWidth =
                constraints.crossAxisExtent - AppLayout.compactCardInset * 2;
            final stacked = innerWidth < 260 || scale > 1.4;
            return stacked ? stackedList : inlineList;
          },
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
              '以上体测成绩读取自学校教务页面，总分、等级与单项均保留学校原文及原有单位，不自动换算或补造判定；离开页面后不留存本机记录。',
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

class _FitnessResultCard extends StatelessWidget {
  const _FitnessResultCard({
    super.key,
    required this.result,
    required this.highContrast,
    required this.stacked,
  });

  static const _emptySchoolValue = '未填写';

  final TeachingFitnessResult result;
  final bool highContrast;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasScore = result.score.trim().isNotEmpty;
    final hasLevel = result.level.trim().isNotEmpty;
    final scoreText = hasScore ? result.score : _emptySchoolValue;
    final levelText = hasLevel ? result.level : _emptySchoolValue;
    final visibleItems = result.items.entries
        .where((e) => e.key.trim().isNotEmpty && e.value.trim().isNotEmpty)
        .toList(growable: false);

    final scoreTile = _FitnessSummaryTile(
      label: '总成绩',
      value: scoreText,
      hasValue: hasScore,
      emphasize: true,
      highContrast: highContrast,
    );
    final levelTile = _FitnessSummaryTile(
      label: '等级',
      value: levelText,
      hasValue: hasLevel,
      emphasize: false,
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
            Text(result.plan, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                AppIcon(
                  AppIcons.calendar,
                  size: 14,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpace.xs),
                Flexible(
                  child: Text(
                    result.term,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontFeatures: tabularTime,
                    ),
                  ),
                ),
              ],
            ),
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
            if (visibleItems.isEmpty)
              _FitnessEmptyItemsNotice(highContrast: highContrast)
            else
              _FitnessItemsList(
                items: visibleItems,
                stacked: stacked,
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
    required this.hasValue,
    required this.emphasize,
    required this.highContrast,
  });

  final String label;
  final String value;
  final bool hasValue;
  final bool emphasize;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
      label: '$label：$value',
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
          child: Column(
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
    required this.stacked,
    required this.highContrast,
  });

  final List<MapEntry<String, String>> items;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  MergeSemantics(
                    child: stacked
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                items[i].key,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                items[i].value,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: tabularTime,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Text(
                                  items[i].key,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              Expanded(
                                flex: 4,
                                child: Text(
                                  items[i].value,
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: tabularTime,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  if (i < items.length - 1)
                    Divider(height: AppSpace.md, thickness: 0.5, color: border),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
