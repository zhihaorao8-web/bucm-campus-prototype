import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/blackboard_controller.dart';
import '../../application/blackboard_notebook.dart';
import '../../design/app_tokens.dart';
import '../../domain/blackboard.dart';
import '../../platform/blackboard_web_view.dart';
import '../../platform/session_epoch_guard.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import '../settings/settings_scaffold.dart';
import 'blackboard_attempt_page.dart';
import 'blackboard_import_page.dart';
import 'blackboard_list_view.dart';
import 'blackboard_practice.dart';
import 'blackboard_review_view.dart';

typedef BlackboardWebViewBuilder =
    Widget Function(BuildContext context, BlackboardController controller);

/// Native Blackboard submitted-record review page.
///
/// Owns and disposes its [BlackboardController] unless injected for testing.
/// Keeps a single [BlackboardWebView] mounted across official and native views
/// while connected (hidden with [Offstage] during native display) and unmounts
/// it whenever disconnected or leaving the page.
class BlackboardPageView extends ConsumerStatefulWidget {
  const BlackboardPageView({
    super.key,
    this.controller,
    this.webViewBuilder,
    this.clearAllRecords,
    this.attemptControllerBuilder,
    this.attemptWebViewBuilder,
  });

  final BlackboardController? controller;
  final BlackboardWebViewBuilder? webViewBuilder;
  final Future<void> Function()? clearAllRecords;
  final BlackboardAttemptControllerBuilder? attemptControllerBuilder;
  final BlackboardAttemptWebViewBuilder? attemptWebViewBuilder;

  @override
  ConsumerState<BlackboardPageView> createState() => _BlackboardPageViewState();
}

class _BlackboardPageViewState extends ConsumerState<BlackboardPageView>
    with WidgetsBindingObserver {
  late final BlackboardController _controller;
  late final bool _ownsController;
  final ScrollController _scrollController = ScrollController();

  int _connectionEpoch = 0;
  int _retryReadToken = 0;
  int _attemptLaunchEpoch = 0;
  bool _wasConnected = false;
  BlackboardPage? _lastPage;
  bool _confirmingAttempt = false;
  bool _confirmingClearAll = false;
  bool _openingAttempt = false;
  bool _openingImport = false;
  bool _clearingRecords = false;
  bool _clearRecordsFailed = false;
  bool _showOfficialGuide = true;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? BlackboardController();
    _wasConnected = _controller.connected;
    _lastPage = _controller.page;
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _attemptLaunchEpoch++;
    }
  }

  @override
  void dispose() {
    _retryReadToken++;
    _attemptLaunchEpoch++;
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    _controller.disconnect();
    if (_ownsController) {
      _controller.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    final nowConnected = _controller.connected;
    if (!_wasConnected && nowConnected) {
      _connectionEpoch++;
      _retryReadToken++;
      _attemptLaunchEpoch++;
    } else if (_wasConnected && !nowConnected) {
      _retryReadToken++;
    }
    _wasConnected = nowConnected;

    final nextPage = _controller.page;
    if (!identical(_lastPage, nextPage)) {
      _lastPage = nextPage;
      _retryReadToken++;
      _resetScroll();
    }
    setState(() {});
  }

  void _resetScroll() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _handleRead() {
    if (!_controller.connected ||
        !_controller.ready ||
        _controller.busy ||
        _controller.page != null) {
      return;
    }
    unawaited(_controller.read());
  }

  void _handleRetryRead() {
    if (!_controller.connected || _controller.busy) {
      return;
    }
    if (_controller.page != null) {
      _controller.showOfficial();
    }
    if (!_controller.connected || _controller.page != null) {
      return;
    }
    final epoch = _connectionEpoch;
    final token = ++_retryReadToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _retryReadToken) {
        return;
      }
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
        return;
      }
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      if (!_controller.connected ||
          _connectionEpoch != epoch ||
          !_controller.ready ||
          _controller.busy ||
          _controller.page != null) {
        return;
      }
      unawaited(_controller.read());
    });
  }

  Future<void> _openAttemptPage() async {
    if (_openingAttempt || _controller.connected) {
      return;
    }
    final initialLifecycle = WidgetsBinding.instance.lifecycleState;
    if (initialLifecycle != null &&
        initialLifecycle != AppLifecycleState.resumed) {
      return;
    }
    _openingAttempt = true;
    final launchEpoch = _attemptLaunchEpoch;
    final sessionEpoch = schoolSessionEpoch.capture();
    try {
      final confirmed = await showBlackboardConfirmSheet(
        context,
        barrierLabel: '取消进入未做测验',
        sheetKey: const ValueKey('blackboard-attempt-entry-sheet'),
        title: '进入未做测验说明核对？',
        message:
            '目前仅在官方页核对测验说明，不读取真题。在官方页点击开始或继续可能消耗次数，请勿点击。离开或切到后台后会关闭当前网页，不代表已退出学校账号。',
        cancelKey: const ValueKey('blackboard-attempt-entry-cancel'),
        cancelLabel: '取消',
        cancelIcon: AppIcons.close,
        confirmKey: const ValueKey('blackboard-attempt-entry-confirm'),
        confirmLabel: '确认进入官方页',
        confirmIcon: AppIcons.globe,
      );
      if (confirmed != true || !mounted) {
        return;
      }
      final currentLifecycle = WidgetsBinding.instance.lifecycleState;
      final route = ModalRoute.of(context);
      final stale =
          launchEpoch != _attemptLaunchEpoch ||
          !schoolSessionEpoch.isCurrent(sessionEpoch) ||
          _controller.connected ||
          (currentLifecycle != null &&
              currentLifecycle != AppLifecycleState.resumed) ||
          (route != null && (!route.isCurrent || !route.isActive));
      if (stale) {
        showAppNotice(context, '确认已过期，请重新确认后再进入');
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => BlackboardAttemptPage(
            controllerBuilder: widget.attemptControllerBuilder,
            webViewBuilder: widget.attemptWebViewBuilder,
          ),
        ),
      );
    } finally {
      _openingAttempt = false;
    }
  }

  Future<void> _openImportPage() async {
    if (_openingImport || _controller.connected) {
      return;
    }
    _openingImport = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const BlackboardImportPage()),
      );
    } finally {
      _openingImport = false;
    }
  }

  Future<void> _handleClearAllRecords() async {
    if (_confirmingClearAll || _clearingRecords) {
      return;
    }
    _confirmingClearAll = true;
    bool? confirmed;
    try {
      confirmed = await showBlackboardClearRecordsSheet(context);
    } finally {
      _confirmingClearAll = false;
    }
    if (confirmed != true || !mounted || _clearingRecords) {
      return;
    }
    setState(() {
      _clearingRecords = true;
      _clearRecordsFailed = false;
    });
    try {
      await (widget.clearAllRecords ?? BlackboardNotebook.clearAll)();
      if (mounted) {
        showAppNotice(context, '已清空全部本机刷题记录', success: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _clearRecordsFailed = true);
        showAppNotice(context, '清空本机刷题记录失败，请重试');
      }
    } finally {
      if (mounted) {
        setState(() => _clearingRecords = false);
      }
    }
  }

  Future<void> _handleSelectItem(
    BlackboardList list,
    BlackboardItem item,
  ) async {
    if (!_controller.connected ||
        !_controller.ready ||
        _controller.busy ||
        item.destination == null) {
      return;
    }
    if (list.kind == BlackboardListKind.attempts) {
      if (_confirmingAttempt) {
        return;
      }
      _confirmingAttempt = true;
      try {
        final confirmed = await showBlackboardAttemptConfirmSheet(
          context,
          item: item,
        );
        if (confirmed == true &&
            mounted &&
            _controller.connected &&
            _controller.ready &&
            !_controller.busy &&
            identical(_controller.page, list)) {
          unawaited(_controller.open(item));
        }
      } finally {
        _confirmingAttempt = false;
      }
      return;
    }
    unawaited(_controller.open(item));
  }

  @override
  Widget build(BuildContext context) {
    final connected = _controller.connected;
    final page = _controller.page;
    final busy = _controller.busy;
    final showOfficialWebView = connected && page == null;
    final interceptBack = connected && page != null && !busy;

    final nativeActions = connected && page != null
        ? <Widget>[
            IconButton(
              key: const ValueKey('blackboard-top-official'),
              tooltip: '返回官方页',
              icon: const AppIcon(AppIcons.globe),
              onPressed: busy ? null : _controller.showOfficial,
            ),
            IconButton(
              key: const ValueKey('blackboard-top-disconnect'),
              tooltip: '断开连接',
              icon: const AppIcon(AppIcons.logOut),
              onPressed: _controller.disconnect,
            ),
            const SizedBox(width: AppSpace.sm),
          ]
        : null;

    return PopScope(
      canPop: !interceptBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _controller.disconnect();
        } else {
          _controller.showOfficial();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: showOfficialWebView,
            child: TickerMode(
              enabled: !showOfficialWebView,
              child: ExcludeFocus(
                excluding: showOfficialWebView,
                child: SettingsScaffold(
                  title: '刷题',
                  scrollController: _scrollController,
                  actions: nativeActions,
                  children: _buildNativeChildren(context),
                ),
              ),
            ),
          ),
          if (connected)
            Offstage(
              offstage: !showOfficialWebView,
              child: ExcludeFocus(
                excluding: !showOfficialWebView,
                child: _BlackboardOfficialView(
                  controller: _controller,
                  visible: showOfficialWebView,
                  showGuide: _showOfficialGuide,
                  onToggleGuide: () =>
                      setState(() => _showOfficialGuide = !_showOfficialGuide),
                  onBack: () => Navigator.maybePop(context),
                  onRead: _handleRead,
                  onDisconnect: _controller.disconnect,
                  webView: KeyedSubtree(
                    key: ValueKey('blackboard-webview-$_connectionEpoch'),
                    child: widget.webViewBuilder != null
                        ? widget.webViewBuilder!(context, _controller)
                        : BlackboardWebView(controller: _controller),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildNativeChildren(BuildContext context) {
    if (!_controller.connected) {
      return [
        _BlackboardPreConnectView(
          onConnect: _controller.connect,
          onOpenAttempt: () => unawaited(_openAttemptPage()),
          onOpenImport: () => unawaited(_openImportPage()),
          clearingRecords: _clearingRecords,
          clearRecordsFailed: _clearRecordsFailed,
          onClearAllRecords: () => unawaited(_handleClearAllRecords()),
        ),
      ];
    }
    final page = _controller.page;
    return switch (page) {
      null => const [SizedBox.shrink()],
      final BlackboardList list => [
        BlackboardListView(
          list: list,
          enabled: _controller.ready && !_controller.busy,
          busy: _controller.busy,
          onSelectItem: (item) => unawaited(_handleSelectItem(list, item)),
          onShowOfficial: _controller.showOfficial,
          onDisconnect: _controller.disconnect,
        ),
      ],
      final BlackboardReview review => [
        BlackboardReviewView(
          key: ValueKey(review),
          review: review,
          busy: _controller.busy,
          onShowOfficial: _controller.showOfficial,
          onDisconnect: _controller.disconnect,
          onQuestionChanged: _resetScroll,
        ),
      ],
      final BlackboardFailure failure => [
        _BlackboardFailureView(
          issue: failure.issue,
          canRetryRead: _controller.ready && !_controller.busy,
          busy: _controller.busy,
          onShowOfficial: _controller.showOfficial,
          onRetryRead: _handleRetryRead,
          onDisconnect: _controller.disconnect,
        ),
      ],
    };
  }
}

class _BlackboardPreConnectView extends ConsumerWidget {
  const _BlackboardPreConnectView({
    required this.onConnect,
    required this.onOpenAttempt,
    required this.onOpenImport,
    required this.clearingRecords,
    required this.clearRecordsFailed,
    required this.onClearAllRecords,
  });

  final VoidCallback onConnect;
  final VoidCallback onOpenAttempt;
  final VoidCallback onOpenImport;
  final bool clearingRecords;
  final bool clearRecordsFailed;
  final VoidCallback onClearAllRecords;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final muted = policy.highContrast
        ? colors.onSurface
        : colors.onSurfaceVariant;

    return Column(
      key: const ValueKey('blackboard-preconnect-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: policy.highContrast
                          ? colors.surfaceContainerHighest
                          : colors.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: policy.highContrast
                          ? Border.all(color: colors.outline)
                          : null,
                    ),
                    child: AppIcon(
                      AppIcons.book,
                      size: 20,
                      color: policy.highContrast
                          ? colors.onSurface
                          : colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Blackboard 已交复习',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '仅限本人前台复习已提交的测验与作业记录',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              _GuideBullet(
                text: '仅读取本人在官方页面手动打开的课程、已评分项目、历次记录与已交复查。',
                color: muted,
              ),
              const SizedBox(height: AppSpace.sm),
              _GuideBullet(
                text: '不打开未交测验，不向学校提交作答或成绩；已交题目仅支持本机练习与核对。',
                color: muted,
              ),
              const SizedBox(height: AppSpace.sm),
              _GuideBullet(
                text: '不读取或保存校园账号密码，题目仅保存在当前内存，断开或离页即清除。',
                color: muted,
              ),
              const SizedBox(height: AppSpace.lg),
              AppActionButton(
                key: const ValueKey('blackboard-connect-button'),
                label: '连接 Blackboard',
                icon: AppIcons.globe,
                prominent: true,
                expand: true,
                onPressed: onConnect,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          key: const ValueKey('blackboard-attempt-entry-card'),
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
                  Text('未做测验', style: theme.textTheme.titleMedium),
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
                        '仅核对说明',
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
              _GuideBullet(text: '目前仅核对测验说明，不读取真题。', color: muted),
              const SizedBox(height: AppSpace.xs),
              _GuideBullet(text: '在官方页点击开始或继续可能消耗测验次数，请先核对说明。', color: muted),
              const SizedBox(height: AppSpace.md),
              AppActionButton(
                key: const ValueKey('blackboard-open-attempt'),
                label: '进入未做测验',
                icon: AppIcons.info,
                outlined: true,
                expand: true,
                onPressed: onOpenAttempt,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('独立题库（离线）', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpace.xs),
              _GuideBullet(
                text: '无需联网或校园登录，手动粘贴自有 JSON 题库即可使用本机练习与独立记录，不与学校会话混用。',
                color: muted,
              ),
              const SizedBox(height: AppSpace.md),
              AppActionButton(
                key: const ValueKey('blackboard-open-import'),
                label: '打开独立题库',
                icon: AppIcons.code,
                outlined: true,
                expand: true,
                onPressed: onOpenImport,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('使用指引', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpace.sm),
              _GuideBullet(text: '1. 点击连接后在学校官方页面由本人完成校园认证。', color: muted),
              const SizedBox(height: AppSpace.xs),
              _GuideBullet(
                text: '2. 进入「课程」或「我的成绩」→「已评分」，选择已提交且允许多次复查的记录。',
                color: muted,
              ),
              const SizedBox(height: AppSpace.xs),
              _GuideBullet(
                text: '3. 页面加载完成后手动点击「读取本页」切换原生复习；遇限时或一次性提示请立即停止。',
                color: muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('本机刷题记录', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpace.xs),
              _GuideBullet(
                text: '仅在启用后于本机保存题目标识摘要、收藏、答题计数与近期错题，不保存题目正文与答案。',
                color: muted,
              ),
              if (clearRecordsFailed) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  '清空本机刷题记录失败，请检查存储状态后重试。',
                  key: const ValueKey('blackboard-preconnect-clear-error'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: policy.highContrast
                        ? colors.onSurface
                        : colors.error,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              AppActionButton(
                key: const ValueKey('blackboard-preconnect-clear-records'),
                label: clearingRecords ? '正在清空…' : '清空全部本机刷题记录',
                icon: AppIcons.trash,
                outlined: true,
                onPressed: clearingRecords ? null : onClearAllRecords,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuideBullet extends StatelessWidget {
  const _GuideBullet({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: color, height: 1.5),
  );
}

class _BlackboardOfficialView extends ConsumerWidget {
  const _BlackboardOfficialView({
    required this.controller,
    required this.visible,
    required this.showGuide,
    required this.onToggleGuide,
    required this.onBack,
    required this.onRead,
    required this.onDisconnect,
    required this.webView,
  });

  final BlackboardController controller;
  final bool visible;
  final bool showGuide;
  final VoidCallback onToggleGuide;
  final VoidCallback onBack;
  final VoidCallback onRead;
  final VoidCallback onDisconnect;
  final Widget webView;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final canRead = controller.ready && !controller.busy;
    final statusText = _officialStatus(controller);

    return Scaffold(
      key: const ValueKey('blackboard-official-view'),
      backgroundColor: colors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxHeaderHeight = (constraints.maxHeight * 0.48).clamp(
              0.0,
              constraints.maxHeight,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeaderHeight),
                  child: SingleChildScrollView(
                    child: Material(
                      color: colors.surface,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.sm,
                          AppSpace.xs,
                          AppSpace.md,
                          AppSpace.sm,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  key: const ValueKey(
                                    'blackboard-official-back',
                                  ),
                                  tooltip: '返回',
                                  icon: const AppIcon(AppIcons.arrowBack),
                                  onPressed: onBack,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '刷题 · 官方页',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        statusText,
                                        key: const ValueKey(
                                          'blackboard-official-status',
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: policy.highContrast
                                                  ? colors.onSurface
                                                  : colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: const ValueKey(
                                    'blackboard-guide-toggle',
                                  ),
                                  tooltip: showGuide ? '收起指引' : '展开指引',
                                  icon: AppIcon(
                                    showGuide
                                        ? AppIcons.chevronUp
                                        : AppIcons.info,
                                    size: 20,
                                  ),
                                  onPressed: onToggleGuide,
                                ),
                              ],
                            ),
                            if (showGuide) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpace.sm,
                                  AppSpace.xs,
                                  0,
                                  AppSpace.sm,
                                ),
                                child: Text(
                                  '请在官方页进入「课程」或「我的成绩」→ 已交且允许多次复查的记录后点「读取本页」；遇限时或一次性提示请立即停止。',
                                  key: const ValueKey(
                                    'blackboard-official-guide',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: policy.highContrast
                                        ? colors.onSurface
                                        : colors.onSurfaceVariant,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                            Padding(
                              padding: const EdgeInsets.only(left: AppSpace.sm),
                              child: Wrap(
                                spacing: AppSpace.sm,
                                runSpacing: AppSpace.sm,
                                children: [
                                  AppActionButton(
                                    key: const ValueKey(
                                      'blackboard-read-button',
                                    ),
                                    label: controller.busy && controller.ready
                                        ? '正在读取…'
                                        : '读取本页',
                                    icon: AppIcons.book,
                                    onPressed: canRead ? onRead : null,
                                  ),
                                  AppActionButton(
                                    key: const ValueKey(
                                      'blackboard-disconnect-button',
                                    ),
                                    label: '断开',
                                    icon: AppIcons.logOut,
                                    outlined: true,
                                    onPressed: onDisconnect,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (controller.busy && visible)
                  ExcludeSemantics(
                    child: policy.reducedMotion
                        ? Container(
                            key: const ValueKey(
                              'blackboard-static-loading-bar',
                            ),
                            height: 3,
                            color: colors.primary,
                          )
                        : const LinearProgressIndicator(
                            key: ValueKey('blackboard-loading-bar'),
                            minHeight: 3,
                          ),
                  ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: policy.highContrast
                      ? colors.onSurface
                      : colors.outlineVariant,
                ),
                Expanded(child: webView),
              ],
            );
          },
        ),
      ),
    );
  }
}

String _officialStatus(BlackboardController controller) {
  if (controller.busy && controller.ready) {
    return '正在读取当前页面…';
  }
  if (controller.busy) {
    return '正在加载学校页面…';
  }
  if (controller.ready) {
    return '页面已加载，到达目标后点击「读取本页」';
  }
  return '等待页面加载完成，也可断开后重新连接';
}

class _BlackboardFailureView extends ConsumerWidget {
  const _BlackboardFailureView({
    required this.issue,
    required this.canRetryRead,
    required this.busy,
    required this.onShowOfficial,
    required this.onRetryRead,
    required this.onDisconnect,
  });

  final BlackboardIssue issue;
  final bool canRetryRead;
  final bool busy;
  final VoidCallback onShowOfficial;
  final VoidCallback onRetryRead;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final copy = _failureCopy(issue);
    final errorTone =
        issue == BlackboardIssue.restricted ||
        issue == BlackboardIssue.gateway ||
        issue == BlackboardIssue.network ||
        issue == BlackboardIssue.timeout;

    return QuietCard(
      key: ValueKey('blackboard-failure-${issue.name}'),
      cornerRadius: AppRadius.card,
      insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: policy.highContrast
                      ? colors.surfaceContainerHighest
                      : (errorTone
                            ? colors.errorContainer
                            : colors.primaryContainer),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  border: policy.highContrast
                      ? Border.all(color: colors.outline)
                      : null,
                ),
                child: AppIcon(
                  copy.icon,
                  size: 20,
                  color: policy.highContrast
                      ? colors.onSurface
                      : (errorTone
                            ? colors.onErrorContainer
                            : colors.onPrimaryContainer),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Text(copy.title, style: theme.textTheme.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            copy.detail,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: policy.highContrast
                  ? colors.onSurface
                  : colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              AppActionButton(
                key: const ValueKey('blackboard-failure-official'),
                label: copy.officialLabel,
                icon: AppIcons.globe,
                prominent: issue == BlackboardIssue.authentication,
                onPressed: busy ? null : onShowOfficial,
              ),
              if (canRetryRead && issue != BlackboardIssue.authentication)
                AppActionButton(
                  key: const ValueKey('blackboard-failure-retry'),
                  label: '重新读取',
                  icon: AppIcons.refresh,
                  outlined: true,
                  onPressed: onRetryRead,
                ),
              AppActionButton(
                key: const ValueKey('blackboard-failure-disconnect'),
                label: '断开连接',
                icon: AppIcons.logOut,
                outlined: true,
                onPressed: onDisconnect,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

({String title, String detail, String officialLabel, AppIconData icon})
_failureCopy(BlackboardIssue issue) => switch (issue) {
  BlackboardIssue.authentication => (
    title: '需要完成校园认证',
    detail: '当前学校会话未登录或已过期。请返回官方页面由本人完成校园认证，进入目标页面后再点击「读取本页」。',
    officialLabel: '返回官方页登录',
    icon: AppIcons.globe,
  ),
  BlackboardIssue.restricted => (
    title: '当前页面受限，已停止读取',
    detail: '检测到未交测验、一次性或限时查看提示，或非允许的学校地址。请返回官方页面仅选择已提交且允许反复查看的记录。',
    officialLabel: '返回官方页',
    icon: AppIcons.info,
  ),
  BlackboardIssue.unsupported => (
    title: '当前页面无法原生展示',
    detail: '当前页还不是可识别的课程、已评分项目、历次记录或已交复查页，或列表为空。请返回官方页面进入目标页后再读取。',
    officialLabel: '返回官方页',
    icon: AppIcons.info,
  ),
  BlackboardIssue.timeout => (
    title: '页面加载或读取超时',
    detail: '学校页面响应较慢，本次操作已超时停止。可返回官方页面确认状态、重新读取，或断开连接后重新进入。',
    officialLabel: '返回官方页',
    icon: AppIcons.clock,
  ),
  BlackboardIssue.gateway => (
    title: '学校网关暂时繁忙（504）',
    detail: '学校 Blackboard 网关暂时无响应。请稍等片刻后返回官方页面重试，或断开连接后重新进入。',
    officialLabel: '返回官方页',
    icon: AppIcons.refresh,
  ),
  BlackboardIssue.network => (
    title: '网络连接异常',
    detail: '未能连接学校 Blackboard 页面或网络中断。请检查网络连接后重试，也可断开连接后重新进入。',
    officialLabel: '返回官方页',
    icon: AppIcons.refresh,
  ),
};
