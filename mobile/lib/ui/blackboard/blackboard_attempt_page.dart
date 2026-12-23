import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/blackboard_attempt_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'blackboard_practice.dart';

typedef BlackboardAttemptControllerBuilder =
    BlackboardAttemptController Function();
typedef BlackboardAttemptWebViewBuilder =
    Widget Function(
      BuildContext context,
      BlackboardAttemptController controller,
    );

/// Foreground official-page route for P6.3 unattempted self-test rule checks.
///
/// Owns and disposes its [BlackboardAttemptController] unless [controller] is
/// injected for testing. Keeps a single platform view mounted while
/// [BlackboardAttemptController.showWeb] is true, unmounts it immediately on
/// any terminal state, and never reconnects automatically.
class BlackboardAttemptPage extends ConsumerStatefulWidget {
  const BlackboardAttemptPage({
    super.key,
    this.controller,
    this.controllerBuilder,
    this.webViewBuilder,
  });

  final BlackboardAttemptController? controller;
  final BlackboardAttemptControllerBuilder? controllerBuilder;
  final BlackboardAttemptWebViewBuilder? webViewBuilder;

  @override
  ConsumerState<BlackboardAttemptPage> createState() =>
      _BlackboardAttemptPageState();
}

class _BlackboardAttemptPageState extends ConsumerState<BlackboardAttemptPage>
    with WidgetsBindingObserver {
  late final BlackboardAttemptController _controller;
  late final bool _ownsController;
  final ScrollController _scrollController = ScrollController();

  bool _showGuide = true;
  bool _inspecting = false;
  bool _suppressSetState = false;
  bool _wasShowingWeb = true;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        (widget.controllerBuilder?.call() ?? BlackboardAttemptController());
    _wasShowingWeb = _controller.showWeb;
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      _closeWithoutRebuild();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && (!route.isCurrent || !route.isActive)) {
      _closeWithoutRebuild();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        (_controller.stage == AttemptStage.checking &&
            state != AppLifecycleState.resumed)) {
      _controller.close();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    _controller.close();
    if (_ownsController) {
      _controller.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _closeWithoutRebuild() {
    _suppressSetState = true;
    try {
      _controller.close();
    } finally {
      _suppressSetState = false;
    }
  }

  void _onControllerChanged() {
    if (!mounted || _suppressSetState) {
      return;
    }
    final showWeb = _controller.showWeb;
    if (_wasShowingWeb && !showWeb && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _wasShowingWeb = showWeb;
    setState(() {});
  }

  bool _isActiveForegroundRoute() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return false;
    }
    final route = ModalRoute.of(context);
    if (route != null &&
        (!route.isCurrent || !route.isActive || route.offstage)) {
      return false;
    }
    return true;
  }

  Future<void> _handleInspect() async {
    if (_inspecting || !_controller.canInspect || !_controller.showWeb) {
      return;
    }
    if (!_isActiveForegroundRoute()) {
      _controller.close();
      return;
    }
    _inspecting = true;
    try {
      await _controller.inspect();
    } finally {
      _inspecting = false;
    }
  }

  void _handleBack() {
    _controller.close();
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final showWeb = _controller.showWeb;
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _controller.close();
        }
      },
      child: showWeb
          ? _AttemptOfficialView(
              controller: _controller,
              showGuide: _showGuide,
              onToggleGuide: () => setState(() => _showGuide = !_showGuide),
              onBack: _handleBack,
              onInspect: () => unawaited(_handleInspect()),
              onClose: _controller.close,
              webView: KeyedSubtree(
                key: const ValueKey('blackboard-attempt-webview'),
                child: widget.webViewBuilder != null
                    ? widget.webViewBuilder!(context, _controller)
                    : AndroidView(
                        viewType: BlackboardAttemptController.viewType,
                        onPlatformViewCreated: _controller.attach,
                      ),
              ),
            )
          : _AttemptTerminalView(
              controller: _controller,
              scrollController: _scrollController,
              onReturn: () => Navigator.maybePop(context),
            ),
    );
  }
}

class _AttemptOfficialView extends ConsumerWidget {
  const _AttemptOfficialView({
    required this.controller,
    required this.showGuide,
    required this.onToggleGuide,
    required this.onBack,
    required this.onInspect,
    required this.onClose,
    required this.webView,
  });

  final BlackboardAttemptController controller;
  final bool showGuide;
  final VoidCallback onToggleGuide;
  final VoidCallback onBack;
  final VoidCallback onInspect;
  final VoidCallback onClose;
  final Widget webView;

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
    final stage = controller.stage;
    final busy =
        stage == AttemptStage.loading || stage == AttemptStage.checking;
    final canInspect = controller.canInspect;

    return Scaffold(
      key: const ValueKey('blackboard-attempt-official-view'),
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
                    primary: false,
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
                                    'blackboard-attempt-official-back',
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
                                        '未做测验 · 仅核对说明',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        _stageStatus(stage),
                                        key: const ValueKey(
                                          'blackboard-attempt-stage-status',
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: muted),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: const ValueKey(
                                    'blackboard-attempt-guide-toggle',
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
                            if (showGuide)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpace.sm,
                                  AppSpace.xs,
                                  0,
                                  AppSpace.sm,
                                ),
                                child: Text(
                                  _stageGuide(stage),
                                  key: const ValueKey(
                                    'blackboard-attempt-official-guide',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(left: AppSpace.sm),
                              child: Wrap(
                                spacing: AppSpace.sm,
                                runSpacing: AppSpace.sm,
                                children: [
                                  AppActionButton(
                                    key: const ValueKey(
                                      'blackboard-attempt-inspect-button',
                                    ),
                                    label: stage == AttemptStage.checking
                                        ? '正在核对…'
                                        : '读取本页',
                                    icon: AppIcons.book,
                                    prominent:
                                        stage == AttemptStage.rules &&
                                        canInspect,
                                    onPressed: canInspect ? onInspect : null,
                                  ),
                                  AppActionButton(
                                    key: const ValueKey(
                                      'blackboard-attempt-close-button',
                                    ),
                                    label: '关闭网页',
                                    icon: AppIcons.close,
                                    outlined: true,
                                    onPressed: onClose,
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
                if (busy)
                  ExcludeSemantics(
                    child: policy.reducedMotion
                        ? Container(
                            key: const ValueKey(
                              'blackboard-attempt-static-loading-bar',
                            ),
                            height: 3,
                            color: colors.primary,
                          )
                        : const LinearProgressIndicator(
                            key: ValueKey('blackboard-attempt-loading-bar'),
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

class _AttemptTerminalView extends ConsumerWidget {
  const _AttemptTerminalView({
    required this.controller,
    required this.scrollController,
    required this.onReturn,
  });

  final BlackboardAttemptController controller;
  final ScrollController scrollController;
  final VoidCallback onReturn;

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
    final stage = controller.stage;
    final copy = _terminalCopy(stage);
    final errorTone =
        stage == AttemptStage.failed || stage == AttemptStage.unconfirmed;

    return BlackboardMiuixScaffold(
      scaffoldKey: const ValueKey('blackboard-attempt-terminal-view'),
      scrollKey: const ValueKey('blackboard-attempt-terminal-scroll'),
      backButtonKey: const ValueKey('blackboard-attempt-terminal-back'),
      title: '未做测验',
      scrollController: scrollController,
      children: [
        QuietCard(
          key: ValueKey('blackboard-attempt-terminal-${stage.name}'),
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  color: muted,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        if (stage == AttemptStage.restricted) ...[
          const SizedBox(height: AppSpace.lg),
          _AttemptRulesCard(
            resumeAllowed: controller.resumeAllowed,
            multipleAllowed: controller.multipleAllowed,
            highContrast: policy.highContrast,
            muted: muted,
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        QuietCard(
          cornerRadius: AppRadius.card,
          insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                copy.disclaimer,
                key: const ValueKey('blackboard-attempt-logout-disclaimer'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              AppActionButton(
                key: const ValueKey('blackboard-attempt-return-button'),
                label: '返回',
                icon: AppIcons.arrowBack,
                prominent: true,
                expand: true,
                onPressed: onReturn,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AttemptRulesCard extends StatelessWidget {
  const _AttemptRulesCard({
    required this.resumeAllowed,
    required this.multipleAllowed,
    required this.highContrast,
    required this.muted,
  });

  final bool resumeAllowed;
  final bool multipleAllowed;
  final bool highContrast;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final missingItems = <String>[
      if (!resumeAllowed) '是否允许稍后继续不明确。',
      if (!multipleAllowed) '是否允许多次尝试不明确。',
      '多次尝试不等于不限次数，剩余次数和是否扣次不明确。',
      '是否计时、有无截止时间不明确。',
      '是否允许回退改题不明确。',
    ];

    return QuietCard(
      key: const ValueKey('blackboard-attempt-rules-card'),
      cornerRadius: AppRadius.card,
      insideMargin: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('已看到的说明', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpace.md),
          _RuleStatusItem(
            itemKey: const ValueKey('blackboard-attempt-rule-resume'),
            title: '稍后继续',
            matched: resumeAllowed,
            status: resumeAllowed ? '允许保存并稍后继续' : '未看到明确说明',
            highContrast: highContrast,
          ),
          const SizedBox(height: AppSpace.md),
          _RuleStatusItem(
            itemKey: const ValueKey('blackboard-attempt-rule-multiple'),
            title: '多次尝试',
            matched: multipleAllowed,
            status: multipleAllowed ? '允许多次尝试（不等于不限次数）' : '未看到明确说明',
            highContrast: highContrast,
          ),
          const SizedBox(height: AppSpace.lg),
          Divider(
            height: 1,
            thickness: 0.5,
            color: highContrast ? colors.outline : colors.outlineVariant,
          ),
          const SizedBox(height: AppSpace.lg),
          Column(
            key: const ValueKey('blackboard-attempt-missing-evidence'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('尚不明确的事项', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpace.sm),
              for (var i = 0; i < missingItems.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpace.xs),
                Text(
                  '• ${missingItems[i]}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: muted,
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RuleStatusItem extends StatelessWidget {
  const _RuleStatusItem({
    required this.itemKey,
    required this.title,
    required this.matched,
    required this.status,
    required this.highContrast,
  });

  final Key itemKey;
  final String title;
  final bool matched;
  final String status;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = highContrast
        ? colors.onSurface
        : (matched ? colors.onSecondaryContainer : colors.onSurfaceVariant);
    final background = highContrast
        ? colors.surfaceContainerHighest
        : (matched
              ? colors.secondaryContainer.withValues(alpha: .72)
              : colors.surfaceContainerHighest);

    return Column(
      key: itemKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpace.xs),
        DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppRadius.small),
            border: Border.all(
              color: highContrast
                  ? colors.outline
                  : foreground.withValues(alpha: .28),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm,
              vertical: AppSpace.xs,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: AppIcon(
                    matched ? AppIcons.check : AppIcons.info,
                    size: 14,
                    color: foreground,
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Flexible(
                  child: Text(
                    status,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _stageStatus(AttemptStage stage) => switch (stage) {
  AttemptStage.loading => '正在加载学校页面…',
  AttemptStage.auth => '请在官方页完成登录',
  AttemptStage.school => '请选课后进入「自我测验」',
  AttemptStage.catalog => '请点测验标题到说明页，勿点开始或继续',
  AttemptStage.rules => '已到说明页，网页已锁定，点「读取本页」核对说明',
  AttemptStage.checking => '正在核对测验说明…',
  AttemptStage.restricted => '无法确认全部测验规则',
  AttemptStage.failed => '未能完成核对，网页已关闭',
  AttemptStage.closed => '网页已关闭',
  AttemptStage.unconfirmed => '无法确认网页是否已关闭',
};

String _stageGuide(AttemptStage stage) => switch (stage) {
  AttemptStage.rules => '当前说明页不可点击「开始」或「继续」。点「读取本页」仅核对说明，不读取真题，核对后会关闭网页。',
  AttemptStage.checking => '正在核对说明并关闭网页，不会读取真题。',
  _ => '步骤：选课 → 自我测验 → 点标题到说明页。到说明页后点「读取本页」仅核对说明，勿点开始或继续（可能消耗次数）。',
};

({String title, String detail, String disclaimer, AppIconData icon})
_terminalCopy(AttemptStage stage) => switch (stage) {
  AttemptStage.restricted => (
    title: '无法确认全部测验规则',
    detail: '网页已关闭，未读取题目。不会自动重连，如需再次核对请返回后重新进入。',
    disclaimer: '关闭网页不代表已退出学校账号，也无法撤回已在学校页面进行的操作。',
    icon: AppIcons.info,
  ),
  AttemptStage.failed => (
    title: '未能完成核对',
    detail: '页面加载异常、跳转受限或核对失败。网页已关闭，未读取题目，不会自动重连。',
    disclaimer: '关闭网页不代表已退出学校账号。如需重新核对，请返回后重新进入。',
    icon: AppIcons.info,
  ),
  AttemptStage.closed => (
    title: '网页已关闭',
    detail: '已停止核对，未读取题目。切到后台、离开或切换页面后不会自动重连。',
    disclaimer: '关闭网页不代表已退出学校账号。如需再次核对，请返回后重新进入。',
    icon: AppIcons.close,
  ),
  AttemptStage.unconfirmed => (
    title: '无法确认网页是否已关闭',
    detail: '已停止核对并移出当前页面，未读取题目，但无法确认网页是否已完全关闭。不会自动重连。',
    disclaimer: '这不代表已退出学校账号。请返回上一页。',
    icon: AppIcons.info,
  ),
  _ => (
    title: '网页已关闭',
    detail: '已停止核对，未读取题目，不会自动重连。',
    disclaimer: '关闭网页不代表已退出学校账号。请返回上一页。',
    icon: AppIcons.info,
  ),
};
