import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import '../../design/app_tokens.dart';
import 'app_header_layout.dart';
import 'macintosh_hello_title.dart';

/// Retains the native bar whenever its unscaled, single-line metrics are safe.
class AppAdaptiveTopBar extends StatelessWidget {
  const AppAdaptiveTopBar({
    super.key,
    required this.title,
    required this.scrollBehavior,
    required this.color,
    required this.blurred,
    required this.blurTintAlpha,
    this.navigationIcon,
    this.actions,
    this.barKey,
    this.artistic = false,
    this.inlineArtisticTitle = false,
    this.inlineTitle = false,
    this.active = true,
    this.routeAction = false,
  });
  final String title;
  final MiuixScrollBehavior scrollBehavior;
  final Color color;
  final bool blurred, artistic, active, routeAction, inlineArtisticTitle;
  final bool inlineTitle;
  final double blurTintAlpha;
  final Widget? navigationIcon;
  final List<Widget>? actions;
  final Key? barKey;

  @override
  Widget build(BuildContext context) {
    final theme = MiuixTheme.of(context);
    final bold = MediaQuery.boldTextOf(context);
    final large = theme.textStyles.title1.copyWith(
      color: theme.colors.onSurface,
      fontWeight: bold
          ? FontWeight.bold
          : inlineTitle
          ? FontWeight.w600
          : FontWeight.normal,
    );
    final small = theme.textStyles.title3.copyWith(
      color: theme.colors.onSurface,
      fontWeight: bold ? FontWeight.bold : FontWeight.w500,
    );
    final padding = MediaQuery.paddingOf(context);
    // These bars occupy the full MiuixScaffold viewport. A LayoutBuilder
    // here schedules an extra frame for each native post-layout measurement.
    final width = MediaQuery.sizeOf(context).width - padding.horizontal;
    double trailing = 0, height = AppLayout.minTap;
    for (final action in actions ?? const <Widget>[]) {
      if (action is SizedBox) {
        trailing += action.width ?? 0;
        continue;
      }
      if (action case TextButton(child: Text(data: final String label))) {
        final size = AppHeaderLayout.measureText(
          context,
          label,
          Theme.of(context).textTheme.labelLarge!,
        );
        trailing += (size.width + AppSpace.xxl).clamp(64.0, double.infinity);
        if (size.height + AppSpace.xl > height) {
          height = size.height + AppSpace.xl;
        }
      } else {
        trailing += AppLayout.minTap;
      }
    }
    if (routeAction && width >= 340) {
      trailing += AppHeader.routeMenuMaxWidth - AppLayout.minTap;
    }
    if (routeAction && navigationIcon == null) trailing += AppSpace.sm;
    final layout = AppHeaderLayout.measure(
      context,
      width: width,
      title: title,
      expandedStyle: large,
      collapsedStyle: small,
      leadingWidth: navigationIcon == null ? 0 : AppLayout.minTap,
      actionsWidth: trailing,
      actionHeight: height,
      artistic: artistic,
      inlineTitle: inlineTitle,
    );
    if (layout.adaptive) {
      return _MeasuredBar(
        key: barKey,
        bar: this,
        layout: layout,
        large: large,
        small: small,
      );
    }
    // Only use the action row when both the lettering and the actions fit.
    final inline =
        inlineArtisticTitle &&
        artistic &&
        navigationIcon == null &&
        title.length * layout.glyphSize + trailing + AppSpace.xl * 2 <= width;
    final native = MiuixTopAppBar(
      key: barKey,
      title: title,
      largeTitleColor: artistic ? Colors.transparent : null,
      color: color,
      scrollBehavior: scrollBehavior,
      blurred: blurred,
      blurTintAlpha: blurTintAlpha,
      blurRadius: AppHeader.blur,
      navigationIcon: navigationIcon,
      actions: actions,
    );
    if (!artistic) return native;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        MiuixTheme(
          data: theme.copyWith(
            textStyles: theme.textStyles.copy(
              title1: theme.textStyles.title1.copyWith(
                // The transparent title band doubles as the native collapse
                // distance. Inline lettering needs only the bottom spacing.
                fontSize: inline ? AppSpace.sm : AppType.artisticHeader,
                height: inline ? 1 : 1.16,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          child: native,
        ),
        Positioned.fill(
          child: MacintoshHelloHeaderOverlay(
            text: title,
            inline: inline,
            titlePadding: inline
                ? layout.inset
                : MiuixTopAppBarDefaults.titlePadding,
            scrollBehavior: scrollBehavior,
            active: active,
          ),
        ),
      ],
    );
  }
}

class _MeasuredBar extends StatefulWidget {
  const _MeasuredBar({
    super.key,
    required this.bar,
    required this.layout,
    required this.large,
    required this.small,
  });
  final AppAdaptiveTopBar bar;
  final AppHeaderLayout layout;
  final TextStyle large, small;
  @override
  State<_MeasuredBar> createState() => _MeasuredBarState();
}

class _MeasuredBarState extends State<_MeasuredBar> {
  static final _filter = ui.ImageFilter.blur(
    sigmaX: AppHeader.blur * .45,
    sigmaY: AppHeader.blur * .45,
  );
  @override
  void initState() {
    super.initState();
    _syncLimit();
  }

  @override
  void didUpdateWidget(_MeasuredBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.layout.expansion != oldWidget.layout.expansion ||
        widget.bar.scrollBehavior != oldWidget.bar.scrollBehavior) {
      _syncLimit();
    }
  }

  void _syncLimit() {
    final state = widget.bar.scrollBehavior.state;
    final limit = -widget.layout.expansion;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          state != widget.bar.scrollBehavior.state ||
          limit != -widget.layout.expansion ||
          limit == state.heightOffsetLimit) {
        return;
      }
      final fraction = state.collapsedFraction;
      state.heightOffsetLimit = limit;
      state.heightOffset = limit * fraction;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bar = widget.bar;
    final layout = widget.layout;
    final state = bar.scrollBehavior.state;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final color = bar.blurred
        ? bar.color.withValues(alpha: bar.blurTintAlpha)
        : bar.color;
    return Material(
      type: MaterialType.transparency,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: AnimatedBuilder(
          animation: state,
          builder: (context, actions) {
            final fraction = state.collapsedFraction;
            final height = layout.expandedHeight - layout.expansion * fraction;
            const threshold = MiuixTopAppBarDefaults.smallTitleRevealFraction;
            final showSmall = fraction >= threshold;
            final opacity = reduce || showSmall
                ? 1.0
                : (1 - fraction * MiuixTopAppBarDefaults.largeTitleFadeRate)
                      .clamp(0.0, 1.0);
            final smallTop = layout.split
                ? layout.rowHeight + AppSpace.xs
                : (layout.collapsedHeight - layout.smallHeight) / 2;
            return SizedBox(
              height: height + top,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: _filter,
                        enabled: bar.blurred,
                        child: ColoredBox(color: color),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: SafeArea(
                      bottom: false,
                      child: Stack(
                        children: [
                          PositionedDirectional(
                            start: AppSpace.lg,
                            end: AppSpace.lg,
                            top: layout.inlineTitle
                                ? (height - layout.rowHeight) / 2
                                : 0,
                            height: layout.rowHeight,
                            child: actions!,
                          ),
                          PositionedDirectional(
                            start: showSmall ? layout.smallLeft : layout.inset,
                            width: showSmall
                                ? layout.smallWidth
                                : layout.expandedWidth,
                            top: showSmall
                                ? smallTop
                                : layout.inlineTitle
                                ? 0
                                : layout.rowHeight + AppSpace.xs,
                            height: !showSmall && layout.inlineTitle
                                ? height
                                : null,
                            child: Semantics(
                              header: true,
                              label: bar.title,
                              excludeSemantics: true,
                              child: AnimatedOpacity(
                                duration: reduce
                                    ? Duration.zero
                                    : AppMotion.contentExit,
                                opacity: opacity,
                                child: showSmall
                                    ? Text(
                                        bar.title,
                                        style: widget.small,
                                        textAlign: TextAlign.center,
                                      )
                                    : layout.artistic
                                    ? Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: MacintoshHelloTitle(
                                          key: ValueKey(
                                            'hello-title-${bar.title}',
                                          ),
                                          text: bar.title,
                                          color: widget.large.color!,
                                          glyphSize: layout.glyphSize,
                                          active: bar.active,
                                        ),
                                      )
                                    : layout.inlineTitle
                                    ? Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Text(
                                          bar.title,
                                          style: widget.large,
                                        ),
                                      )
                                    : Text(bar.title, style: widget.large),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          child: Row(
            children: [?bar.navigationIcon, const Spacer(), ...?bar.actions],
          ),
        ),
      ),
    );
  }
}
