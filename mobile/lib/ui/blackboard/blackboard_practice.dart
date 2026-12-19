import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/blackboard_notebook.dart';
import '../../design/app_tokens.dart';
import '../../domain/blackboard.dart';
import '../../domain/blackboard_practice.dart';
import '../../platform/session_epoch_guard.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/quiet_backdrop.dart';
import '../common/visual_policy.dart';

class _PracticeHandle {
  bool terminated = false;
  VoidCallback? onTerminate;
  VoidCallback? closeSheet;

  void terminate() {
    if (terminated) {
      return;
    }
    terminated = true;
    onTerminate?.call();
  }
}

/// Shared MIUIX scaffold with QuietBackdrop for Blackboard subpages.
class BlackboardMiuixScaffold extends ConsumerStatefulWidget {
  const BlackboardMiuixScaffold({
    super.key,
    required this.title,
    required this.scrollController,
    required this.children,
    this.scaffoldKey,
    this.scrollKey,
    this.backButtonKey,
    this.backTooltip = '返回',
  });

  final String title;
  final ScrollController scrollController;
  final List<Widget> children;
  final Key? scaffoldKey;
  final Key? scrollKey;
  final Key? backButtonKey;
  final String backTooltip;

  @override
  ConsumerState<BlackboardMiuixScaffold> createState() =>
      _BlackboardMiuixScaffoldState();
}

class _BlackboardMiuixScaffoldState
    extends ConsumerState<BlackboardMiuixScaffold> {
  final _scrollBehavior = miuixScrollBehavior(snapOnRelease: false);

  @override
  void dispose() {
    _scrollBehavior.state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, settings);
    return Scaffold(
      key: widget.scaffoldKey,
      body: QuietBackdrop(
        tab: 3,
        child: MiuixScaffold(
          containerColor: Colors.transparent,
          topBar: HeaderTintBuilder(
            scroll: widget.scrollController,
            builder: (context, tint) => BackdropTransitionBuilder(
              builder: (context, suspended) {
                final translucent = policy.translucent;
                final surface = Theme.of(context).colorScheme.surface;
                return MiuixTopAppBar(
                  title: widget.title,
                  color: translucent && suspended
                      ? surface.withValues(alpha: tint)
                      : surface,
                  scrollBehavior: _scrollBehavior,
                  blurred: translucent && !suspended,
                  blurRadius: AppHeader.blur,
                  blurTintAlpha: tint,
                  navigationIcon: IconButton(
                    key: widget.backButtonKey,
                    tooltip: widget.backTooltip,
                    icon: const AppIcon(AppIcons.arrowBack),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                );
              },
            ),
          ),
          content: (insets) => FocusTraversalGroup(
            child: MiuixScrollBehaviorListener(
              behavior: _scrollBehavior,
              child: CustomScrollView(
                key: widget.scrollKey,
                controller: widget.scrollController,
                slivers: [
                  PinnedHeaderSliver(child: SizedBox(height: insets.top)),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpace.lg + insets.left,
                      AppSpace.lg,
                      AppSpace.lg + insets.right,
                      insets.bottom + AppSpace.xxl,
                    ),
                    sliver: SliverList.list(children: widget.children),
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

/// Shared confirmation sheet for Blackboard local actions.
Future<bool?> showBlackboardConfirmSheet(
  BuildContext context, {
  required String barrierLabel,
  required Key sheetKey,
  required String title,
  required String message,
  required Key cancelKey,
  required String cancelLabel,
  required AppIconData cancelIcon,
  required Key confirmKey,
  required String confirmLabel,
  required AppIconData confirmIcon,
}) => showQuietSheet<bool>(
  context,
  barrierLabel: barrierLabel,
  builder: (_) => _PracticeConfirmSheet(
    sheetKey: sheetKey,
    title: title,
    message: message,
    cancelKey: cancelKey,
    cancelLabel: cancelLabel,
    cancelIcon: cancelIcon,
    confirmKey: confirmKey,
    confirmLabel: confirmLabel,
    confirmIcon: confirmIcon,
  ),
);

/// Shared confirmation sheet before wiping all local Blackboard practice records.
Future<bool?> showBlackboardClearRecordsSheet(BuildContext context) =>
    showBlackboardConfirmSheet(
      context,
      barrierLabel: '取消清空本机刷题记录',
      sheetKey: const ValueKey('blackboard-clear-records-sheet'),
      title: '清空全部本机刷题记录？',
      message: '将删除本机保存的全部收藏、近期错题与练习计数，不会影响学校页面或本地课表，且无法恢复。',
      cancelKey: const ValueKey('blackboard-clear-records-cancel'),
      cancelLabel: '取消',
      cancelIcon: AppIcons.close,
      confirmKey: const ValueKey('blackboard-clear-records-confirm'),
      confirmLabel: '确认清空',
      confirmIcon: AppIcons.trash,
    );

/// Reusable local-only practice and optional opt-in record entry embedded in
/// review views and future independent question banks. Never submits answers
/// or touches school pages.
class BlackboardPracticeLauncher extends ConsumerStatefulWidget {
  const BlackboardPracticeLauncher({
    super.key,
    required this.review,
    this.independent = false,
    this.currentQuestion,
    this.notebook,
  });

  final BlackboardReview review;
  final bool independent;
  final BlackboardQuestion? currentQuestion;
  final BlackboardNotebook? notebook;

  @override
  ConsumerState<BlackboardPracticeLauncher> createState() =>
      _BlackboardPracticeLauncherState();
}

class _BlackboardPracticeLauncherState
    extends ConsumerState<BlackboardPracticeLauncher> {
  Route<void>? _activeRoute;
  NavigatorState? _activeNavigator;
  _PracticeHandle? _activeHandle;
  late BlackboardPractice _probe;
  late BlackboardNotebook _notebook;
  late bool _ownsNotebook;
  bool _confirmingClear = false;

  bool get _canUseRecords =>
      widget.independent ||
      (widget.review.attempt != null && widget.review.attempt!.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _probe = BlackboardPractice(widget.review);
    _attachNotebook();
  }

  void _attachNotebook() {
    _ownsNotebook = widget.notebook == null;
    _notebook =
        widget.notebook ??
        BlackboardNotebook(
          review: widget.review,
          independent: widget.independent,
        );
    _notebook.addListener(_onNotebookChanged);
  }

  void _detachNotebook() {
    _notebook.removeListener(_onNotebookChanged);
    if (_ownsNotebook) {
      _notebook.dispose();
    }
  }

  void _onNotebookChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant BlackboardPracticeLauncher oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reviewChanged = !identical(oldWidget.review, widget.review);
    final notebookChanged =
        !identical(oldWidget.notebook, widget.notebook) ||
        oldWidget.independent != widget.independent;
    if (reviewChanged || notebookChanged) {
      _forceClosePractice();
      _probe = BlackboardPractice(widget.review);
      _detachNotebook();
      _attachNotebook();
    }
  }

  @override
  void dispose() {
    _forceClosePractice();
    _detachNotebook();
    super.dispose();
  }

  void _forceClosePractice() {
    final handle = _activeHandle;
    final route = _activeRoute;
    final navigator = _activeNavigator;
    _activeHandle = null;
    _activeRoute = null;
    _activeNavigator = null;
    handle?.terminate();
    if (route != null && navigator != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        handle?.closeSheet?.call();
        if (navigator.mounted && route.isActive) {
          navigator.removeRoute(route);
        }
      });
    }
  }

  void _launchReview(BlackboardReview target, {bool randomize = false}) {
    if (_activeRoute != null || _notebook.busy) {
      return;
    }
    final practice = BlackboardPractice(target, randomize: randomize);
    if (practice.total == 0) {
      return;
    }
    final navigator = Navigator.of(context);
    final handle = _PracticeHandle();
    late final MaterialPageRoute<void> route;
    route = MaterialPageRoute<void>(
      builder: (_) => _BlackboardPracticePage(
        practice: practice,
        notebook: _notebook,
        independent: widget.independent,
        handle: handle,
      ),
    );
    _activeRoute = route;
    _activeNavigator = navigator;
    _activeHandle = handle;
    unawaited(
      navigator.push<void>(route).whenComplete(() {
        if (identical(_activeRoute, route)) {
          _activeRoute = null;
          _activeNavigator = null;
          _activeHandle = null;
        }
      }),
    );
  }

  Future<void> _confirmClearNotebook() async {
    if (_confirmingClear || _notebook.busy) {
      return;
    }
    _confirmingClear = true;
    try {
      final confirmed = await showBlackboardClearRecordsSheet(context);
      if (confirmed == true && mounted && !_notebook.busy) {
        await _notebook.clear();
        if (mounted && !_notebook.failed) {
          showAppNotice(context, '已清空全部本机刷题记录', success: true);
        }
      }
    } finally {
      _confirmingClear = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_probe.total == 0) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final muted = policy.highContrast
        ? colors.onSurface
        : colors.onSurfaceVariant;
    final eligibilityText = _probe.skipped > 0
        ? '可练 ${_probe.total} 题，已跳过 ${_probe.skipped} 题（仅本机练习，不回传）'
        : '可练 ${_probe.total} 题（仅本机练习，不回传）';
    final currentChoice = switch (widget.currentQuestion) {
      final BlackboardChoice choice
          when BlackboardPractice.isEligible(choice) =>
        choice,
      _ => null,
    };
    final favoritesReview = _notebook.enabled ? _notebook.favorites : null;
    final mistakesReview = _notebook.enabled ? _notebook.mistakes : null;
    final favCount = favoritesReview?.questions.length ?? 0;
    final mistakeCount = mistakesReview?.questions.length ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: QuietCard(
        key: const ValueKey('blackboard-practice-launcher'),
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
                  widget.independent ? '本机练习 · 独立题库' : '本机练习 · 不回传',
                  style: theme.textTheme.titleMedium,
                ),
                _PracticeTag(
                  label: widget.independent ? '自带答案 · 离线独立' : '不提交学校',
                  highContrast: policy.highContrast,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              eligibilityText,
              key: const ValueKey('blackboard-practice-eligibility'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: muted,
                fontFeatures: tabularTime,
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppActionButton(
                  key: const ValueKey('blackboard-practice-sequential'),
                  label: '顺序本机练习',
                  icon: AppIcons.play,
                  onPressed: _notebook.busy
                      ? null
                      : () => _launchReview(widget.review, randomize: false),
                ),
                AppActionButton(
                  key: const ValueKey('blackboard-practice-random'),
                  label: '随机本机练习',
                  icon: AppIcons.swapHorizontal,
                  outlined: true,
                  onPressed: _notebook.busy
                      ? null
                      : () => _launchReview(widget.review, randomize: true),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Divider(
              height: 1,
              thickness: 0.5,
              color: policy.highContrast
                  ? colors.outline
                  : colors.outlineVariant,
            ),
            const SizedBox(height: AppSpace.md),
            if (!_canUseRecords)
              Text(
                '当前页面无法区分试卷记录，仅支持本轮内存练习。',
                key: const ValueKey('blackboard-records-unavailable'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  height: 1.45,
                ),
              )
            else if (!_notebook.enabled) ...[
              Text(
                widget.independent
                    ? '仅在本机保存题目标识摘要、收藏、答题计数与最近对错，需重新导入相同题目匹配，不保存题目与答案，与学校记录隔离。'
                    : '仅在本机保存题目标识摘要、收藏、答题计数与最近对错，需重新打开相同试卷匹配，不保存题目与答案，校方记录与导入隔离。',
                key: const ValueKey('blackboard-records-disclosure'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  height: 1.45,
                ),
              ),
              if (_notebook.failed) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  '本机记录读取失败（文件异常或已损坏），仍可继续普通内存练习，可重试或清空记录。',
                  key: const ValueKey('blackboard-records-error'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: policy.highContrast
                        ? colors.onSurface
                        : colors.error,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  AppActionButton(
                    key: const ValueKey('blackboard-records-enable'),
                    label: _notebook.busy
                        ? '正在启用…'
                        : (_notebook.failed ? '重试启用本机记录' : '启用本机记录'),
                    icon: AppIcons.book,
                    outlined: true,
                    onPressed: _notebook.busy
                        ? null
                        : () => unawaited(_notebook.load()),
                  ),
                  if (_notebook.failed)
                    AppActionButton(
                      key: const ValueKey('blackboard-records-clear'),
                      label: '清空全部本机记录',
                      icon: AppIcons.trash,
                      outlined: true,
                      onPressed: _notebook.busy ? null : _confirmClearNotebook,
                    ),
                ],
              ),
            ] else ...[
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('本机记录已启用', style: theme.textTheme.titleSmall),
                  _PracticeTag(
                    tagKey: const ValueKey('blackboard-records-summary'),
                    label: '收藏 $favCount · 近期错题 $mistakeCount',
                    highContrast: policy.highContrast,
                    tabular: true,
                  ),
                ],
              ),
              if (_notebook.failed) ...[
                const SizedBox(height: AppSpace.xs),
                Text(
                  '本机记录读写失败，普通内存练习不受影响，可重试操作或清空记录。',
                  key: const ValueKey('blackboard-records-error'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: policy.highContrast
                        ? colors.onSurface
                        : colors.error,
                    height: 1.45,
                  ),
                ),
              ],
              if (currentChoice != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  '当前题记录：已练 ${_notebook.attempts(currentChoice)} 次 · 对 ${_notebook.successes(currentChoice)} 次',
                  key: const ValueKey('blackboard-review-current-stats'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: muted,
                    fontFeatures: tabularTime,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  if (currentChoice != null)
                    AppActionButton(
                      key: const ValueKey('blackboard-review-favorite'),
                      label: _notebook.favorite(currentChoice)
                          ? '已收藏本题'
                          : '收藏本题',
                      icon: _notebook.favorite(currentChoice)
                          ? AppIcons.check
                          : AppIcons.pin,
                      outlined: !_notebook.favorite(currentChoice),
                      onPressed: _notebook.busy
                          ? null
                          : () => unawaited(
                              _notebook.toggleFavorite(currentChoice),
                            ),
                    ),
                  if (favCount > 0)
                    AppActionButton(
                      key: const ValueKey('blackboard-practice-favorites'),
                      label: '收藏本机练习（$favCount 题）',
                      icon: AppIcons.play,
                      onPressed: _notebook.busy
                          ? null
                          : () => _launchReview(favoritesReview!),
                    ),
                  if (mistakeCount > 0)
                    AppActionButton(
                      key: const ValueKey('blackboard-practice-mistakes'),
                      label: '近期错题重练（$mistakeCount 题）',
                      icon: AppIcons.refresh,
                      outlined: true,
                      onPressed: _notebook.busy
                          ? null
                          : () => _launchReview(mistakesReview!),
                    ),
                  AppActionButton(
                    key: const ValueKey('blackboard-records-clear'),
                    label: '清空本机记录',
                    icon: AppIcons.trash,
                    outlined: true,
                    onPressed: _notebook.busy ? null : _confirmClearNotebook,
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

class _BlackboardPracticePage extends ConsumerStatefulWidget {
  const _BlackboardPracticePage({
    required this.practice,
    required this.notebook,
    required this.independent,
    required this.handle,
  });

  final BlackboardPractice practice;
  final BlackboardNotebook notebook;
  final bool independent;
  final _PracticeHandle handle;

  @override
  ConsumerState<_BlackboardPracticePage> createState() =>
      _BlackboardPracticePageState();
}

class _BlackboardPracticePageState
    extends ConsumerState<_BlackboardPracticePage> {
  final _scrollController = ScrollController();

  BlackboardPractice? _practice;
  VoidCallback? _unsubscribeSession;
  bool _confirmingExit = false;
  bool _closing = false;
  int _recordTurn = 0;
  bool _recordFailedThisTurn = false;

  bool get _recordBusy => widget.notebook.enabled && widget.notebook.busy;

  @override
  void initState() {
    super.initState();
    _practice = widget.handle.terminated ? null : widget.practice;
    widget.handle.onTerminate = _onParentTerminated;
    widget.handle.closeSheet = _closeExitSheetIfOpen;
    widget.notebook.addListener(_onNotebookChanged);
    if (!widget.independent) {
      _unsubscribeSession = schoolSessionEpoch.listen(_onSchoolSessionChanged);
    }
  }

  @override
  void dispose() {
    _closing = true;
    _practice = null;
    widget.handle.onTerminate = null;
    widget.handle.closeSheet = null;
    widget.notebook.removeListener(_onNotebookChanged);
    _unsubscribeSession?.call();
    _unsubscribeSession = null;
    _scrollController.dispose();
    super.dispose();
  }

  void _onNotebookChanged() {
    if (mounted && !_closing) {
      setState(() {});
    }
  }

  void _onParentTerminated() {
    _closing = true;
    _practice = null;
  }

  void _closeExitSheetIfOpen() {
    if (!mounted || !_confirmingExit) {
      return;
    }
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop(false);
    }
  }

  void _onSchoolSessionChanged() {
    if (_closing) {
      return;
    }
    _closing = true;
    _practice = null;
    if (!mounted) {
      return;
    }
    final navigator = Navigator.of(context);
    _closeExitSheetIfOpen();
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      navigator.removeRoute(route);
    }
  }

  void _resetScroll() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _saveCurrentRecord(
    BlackboardChoice question,
    bool correct,
  ) async {
    final turn = ++_recordTurn;
    _recordFailedThisTurn = false;
    await widget.notebook.record(question, correct);
    if (mounted && !_closing && turn == _recordTurn) {
      setState(() {
        _recordFailedThisTurn = widget.notebook.failed;
      });
    }
  }

  void _handleCheck() {
    final practice = _practice;
    if (_closing ||
        practice == null ||
        practice.finished ||
        practice.checked ||
        practice.selection.isEmpty ||
        _recordBusy) {
      return;
    }
    final question = practice.current;
    setState(() {
      practice.check();
      _recordFailedThisTurn = false;
    });
    if (practice.checked && widget.notebook.enabled) {
      unawaited(_saveCurrentRecord(question, practice.isCorrect));
    }
  }

  void _handleRetryRecord() {
    final practice = _practice;
    if (_closing ||
        practice == null ||
        practice.finished ||
        !practice.checked ||
        !_recordFailedThisTurn ||
        !widget.notebook.enabled ||
        widget.notebook.busy) {
      return;
    }
    unawaited(_saveCurrentRecord(practice.current, practice.isCorrect));
  }

  void _handleNext() {
    final practice = _practice;
    if (_closing || practice == null || !practice.checked || _recordBusy) {
      return;
    }
    setState(() {
      ++_recordTurn;
      _recordFailedThisTurn = false;
      practice.next();
    });
    _resetScroll();
  }

  void _handleRetryWrong() {
    final practice = _practice;
    if (_closing || practice == null || !practice.finished || _recordBusy) {
      return;
    }
    setState(() {
      ++_recordTurn;
      _recordFailedThisTurn = false;
      practice.retryWrong();
    });
    _resetScroll();
  }

  Future<void> _confirmExit() async {
    final practice = _practice;
    if (_closing || practice == null || practice.finished) {
      _exitImmediately();
      return;
    }
    if (_confirmingExit) {
      return;
    }
    _confirmingExit = true;
    try {
      final confirmed = await showBlackboardConfirmSheet(
        context,
        barrierLabel: '取消退出练习',
        sheetKey: const ValueKey('blackboard-practice-exit-sheet'),
        title: '退出本机练习？',
        message: widget.independent
            ? '当前独立题库本机练习尚未完成，退出后将清除本轮作答与统计进度。'
            : '当前本机练习尚未完成，退出后将清除本轮作答与统计进度，不影响学校记录。',
        cancelKey: const ValueKey('blackboard-practice-exit-cancel'),
        cancelLabel: '继续练习',
        cancelIcon: AppIcons.play,
        confirmKey: const ValueKey('blackboard-practice-exit-confirm'),
        confirmLabel: '退出并清除',
        confirmIcon: AppIcons.close,
      );
      if (confirmed == true && mounted && !_closing) {
        _exitImmediately();
      }
    } finally {
      _confirmingExit = false;
    }
  }

  void _exitImmediately() {
    if (_closing) {
      return;
    }
    _closing = true;
    _practice = null;
    if (!mounted) {
      return;
    }
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      navigator.removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(currentAppearanceProvider);
    final policy = AppVisualPolicy.of(context, settings);
    final practice = _practice;
    final needsExitConfirm =
        !_closing && practice != null && !practice.finished;

    return PopScope(
      canPop: !needsExitConfirm,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_confirmExit());
        } else {
          _closing = true;
          _practice = null;
        }
      },
      child: BlackboardMiuixScaffold(
        scaffoldKey: const ValueKey('blackboard-practice-page'),
        scrollKey: const ValueKey('blackboard-practice-scroll'),
        backButtonKey: const ValueKey('blackboard-practice-back'),
        backTooltip: '退出本机练习',
        title: widget.independent ? '本机练习（独立题库）' : '本机练习',
        scrollController: _scrollController,
        children: practice == null
            ? const [SizedBox.shrink()]
            : practice.finished
            ? [
                _PracticeSummaryCard(
                  practice: practice,
                  independent: widget.independent,
                  highContrast: policy.highContrast,
                  onRetryWrong: _handleRetryWrong,
                  onExit: _exitImmediately,
                ),
              ]
            : [
                _PracticeQuestionBody(
                  practice: practice,
                  notebook: widget.notebook,
                  independent: widget.independent,
                  recordBusy: _recordBusy,
                  canRetryRecord: _recordFailedThisTurn && !_recordBusy,
                  highContrast: policy.highContrast,
                  onToggle: (index) {
                    setState(() {
                      practice.toggle(index);
                    });
                  },
                  onCheck: _handleCheck,
                  onNext: _handleNext,
                  onToggleFavorite: () {
                    if (!widget.notebook.busy) {
                      unawaited(
                        widget.notebook.toggleFavorite(practice.current),
                      );
                    }
                  },
                  onRetryRecord: _handleRetryRecord,
                  onRequestExit: () => unawaited(_confirmExit()),
                ),
              ],
      ),
    );
  }
}

class _PracticeQuestionBody extends StatelessWidget {
  const _PracticeQuestionBody({
    required this.practice,
    required this.notebook,
    required this.independent,
    required this.recordBusy,
    required this.canRetryRecord,
    required this.highContrast,
    required this.onToggle,
    required this.onCheck,
    required this.onNext,
    required this.onToggleFavorite,
    required this.onRetryRecord,
    required this.onRequestExit,
  });

  final BlackboardPractice practice;
  final BlackboardNotebook notebook;
  final bool independent;
  final bool recordBusy;
  final bool canRetryRecord;
  final bool highContrast;
  final ValueChanged<int> onToggle;
  final VoidCallback onCheck;
  final VoidCallback onNext;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRetryRecord;
  final VoidCallback onRequestExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final question = practice.current;
    final muted = highContrast ? colors.onSurface : colors.onSurfaceVariant;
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
    final errorAccent = highContrast
        ? colors.onSurface
        : colors.onErrorContainer;
    final errorBg = highContrast
        ? colors.surfaceContainerHighest
        : colors.errorContainer;

    final typeLabel = switch (question.type) {
      BlackboardQuestionType.singleChoice => '单选',
      BlackboardQuestionType.multipleChoice => '多选',
      BlackboardQuestionType.unknown => '题型未明示',
    };
    final selectionHint = independent
        ? switch (question.type) {
            BlackboardQuestionType.singleChoice => '请选择一个选项（按题库自带答案本机核对）',
            BlackboardQuestionType.multipleChoice => '可选择多个选项（按题库自带答案本机核对）',
            BlackboardQuestionType.unknown => '未明示题型，可单选或多选（按题库自带答案本机核对）',
          }
        : switch (question.type) {
            BlackboardQuestionType.singleChoice => '请选择一个选项（本机核对，不回传学校）',
            BlackboardQuestionType.multipleChoice => '可选择多个选项（本机核对，不回传学校）',
            BlackboardQuestionType.unknown => '未明示题型，可单选或多选，不自动猜测答案（不回传学校）',
          };
    final isLast = practice.index == practice.total - 1;
    final sortedCorrect = question.correct.toList()..sort();
    final recordEnabled = notebook.enabled;
    final isFavorite = recordEnabled && notebook.favorite(question);
    final answerSourceLabel = independent ? '题库自带答案' : '学校答案';
    final correctPillLabel = independent ? '自带答案' : '学校答案';

    return Column(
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
                    '第 ${practice.index + 1} / ${practice.total} 题',
                    key: const ValueKey('blackboard-practice-progress'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFeatures: tabularTime,
                    ),
                  ),
                  _PracticeTag(
                    label: typeLabel,
                    highContrast: highContrast,
                    tagKey: const ValueKey('blackboard-practice-type'),
                  ),
                  _PracticeTag(
                    label: independent ? '独立题库 · 离线本机' : '仅本机练习 · 不回传',
                    highContrast: highContrast,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                '原题号 #${question.number} · 对 ${practice.correctCount} · 错 ${practice.wrongCount}',
                key: const ValueKey('blackboard-practice-stats'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  fontFeatures: tabularTime,
                ),
              ),
              if (recordEnabled) ...[
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '本机记录：已练 ${notebook.attempts(question)} 次 · 对 ${notebook.successes(question)} 次',
                      key: const ValueKey(
                        'blackboard-practice-question-record',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: muted,
                        fontFeatures: tabularTime,
                      ),
                    ),
                    AppActionButton(
                      key: const ValueKey('blackboard-practice-favorite'),
                      label: isFavorite ? '已收藏本题' : '收藏本题',
                      icon: isFavorite ? AppIcons.check : AppIcons.pin,
                      outlined: !isFavorite,
                      onPressed: notebook.busy ? null : onToggleFavorite,
                    ),
                  ],
                ),
                if (notebook.failed) ...[
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '本机记录保存失败，普通练习不受影响。',
                        key: const ValueKey('blackboard-practice-record-error'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: highContrast ? colors.onSurface : colors.error,
                        ),
                      ),
                      if (canRetryRecord)
                        AppActionButton(
                          key: const ValueKey(
                            'blackboard-practice-record-retry',
                          ),
                          label: '重试保存记录',
                          icon: AppIcons.refresh,
                          outlined: true,
                          onPressed: onRetryRecord,
                        ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                question.stem,
                key: const ValueKey('blackboard-practice-stem'),
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                selectionHint,
                key: const ValueKey('blackboard-practice-hint'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              for (var i = 0; i < question.options.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpace.sm),
                _PracticeOptionTile(
                  index: i,
                  text: question.options[i],
                  checked: practice.checked,
                  isSelected: practice.selection.contains(i),
                  isCorrectOption: question.correct.contains(i),
                  correctPillLabel: correctPillLabel,
                  highContrast: highContrast,
                  correctAccent: correctAccent,
                  correctBg: correctBg,
                  correctBorder: correctBorder,
                  selectedAccent: selectedAccent,
                  selectedBg: selectedBg,
                  errorAccent: errorAccent,
                  errorBg: errorBg,
                  onTap: practice.checked ? null : () => onToggle(i),
                ),
              ],
              if (practice.checked) ...[
                const SizedBox(height: AppSpace.md),
                DecoratedBox(
                  key: const ValueKey('blackboard-practice-feedback'),
                  decoration: BoxDecoration(
                    color: practice.isCorrect ? correctBg : errorBg,
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    border: Border.all(
                      color: highContrast
                          ? colors.onSurface
                          : (practice.isCorrect
                                ? correctBorder
                                : colors.error.withValues(alpha: .55)),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppIcon(
                              practice.isCorrect
                                  ? AppIcons.check
                                  : AppIcons.info,
                              size: 18,
                              color: practice.isCorrect
                                  ? correctAccent
                                  : errorAccent,
                            ),
                            const SizedBox(width: AppSpace.xs),
                            Expanded(
                              child: Text(
                                independent
                                    ? (practice.isCorrect
                                          ? '回答正确（按题库自带答案）'
                                          : '回答有误（按题库自带答案）')
                                    : (practice.isCorrect
                                          ? '回答正确（本机核对）'
                                          : '回答有误（本机核对）'),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: practice.isCorrect
                                      ? correctAccent
                                      : errorAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          '$answerSourceLabel：\n${sortedCorrect.map((i) => '第 ${i + 1} 项：${question.options[i]}').join('\n')}',
                          key: const ValueKey('blackboard-practice-answer'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: practice.isCorrect
                                ? correctAccent
                                : errorAccent,
                            height: 1.5,
                            fontFeatures: tabularTime,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.lg),
              if (!practice.checked)
                AppActionButton(
                  key: const ValueKey('blackboard-practice-check'),
                  label: recordBusy
                      ? '正在保存记录…'
                      : (independent ? '确认本题（按自带答案核对）' : '确认本题（仅本机判对）'),
                  icon: AppIcons.check,
                  prominent: true,
                  expand: true,
                  onPressed: practice.selection.isEmpty || recordBusy
                      ? null
                      : onCheck,
                )
              else
                AppActionButton(
                  key: const ValueKey('blackboard-practice-next'),
                  label: recordBusy
                      ? '正在保存记录…'
                      : (isLast ? '查看本机结果' : '下一题（本机练习）'),
                  icon: AppIcons.chevronRight,
                  prominent: true,
                  expand: true,
                  onPressed: recordBusy ? null : onNext,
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
              key: const ValueKey('blackboard-practice-exit'),
              label: '退出本机练习',
              icon: AppIcons.close,
              outlined: true,
              onPressed: onRequestExit,
            ),
          ],
        ),
      ],
    );
  }
}

class _PracticeOptionTile extends StatelessWidget {
  const _PracticeOptionTile({
    required this.index,
    required this.text,
    required this.checked,
    required this.isSelected,
    required this.isCorrectOption,
    required this.correctPillLabel,
    required this.highContrast,
    required this.correctAccent,
    required this.correctBg,
    required this.correctBorder,
    required this.selectedAccent,
    required this.selectedBg,
    required this.errorAccent,
    required this.errorBg,
    required this.onTap,
  });

  final int index;
  final String text;
  final bool checked;
  final bool isSelected;
  final bool isCorrectOption;
  final String correctPillLabel;
  final bool highContrast;
  final Color correctAccent;
  final Color correctBg;
  final Color correctBorder;
  final Color selectedAccent;
  final Color selectedBg;
  final Color errorAccent;
  final Color errorBg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final revealCorrect = checked && isCorrectOption;
    final revealWrongSelection = checked && isSelected && !isCorrectOption;

    final Color background;
    final Color borderColor;
    final double borderWidth;
    if (highContrast) {
      background = (isSelected || revealCorrect)
          ? colors.surfaceContainerHighest
          : colors.surface;
      borderColor = (isSelected || revealCorrect)
          ? colors.onSurface
          : colors.outline;
      borderWidth = (isSelected || revealCorrect) ? 1.5 : 1.0;
    } else if (revealCorrect) {
      background = correctBg;
      borderColor = correctBorder;
      borderWidth = 1.2;
    } else if (revealWrongSelection) {
      background = errorBg;
      borderColor = colors.error.withValues(alpha: .55);
      borderWidth = 1.2;
    } else if (isSelected) {
      background = selectedBg.withValues(alpha: .65);
      borderColor = colors.primary;
      borderWidth = 1.5;
    } else {
      background = colors.surfaceContainerHighest.withValues(alpha: .42);
      borderColor = colors.outlineVariant;
      borderWidth = 0.8;
    }

    return Semantics(
      button: true,
      enabled: !checked,
      selected: isSelected,
      label: '第 ${index + 1} 项，$text${isSelected ? '，已选' : ''}',
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('blackboard-practice-option-$index'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.minTap),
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
                          color: isSelected && !checked
                              ? (highContrast
                                    ? colors.onSurface
                                    : colors.primary)
                              : (highContrast
                                    ? colors.surface
                                    : colors.surface.withValues(alpha: .85)),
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
                              color: isSelected && !checked
                                  ? (highContrast
                                        ? colors.surface
                                        : colors.onPrimary)
                                  : colors.onSurface,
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
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (revealCorrect || (checked && isSelected)) ...[
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        if (revealCorrect)
                          _PracticePill(
                            pillKey: ValueKey(
                              'blackboard-practice-correct-$index',
                            ),
                            label: correctPillLabel,
                            icon: AppIcons.check,
                            foreground: correctAccent,
                            background: correctBg,
                            highContrast: highContrast,
                          ),
                        if (checked && isSelected)
                          _PracticePill(
                            pillKey: ValueKey(
                              'blackboard-practice-selected-$index',
                            ),
                            label: revealWrongSelection ? '已选（误）' : '已选',
                            icon: AppIcons.info,
                            foreground: revealWrongSelection
                                ? errorAccent
                                : selectedAccent,
                            background: revealWrongSelection
                                ? errorBg
                                : selectedBg,
                            highContrast: highContrast,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PracticeSummaryCard extends StatelessWidget {
  const _PracticeSummaryCard({
    required this.practice,
    required this.independent,
    required this.highContrast,
    required this.onRetryWrong,
    required this.onExit,
  });

  final BlackboardPractice practice;
  final bool independent;
  final bool highContrast;
  final VoidCallback onRetryWrong;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = highContrast ? colors.onSurface : colors.onSurfaceVariant;

    return QuietCard(
      key: const ValueKey('blackboard-practice-summary'),
      cornerRadius: AppRadius.card,
      insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('本机练习完成', style: theme.textTheme.titleLarge),
              _PracticeTag(
                label: independent ? '仅本机统计 · 自带答案' : '仅本机统计 · 不回传',
                highContrast: highContrast,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              _StatChip(
                chipKey: const ValueKey('blackboard-practice-total-count'),
                label: '本轮题数',
                value: '${practice.total}',
                highContrast: highContrast,
              ),
              _StatChip(
                chipKey: const ValueKey('blackboard-practice-correct-count'),
                label: '答对',
                value: '${practice.correctCount}',
                highContrast: highContrast,
              ),
              _StatChip(
                chipKey: const ValueKey('blackboard-practice-wrong-count'),
                label: '答错',
                value: '${practice.wrongCount}',
                highContrast: highContrast,
              ),
            ],
          ),
          if (practice.skipped > 0) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              '本次已跳过 ${practice.skipped} 道不可练题目，未向学校提交任何记录。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: muted,
                fontFeatures: tabularTime,
              ),
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              if (practice.wrongCount > 0)
                AppActionButton(
                  key: const ValueKey('blackboard-practice-retry-wrong'),
                  label: '错题本机再练（${practice.wrongCount} 题）',
                  icon: AppIcons.refresh,
                  prominent: true,
                  onPressed: onRetryWrong,
                ),
              AppActionButton(
                key: const ValueKey('blackboard-practice-done-exit'),
                label: '结束本机练习',
                icon: AppIcons.check,
                outlined: practice.wrongCount > 0,
                prominent: practice.wrongCount == 0,
                onPressed: onExit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PracticeConfirmSheet extends ConsumerWidget {
  const _PracticeConfirmSheet({
    required this.sheetKey,
    required this.title,
    required this.message,
    required this.cancelKey,
    required this.cancelLabel,
    required this.cancelIcon,
    required this.confirmKey,
    required this.confirmLabel,
    required this.confirmIcon,
  });

  final Key sheetKey;
  final String title;
  final String message;
  final Key cancelKey;
  final String cancelLabel;
  final AppIconData cancelIcon;
  final Key confirmKey;
  final String confirmLabel;
  final AppIconData confirmIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final scaledBody = MediaQuery.textScalerOf(context).scale(AppType.label);

    return SafeArea(
      key: sheetKey,
      top: false,
      child: SingleChildScrollView(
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
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
                IconButton(
                  tooltip: '关闭',
                  icon: const AppIcon(AppIcons.close),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: policy.highContrast
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = scaledBody > 22 || constraints.maxWidth < 300;
                final cancelButton = AppActionButton(
                  key: cancelKey,
                  label: cancelLabel,
                  icon: cancelIcon,
                  outlined: true,
                  expand: stacked,
                  onPressed: () => Navigator.of(context).pop(false),
                );
                final confirmButton = AppActionButton(
                  key: confirmKey,
                  label: confirmLabel,
                  icon: confirmIcon,
                  prominent: true,
                  expand: stacked,
                  onPressed: () => Navigator.of(context).pop(true),
                );
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      confirmButton,
                      const SizedBox(height: AppSpace.sm),
                      cancelButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    cancelButton,
                    const SizedBox(width: AppSpace.sm),
                    Expanded(child: confirmButton),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PracticeTag extends StatelessWidget {
  const _PracticeTag({
    required this.label,
    required this.highContrast,
    this.tagKey,
    this.tabular = false,
  });

  final Key? tagKey;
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

class _PracticePill extends StatelessWidget {
  const _PracticePill({
    required this.pillKey,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
    required this.highContrast,
  });

  final Key pillKey;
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
      key: pillKey,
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

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.chipKey,
    required this.label,
    required this.value,
    required this.highContrast,
  });

  final Key chipKey;
  final String label;
  final String value;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      key: chipKey,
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
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: highContrast
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFeatures: tabularTime,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
