import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../../domain/blackboard.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'blackboard_practice.dart';

/// Native read-only review screen for submitted Blackboard questions.
///
/// Answers remain collapsed by default and reset whenever switching questions.
/// Original selections and school correct marks are presented independently,
/// and unknown question types are never inferred from mark counts.
class BlackboardReviewView extends ConsumerStatefulWidget {
  const BlackboardReviewView({
    super.key,
    required this.review,
    required this.busy,
    required this.onShowOfficial,
    required this.onDisconnect,
    this.onQuestionChanged,
  });

  final BlackboardReview review;
  final bool busy;
  final VoidCallback onShowOfficial;
  final VoidCallback onDisconnect;
  final VoidCallback? onQuestionChanged;

  @override
  ConsumerState<BlackboardReviewView> createState() =>
      _BlackboardReviewViewState();
}

class _BlackboardReviewViewState extends ConsumerState<BlackboardReviewView> {
  int _index = 0;
  bool _showAnswer = false;
  bool _sheetOpen = false;

  @override
  void didUpdateWidget(covariant BlackboardReviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.review, widget.review)) {
      _index = 0;
      _showAnswer = false;
    }
  }

  void _selectIndex(int next) {
    final total = widget.review.questions.length;
    if (total == 0) {
      return;
    }
    final clamped = next.clamp(0, total - 1);
    if (clamped == _index) {
      return;
    }
    setState(() {
      _index = clamped;
      _showAnswer = false;
    });
    widget.onQuestionChanged?.call();
  }

  Future<void> _openAnswerSheet() async {
    if (_sheetOpen || widget.review.questions.isEmpty) {
      return;
    }
    _sheetOpen = true;
    try {
      final selected = await showQuietSheet<int>(
        context,
        barrierLabel: '关闭答题卡',
        builder: (_) => _BlackboardAnswerSheet(
          questions: widget.review.questions,
          currentIndex: _index,
        ),
      );
      if (mounted && selected != null) {
        _selectIndex(selected);
      }
    } finally {
      _sheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final questions = widget.review.questions;

    if (questions.isEmpty) {
      return Column(
        key: const ValueKey('blackboard-review-empty'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QuietCard(
            cornerRadius: AppRadius.card,
            insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('当前复查暂无题目', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpace.xs),
                Text(
                  '未读取到可复习的题目内容，请返回官方页面确认。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: policy.highContrast
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    AppActionButton(
                      key: const ValueKey('blackboard-review-empty-official'),
                      label: '返回官方页',
                      icon: AppIcons.globe,
                      onPressed: widget.busy ? null : widget.onShowOfficial,
                    ),
                    AppActionButton(
                      key: const ValueKey('blackboard-review-empty-disconnect'),
                      label: '断开连接',
                      icon: AppIcons.logOut,
                      outlined: true,
                      onPressed: widget.onDisconnect,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }

    final safeIndex = _index.clamp(0, questions.length - 1);
    final question = questions[safeIndex];
    final kindLabel = _questionKindLabel(question);

    return Column(
      key: const ValueKey('blackboard-review-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '第 ${question.number} 题',
                    key: const ValueKey('blackboard-question-number'),
                    style: theme.textTheme.titleLarge,
                  ),
                  _InfoTag(
                    tagKey: const ValueKey('blackboard-question-progress'),
                    label: '${safeIndex + 1} / ${questions.length}',
                    tabular: true,
                    highContrast: policy.highContrast,
                  ),
                  _InfoTag(
                    tagKey: const ValueKey('blackboard-question-kind'),
                    label: kindLabel,
                    highContrast: policy.highContrast,
                  ),
                ],
              ),
              if (question is BlackboardStem) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  '得分：${question.score}',
                  key: const ValueKey('blackboard-question-score'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: policy.highContrast
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                    fontFeatures: tabularTime,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        BlackboardPracticeLauncher(
          review: widget.review,
          currentQuestion: question,
        ),
        switch (question) {
          final BlackboardChoice choice => _BlackboardChoiceCard(
            question: choice,
            showAnswer: _showAnswer,
            highContrast: policy.highContrast,
            onToggleAnswer: () => setState(() => _showAnswer = !_showAnswer),
          ),
          final BlackboardStem stem => _BlackboardStemCard(
            question: stem,
            busy: widget.busy,
            highContrast: policy.highContrast,
            onShowOfficial: widget.onShowOfficial,
          ),
          final OfficialOnly official => _BlackboardOfficialOnlyCard(
            question: official,
            busy: widget.busy,
            highContrast: policy.highContrast,
            onShowOfficial: widget.onShowOfficial,
          ),
        },
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppSpace.md),
          child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              AppActionButton(
                key: const ValueKey('blackboard-prev-question'),
                label: '上一题',
                icon: AppIcons.chevronLeft,
                outlined: true,
                onPressed: safeIndex > 0
                    ? () => _selectIndex(safeIndex - 1)
                    : null,
              ),
              AppActionButton(
                key: const ValueKey('blackboard-sheet-button'),
                label: '答题卡',
                icon: AppIcons.grid,
                outlined: true,
                onPressed: _openAnswerSheet,
              ),
              AppActionButton(
                key: const ValueKey('blackboard-next-question'),
                label: '下一题',
                icon: AppIcons.chevronRight,
                onPressed: safeIndex < questions.length - 1
                    ? () => _selectIndex(safeIndex + 1)
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            AppActionButton(
              key: const ValueKey('blackboard-review-official'),
              label: '返回官方页',
              icon: AppIcons.globe,
              outlined: true,
              onPressed: widget.busy ? null : widget.onShowOfficial,
            ),
            AppActionButton(
              key: const ValueKey('blackboard-review-disconnect'),
              label: '断开连接',
              icon: AppIcons.logOut,
              outlined: true,
              onPressed: widget.onDisconnect,
            ),
          ],
        ),
      ],
    );
  }
}

class _BlackboardChoiceCard extends StatelessWidget {
  const _BlackboardChoiceCard({
    required this.question,
    required this.showAnswer,
    required this.highContrast,
    required this.onToggleAnswer,
  });

  final BlackboardChoice question;
  final bool showAnswer;
  final bool highContrast;
  final VoidCallback onToggleAnswer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final correctAccent = highContrast
        ? colors.onSurface
        : colors.onTertiaryContainer;
    final correctBg = highContrast
        ? colors.surfaceContainerHighest
        : colors.tertiaryContainer;
    final correctBorder = highContrast
        ? colors.onSurface
        : colors.tertiary.withValues(alpha: .55);
    final selectedAccent = highContrast
        ? colors.onSurface
        : colors.onPrimaryContainer;
    final selectedBg = highContrast
        ? colors.surfaceContainerHighest
        : colors.primaryContainer;

    final sortedCorrect =
        question.correct
            .where((i) => i >= 0 && i < question.options.length)
            .toList()
          ..sort();
    final sortedSelected = question.selected == null
        ? null
        : (question.selected!
              .where((i) => i >= 0 && i < question.options.length)
              .toList()
            ..sort());

    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            question.stem,
            key: const ValueKey('blackboard-question-stem'),
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
          ),
          if (question.type == BlackboardQuestionType.unknown) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              '学校复查页未明示题型，不根据标记或已选数量推断单选或多选。',
              key: const ValueKey('blackboard-unknown-type-note'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: highContrast
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          for (var i = 0; i < question.options.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.sm),
            _ChoiceOptionTile(
              index: i,
              text: question.options[i],
              showAnswer: showAnswer,
              isCorrect: question.correct.contains(i),
              isSelected: question.selected?.contains(i) ?? false,
              highContrast: highContrast,
              correctAccent: correctAccent,
              correctBg: correctBg,
              correctBorder: correctBorder,
              selectedAccent: selectedAccent,
              selectedBg: selectedBg,
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          AppActionButton(
            key: const ValueKey('blackboard-toggle-answer'),
            label: showAnswer ? '收起校方标记与原选' : '显示校方标记与原选',
            icon: showAnswer ? AppIcons.chevronUp : AppIcons.chevronDown,
            outlined: showAnswer,
            expand: true,
            onPressed: onToggleAnswer,
          ),
          if (showAnswer) ...[
            const SizedBox(height: AppSpace.md),
            DecoratedBox(
              key: const ValueKey('blackboard-answer-panel'),
              decoration: BoxDecoration(
                color: highContrast
                    ? colors.surfaceContainerHighest
                    : colors.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.input),
                border: Border.all(
                  color: highContrast ? colors.outline : colors.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AnswerSection(
                      sectionKey: const ValueKey('blackboard-correct-summary'),
                      icon: AppIcons.check,
                      title: '校方正确标记',
                      accent: correctAccent,
                      highContrast: highContrast,
                      body: sortedCorrect
                          .map((i) => '第 ${i + 1} 项：${question.options[i]}')
                          .join('\n'),
                    ),
                    Divider(
                      height: AppSpace.lg,
                      thickness: 0.5,
                      color: highContrast
                          ? colors.outline
                          : colors.outlineVariant,
                    ),
                    _AnswerSection(
                      sectionKey: const ValueKey('blackboard-selected-summary'),
                      icon: AppIcons.info,
                      title: '本次提交原选',
                      accent: selectedAccent,
                      highContrast: highContrast,
                      body: sortedSelected != null && sortedSelected.isNotEmpty
                          ? sortedSelected
                                .map(
                                  (i) => '第 ${i + 1} 项：${question.options[i]}',
                                )
                                .join('\n')
                          : '原选未唯一对应（页面未标明或存在重复选项），请以官方页面为准。',
                      footnote:
                          question.selectedMultiple &&
                              question.type == BlackboardQuestionType.unknown
                          ? '本次提交记录包含多项原选，但学校未明示题型。'
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChoiceOptionTile extends StatelessWidget {
  const _ChoiceOptionTile({
    required this.index,
    required this.text,
    required this.showAnswer,
    required this.isCorrect,
    required this.isSelected,
    required this.highContrast,
    required this.correctAccent,
    required this.correctBg,
    required this.correctBorder,
    required this.selectedAccent,
    required this.selectedBg,
  });

  final int index;
  final String text;
  final bool showAnswer;
  final bool isCorrect;
  final bool isSelected;
  final bool highContrast;
  final Color correctAccent;
  final Color correctBg;
  final Color correctBorder;
  final Color selectedAccent;
  final Color selectedBg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final revealCorrect = showAnswer && isCorrect;
    final revealSelected = showAnswer && isSelected;

    final Color background;
    final Color borderColor;
    final double borderWidth;
    if (highContrast) {
      background = (revealCorrect || revealSelected)
          ? colors.surfaceContainerHighest
          : colors.surface;
      borderColor = (revealCorrect || revealSelected)
          ? colors.onSurface
          : colors.outline;
      borderWidth = (revealCorrect || revealSelected) ? 1.5 : 1.0;
    } else if (revealCorrect) {
      background = correctBg;
      borderColor = correctBorder;
      borderWidth = 1.2;
    } else if (revealSelected) {
      background = selectedBg.withValues(alpha: .55);
      borderColor = colors.primary.withValues(alpha: .45);
      borderWidth = 1.2;
    } else {
      background = colors.surfaceContainerHighest.withValues(alpha: .42);
      borderColor = colors.outlineVariant;
      borderWidth = 0.8;
    }

    return DecoratedBox(
      key: ValueKey('blackboard-option-$index'),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: highContrast
                        ? colors.surface
                        : colors.surface.withValues(alpha: .85),
                    borderRadius: BorderRadius.circular(AppSpace.sm),
                    border: Border.all(
                      color: highContrast
                          ? colors.outline
                          : colors.outlineVariant,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm,
                      vertical: 2,
                    ),
                    child: Text(
                      '${index + 1}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontFeatures: tabularTime,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                ),
              ],
            ),
            if (revealCorrect || revealSelected) ...[
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [
                  if (revealCorrect)
                    _OptionBadge(
                      badgeKey: ValueKey('blackboard-option-correct-$index'),
                      label: '校方正确标记',
                      icon: AppIcons.check,
                      foreground: correctAccent,
                      background: correctBg,
                      highContrast: highContrast,
                    ),
                  if (revealSelected)
                    _OptionBadge(
                      badgeKey: ValueKey('blackboard-option-selected-$index'),
                      label: '本次原选',
                      icon: AppIcons.info,
                      foreground: selectedAccent,
                      background: selectedBg,
                      highContrast: highContrast,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionBadge extends StatelessWidget {
  const _OptionBadge({
    required this.badgeKey,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    required this.highContrast,
  });

  final Key badgeKey;
  final String label;
  final AppIconData icon;
  final Color foreground;
  final Color background;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      key: badgeKey,
      decoration: BoxDecoration(
        color: highContrast ? colors.surface : background,
        borderRadius: BorderRadius.circular(AppSpace.sm),
        border: Border.all(
          color: highContrast
              ? colors.onSurface
              : foreground.withValues(alpha: .35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: 3,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 14, color: foreground),
            const SizedBox(width: AppSpace.xs),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnswerSection extends StatelessWidget {
  const _AnswerSection({
    required this.sectionKey,
    required this.icon,
    required this.title,
    required this.accent,
    required this.highContrast,
    required this.body,
    this.footnote,
  });

  final Key sectionKey;
  final AppIconData icon;
  final String title;
  final Color accent;
  final bool highContrast;
  final String body;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      key: sectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppIcon(icon, size: 16, color: accent),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          body,
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.5,
            fontFeatures: tabularTime,
          ),
        ),
        if (footnote != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            footnote!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: highContrast ? colors.onSurface : colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _BlackboardStemCard extends StatelessWidget {
  const _BlackboardStemCard({
    required this.question,
    required this.busy,
    required this.highContrast,
    required this.onShowOfficial,
  });

  final BlackboardStem question;
  final bool busy;
  final bool highContrast;
  final VoidCallback onShowOfficial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question.stem,
            key: const ValueKey('blackboard-question-stem'),
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
          ),
          const SizedBox(height: AppSpace.lg),
          DecoratedBox(
            key: const ValueKey('blackboard-stem-notice'),
            decoration: BoxDecoration(
              color: highContrast
                  ? colors.surfaceContainerHighest
                  : colors.surfaceContainerHighest.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(AppRadius.input),
              border: Border.all(
                color: highContrast ? colors.outline : colors.outlineVariant,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '学校复查页当前仅提供题干与得分，未提供可展示的选项或答案标记。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: highContrast
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AppActionButton(
                    key: const ValueKey('blackboard-stem-official'),
                    label: '返回官方页查看',
                    icon: AppIcons.globe,
                    outlined: true,
                    onPressed: busy ? null : onShowOfficial,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlackboardOfficialOnlyCard extends StatelessWidget {
  const _BlackboardOfficialOnlyCard({
    required this.question,
    required this.busy,
    required this.highContrast,
    required this.onShowOfficial,
  });

  final OfficialOnly question;
  final bool busy;
  final bool highContrast;
  final VoidCallback onShowOfficial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return QuietCard(
      key: const ValueKey('blackboard-official-only-notice'),
      cornerRadius: AppRadius.card,
      insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(
                AppIcons.info,
                size: 20,
                color: highContrast ? colors.onSurface : colors.primary,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  '第 ${question.number} 题仅支持在官方页面查看',
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            '该题包含图片、特殊格式或无法唯一对应的选项与标记，为避免误导已跳过原生解析。请返回官方页面查看完整内容。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: highContrast ? colors.onSurface : colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          AppActionButton(
            key: const ValueKey('blackboard-official-only-open'),
            label: '返回官方页查看',
            icon: AppIcons.globe,
            outlined: true,
            onPressed: busy ? null : onShowOfficial,
          ),
        ],
      ),
    );
  }
}

class _BlackboardAnswerSheet extends ConsumerWidget {
  const _BlackboardAnswerSheet({
    required this.questions,
    required this.currentIndex,
  });

  final List<BlackboardQuestion> questions;
  final int currentIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return SafeArea(
      key: const ValueKey('blackboard-answer-sheet'),
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xl,
            AppSpace.md,
            AppSpace.xl,
            AppSpace.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: policy.highContrast
                        ? colors.outline
                        : colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '答题卡（共 ${questions.length} 题）',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFeatures: tabularTime,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭答题卡',
                    icon: const AppIcon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                '选：完整选项 · 干：仅题干与得分 · 官：需官方页查看',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: policy.highContrast
                      ? colors.onSurface
                      : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      for (var i = 0; i < questions.length; i++)
                        _AnswerCardTile(
                          question: questions[i],
                          selected: i == currentIndex,
                          highContrast: policy.highContrast,
                          onTap: () => Navigator.of(context).pop(i),
                        ),
                    ],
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

class _AnswerCardTile extends StatelessWidget {
  const _AnswerCardTile({
    required this.question,
    required this.selected,
    required this.highContrast,
    required this.onTap,
  });

  final BlackboardQuestion question;
  final bool selected;
  final bool highContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shortKind = switch (question) {
      BlackboardChoice() => '选',
      BlackboardStem() => '干',
      OfficialOnly() => '官',
    };
    final semanticKind = _questionKindLabel(question);

    final bg = selected
        ? (highContrast ? colors.onSurface : colors.primaryContainer)
        : (highContrast
              ? colors.surfaceContainerHighest
              : colors.surfaceContainer);
    final fg = selected
        ? (highContrast ? colors.surface : colors.onPrimaryContainer)
        : colors.onSurface;
    final border = selected
        ? (highContrast ? colors.onSurface : colors.primary)
        : (highContrast ? colors.outline : colors.outlineVariant);

    return Semantics(
      button: true,
      selected: selected,
      label: '第 ${question.number} 题，$semanticKind${selected ? '，当前题' : ''}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
          side: BorderSide(color: border, width: selected ? 1.5 : 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('blackboard-jump-${question.number}'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 56,
              minHeight: AppLayout.minTap,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.compact,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${question.number}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabularTime,
                    ),
                  ),
                  Text(
                    shortKind,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected
                          ? fg
                          : (highContrast
                                ? colors.onSurface
                                : colors.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoTag extends StatelessWidget {
  const _InfoTag({
    required this.tagKey,
    required this.label,
    required this.highContrast,
    this.tabular = false,
  });

  final Key tagKey;
  final String label;
  final bool highContrast;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      key: tagKey,
      decoration: BoxDecoration(
        color: highContrast
            ? colors.surfaceContainerHighest
            : colors.secondaryContainer.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: highContrast ? Border.all(color: colors.outline) : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: highContrast
                ? colors.onSurface
                : colors.onSecondaryContainer,
            fontFeatures: tabular ? tabularTime : null,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

String _questionKindLabel(BlackboardQuestion question) => switch (question) {
  BlackboardChoice(:final type) => switch (type) {
    BlackboardQuestionType.singleChoice => '单选',
    BlackboardQuestionType.multipleChoice => '多选',
    BlackboardQuestionType.unknown => '题型未明示',
  },
  BlackboardStem() => '仅题干与得分',
  OfficialOnly() => '需官方页查看',
};
