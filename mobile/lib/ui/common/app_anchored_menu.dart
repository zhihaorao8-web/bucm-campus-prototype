import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import 'app_icons.dart';
import 'app_motion_primitives.dart';
import 'app_theme.dart';
import 'visual_policy.dart';

final _anchoredBarrierColor = Colors.black.withValues(alpha: .14);

/// Selectable item for [showAppAnchoredMenu].
class AppMenuOption<T> {
  const AppMenuOption({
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
Future<T?> showAppAnchoredMenu<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<AppMenuOption<T>> options,
  required T? selected,
  String? headerTitle,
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
    _AppAnchoredMenuRoute<T>(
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

class _AppAnchoredMenuRoute<T> extends PopupRoute<T> {
  _AppAnchoredMenuRoute({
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
  final List<AppMenuOption<T>> options;
  final T? selected;
  final String? headerTitle;
  final String barrierText;
  final Key? menuKey;
  final bool alignEnd;
  final bool matchAnchorWidth;
  final double minWidth;
  final double maxWidth;
  final bool reducedMotion;

  @override
  Color get barrierColor => _anchoredBarrierColor;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => barrierText;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.popoverEnter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : AppMotion.popoverExit;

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
    final scaleAlignment = _anchoredScaleAlignment(
      anchorRect: anchorRect,
      viewport: media.size,
      openBelow: openBelow,
      alignEnd: alignEnd,
    );

    Widget menu = CustomSingleChildLayout(
      delegate: _AppMenuPositionDelegate(
        anchorRect: anchorRect,
        padding: viewPadding,
        alignEnd: alignEnd,
        matchAnchorWidth: matchAnchorWidth,
        minWidth: minWidth,
        maxWidth: maxWidth,
      ),
      child: _AppAnchoredMenuBody<T>(
        menuKey: menuKey,
        headerTitle: headerTitle,
        options: options,
        selected: selected,
        // Fade the card surface/foreground from inside Material rather than
        // wrapping the elevated shadow in an outer FadeTransition layer.
        revealAnimation: reducedMotion ? null : animation,
      ),
    );

    if (!reducedMotion) {
      menu = _buildAnchoredPopoverTransition(
        animation: animation,
        scaleAlignment: scaleAlignment,
        openBelow: openBelow,
        fade: false,
        child: menu,
      );
    }

    return menu;
  }
}

Alignment _anchoredScaleAlignment({
  required Rect anchorRect,
  required Size viewport,
  required bool openBelow,
  required bool alignEnd,
}) {
  final horizontalFraction = viewport.width > 0
      ? ((anchorRect.center.dx / viewport.width) * 2 - 1).clamp(-0.9, 0.9)
      : (alignEnd ? 0.85 : -0.85);
  return Alignment(horizontalFraction, openBelow ? -1.0 : 1.0);
}

CurvedAnimation _anchoredFadeAnimation(Animation<double> parent) =>
    CurvedAnimation(
      parent: parent,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );

Widget _buildAnchoredPopoverTransition({
  required Animation<double> animation,
  required Alignment scaleAlignment,
  required bool openBelow,
  required Widget child,
  bool fade = true,
}) {
  final curved = CurvedAnimation(
    parent: animation,
    curve: AppMotion.fluidCurve,
    reverseCurve: Curves.easeInCubic,
  );
  final transformed = SlideTransition(
    position: Tween<Offset>(
      begin: Offset(0, openBelow ? -0.035 : 0.035),
      end: Offset.zero,
    ).animate(curved),
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
      alignment: scaleAlignment,
      child: child,
    ),
  );
  if (!fade) return transformed;
  return FadeTransition(
    opacity: _anchoredFadeAnimation(animation),
    child: transformed,
  );
}

bool _shouldOpenBelow({
  required double viewportHeight,
  required EdgeInsets padding,
  required Rect anchorRect,
}) {
  const margin = AppSpace.md;
  const gap = _AppMenuPositionDelegate._gap;
  final safeTop = padding.top + margin;
  final safeBottom = math.max(
    safeTop,
    viewportHeight - padding.bottom - margin,
  );
  final spaceBelow = math.max(0.0, safeBottom - (anchorRect.bottom + gap));
  final spaceAbove = math.max(0.0, (anchorRect.top - gap) - safeTop);
  return spaceBelow >= 140.0 || spaceBelow >= spaceAbove;
}

/// Shares safe bounds and vertical flipping with the selection menu.
Future<void> showAppAnchoredInfo(
  BuildContext context, {
  required WidgetBuilder builder,
  required String barrierLabel,
}) async {
  final navigator = Navigator.of(context);
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return;
  final anchor =
      box.localToGlobal(
        Offset.zero,
        ancestor: navigator.overlay?.context.findRenderObject(),
      ) &
      box.size;
  final reducedMotion =
      MediaQuery.disableAnimationsOf(context) ||
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierColor: _anchoredBarrierColor,
    barrierLabel: barrierLabel,
    transitionDuration: reducedMotion ? Duration.zero : AppMotion.popoverEnter,
    transitionBuilder: (context, animation, _, child) {
      if (reducedMotion) return child;
      final media = MediaQuery.of(context);
      final openBelow = _shouldOpenBelow(
        viewportHeight: media.size.height,
        padding: media.padding + media.viewInsets,
        anchorRect: anchor,
      );
      return _buildAnchoredPopoverTransition(
        animation: animation,
        scaleAlignment: _anchoredScaleAlignment(
          anchorRect: anchor,
          viewport: media.size,
          openBelow: openBelow,
          alignEnd: false,
        ),
        openBelow: openBelow,
        child: child,
      );
    },
    pageBuilder: (context, _, _) {
      final media = MediaQuery.of(context);
      return CustomSingleChildLayout(
        delegate: _AppMenuPositionDelegate(
          anchorRect: anchor,
          padding: media.padding + media.viewInsets,
          alignEnd: false,
          matchAnchorWidth: false,
          minWidth: 188,
          maxWidth: 340,
        ),
        child: builder(context),
      );
    },
  );
}

class _AppMenuPositionDelegate extends SingleChildLayoutDelegate {
  _AppMenuPositionDelegate({
    required this.anchorRect,
    required this.padding,
    required this.alignEnd,
    required this.matchAnchorWidth,
    required this.minWidth,
    required this.maxWidth,
  });

  static const _margin = AppSpace.md;
  static const _gap = AppSpace.sm;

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
        .min(preferredCap, availableSide)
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
  bool shouldRelayout(covariant _AppMenuPositionDelegate oldDelegate) =>
      anchorRect != oldDelegate.anchorRect ||
      padding != oldDelegate.padding ||
      alignEnd != oldDelegate.alignEnd ||
      matchAnchorWidth != oldDelegate.matchAnchorWidth ||
      minWidth != oldDelegate.minWidth ||
      maxWidth != oldDelegate.maxWidth;
}

class _AppAnchoredMenuBody<T> extends ConsumerStatefulWidget {
  const _AppAnchoredMenuBody({
    this.menuKey,
    required this.headerTitle,
    required this.options,
    required this.selected,
    this.revealAnimation,
  });

  final Key? menuKey;
  final String? headerTitle;
  final List<AppMenuOption<T>> options;
  final T? selected;
  final Animation<double>? revealAnimation;

  @override
  ConsumerState<_AppAnchoredMenuBody<T>> createState() =>
      _AppAnchoredMenuBodyState<T>();
}

class _AppAnchoredMenuBodyState<T>
    extends ConsumerState<_AppAnchoredMenuBody<T>> {
  final GlobalKey _selectedItemKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  CurvedAnimation? _fade;

  int get _selectedIndex =>
      widget.options.indexWhere((option) => option.value == widget.selected);

  @override
  void initState() {
    super.initState();
    final reveal = widget.revealAnimation;
    if (reveal != null) _fade = _anchoredFadeAnimation(reveal);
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
  void didUpdateWidget(covariant _AppAnchoredMenuBody<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revealAnimation != widget.revealAnimation) {
      final previous = _fade;
      final reveal = widget.revealAnimation;
      _fade = reveal == null ? null : _anchoredFadeAnimation(reveal);
      if (previous != null) {
        // Let the previous AnimatedBuilder detach before disposal.
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
    }
  }

  @override
  void dispose() {
    _fade?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final highContrast = policy.highContrast;
    final selectedIndex = _selectedIndex;
    final autofocusIndex = selectedIndex >= 0 ? selectedIndex : 0;

    final surfaceColor = policy.opaque
        ? colors.surface
        : colors.surfaceContainerHigh.withValues(alpha: dark ? 0.96 : 0.98);

    final baseElevation = highContrast ? 2.0 : 10.0;
    final shadowColor = Colors.black.withValues(alpha: dark ? 0.45 : 0.16);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.section),
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.headerTitle != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: AppSpace.sm,
            ),
            child: Text(
              widget.headerTitle!,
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
        ],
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
                    _AppMenuItemTile<T>(
                      itemContainerKey: i == selectedIndex
                          ? _selectedItemKey
                          : null,
                      option: widget.options[i],
                      selected: i == selectedIndex,
                      autofocus: i == autofocusIndex,
                      highContrast: highContrast,
                      onTap: () {
                        AppHaptics.selection();
                        Navigator.of(context).pop(widget.options[i].value);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    final fade = _fade;
    final Widget surface = fade == null
        ? Material(
            key: widget.menuKey,
            color: surfaceColor,
            elevation: baseElevation,
            shadowColor: shadowColor,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: content,
          )
        : AnimatedBuilder(
            animation: fade,
            builder: (context, child) {
              final t = fade.value.clamp(0.0, 1.0);
              final settled = t >= 0.99;
              return Material(
                key: widget.menuKey,
                // Avoid per-frame shadow blur recomputation during open/close
                // and skip the foreground Opacity layer once settled.
                color: settled
                    ? surfaceColor
                    : surfaceColor.withValues(alpha: surfaceColor.a * t),
                elevation: settled ? baseElevation : 0.0,
                shadowColor: settled ? shadowColor : Colors.transparent,
                shape: shape,
                clipBehavior: Clip.antiAlias,
                child: settled
                    ? child!
                    : (t <= 0.01
                          ? const SizedBox.shrink()
                          : Opacity(opacity: t, child: child!)),
              );
            },
            child: content,
          );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.headerTitle,
      child: RepaintBoundary(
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
            child: surface,
          ),
        ),
      ),
    );

  }
}

class _AppMenuItemTile<T> extends StatelessWidget {
  const _AppMenuItemTile({
    this.itemContainerKey,
    required this.option,
    required this.selected,
    required this.autofocus,
    required this.highContrast,
    required this.onTap,
  });

  final Key? itemContainerKey;
  final AppMenuOption<T> option;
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
                              const SizedBox(height: AppSpace.xs),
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

Future<T?> showAppRouteMenu<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<AppMenuOption<T>> options,
  required T? selected,
  Key? menuKey,
  String headerTitle = '访问线路',
  String barrierLabel = '关闭访问线路菜单',
}) => showAppAnchoredMenu<T>(
  context: context,
  anchorContext: anchorContext,
  options: options,
  selected: selected,
  menuKey: menuKey,
  headerTitle: headerTitle,
  barrierLabel: barrierLabel,
  alignEnd: true,
  matchAnchorWidth: false,
  minWidth: 196,
  maxWidth: 260,
);
