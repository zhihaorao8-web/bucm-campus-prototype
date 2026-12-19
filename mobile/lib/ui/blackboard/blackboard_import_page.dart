import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/blackboard_notebook.dart';
import '../../design/app_tokens.dart';
import '../../domain/blackboard.dart';
import '../../domain/blackboard_import.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'blackboard_practice.dart';

/// Offline personal question-bank import page. Never accesses the network,
/// school sessions, or stored credentials; clears all imported content on exit.
class BlackboardImportPage extends ConsumerStatefulWidget {
  const BlackboardImportPage({super.key, this.notebookBuilder});

  final BlackboardNotebook Function(BlackboardReview review)? notebookBuilder;

  @override
  ConsumerState<BlackboardImportPage> createState() =>
      _BlackboardImportPageState();
}

class _BlackboardImportPageState extends ConsumerState<BlackboardImportPage> {
  final _scrollController = ScrollController();
  final _textController = TextEditingController();

  BlackboardReview? _imported;
  BlackboardNotebook? _customNotebook;
  bool _usedExample = false;
  bool _oversizedRejected = false;
  String? _error;
  bool _confirmingExample = false;

  @override
  void dispose() {
    _clearImported();
    _textController.clear();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _clearImported() {
    _imported = null;
    _usedExample = false;
    _customNotebook?.dispose();
    _customNotebook = null;
  }

  void _resetScroll() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _handleOversizedEdit() {
    if (!mounted) {
      return;
    }
    setState(() {
      _oversizedRejected = true;
      _error = '题库过大，请拆分后导入';
    });
  }

  Future<void> _handleFillExample() async {
    if (_confirmingExample) {
      return;
    }
    if (_textController.text.trim().isNotEmpty) {
      _confirmingExample = true;
      bool? confirmed;
      try {
        confirmed = await showBlackboardConfirmSheet(
          context,
          barrierLabel: '取消填入示例',
          sheetKey: const ValueKey('blackboard-import-example-sheet'),
          title: '覆盖当前内容并填入示例？',
          message: '输入框已有内容，继续将替换为内置合成示例 JSON。示例仅用于演示格式，与学校题目无关。',
          cancelKey: const ValueKey('blackboard-import-example-cancel'),
          cancelLabel: '取消',
          cancelIcon: AppIcons.close,
          confirmKey: const ValueKey('blackboard-import-example-confirm'),
          confirmLabel: '确认填入示例',
          confirmIcon: AppIcons.copy,
        );
      } finally {
        _confirmingExample = false;
      }
      if (confirmed != true || !mounted) {
        return;
      }
    }
    setState(() {
      _textController.text = blackboardImportExample;
      _oversizedRejected = false;
      _error = null;
    });
  }

  void _handleClearInput() {
    setState(() {
      _textController.clear();
      _oversizedRejected = false;
      _error = null;
    });
  }

  void _handleImport() {
    if (_oversizedRejected) {
      return;
    }
    final raw = _textController.text;
    try {
      final review = importBlackboardBank(raw);
      final usedExample = raw.trim() == blackboardImportExample.trim();
      setState(() {
        _clearImported();
        _imported = review;
        _usedExample = usedExample;
        if (widget.notebookBuilder != null) {
          _customNotebook = widget.notebookBuilder!(review);
        }
        _textController.clear();
        _oversizedRejected = false;
        _error = null;
      });
      _resetScroll();
    } on FormatException catch (e) {
      setState(() {
        _error = e.message.isNotEmpty ? e.message : '导入格式不正确，请参照示例';
      });
    } catch (_) {
      setState(() {
        _error = '导入失败，请检查 JSON 格式后重试';
      });
    }
  }

  void _handleReimport() {
    setState(() {
      _clearImported();
      _textController.clear();
      _oversizedRejected = false;
      _error = null;
    });
    _resetScroll();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final muted = policy.highContrast
        ? colors.onSurface
        : colors.onSurfaceVariant;
    final imported = _imported;

    return BlackboardMiuixScaffold(
      scaffoldKey: const ValueKey('blackboard-import-page'),
      scrollKey: const ValueKey('blackboard-import-scroll'),
      backButtonKey: const ValueKey('blackboard-import-back'),
      title: '独立题库',
      scrollController: _scrollController,
      children: imported == null
          ? _buildInputChildren(context, theme, colors, policy, muted)
          : _buildImportedChildren(
              context,
              theme,
              colors,
              policy,
              muted,
              imported,
            ),
    );
  }

  List<Widget> _buildInputChildren(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    AppVisualPolicy policy,
    Color muted,
  ) {
    final length = _textController.text.length;
    final hasText = _textController.text.trim().isNotEmpty;
    final canImport = hasText && !_oversizedRejected;
    return [
      QuietCard(
        key: const ValueKey('blackboard-import-notice'),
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
                Text('本地独立题库（离线）', style: theme.textTheme.titleMedium),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: policy.highContrast
                        ? colors.surfaceContainerHighest
                        : colors.secondaryContainer.withValues(alpha: .72),
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    border: policy.highContrast
                        ? Border.all(color: colors.outline)
                        : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm,
                      vertical: AppSpace.xs,
                    ),
                    child: Text(
                      '无需联网与登录',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: policy.highContrast
                            ? colors.onSurface
                            : colors.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              '请仅导入自己有权使用的学习材料。题目和自带答案仅保存在当前内存，退出即清除；与学校 Blackboard 会话及记录完全隔离。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: muted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.lg),
      QuietCard(
        cornerRadius: AppRadius.card,
        insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('粘贴题库 JSON', style: theme.textTheme.titleMedium),
                Text(
                  '$length / $blackboardImportLimit 字符',
                  key: const ValueKey('blackboard-import-counter'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: length > blackboardImportLimit
                        ? (policy.highContrast
                              ? colors.onSurface
                              : colors.error)
                        : muted,
                    fontFeatures: tabularTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            TextField(
              key: const ValueKey('blackboard-import-input'),
              controller: _textController,
              minLines: 5,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
              smartDashesType: SmartDashesType.disabled,
              smartQuotesType: SmartQuotesType.disabled,
              inputFormatters: [
                _BoundedImportFormatter(
                  limit: blackboardImportLimit,
                  onRejected: _handleOversizedEdit,
                ),
              ],
              onChanged: (_) => setState(() {
                _oversizedRejected = false;
                if (_error != null) {
                  _error = null;
                }
              }),
              decoration: InputDecoration(
                hintText: '请手动粘贴版本 1 的题库 JSON，或点击下方填入示例查看格式',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  borderSide: policy.highContrast
                      ? BorderSide(color: colors.outline)
                      : BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  borderSide: BorderSide(
                    color: policy.highContrast
                        ? colors.outline
                        : colors.outlineVariant,
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                _error!,
                key: const ValueKey('blackboard-import-error'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: policy.highContrast ? colors.onSurface : colors.error,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppActionButton(
                  key: const ValueKey('blackboard-import-submit'),
                  label: '导入题库',
                  icon: AppIcons.check,
                  prominent: true,
                  onPressed: canImport ? _handleImport : null,
                ),
                AppActionButton(
                  key: const ValueKey('blackboard-import-example'),
                  label: '填入示例',
                  icon: AppIcons.copy,
                  outlined: true,
                  onPressed: () => unawaited(_handleFillExample()),
                ),
                AppActionButton(
                  key: const ValueKey('blackboard-import-clear'),
                  label: '清空',
                  icon: AppIcons.trash,
                  outlined: true,
                  onPressed:
                      _textController.text.isEmpty &&
                          _error == null &&
                          !_oversizedRejected
                      ? null
                      : _handleClearInput,
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildImportedChildren(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    AppVisualPolicy policy,
    Color muted,
    BlackboardReview review,
  ) => [
    QuietCard(
      key: const ValueKey('blackboard-import-ready'),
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
                _usedExample ? '合成示例题库已载入' : '独立题库已导入',
                style: theme.textTheme.titleMedium,
              ),
              DecoratedBox(
                key: const ValueKey('blackboard-import-count'),
                decoration: BoxDecoration(
                  color: policy.highContrast
                      ? colors.surfaceContainerHighest
                      : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  border: policy.highContrast
                      ? Border.all(color: colors.outline)
                      : null,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm,
                    vertical: AppSpace.xs,
                  ),
                  child: Text(
                    '共 ${review.questions.length} 题',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: policy.highContrast
                          ? colors.onSurface
                          : colors.onPrimaryContainer,
                      fontFeatures: tabularTime,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                key: const ValueKey('blackboard-import-answer-source'),
                decoration: BoxDecoration(
                  color: policy.highContrast
                      ? colors.surfaceContainerHighest
                      : colors.secondaryContainer.withValues(alpha: .72),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  border: policy.highContrast
                      ? Border.all(color: colors.outline)
                      : null,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm,
                    vertical: AppSpace.xs,
                  ),
                  child: Text(
                    _usedExample ? '示例自带答案 · 非学校会话' : '题库自带答案 · 非学校会话',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: policy.highContrast
                          ? colors.onSurface
                          : colors.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            _usedExample
                ? '当前为内置合成示例，答案来自示例自带内容，与学校课程无关；离开本页即清除内存。'
                : '练习核对以导入内容自带答案为准，不代表学校标准答案，且不访问学校服务；离开本页即清除内存。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpace.md),
          AppActionButton(
            key: const ValueKey('blackboard-import-reimport'),
            label: '返回重新导入',
            icon: AppIcons.refresh,
            outlined: true,
            onPressed: _handleReimport,
          ),
        ],
      ),
    ),
    const SizedBox(height: AppSpace.lg),
    BlackboardPracticeLauncher(
      review: review,
      independent: true,
      notebook: _customNotebook,
    ),
  ];
}

class _BoundedImportFormatter extends TextInputFormatter {
  const _BoundedImportFormatter({
    required this.limit,
    required this.onRejected,
  });

  final int limit;
  final VoidCallback onRejected;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length > limit) {
      onRejected();
      return oldValue;
    }
    return newValue;
  }
}
