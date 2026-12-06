import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../config/network_policy.dart';
import '../../design/app_tokens.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/restricted_webview.dart';
import '../../platform/session_epoch_guard.dart';
import '../../platform/teaching_query_session.dart';
import '../../platform/webview_identity.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../auth/campus_login_page.dart';
import '../common/course_surface.dart';
import '../common/school_loading_view.dart';
import '../settings/settings_scaffold.dart';
import '../shell/dock_pin_button.dart';
import '../common/visual_policy.dart';

/// User-facing route label for undergraduate teaching queries.
String teachingTargetLabel(CampusLoginTarget target) => switch (target) {
  CampusLoginTarget.teaching => '校园网直连',
  CampusLoginTarget.vpn => '学校 WebVPN',
  _ => target.label,
};

typedef TeachingQueryLoginOpener =
    Future<bool> Function(
      BuildContext context, {
      required CampusLoginTarget target,
      required String reason,
    });

typedef TeachingQueryOfficialPageBuilder<
  S extends TeachingQuerySession<Object?>
> = Widget Function(BuildContext context, S session, CampusLoginTarget target);

typedef TeachingQueryResultsBuilder<T, S extends TeachingQuerySession<T>> =
    Widget Function(
      BuildContext context, {
      required S session,
      required String selectedTerm,
      required AppVisualPolicy policy,
      required VoidCallback? onOpenOfficial,
      required VoidCallback? onOpenLogin,
    });

typedef TeachingQuerySliverResults = ({
  int semanticChildCount,
  List<Widget> slivers,
});

typedef TeachingQuerySliverResultsBuilder<
  T,
  S extends TeachingQuerySession<T>
> =
    TeachingQuerySliverResults Function(
      BuildContext context, {
      required S session,
      required String selectedTerm,
      required AppVisualPolicy policy,
    });

/// Custom status notice returned by [TeachingQueryStatusNoticeBuilder].
class TeachingQueryCustomNotice {
  const TeachingQueryCustomNotice({
    required this.child,
    this.includesOfficialAction = false,
  });

  final Widget child;
  final bool includesOfficialAction;
}

typedef TeachingQueryStatusNoticeBuilder<
  S extends TeachingQuerySession<Object?>
> =
    TeachingQueryCustomNotice? Function(
      BuildContext context, {
      required S session,
      required TeachingQueryStatus status,
      required CampusLoginTarget target,
      required String? selectedTerm,
      required String? displayedResultTerm,
      required bool isBusy,
      required bool canRetryQuery,
      required VoidCallback onQuery,
      required VoidCallback onReconnect,
      required VoidCallback onLogin,
      required VoidCallback? onOpenOfficial,
    });

/// Consistent key namespace for read-only undergraduate teaching query pages.
class TeachingQueryKeys {
  const TeachingQueryKeys(this.prefix);

  final String prefix;

  Key get demoCard => ValueKey('$prefix-demo-card');
  Key get exitDemo => ValueKey('$prefix-exit-demo');
  Key get platformCard => ValueKey('$prefix-platform-card');
  Key get controls => ValueKey('$prefix-controls');
  Key get routeMenu => ValueKey('$prefix-route-menu');
  Key get routeMenuPopup => ValueKey('$prefix-route-menu-popup');
  Key get targetTeaching => ValueKey('$prefix-target-teaching');
  Key get targetVpn => ValueKey('$prefix-target-vpn');
  Key get termSelector => ValueKey('$prefix-term-selector');
  Key get termMenu => ValueKey('$prefix-term-menu');
  Key get queryButton => ValueKey('$prefix-query-button');
  Key get openOfficial => ValueKey('$prefix-open-official');
  Key get loadingCard => ValueKey('$prefix-loading-card');
  Key get cancel => ValueKey('$prefix-cancel');
  Key get idleCard => ValueKey('$prefix-idle-card');
  Key get connectButton => ValueKey('$prefix-connect-button');
  Key get readyCard => ValueKey('$prefix-ready-card');
  Key get loginCard => ValueKey('$prefix-login-card');
  Key get loginButton => ValueKey('$prefix-login-button');
  Key get emptyCard => ValueKey('$prefix-empty-card');
  Key get requeryButton => ValueKey('$prefix-requery-button');
  Key get unavailableCard => ValueKey('$prefix-unavailable-card');
  Key get retryQuery => ValueKey('$prefix-retry-query');
  Key get reconnect => ValueKey('$prefix-reconnect');
  Key get unsupportedCard => ValueKey('$prefix-unsupported-card');
  Key get officialReload => ValueKey('$prefix-official-reload');
  Key get officialReveal => ValueKey('$prefix-official-reveal');
}

/// Page-specific copy and optional term formatter for [TeachingQueryView].
class TeachingQueryCopy {
  const TeachingQueryCopy({
    required this.pageTitle,
    required this.cardTitle,
    required this.cardSubtitle,
    required this.demoDetail,
    required this.platformDetail,
    required this.termFieldLabel,
    required this.termSheetTitle,
    required this.termUnreadyPlaceholder,
    required this.queryLabel,
    required this.queryingLabel,
    required this.loginReason,
    required this.loginCancelledNotice,
    required this.loginSuccessNotice,
    required this.loadingConnectSubtitle,
    required this.loadingQuerySubtitle,
    required this.loadingQueryTitle,
    required this.idleTitle,
    required this.idleDetail,
    required this.readyTitle,
    required this.readyDetail,
    required this.loginDetail,
    required this.emptyTitle,
    required this.emptyDetail,
    required this.unavailableDetail,
    required this.unsupportedTitle,
    required this.unsupportedDetail,
    this.formatTerm,
  });

  final String pageTitle;
  final String cardTitle;
  final String cardSubtitle;
  final String demoDetail;
  final String platformDetail;
  final String termFieldLabel;
  final String termSheetTitle;
  final String termUnreadyPlaceholder;
  final String queryLabel;
  final String queryingLabel;
  final String loginReason;
  final String loginCancelledNotice;
  final String loginSuccessNotice;
  final String loadingConnectSubtitle;
  final String loadingQuerySubtitle;
  final String Function(String termLabel) loadingQueryTitle;
  final String idleTitle;
  final String idleDetail;
  final String Function(String? termLabel) readyTitle;
  final String Function(String targetLabel, int termCount) readyDetail;
  final String Function(String targetLabel) loginDetail;
  final String emptyTitle;
  final String Function(String termLabel) emptyDetail;
  final String Function(String targetLabel) unavailableDetail;
  final String unsupportedTitle;
  final String unsupportedDetail;
  final String Function(String term)? formatTerm;

  String displayTerm(String term) => formatTerm?.call(term) ?? term;
}

/// Selectable item for [showTeachingAnchoredMenu].
class TeachingMenuOption<T> {
  const TeachingMenuOption({
    required this.value,
    required this.label,
    this.itemKey,
    this.subtitle,
  });

  final T value;
  final String label;
  final Key? itemKey;
  final String? subtitle;
}

/// Displays a compact scrollable popover anchored to [anchorContext], adjusting
/// within safe screen bounds and preserving selection, semantics, and keyboard focus.
Future<T?> showTeachingAnchoredMenu<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<TeachingMenuOption<T>> options,
  required T? selected,
  required String headerTitle,
  required String barrierLabel,
  Key? menuKey,
  bool alignEnd = false,
  bool matchAnchorWidth = true,
  double minWidth = 188,
  double maxWidth = 340,
}) {
  if (options.isEmpty) return Future<T?>.value(null);
  final navigator = Navigator.of(context);
  final overlayBox =
      navigator.overlay?.context.findRenderObject() as RenderBox?;
  final anchorBox = anchorContext.findRenderObject() as RenderBox?;
  if (anchorBox == null || !anchorBox.hasSize) {
    return Future<T?>.value(null);
  }
  final anchorOffset = anchorBox.localToGlobal(
    Offset.zero,
    ancestor: overlayBox,
  );
  final anchorRect = anchorOffset & anchorBox.size;
  final reducedMotion =
      MediaQuery.disableAnimationsOf(context) ||
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  return navigator.push<T>(
    _TeachingAnchoredMenuRoute<T>(
      anchorRect: anchorRect,
      options: options,
      selected: selected,
      headerTitle: headerTitle,
      barrierText: barrierLabel,
      menuKey: menuKey,
      alignEnd: alignEnd,
      matchAnchorWidth: matchAnchorWidth,
      minWidth: minWidth,
      maxWidth: maxWidth,
      reducedMotion: reducedMotion,
    ),
  );
}

/// Anchored compact popover for teaching term lists, keeping empty string `''`
/// selectable for course grade all-terms queries.
Future<String?> showTeachingTermPopover({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<String> terms,
  required String? selected,
  String title = '选择学年学期',
  String Function(String term)? formatTerm,
  Key? menuKey,
}) => showTeachingAnchoredMenu<String>(
  context: context,
  anchorContext: anchorContext,
  menuKey: menuKey,
  headerTitle: title,
  barrierLabel: '关闭$title',
  selected: selected,
  matchAnchorWidth: true,
  minWidth: 204,
  maxWidth: 360,
  options: [
    for (final term in terms)
      TeachingMenuOption<String>(
        value: term,
        label: formatTerm?.call(term) ?? term,
      ),
  ],
);

class _TeachingAnchoredMenuRoute<T> extends PopupRoute<T> {
  _TeachingAnchoredMenuRoute({
    required this.anchorRect,
    required this.options,
    required this.selected,
    required this.headerTitle,
    required this.barrierText,
    this.menuKey,
    required this.alignEnd,
    required this.matchAnchorWidth,
    required this.minWidth,
    required this.maxWidth,
    required this.reducedMotion,
  });

  final Rect anchorRect;
  final List<TeachingMenuOption<T>> options;
  final T? selected;
  final String headerTitle;
  final String barrierText;
  final Key? menuKey;
  final bool alignEnd;
  final bool matchAnchorWidth;
  final double minWidth;
  final double maxWidth;
  final bool reducedMotion;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.14);

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => barrierText;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.contentEnter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.contentExit;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    final viewPadding = media.padding + media.viewInsets;
    final openBelow = _shouldOpenBelow(
      viewportHeight: media.size.height,
      padding: viewPadding,
      anchorRect: anchorRect,
    );
    final scaleAlignment = Alignment(
      alignEnd ? 0.85 : -0.85,
      openBelow ? -1.0 : 1.0,
    );

    Widget menu = CustomSingleChildLayout(
      delegate: _TeachingMenuPositionDelegate(
        anchorRect: anchorRect,
        padding: viewPadding,
        alignEnd: alignEnd,
        matchAnchorWidth: matchAnchorWidth,
        minWidth: minWidth,
        maxWidth: maxWidth,
      ),
      child: _TeachingAnchoredMenuBody<T>(
        menuKey: menuKey,
        headerTitle: headerTitle,
        options: options,
        selected: selected,
      ),
    );

    if (!reducedMotion) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.segmentCurve,
        reverseCurve: Curves.easeIn,
      );
      menu = FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          alignment: scaleAlignment,
          child: menu,
        ),
      );
    }

    return menu;
  }
}

bool _shouldOpenBelow({
  required double viewportHeight,
  required EdgeInsets padding,
  required Rect anchorRect,
}) {
  const margin = AppSpace.md;
  const gap = 6.0;
  final safeTop = padding.top + margin;
  final safeBottom = math.max(
    safeTop,
    viewportHeight - padding.bottom - margin,
  );
  final spaceBelow = math.max(0.0, safeBottom - (anchorRect.bottom + gap));
  final spaceAbove = math.max(0.0, (anchorRect.top - gap) - safeTop);
  return spaceBelow >= 140.0 || spaceBelow >= spaceAbove;
}

class _TeachingMenuPositionDelegate extends SingleChildLayoutDelegate {
  _TeachingMenuPositionDelegate({
    required this.anchorRect,
    required this.padding,
    required this.alignEnd,
    required this.matchAnchorWidth,
    required this.minWidth,
    required this.maxWidth,
  });

  static const _margin = AppSpace.md;
  static const _gap = 6.0;

  final Rect anchorRect;
  final EdgeInsets padding;
  final bool alignEnd;
  final bool matchAnchorWidth;
  final double minWidth;
  final double maxWidth;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final safeLeft = padding.left + _margin;
    final safeRight = math.max(safeLeft, size.width - padding.right - _margin);
    final safeTop = padding.top + _margin;
    final safeBottom = math.max(
      safeTop,
      size.height - padding.bottom - _margin,
    );
    final safeWidth = math.max(0.0, safeRight - safeLeft);
    final safeHeight = math.max(0.0, safeBottom - safeTop);

    final minW = math.min(minWidth, safeWidth);
    final maxW = math.max(minW, math.min(maxWidth, safeWidth));
    final targetMaxWidth = matchAnchorWidth
        ? anchorRect.width.clamp(minW, maxW)
        : maxW;
    final targetMinWidth = matchAnchorWidth ? targetMaxWidth : minW;

    final openBelow = _shouldOpenBelow(
      viewportHeight: size.height,
      padding: padding,
      anchorRect: anchorRect,
    );
    final spaceBelow = math.max(0.0, safeBottom - (anchorRect.bottom + _gap));
    final spaceAbove = math.max(0.0, (anchorRect.top - _gap) - safeTop);
    final availableSide = openBelow ? spaceBelow : spaceAbove;
    final preferredCap = math.min(size.height * 0.48, 340.0);
    final maxHeight = math
        .min(preferredCap, math.max(availableSide, math.min(120.0, safeHeight)))
        .clamp(0.0, safeHeight);

    return BoxConstraints(
      minWidth: targetMinWidth,
      maxWidth: targetMaxWidth,
      minHeight: 0,
      maxHeight: maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final safeLeft = padding.left + _margin;
    final safeRight = math.max(safeLeft, size.width - padding.right - _margin);
    final safeTop = padding.top + _margin;
    final safeBottom = math.max(
      safeTop,
      size.height - padding.bottom - _margin,
    );

    final openBelow = _shouldOpenBelow(
      viewportHeight: size.height,
      padding: padding,
      anchorRect: anchorRect,
    );

    final rawDx = alignEnd
        ? (anchorRect.right - childSize.width)
        : anchorRect.left;
    final dx = clampDouble(
      rawDx,
      safeLeft,
      math.max(safeLeft, safeRight - childSize.width),
    );
    final rawDy = openBelow
        ? (anchorRect.bottom + _gap)
        : (anchorRect.top - _gap - childSize.height);
    final dy = clampDouble(
      rawDy,
      safeTop,
      math.max(safeTop, safeBottom - childSize.height),
    );
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _TeachingMenuPositionDelegate oldDelegate) =>
      anchorRect != oldDelegate.anchorRect ||
      padding != oldDelegate.padding ||
      alignEnd != oldDelegate.alignEnd ||
      matchAnchorWidth != oldDelegate.matchAnchorWidth ||
      minWidth != oldDelegate.minWidth ||
      maxWidth != oldDelegate.maxWidth;
}

class _TeachingAnchoredMenuBody<T> extends StatefulWidget {
  const _TeachingAnchoredMenuBody({
    this.menuKey,
    required this.headerTitle,
    required this.options,
    required this.selected,
  });

  final Key? menuKey;
  final String headerTitle;
  final List<TeachingMenuOption<T>> options;
  final T? selected;

  @override
  State<_TeachingAnchoredMenuBody<T>> createState() =>
      _TeachingAnchoredMenuBodyState<T>();
}

class _TeachingAnchoredMenuBodyState<T>
    extends State<_TeachingAnchoredMenuBody<T>> {
  final GlobalKey _selectedItemKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();

  int get _selectedIndex =>
      widget.options.indexWhere((option) => option.value == widget.selected);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selectedContext = _selectedItemKey.currentContext;
      if (selectedContext != null) {
        Scrollable.ensureVisible(
          selectedContext,
          alignment: 0.5,
          duration: Duration.zero,
        );
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final selectedIndex = _selectedIndex;
    final autofocusIndex = selectedIndex >= 0 ? selectedIndex : 0;

    final surfaceColor = highContrast
        ? colors.surface
        : colors.surfaceContainerHigh.withValues(alpha: dark ? 0.96 : 0.98);

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.headerTitle,
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).maybePop(),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                FocusScope.of(context).nextFocus(),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                FocusScope.of(context).previousFocus(),
          },
          child: Material(
            key: widget.menuKey,
            color: surfaceColor,
            elevation: highContrast ? 2 : 10,
            shadowColor: Colors.black.withValues(alpha: dark ? 0.45 : 0.16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.section),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg,
                    vertical: AppSpace.sm,
                  ),
                  child: Text(
                    widget.headerTitle,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: highContrast
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: highContrast ? colors.outline : colors.outlineVariant,
                ),
                Flexible(
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: widget.options.length > 6,
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(AppSpace.xs),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < widget.options.length; i++)
                            _TeachingMenuItemTile<T>(
                              itemContainerKey: i == selectedIndex
                                  ? _selectedItemKey
                                  : null,
                              option: widget.options[i],
                              selected: i == selectedIndex,
                              autofocus: i == autofocusIndex,
                              highContrast: highContrast,
                              onTap: () => Navigator.of(
                                context,
                              ).pop(widget.options[i].value),
                            ),
                        ],
                      ),
                    ),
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

class _TeachingMenuItemTile<T> extends StatelessWidget {
  const _TeachingMenuItemTile({
    this.itemContainerKey,
    required this.option,
    required this.selected,
    required this.autofocus,
    required this.highContrast,
    required this.onTap,
  });

  final Key? itemContainerKey;
  final TeachingMenuOption<T> option;
  final bool selected;
  final bool autofocus;
  final bool highContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fillColor = selected
        ? (highContrast
              ? colors.surfaceContainerHighest
              : colors.primaryContainer.withValues(alpha: 0.72))
        : Colors.transparent;
    final foreground = selected
        ? (highContrast ? colors.onSurface : colors.primary)
        : colors.onSurface;

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Padding(
          key: itemContainerKey,
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Material(
            color: fillColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.small),
              side: selected && highContrast
                  ? BorderSide(width: 1.1, color: colors.outline)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: option.itemKey,
              autofocus: autofocus,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: AppLayout.minTap),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              option.label,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: foreground,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                fontFeatures: tabularTime,
                              ),
                            ),
                            if (option.subtitle != null &&
                                option.subtitle!.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                option.subtitle!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(width: AppSpace.sm),
                        AppIcon(
                          AppIcons.check,
                          size: AppControl.icon,
                          color: highContrast
                              ? colors.onSurface
                              : colors.primary,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bridges the embedded teaching tab's current route and busy state to the
/// shell's top-bar route menu action without triggering eager connections.
class TeachingQueryTabController extends ChangeNotifier {
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  bool _canSwitchTarget = true;
  Future<void> Function(BuildContext anchorContext)? _onOpenRouteMenu;
  bool _disposed = false;

  CampusLoginTarget get target => _target;
  bool get canSwitchTarget => _canSwitchTarget;

  void _sync({
    required CampusLoginTarget target,
    required bool canSwitchTarget,
    required Future<void> Function(BuildContext anchorContext) onOpenRouteMenu,
  }) {
    if (_disposed) return;
    _onOpenRouteMenu = onOpenRouteMenu;
    if (_target == target && _canSwitchTarget == canSwitchTarget) return;
    _target = target;
    _canSwitchTarget = canSwitchTarget;
    _notifySafe();
  }

  void _detach(Future<void> Function(BuildContext anchorContext) handler) {
    if (!identical(_onOpenRouteMenu, handler)) return;
    _onOpenRouteMenu = null;
    final changed = _target != CampusLoginTarget.teaching || !_canSwitchTarget;
    _target = CampusLoginTarget.teaching;
    _canSwitchTarget = true;
    if (changed) _notifySafe();
  }

  void _notifySafe() {
    if (_disposed) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  void openRouteMenu(BuildContext anchorContext) {
    final handler = _onOpenRouteMenu;
    if (_disposed || handler == null || !_canSwitchTarget) return;
    unawaited(handler(anchorContext));
  }

  @override
  void dispose() {
    _disposed = true;
    _onOpenRouteMenu = null;
    super.dispose();
  }
}

/// Top-bar route switcher action bound to an embedded [TeachingQueryTabController].
class TeachingQueryRouteMenuAction extends StatefulWidget {
  const TeachingQueryRouteMenuAction({
    super.key,
    required this.controller,
    required this.buttonKey,
    required this.highContrast,
    this.visible = true,
    this.enabled = true,
  });

  final TeachingQueryTabController controller;
  final Key buttonKey;
  final bool highContrast;
  final bool visible;
  final bool enabled;

  @override
  State<TeachingQueryRouteMenuAction> createState() =>
      _TeachingQueryRouteMenuActionState();
}

class _TeachingQueryRouteMenuActionState
    extends State<TeachingQueryRouteMenuAction> {
  final GlobalKey _anchorKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final effectiveEnabled =
            widget.enabled && widget.controller.canSwitchTarget;
        return _TeachingRouteMenuButton(
          anchorKey: _anchorKey,
          buttonKey: widget.buttonKey,
          label: teachingTargetLabel(widget.controller.target),
          enabled: effectiveEnabled,
          highContrast: widget.highContrast,
          onTap: () {
            if (!effectiveEnabled) return;
            final anchorContext = _anchorKey.currentContext;
            if (anchorContext != null) {
              widget.controller.openRouteMenu(anchorContext);
            }
          },
        );
      },
    );
  }
}

/// Shared state-flow, route/term controls, and status surfaces for read-only
/// undergraduate teaching queries backed by [TeachingQuerySession].
class TeachingQueryView<T, S extends TeachingQuerySession<T>>
    extends ConsumerStatefulWidget {
  const TeachingQueryView({
    super.key,
    required this.demo,
    this.onExitDemo,
    required this.autoConnect,
    required this.dockFeature,
    required this.icon,
    required this.keys,
    required this.copy,
    required this.sessionFactory,
    required this.hasCustomSessionFactory,
    this.loginOpener,
    this.officialPageBuilder,
    this.statusNoticeBuilder,
    this.resultsShowOfficialAction,
    this.resultsBuilder,
    this.sliverResultsBuilder,
    this.embedded = false,
    this.active = true,
    this.scrollController,
    this.contentInsets,
    this.tabController,
  }) : assert((resultsBuilder == null) != (sliverResultsBuilder == null));

  final bool demo;
  final VoidCallback? onExitDemo;
  final bool autoConnect;
  final PinnedDockFeature dockFeature;
  final AppIconData icon;
  final TeachingQueryKeys keys;
  final TeachingQueryCopy copy;
  final S Function() sessionFactory;
  final bool hasCustomSessionFactory;
  final TeachingQueryLoginOpener? loginOpener;
  final TeachingQueryOfficialPageBuilder<S>? officialPageBuilder;
  final TeachingQueryStatusNoticeBuilder<S>? statusNoticeBuilder;
  final bool Function(S session)? resultsShowOfficialAction;
  final TeachingQueryResultsBuilder<T, S>? resultsBuilder;
  final TeachingQuerySliverResultsBuilder<T, S>? sliverResultsBuilder;
  final bool embedded;
  final bool active;
  final ScrollController? scrollController;
  final EdgeInsets? contentInsets;
  final TeachingQueryTabController? tabController;

  @override
  ConsumerState<TeachingQueryView<T, S>> createState() =>
      _TeachingQueryViewState<T, S>();
}

class _TeachingQueryViewState<T, S extends TeachingQuerySession<T>>
    extends ConsumerState<TeachingQueryView<T, S>> {
  final GlobalKey _routeMenuAnchorKey = GlobalKey();
  final GlobalKey _termAnchorKey = GlobalKey();
  ScrollController? _ownedScrollController;

  ScrollController get _effectiveScrollController =>
      widget.scrollController ??
      (_ownedScrollController ??= ScrollController());

  S? _session;
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  String? _selectedTerm;
  String? _displayedResultTerm;
  String? _allowedResultTerm;
  int _allowedResultRevision = 0;
  bool _hasSubmittedQuery = false;
  bool _queryOutcomeActive = false;
  bool _dismissedQueryError = false;
  bool _acceptingConnect = false;
  bool _connecting = false;
  bool _querying = false;
  bool _openingLogin = false;
  bool _openingOfficial = false;
  int _connectToken = 0;
  int _queryToken = 0;
  int _actionToken = 0;

  bool get _canRunSession =>
      widget.hasCustomSessionFactory ||
      defaultTargetPlatform == TargetPlatform.android;

  bool get _effectiveAutoConnect =>
      widget.embedded ? false : widget.autoConnect;

  bool get _isInactiveEmbedded => widget.embedded && !widget.active;

  bool get _canSwitchTargetNow =>
      !_isInactiveEmbedded &&
      !_querying &&
      !_openingLogin &&
      !_openingOfficial &&
      !widget.demo &&
      _canRunSession;

  double get _noticeBottomInset => widget.embedded
      ? ((widget.contentInsets?.bottom ?? 0) -
                MediaQuery.paddingOf(context).bottom)
            .clamp(0.0, 200.0)
      : 0.0;

  bool get _isLoading =>
      _connecting ||
      _querying ||
      (_acceptingConnect &&
          _session != null &&
          _session!.target == _target &&
          _session!.status == TeachingQueryStatus.loading);

  bool get _isBusy => _isLoading || _openingLogin || _openingOfficial;

  TeachingQueryStatus get _effectiveStatus {
    final session = _session;
    if (session == null) return TeachingQueryStatus.idle;
    if (_isLoading) return TeachingQueryStatus.loading;
    if (!_acceptingConnect || session.target != _target) {
      return TeachingQueryStatus.idle;
    }
    final status = session.status;
    if (status == TeachingQueryStatus.results ||
        status == TeachingQueryStatus.empty) {
      final sessionTerm = session.selectedTerm;
      if (_displayedResultTerm == null ||
          _displayedResultTerm != _selectedTerm ||
          (sessionTerm != null && sessionTerm != _selectedTerm)) {
        return session.terms.isEmpty || _selectedTerm == null
            ? TeachingQueryStatus.idle
            : TeachingQueryStatus.ready;
      }
    }
    if ((status == TeachingQueryStatus.unavailable ||
            status == TeachingQueryStatus.unsupported) &&
        _queryOutcomeActive &&
        _dismissedQueryError &&
        session.terms.isNotEmpty &&
        _selectedTerm != null &&
        session.terms.contains(_selectedTerm)) {
      return TeachingQueryStatus.ready;
    }
    return status;
  }

  Future<void> _openRouteMenuForAnchor(BuildContext anchorContext) =>
      _openRouteMenu(anchorContext: anchorContext);

  void _syncTabController() {
    widget.tabController?._sync(
      target: _target,
      canSwitchTarget:
          !_querying &&
          !_openingLogin &&
          !_openingOfficial &&
          !widget.demo &&
          _canRunSession,
      onOpenRouteMenu: _openRouteMenuForAnchor,
    );
  }

  S _ensureSession() {
    final existing = _session;
    if (existing != null) return existing;
    final session = widget.sessionFactory();
    _session = session;
    session.addListener(_onSessionChanged);
    return session;
  }

  late final VoidCallback _stopSessionListener;

  @override
  void initState() {
    super.initState();
    _stopSessionListener = schoolSessionEpoch.listen(_onSchoolSessionChanged);
    if (!widget.embedded && !widget.demo && _canRunSession) {
      _initSession(scheduleConnect: _effectiveAutoConnect);
    } else {
      _syncTabController();
    }
  }

  @override
  void didUpdateWidget(covariant TeachingQueryView<T, S> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.tabController, widget.tabController)) {
      oldWidget.tabController?._detach(_openRouteMenuForAnchor);
    }
    if (widget.embedded) {
      if ((oldWidget.active && !widget.active) ||
          (!oldWidget.demo && widget.demo)) {
        _deactivateEmbedded();
        return;
      }
      _syncTabController();
      return;
    }
    if (oldWidget.demo && !widget.demo && _session == null && _canRunSession) {
      _initSession(scheduleConnect: _effectiveAutoConnect);
    } else if (!oldWidget.demo && widget.demo && _session != null) {
      _disposeSession();
    }
    _syncTabController();
  }

  void _deactivateEmbedded() {
    _disposeSession();
    _target = CampusLoginTarget.teaching;
    final externalScroll = widget.scrollController;
    if (externalScroll != null &&
        externalScroll.hasClients &&
        externalScroll.offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.embedded &&
            !widget.active &&
            externalScroll.hasClients &&
            externalScroll.offset > 0) {
          externalScroll.jumpTo(0);
        }
      });
    }
    _syncTabController();
  }

  void _initSession({required bool scheduleConnect}) {
    final session = widget.sessionFactory();
    _session = session;
    _target =
        session.target == CampusLoginTarget.vpn ||
            session.target == CampusLoginTarget.teaching
        ? session.target
        : CampusLoginTarget.teaching;
    _acceptingConnect = session.status != TeachingQueryStatus.idle;
    _hasSubmittedQuery =
        session.status == TeachingQueryStatus.results ||
        session.status == TeachingQueryStatus.empty;
    _queryOutcomeActive = false;
    _dismissedQueryError = false;
    if (_hasSubmittedQuery) {
      _allowedResultTerm = session.selectedTerm;
      _allowedResultRevision = schoolSessionEpoch.capture();
    } else {
      _allowedResultTerm = null;
    }
    session.addListener(_onSessionChanged);
    _syncFromSession();
    _syncTabController();
    if (scheduleConnect && session.status == TeachingQueryStatus.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            widget.demo ||
            _isInactiveEmbedded ||
            !identical(_session, session)) {
          return;
        }
        if (session.status == TeachingQueryStatus.idle && !_isBusy) {
          unawaited(_connect(_target));
        }
      });
    }
  }

  void _disposeSession() {
    _connectToken++;
    _queryToken++;
    _actionToken++;
    _hasSubmittedQuery = false;
    _queryOutcomeActive = false;
    _dismissedQueryError = false;
    _acceptingConnect = false;
    _connecting = false;
    _querying = false;
    _openingLogin = false;
    _openingOfficial = false;
    _selectedTerm = null;
    _displayedResultTerm = null;
    _allowedResultTerm = null;
    final session = _session;
    _session = null;
    if (session != null) {
      session.removeListener(_onSessionChanged);
      session.dispose();
    }
  }

  @override
  void dispose() {
    widget.tabController?._detach(_openRouteMenuForAnchor);
    _stopSessionListener();
    _disposeSession();
    _ownedScrollController?.dispose();
    super.dispose();
  }

  void _onSchoolSessionChanged() {
    _connectToken++;
    _queryToken++;
    _actionToken++;
    if (widget.embedded) {
      _disposeSession();
      _target = CampusLoginTarget.teaching;
    } else {
      _acceptingConnect = false;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
      _connecting = false;
      _querying = false;
      _selectedTerm = null;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
    }
    _syncTabController();
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (!mounted || _session == null || _isInactiveEmbedded) return;
    _syncFromSession();
    _syncTabController();
    setState(() {});
  }

  void _syncFromSession({String? queriedTerm}) {
    final session = _session;
    if (session == null || !_acceptingConnect || session.target != _target) {
      _displayedResultTerm = null;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
      return;
    }
    final status = session.status;
    final terms = session.terms;
    final sessionTerm = session.selectedTerm;

    switch (status) {
      case TeachingQueryStatus.ready:
        _displayedResultTerm = null;
        _queryOutcomeActive = false;
        _dismissedQueryError = false;
        if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : (terms.isNotEmpty ? terms.first : null);
        }
      case TeachingQueryStatus.results:
      case TeachingQueryStatus.empty:
        _dismissedQueryError = false;
        if (sessionTerm != null && terms.contains(sessionTerm)) {
          _selectedTerm ??= sessionTerm;
        }
        final canBindResult =
            (!_connecting &&
                !_querying &&
                !_openingLogin &&
                !_openingOfficial) &&
            _selectedTerm != null &&
            _selectedTerm == _allowedResultTerm &&
            schoolSessionEpoch.isCurrent(_allowedResultRevision) &&
            (queriedTerm == null || queriedTerm == _selectedTerm) &&
            (sessionTerm == null || sessionTerm == _selectedTerm);
        _displayedResultTerm = canBindResult ? _selectedTerm : null;
      case TeachingQueryStatus.idle:
      case TeachingQueryStatus.login:
        _displayedResultTerm = null;
        _queryOutcomeActive = false;
        _dismissedQueryError = false;
        if (terms.isEmpty) {
          _selectedTerm = null;
        } else if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : terms.first;
        }
      case TeachingQueryStatus.loading:
        _displayedResultTerm = null;
        if (terms.isEmpty) {
          _selectedTerm = null;
        } else if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : terms.first;
        }
      case TeachingQueryStatus.unavailable:
      case TeachingQueryStatus.unsupported:
        _displayedResultTerm = null;
        if (terms.isEmpty) {
          _selectedTerm = null;
          _queryOutcomeActive = false;
          _dismissedQueryError = false;
        } else if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _dismissedQueryError = false;
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : terms.first;
        }
    }
  }

  Future<void> _connect(CampusLoginTarget target) async {
    if (!mounted || widget.demo || !_canRunSession || _isInactiveEmbedded) {
      return;
    }
    final session = _session ?? _ensureSession();
    final token = ++_connectToken;
    _queryToken++;
    setState(() {
      _target = target;
      _acceptingConnect = true;
      _selectedTerm = null;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
      _connecting = true;
      _querying = false;
    });
    _syncTabController();
    try {
      await session.connect(target);
    } finally {
      if (mounted &&
          !_isInactiveEmbedded &&
          token == _connectToken &&
          identical(_session, session)) {
        _connecting = false;
        _syncFromSession();
        _syncTabController();
        setState(() {});
      }
    }
  }

  void _selectTarget(CampusLoginTarget target) {
    if (target == _target ||
        _isInactiveEmbedded ||
        _querying ||
        _openingLogin ||
        _openingOfficial ||
        widget.demo ||
        !_canRunSession ||
        (!widget.embedded && _session == null)) {
      return;
    }
    unawaited(_connect(target));
  }

  Future<void> _openRouteMenu({BuildContext? anchorContext}) async {
    final effectiveAnchor = anchorContext ?? _routeMenuAnchorKey.currentContext;
    if (!_canSwitchTargetNow ||
        effectiveAnchor == null ||
        (!widget.embedded && _session == null)) {
      return;
    }
    final action = _actionToken;
    final picked = await showTeachingAnchoredMenu<CampusLoginTarget>(
      context: context,
      anchorContext: effectiveAnchor,
      menuKey: widget.keys.routeMenuPopup,
      headerTitle: '访问线路',
      barrierLabel: '关闭访问线路菜单',
      alignEnd: true,
      matchAnchorWidth: false,
      minWidth: 196,
      maxWidth: 260,
      selected: _target,
      options: [
        TeachingMenuOption<CampusLoginTarget>(
          value: CampusLoginTarget.teaching,
          label: teachingTargetLabel(CampusLoginTarget.teaching),
          itemKey: widget.keys.targetTeaching,
        ),
        TeachingMenuOption<CampusLoginTarget>(
          value: CampusLoginTarget.vpn,
          label: teachingTargetLabel(CampusLoginTarget.vpn),
          itemKey: widget.keys.targetVpn,
        ),
      ],
    );
    if (!mounted ||
        picked == null ||
        _isInactiveEmbedded ||
        action != _actionToken) {
      return;
    }
    _selectTarget(picked);
  }

  void _selectTerm(String term) {
    if (_isInactiveEmbedded || term == _selectedTerm) return;
    final session = _session;
    final canDismissQueryError =
        _queryOutcomeActive &&
        session != null &&
        session.terms.isNotEmpty &&
        session.terms.contains(term) &&
        (session.status == TeachingQueryStatus.unavailable ||
            session.status == TeachingQueryStatus.unsupported);
    setState(() {
      _selectedTerm = term;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
      if (canDismissQueryError) _dismissedQueryError = true;
    });
  }

  Future<void> _pickTerm() async {
    final session = _session;
    final anchorContext = _termAnchorKey.currentContext;
    if (_isInactiveEmbedded ||
        _isBusy ||
        session == null ||
        session.status == TeachingQueryStatus.login ||
        session.terms.isEmpty ||
        anchorContext == null) {
      return;
    }
    final action = _actionToken;
    final picked = await showTeachingTermPopover(
      context: context,
      anchorContext: anchorContext,
      menuKey: widget.keys.termMenu,
      terms: session.terms,
      selected: _selectedTerm,
      title: widget.copy.termSheetTitle,
      formatTerm: widget.copy.formatTerm,
    );
    if (!mounted ||
        picked == null ||
        _isInactiveEmbedded ||
        action != _actionToken ||
        !identical(_session, session)) {
      return;
    }
    _selectTerm(picked);
  }

  Future<void> _querySelectedTerm() async {
    final session = _session;
    final term = _selectedTerm;
    if (_isInactiveEmbedded ||
        _isBusy ||
        session == null ||
        term == null ||
        session.status == TeachingQueryStatus.login ||
        !session.terms.contains(term)) {
      return;
    }
    final token = ++_queryToken;
    final wasCompact = _hasSubmittedQuery;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final scroll = _effectiveScrollController;
    setState(() {
      _hasSubmittedQuery = true;
      _queryOutcomeActive = true;
      _dismissedQueryError = false;
      _querying = true;
      _displayedResultTerm = null;
      _allowedResultTerm = term;
      _allowedResultRevision = schoolSessionEpoch.capture();
    });
    _syncTabController();
    if (!wasCompact && scroll.hasClients && scroll.offset > 0) {
      if (reducedMotion) {
        scroll.jumpTo(0);
      } else {
        unawaited(
          scroll.animateTo(
            0,
            duration: AppMotion.segment,
            curve: AppMotion.segmentCurve,
          ),
        );
      }
    }
    try {
      await session.query(term);
    } finally {
      if (mounted &&
          !_isInactiveEmbedded &&
          token == _queryToken &&
          identical(_session, session)) {
        _querying = false;
        _syncFromSession(queriedTerm: term);
        _syncTabController();
        setState(() {});
      }
    }
  }

  void _cancel() {
    final session = _session;
    if (session == null) return;
    _connectToken++;
    _queryToken++;
    setState(() {
      _acceptingConnect = false;
      _connecting = false;
      _querying = false;
      _selectedTerm = null;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
    });
    session.cancel();
    _syncTabController();
  }

  Future<void> _openLogin() async {
    final session = _session;
    if (!mounted ||
        widget.demo ||
        _isInactiveEmbedded ||
        session == null ||
        _openingLogin ||
        _openingOfficial) {
      return;
    }
    if (_isLoading) _cancel();
    final target = _target;
    final revision = schoolSessionEpoch.capture();
    final action = ++_actionToken;
    setState(() {
      _openingLogin = true;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
    });
    _syncTabController();
    var available = false;
    try {
      available =
          await (widget.loginOpener?.call(
                context,
                target: target,
                reason: widget.copy.loginReason,
              ) ??
              openCampusLogin(
                context,
                target: target,
                reason: widget.copy.loginReason,
                recoverSavedCredentials: false,
              ));
    } finally {
      if (mounted) {
        setState(() => _openingLogin = false);
        _syncTabController();
      }
    }
    if (!mounted ||
        _isInactiveEmbedded ||
        action != _actionToken ||
        !identical(_session, session) ||
        !schoolSessionEpoch.isCurrent(revision)) {
      return;
    }
    final bottomInset = _noticeBottomInset;
    if (!available) {
      showAppNotice(
        context,
        widget.copy.loginCancelledNotice,
        bottomInset: bottomInset,
      );
      return;
    }
    showAppNotice(
      context,
      widget.copy.loginSuccessNotice,
      success: true,
      bottomInset: bottomInset,
    );
    await _connect(target);
  }

  Future<void> _openOfficialPage() async {
    if (!mounted ||
        widget.demo ||
        _isInactiveEmbedded ||
        !_canRunSession ||
        _openingOfficial ||
        _openingLogin) {
      return;
    }
    final wasAcceptingConnect = _acceptingConnect;
    final session = _session ?? _ensureSession();
    final target = _target;
    final revision = schoolSessionEpoch.capture();
    final action = ++_actionToken;
    _connectToken++;
    _queryToken++;
    // Keep session entry/WebVPN prefix intact while viewing the official page.
    setState(() {
      _openingOfficial = true;
      _connecting = false;
      _querying = false;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
    });
    _syncTabController();
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (routeContext) =>
              widget.officialPageBuilder?.call(routeContext, session, target) ??
              TeachingQueryOfficialPage(
                session: session,
                target: target,
                icon: widget.icon,
                reloadButtonKey: widget.keys.officialReload,
                revealButtonKey: widget.keys.officialReveal,
              ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _openingOfficial = false);
        _syncTabController();
      }
    }
    if (!mounted ||
        _isInactiveEmbedded ||
        action != _actionToken ||
        !identical(_session, session) ||
        !schoolSessionEpoch.isCurrent(revision)) {
      return;
    }
    if (widget.embedded && !wasAcceptingConnect) {
      _disposeSession();
      setState(() {});
      _syncTabController();
      return;
    }
    setState(() {
      _selectedTerm = null;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
      _queryOutcomeActive = false;
      _dismissedQueryError = false;
    });
    await _connect(target);
  }

  static const double _maxContentWidth = 560;

  Widget _buildEmbeddedScrollBody({
    Widget? fillChild,
    List<Widget> children = const [],
    Widget? contentSliver,
    int? semanticChildCount,
  }) {
    final insets = widget.contentInsets ?? EdgeInsets.zero;
    return FocusTraversalGroup(
      child: CustomScrollView(
        key: ValueKey('embedded-${widget.keys.prefix}-page'),
        controller: _effectiveScrollController,
        semanticChildCount: semanticChildCount,
        slivers: [
          PinnedHeaderSliver(child: SizedBox(height: insets.top)),
          if (fillChild != null)
            SliverLayoutBuilder(
              builder: (context, sliverConstraints) {
                final minHeight = math.max(
                  0.0,
                  sliverConstraints.viewportMainAxisExtent -
                      insets.top -
                      AppSpace.md -
                      insets.bottom -
                      AppSpace.xxl,
                );
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.lg + insets.left,
                    AppSpace.md,
                    AppSpace.lg + insets.right,
                    insets.bottom + AppSpace.xxl,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minHeight),
                      child: fillChild,
                    ),
                  ),
                );
              },
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                AppSpace.lg + insets.left,
                AppSpace.md,
                AppSpace.lg + insets.right,
                insets.bottom + AppSpace.xxl,
              ),
              sliver: contentSliver ?? SliverList.list(children: children),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = widget.keys;
    final copy = widget.copy;

    if (widget.demo) {
      final notice = TeachingQueryNoticeCard(
        cardKey: keys.demoCard,
        icon: AppIcons.info,
        title: '合成示例模式',
        detail: copy.demoDetail,
        actions: [
          if (widget.onExitDemo != null)
            AppActionButton(
              key: keys.exitDemo,
              label: '退出示例',
              icon: AppIcons.check,
              onPressed: widget.onExitDemo,
            ),
        ],
      );
      if (widget.embedded) {
        return _buildEmbeddedScrollBody(children: [notice]);
      }
      return SettingsScaffold(
        title: copy.pageTitle,
        actions: [DockPinButton(widget.dockFeature)],
        children: [notice],
      );
    }

    if (!_canRunSession || (!widget.embedded && _session == null)) {
      final notice = TeachingQueryNoticeCard(
        cardKey: keys.platformCard,
        icon: AppIcons.info,
        title: copy.pageTitle,
        detail: copy.platformDetail,
      );
      if (widget.embedded) {
        return _buildEmbeddedScrollBody(children: [notice]);
      }
      return SettingsScaffold(
        title: copy.pageTitle,
        actions: [DockPinButton(widget.dockFeature)],
        children: [notice],
      );
    }

    final session = _session;
    final terms = session?.terms ?? const <String>[];
    final status = _effectiveStatus;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final canPickTerm =
        !_isBusy &&
        !_isInactiveEmbedded &&
        status != TeachingQueryStatus.login &&
        terms.isNotEmpty;
    final canQuery =
        !_isBusy &&
        !_isInactiveEmbedded &&
        status != TeachingQueryStatus.login &&
        _selectedTerm != null &&
        terms.contains(_selectedTerm);
    final canSwitchTarget = _canSwitchTargetNow;
    final compact = _hasSubmittedQuery;

    final controlsAndStatus = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildControlsCard(
          context,
          policy: policy,
          compact: compact,
          canPickTerm: canPickTerm,
          canQuery: canQuery,
        ),
        ..._buildStatusAndOfficialWidgets(
          context,
          session: session,
          status: status,
          policy: policy,
        ),
      ],
    );

    Widget? fillChild;
    Widget? contentSliver;
    final sliverResultsBuilder = widget.sliverResultsBuilder;
    final sliverResults =
        status == TeachingQueryStatus.results && sliverResultsBuilder != null
        ? sliverResultsBuilder(
            context,
            session: session!,
            selectedTerm: _displayedResultTerm ?? _selectedTerm ?? '',
            policy: policy,
          )
        : null;
    if (sliverResults != null) {
      final content = SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: controlsAndStatus),
          ...sliverResults.slivers,
        ],
      );
      contentSliver = SliverLayoutBuilder(
        builder: (context, constraints) => SliverPadding(
          padding: EdgeInsets.symmetric(
            horizontal: math.max(
              0.0,
              (constraints.crossAxisExtent - _maxContentWidth) / 2,
            ),
          ),
          sliver: content,
        ),
      );
    } else {
      final alignedContent = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        child: controlsAndStatus,
      );
      final alignment = compact ? Alignment.topCenter : Alignment.center;
      fillChild = policy.reducedMotion
          ? Align(alignment: alignment, child: alignedContent)
          : AnimatedAlign(
              alignment: alignment,
              duration: AppMotion.navigation,
              curve: AppMotion.navigationCurve,
              child: alignedContent,
            );
    }

    if (widget.embedded) {
      return _buildEmbeddedScrollBody(
        fillChild: fillChild,
        contentSliver: contentSliver,
        semanticChildCount: sliverResults?.semanticChildCount,
      );
    }

    return SettingsScaffold(
      title: copy.pageTitle,
      scrollController: _effectiveScrollController,
      actions: [
        _TeachingRouteMenuButton(
          anchorKey: _routeMenuAnchorKey,
          buttonKey: keys.routeMenu,
          label: teachingTargetLabel(_target),
          enabled: canSwitchTarget,
          highContrast: policy.highContrast,
          onTap: _openRouteMenu,
        ),
        DockPinButton(widget.dockFeature),
      ],
      fillChild: fillChild,
      contentSliver: contentSliver,
      semanticChildCount: sliverResults?.semanticChildCount,
    );
  }

  Widget _buildControlsCard(
    BuildContext context, {
    required AppVisualPolicy policy,
    required bool compact,
    required bool canPickTerm,
    required bool canQuery,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final keys = widget.keys;
    final copy = widget.copy;
    final selectedTerm = _selectedTerm;
    final termDisplay = selectedTerm == null
        ? copy.termUnreadyPlaceholder
        : copy.displayTerm(selectedTerm);
    final termSemantics = selectedTerm == null
        ? '${copy.termFieldLabel}，尚未获取'
        : '${copy.termFieldLabel}，$termDisplay，点击切换';

    final termSelector = TeachingTermSelector(
      anchorKey: _termAnchorKey,
      selectorKey: keys.termSelector,
      fieldLabel: copy.termFieldLabel,
      displayText: termDisplay,
      hasSelection: selectedTerm != null,
      semanticsLabel: termSemantics,
      enabled: canPickTerm,
      compact: compact,
      highContrast: policy.highContrast,
      onTap: _pickTerm,
    );

    final Widget cardBody;
    if (compact) {
      cardBody = LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1.0);
          final stacked = constraints.maxWidth < 320 || scale >= 1.35;
          final queryButton = AppActionButton(
            key: keys.queryButton,
            label: _querying
                ? (stacked ? copy.queryingLabel : '查询中')
                : copy.queryLabel,
            icon: AppIcons.search,
            prominent: true,
            expand: stacked,
            horizontalInset: stacked ? AppControl.inset : AppSpace.md,
            onPressed: canQuery ? _querySelectedTerm : null,
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                termSelector,
                const SizedBox(height: AppSpace.sm),
                queryButton,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: termSelector),
              const SizedBox(width: AppSpace.sm),
              queryButton,
            ],
          );
        },
      );
    } else {
      cardBody = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: AppIcon(widget.icon, size: 20, color: colors.primary),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(copy.cardTitle, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      copy.cardSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          termSelector,
          const SizedBox(height: AppSpace.md),
          AppActionButton(
            key: keys.queryButton,
            label: _querying ? copy.queryingLabel : copy.queryLabel,
            icon: AppIcons.search,
            prominent: true,
            expand: true,
            onPressed: canQuery ? _querySelectedTerm : null,
          ),
        ],
      );
    }

    final cardPadding = EdgeInsets.all(
      compact ? AppSpace.md : AppLayout.compactCardInset,
    );
    return QuietCard(
      key: keys.controls,
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: policy.reducedMotion
          ? Padding(padding: cardPadding, child: cardBody)
          : AnimatedPadding(
              padding: cardPadding,
              duration: AppMotion.segment,
              curve: AppMotion.segmentCurve,
              child: AnimatedSize(
                duration: AppMotion.segment,
                curve: AppMotion.segmentCurve,
                alignment: Alignment.topCenter,
                child: cardBody,
              ),
            ),
    );
  }

  List<Widget> _buildStatusAndOfficialWidgets(
    BuildContext context, {
    required S? session,
    required TeachingQueryStatus status,
    required AppVisualPolicy policy,
  }) {
    final keys = widget.keys;
    final copy = widget.copy;
    final targetLabel = teachingTargetLabel(_target);
    final terms = session?.terms ?? const <String>[];
    final canRetryQuery =
        terms.isNotEmpty &&
        _selectedTerm != null &&
        terms.contains(_selectedTerm);
    final officialCallback = (_openingOfficial || _openingLogin)
        ? null
        : _openOfficialPage;

    if (session != null &&
        status != TeachingQueryStatus.loading &&
        (status != TeachingQueryStatus.results ||
            widget.sliverResultsBuilder != null) &&
        widget.statusNoticeBuilder != null) {
      final custom = widget.statusNoticeBuilder!(
        context,
        session: session,
        status: status,
        target: _target,
        selectedTerm: _selectedTerm,
        displayedResultTerm: _displayedResultTerm,
        isBusy: _isBusy,
        canRetryQuery: canRetryQuery,
        onQuery: _querySelectedTerm,
        onReconnect: () => unawaited(_connect(_target)),
        onLogin: _openLogin,
        onOpenOfficial: officialCallback,
      );
      if (custom != null) {
        return [
          const SizedBox(height: AppSpace.md),
          custom.child,
          if (!custom.includesOfficialAction) ...[
            const SizedBox(height: AppSpace.sm),
            Center(child: _buildLowWeightOfficialButton(context, policy)),
          ],
        ];
      }
    }

    switch (status) {
      case TeachingQueryStatus.loading:
        final queryLabel = _selectedTerm == null
            ? ''
            : copy.displayTerm(_selectedTerm!);
        return [
          const SizedBox(height: AppSpace.md),
          QuietCard(
            key: keys.loadingCard,
            cornerRadius: AppRadius.card,
            insideMargin: EdgeInsets.zero,
            child: SchoolPageLoadingView(
              compact: true,
              animate: !policy.reducedMotion,
              icon: widget.icon,
              badge: targetLabel,
              title: _querying
                  ? copy.loadingQueryTitle(queryLabel)
                  : '正在连接$targetLabel',
              subtitle: _querying
                  ? copy.loadingQuerySubtitle
                  : copy.loadingConnectSubtitle,
              openSchoolButtonKey: keys.openOfficial,
              onOpenSchoolPage: officialCallback,
              secondaryAction: AppActionButton(
                key: keys.cancel,
                label: '取消',
                icon: AppIcons.close,
                outlined: true,
                onPressed: _cancel,
              ),
            ),
          ),
        ];

      case TeachingQueryStatus.idle:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.idleCard,
            icon: widget.icon,
            title: copy.idleTitle,
            detail: copy.idleDetail,
            actions: [
              AppActionButton(
                key: keys.connectButton,
                label: '连接教务系统',
                icon: AppIcons.sync,
                onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.ready:
        final termLabel = _selectedTerm == null
            ? null
            : copy.displayTerm(_selectedTerm!);
        return [
          const SizedBox(height: AppSpace.md),
          _TeachingReadyStrip(
            key: keys.readyCard,
            title: copy.readyTitle(termLabel),
            detail: copy.readyDetail(targetLabel, terms.length),
          ),
          const SizedBox(height: AppSpace.xs),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.login:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.loginCard,
            icon: AppIcons.info,
            title: '需要登录校园账号',
            detail: copy.loginDetail(targetLabel),
            actions: [
              AppActionButton(
                key: keys.loginButton,
                label: '登录校园账号',
                icon: AppIcons.globe,
                onPressed: (_openingLogin || _openingOfficial)
                    ? null
                    : _openLogin,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.empty:
        final term = _displayedResultTerm ?? _selectedTerm ?? '';
        final termLabel = copy.displayTerm(term);
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.emptyCard,
            icon: AppIcons.info,
            title: copy.emptyTitle,
            detail: copy.emptyDetail(termLabel),
            actions: [
              if (_selectedTerm != null && terms.contains(_selectedTerm))
                AppActionButton(
                  key: keys.requeryButton,
                  label: '重新查询',
                  icon: AppIcons.refresh,
                  outlined: true,
                  onPressed: _isBusy ? null : _querySelectedTerm,
                ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.unavailable:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.unavailableCard,
            icon: AppIcons.info,
            errorTone: true,
            title: '暂时无法连接学校服务',
            detail: copy.unavailableDetail(targetLabel),
            actions: [
              if (canRetryQuery)
                AppActionButton(
                  key: keys.retryQuery,
                  label: '重试查询',
                  icon: AppIcons.refresh,
                  onPressed: _isBusy ? null : _querySelectedTerm,
                ),
              AppActionButton(
                key: keys.reconnect,
                label: '重新连接',
                icon: AppIcons.sync,
                outlined: canRetryQuery,
                onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
              ),
              AppActionButton(
                key: keys.openOfficial,
                label: '打开学校页面',
                icon: AppIcons.globe,
                outlined: true,
                onPressed: officialCallback,
              ),
            ],
          ),
        ];

      case TeachingQueryStatus.unsupported:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.unsupportedCard,
            icon: AppIcons.info,
            errorTone: true,
            title: copy.unsupportedTitle,
            detail: copy.unsupportedDetail,
            actions: [
              AppActionButton(
                key: keys.openOfficial,
                label: '打开学校页面',
                icon: AppIcons.globe,
                outlined: false,
                onPressed: officialCallback,
              ),
              AppActionButton(
                key: keys.reconnect,
                label: '重新连接',
                icon: AppIcons.sync,
                outlined: true,
                onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
              ),
            ],
          ),
        ];

      case TeachingQueryStatus.results:
        final activeSession = session!;
        final includesOfficial =
            widget.resultsShowOfficialAction?.call(activeSession) ?? false;
        final resultsBuilder = widget.resultsBuilder;
        return [
          if (!includesOfficial) ...[
            const SizedBox(height: AppSpace.xs),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _buildLowWeightOfficialButton(context, policy),
            ),
            const SizedBox(height: AppSpace.xs),
          ] else
            const SizedBox(height: AppSpace.md),
          if (resultsBuilder != null)
            resultsBuilder(
              context,
              session: activeSession,
              selectedTerm: _displayedResultTerm ?? _selectedTerm ?? '',
              policy: policy,
              onOpenOfficial: officialCallback,
              onOpenLogin: (_openingLogin || _openingOfficial)
                  ? null
                  : _openLogin,
            ),
        ];
    }
  }

  Widget _buildLowWeightOfficialButton(
    BuildContext context,
    AppVisualPolicy policy,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final disabled = _openingOfficial || _openingLogin;
    final fg = disabled
        ? colors.onSurface.withValues(alpha: .38)
        : (policy.highContrast ? colors.onSurface : colors.onSurfaceVariant);

    return TextButton.icon(
      key: widget.keys.openOfficial,
      onPressed: disabled ? null : _openOfficialPage,
      style: TextButton.styleFrom(
        minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        foregroundColor: fg,
      ),
      icon: AppIcon(AppIcons.globe, size: 16, color: fg),
      label: const Text('打开学校页面'),
    );
  }
}

class _TeachingRouteMenuButton extends StatelessWidget {
  const _TeachingRouteMenuButton({
    required this.anchorKey,
    required this.buttonKey,
    required this.label,
    required this.enabled,
    required this.highContrast,
    required this.onTap,
  });

  final Key anchorKey;
  final Key buttonKey;
  final String label;
  final bool enabled;
  final bool highContrast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final iconOnly = width < 340 || scale >= 1.6;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerHighest.withValues(
            alpha: AppHeader.routeMenuFillAlpha,
          );
    final border = highContrast
        ? colors.outline
        : colors.outlineVariant.withValues(alpha: .32);
    final fg = enabled
        ? colors.onSurface
        : colors.onSurfaceVariant.withValues(alpha: .48);
    final radius = BorderRadius.circular(AppRadius.button);

    final button = Tooltip(
      message: '访问线路：$label',
      child: Semantics(
        button: true,
        enabled: enabled,
        label: '访问线路，$label，点击切换',
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: buttonKey,
            borderRadius: radius,
            onTap: enabled ? onTap : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: AppLayout.minTap,
                minHeight: AppLayout.minTap,
                maxWidth: iconOnly
                    ? AppLayout.minTap
                    : AppHeader.routeMenuMaxWidth,
              ),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                child: Ink(
                  key: anchorKey,
                  height: AppHeader.routeMenuHeight,
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: BorderSide(
                        width: highContrast ? 1.1 : .7,
                        color: border,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: iconOnly ? AppSpace.compact : AppSpace.sm,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon(
                          AppIcons.globe,
                          size: 16,
                          color: enabled ? colors.primary : fg,
                        ),
                        if (!iconOnly) ...[
                          const SizedBox(width: AppSpace.xs),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: AppSpace.xs),
                        AppIcon(AppIcons.chevronDown, size: 12, color: fg),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
      child: button,
    );
  }
}

class _TeachingReadyStrip extends StatelessWidget {
  const _TeachingReadyStrip({
    super.key,
    required this.title,
    required this.detail,
  });

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: AppIcon(AppIcons.calendar, size: 16, color: colors.primary),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabularTime,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TeachingTermSelector extends StatelessWidget {
  const TeachingTermSelector({
    super.key,
    this.anchorKey,
    this.selectorKey,
    required this.fieldLabel,
    required this.displayText,
    required this.hasSelection,
    required this.semanticsLabel,
    required this.enabled,
    required this.highContrast,
    required this.onTap,
    this.compact = false,
  });

  final Key? anchorKey;
  final Key? selectorKey;
  final String fieldLabel;
  final String displayText;
  final bool hasSelection;
  final String semanticsLabel;
  final bool enabled;
  final bool highContrast;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerHighest.withValues(alpha: .55);
    final border = highContrast ? colors.outline : colors.outlineVariant;

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      child: Material(
        key: anchorKey,
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          side: BorderSide(width: highContrast ? 1.1 : .7, color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: selectorKey,
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.minTap),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: compact ? AppSpace.sm : AppSpace.control,
              ),
              child: Row(
                children: [
                  AppIcon(
                    AppIcons.calendar,
                    size: compact ? 16 : AppControl.icon,
                    color: enabled ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: compact
                        ? Text(
                            displayText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: hasSelection
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                              fontWeight: hasSelection
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              fontFeatures: tabularTime,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                fieldLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                displayText,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: hasSelection
                                      ? colors.onSurface
                                      : colors.onSurfaceVariant,
                                  fontWeight: hasSelection
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  fontFeatures: tabularTime,
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppIcon(
                    AppIcons.chevronDown,
                    size: compact ? 16 : 18,
                    color: enabled
                        ? colors.onSurfaceVariant
                        : colors.onSurfaceVariant.withValues(alpha: .45),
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

class TeachingQueryNoticeCard extends StatelessWidget {
  const TeachingQueryNoticeCard({
    super.key,
    required this.cardKey,
    required this.icon,
    required this.title,
    required this.detail,
    this.errorTone = false,
    this.actions = const [],
  });

  final Key cardKey;
  final AppIconData icon;
  final String title;
  final String detail;
  final bool errorTone;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final badgeBg = errorTone
        ? colors.errorContainer.withValues(alpha: .72)
        : colors.primaryContainer.withValues(alpha: .78);
    final badgeFg = errorTone ? colors.error : colors.primary;

    return QuietCard(
      key: cardKey,
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: AppIcon(icon, size: 20, color: badgeFg),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        detail,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

typedef TeachingExamOfficialPage = TeachingQueryOfficialPage;

/// Visible official-page fallback route bounded strictly to [session.allowsNavigation].
class TeachingQueryOfficialPage extends StatefulWidget {
  const TeachingQueryOfficialPage({
    super.key,
    required this.session,
    required this.target,
    this.icon = AppIcons.calendarWeek,
    this.reloadButtonKey = const ValueKey('teaching-exam-official-reload'),
    this.revealButtonKey = const ValueKey('teaching-exam-official-reveal'),
  });

  final TeachingQuerySession<Object?> session;
  final CampusLoginTarget target;
  final AppIconData icon;
  final Key reloadButtonKey;
  final Key revealButtonKey;

  @override
  State<TeachingQueryOfficialPage> createState() =>
      _TeachingQueryOfficialPageState();
}

class _TeachingQueryOfficialPageState extends State<TeachingQueryOfficialPage> {
  InAppWebViewController? _web;
  bool _loading = true;
  bool _revealWhileLoading = false;
  bool _canGoBack = false;
  bool _goingBack = false;
  int _historyRevision = 0;
  int _httpsUpgrades = 0;
  final Set<String> _upgradedHttpUrls = <String>{};
  String? _error;
  String? _blockedNotice;

  void _showError(InAppWebViewController? web, String message) {
    if (!mounted) return;
    if (web != null && _web != null && !sameWebViewController(web, _web)) {
      return;
    }
    setState(() {
      _historyRevision++;
      _web = null;
      _canGoBack = false;
      _loading = false;
      _error = message;
    });
  }

  bool _checkDocument(InAppWebViewController web, WebUri? url) {
    if (!mounted || !sameWebViewController(web, _web)) return false;
    final address = url?.toString();
    if (address == null || _upgradedHttpUrls.contains(address)) return true;
    if (widget.session.allowsNavigation(address)) return true;
    _showError(web, '已停止加载非学校官方 HTTPS 来源。');
    return false;
  }

  Future<void> _updateHistory(InAppWebViewController web) async {
    final revision = ++_historyRevision;
    try {
      final history = await web.getCopyBackForwardList();
      if (!mounted ||
          !sameWebViewController(web, _web) ||
          revision != _historyRevision) {
        return;
      }
      final entries = history?.list;
      final index = history?.currentIndex ?? -1;
      final canGoBack =
          entries != null &&
          index > 0 &&
          index < entries.length &&
          widget.session.allowsNavigation(entries[index].url?.toString()) &&
          widget.session.allowsNavigation(entries[index - 1].url?.toString()) &&
          !campusLoginDocument(entries[index - 1].url?.toString());
      if (canGoBack != _canGoBack) setState(() => _canGoBack = canGoBack);
    } catch (_) {
      // Test platform controllers may not implement back/forward history queries.
    }
  }

  Future<void> _goBack() async {
    final web = _web;
    if (web == null || _goingBack) return;
    _goingBack = true;
    try {
      await web.goBack();
    } finally {
      _goingBack = false;
    }
  }

  void _reloadOfficial() {
    setState(() {
      _error = null;
      _blockedNotice = null;
      _loading = true;
      _revealWhileLoading = false;
      _httpsUpgrades = 0;
      _upgradedHttpUrls.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final initialUrl = widget.session.officialEntry;
    final trustedEntry = widget.session.allowsNavigation(initialUrl);
    final routeLabel = teachingTargetLabel(widget.target);

    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canGoBack) unawaited(_goBack());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('学校页面 · $routeLabel'),
          leading: IconButton(
            tooltip: '返回',
            icon: const AppIcon(AppIcons.arrowBack),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('返回查询'),
            ),
          ],
          bottom:
              _loading &&
                  trustedEntry &&
                  defaultTargetPlatform == TargetPlatform.android &&
                  _error == null
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: SafeArea(
          child: defaultTargetPlatform != TargetPlatform.android
              ? _buildUnsupportedPlatform(context)
              : !trustedEntry
              ? _buildRecovery(
                  context,
                  '当前学校入口来源不受信任，已停止加载。',
                  allowReload: false,
                )
              : _error != null
              ? _buildRecovery(context, _error!)
              : _buildWebContent(context, initialUrl, routeLabel),
        ),
      ),
    );
  }

  Widget _buildUnsupportedPlatform(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.comfortable),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('学校官方网页目前仅支持 Android。', textAlign: TextAlign.center),
          const SizedBox(height: AppSpace.md),
          AppActionButton(
            label: '返回查询',
            icon: AppIcons.arrowBack,
            outlined: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  Widget _buildRecovery(
    BuildContext context,
    String message, {
    bool allowReload = true,
  }) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.comfortable),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpace.comfortable),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              if (allowReload)
                AppActionButton(
                  key: widget.reloadButtonKey,
                  label: '重新加载学校页面',
                  icon: AppIcons.refresh,
                  onPressed: _reloadOfficial,
                ),
              AppActionButton(
                label: '返回查询',
                icon: AppIcons.arrowBack,
                outlined: allowReload,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildWebContent(
    BuildContext context,
    String initialUrl,
    String routeLabel,
  ) {
    final covered = _loading && !_revealWhileLoading;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      children: [
        if (_blockedNotice != null)
          Material(
            color: colors.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg,
                vertical: AppSpace.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _blockedNotice!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭提示',
                    icon: AppIcon(
                      AppIcons.close,
                      size: 18,
                      color: colors.onErrorContainer,
                    ),
                    onPressed: () => setState(() => _blockedNotice = null),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                excluding: covered,
                child: ExcludeFocus(
                  excluding: covered,
                  child: IgnorePointer(
                    ignoring: covered,
                    child: _buildWebView(initialUrl),
                  ),
                ),
              ),
              if (covered)
                Positioned.fill(
                  child: ColoredBox(
                    color: colors.surface,
                    child: SchoolPageLoadingView(
                      title: '正在连接$routeLabel',
                      subtitle: '加载完成后将显示学校官方页面，返回查询页后会自动重新准备可选学期。',
                      icon: widget.icon,
                      openSchoolButtonKey: widget.revealButtonKey,
                      openSchoolLabel: '立即显示网页',
                      onOpenSchoolPage: () =>
                          setState(() => _revealWhileLoading = true),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWebView(String initialUrl) => RestrictedWebViewGate(
    builder: (_) => InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(initialUrl)),
      initialSettings: restrictedWebViewSettings(
        preferredContentMode: UserPreferredContentMode.DESKTOP,
        supportMultipleWindows: true,
        cacheEnabled: false,
      ),
      onWebViewCreated: (web) => _web = web,
      shouldOverrideUrlLoading: (web, action) async {
        if (!mounted || !sameWebViewController(web, _web)) {
          return NavigationActionPolicy.CANCEL;
        }
        final address = action.request.url?.toString();
        final upgraded = widget.target.upgradeSameHostHttps(address);
        if (upgraded != null &&
            action.isForMainFrame &&
            widget.session.allowsNavigation(upgraded.toString())) {
          if (++_httpsUpgrades <= CampusLoginPolicy.maxHttpsUpgrades) {
            if (address != null) _upgradedHttpUrls.add(address);
            await web.loadUrl(
              urlRequest: URLRequest(url: WebUri.uri(upgraded)),
            );
          } else {
            _showError(web, '学校页面重定向次数过多，已停止加载。');
          }
          return NavigationActionPolicy.CANCEL;
        }
        if (widget.session.allowsNavigation(address)) {
          return NavigationActionPolicy.ALLOW;
        }
        if (action.isForMainFrame || action.hasGesture == true) {
          if (mounted) {
            setState(
              () => _blockedNotice = '已拦截非学校官方 HTTPS 页面，仅允许访问当前线路的学校入口。',
            );
            showAppNotice(context, '已拦截非学校官方 HTTPS 页面');
          }
        }
        return NavigationActionPolicy.CANCEL;
      },
      onCreateWindow: (_, _) async => false,
      onLoadStart: (web, url) {
        if (!_checkDocument(web, url)) return;
        setState(() {
          _historyRevision++;
          _loading = true;
          _canGoBack = false;
        });
      },
      onLoadStop: (web, url) {
        if (!_checkDocument(web, url)) return;
        setState(() => _loading = false);
        unawaited(_updateHistory(web));
      },
      onUpdateVisitedHistory: (web, url, _) {
        if (_checkDocument(web, url)) unawaited(_updateHistory(web));
      },
      onReceivedError: (web, request, _) {
        final address = request.url.toString();
        if (request.isForMainFrame == true &&
            !_upgradedHttpUrls.contains(address) &&
            widget.target.upgradeSameHostHttps(address) == null) {
          _showError(web, '学校页面加载失败，请检查网络连接或返回查询页切换线路。');
        }
      },
      onReceivedHttpError: (web, request, _) {
        if (request.isForMainFrame == true) {
          _showError(web, '学校页面暂时无法访问，请稍后重试或返回查询页切换线路。');
        }
      },
      onReceivedServerTrustAuthRequest: (web, challenge) async {
        _showError(web, '学校页面安全证书校验未通过，已取消加载。');
        return cancelWebViewServerTrust(web, challenge);
      },
      onPermissionRequest: denyWebViewPermission,
    ),
  );
}
