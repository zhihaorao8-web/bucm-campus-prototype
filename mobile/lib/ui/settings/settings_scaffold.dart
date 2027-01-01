import 'dart:ui' as ui show ImageFilter, TileMode;
import '../common/app_adaptive_top_bar.dart';
import '../common/app_route_selector.dart';
import 'dart:math' as math;

import '../../design/app_tokens.dart';
import '../common/visual_policy.dart';
import '../common/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../common/quiet_backdrop.dart';
import '../common/course_surface.dart';

class SettingsScaffold extends ConsumerStatefulWidget {
  const SettingsScaffold({
    super.key,
    required this.title,
    this.children = const [],
    this.actions,
    this.fillChild,
    this.contentSliver,
    this.semanticChildCount,
    this.scrollController,
    this.contentPadding,
    this.compactHeader = false,
  }) : assert(fillChild == null || children.length == 0),
       assert(!compactHeader || actions == null),
       assert(
         contentSliver == null || (fillChild == null && children.length == 0),
       );
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? fillChild;
  final Widget? contentSliver;
  final int? semanticChildCount;
  final ScrollController? scrollController;
  final EdgeInsets? contentPadding;
  final bool compactHeader;
  @override
  ConsumerState<SettingsScaffold> createState() => _SettingsScaffoldState();
}

class _SettingsScaffoldState extends ConsumerState<SettingsScaffold> {
  final behavior = miuixScrollBehavior(snapOnRelease: false);
  ScrollController? _ownedScroll;
  double drag = 0;

  ScrollController get _scroll =>
      widget.scrollController ?? (_ownedScroll ??= ScrollController());

  @override
  void dispose() {
    _ownedScroll?.dispose();
    behavior.state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(currentAppearanceProvider);
    final scroll = _scroll;
    final padding =
        widget.contentPadding ??
        const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.lg,
          AppSpace.lg,
          AppSpace.xxl,
        );
    return Scaffold(
      body: Stack(
        children: [
          QuietBackdrop(
            tab: 3,
            child: MiuixScaffold(
              containerColor: Colors.transparent,
              topBar: HeaderTintBuilder(
                scroll: scroll,
                builder: (context, tint) => BackdropTransitionBuilder(
                  builder: (context, suspended) {
                    final translucent = AppVisualPolicy.of(
                      context,
                      settings,
                    ).translucent;
                    final surface = Theme.of(context).colorScheme.surface;
                    final back = IconButton(
                      tooltip: '返回',
                      icon: const AppIcon(AppIcons.arrowBack),
                      onPressed: () => Navigator.maybePop(context),
                    );
                    if (widget.compactHeader) {
                      return _CompactSettingsHeader(
                        title: widget.title,
                        back: back,
                        color: translucent
                            ? surface.withValues(alpha: tint)
                            : surface,
                        blurred:
                            translucent &&
                            !suspended &&
                            tint > AppHeader.initialTint,
                      );
                    }
                    return AppAdaptiveTopBar(
                      routeAction:
                          widget.actions?.any((w) => w is AppRouteSelector) ??
                          false,
                      title: widget.title,
                      color: translucent && suspended
                          ? surface.withValues(alpha: tint)
                          : surface,
                      scrollBehavior: behavior,
                      blurred: translucent && !suspended,
                      blurTintAlpha: tint,
                      navigationIcon: back,
                      actions: widget.actions,
                    );
                  },
                ),
              ),
              content: (insets) => FocusTraversalGroup(
                child: MiuixScrollBehaviorListener(
                  behavior: behavior,
                  child: CustomScrollView(
                    key: ValueKey('settings-route-${widget.title}'),
                    controller: scroll,
                    semanticChildCount: widget.semanticChildCount,
                    slivers: [
                      // The externally painted bar must count as viewport obstruction.
                      PinnedHeaderSliver(child: SizedBox(height: insets.top)),
                      if (widget.fillChild != null)
                        SliverLayoutBuilder(
                          builder: (context, sliverConstraints) {
                            final expandedTop =
                                insets.top - behavior.state.heightOffset;
                            final minHeight = math.max(
                              0.0,
                              sliverConstraints.viewportMainAxisExtent -
                                  expandedTop -
                                  padding.vertical -
                                  insets.bottom,
                            );
                            return SliverPadding(
                              padding: padding + insets.copyWith(top: 0),
                              sliver: SliverToBoxAdapter(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: minHeight,
                                  ),
                                  child: widget.fillChild,
                                ),
                              ),
                            );
                          },
                        )
                      else
                        SliverPadding(
                          padding: padding + insets.copyWith(top: 0),
                          sliver:
                              widget.contentSliver ??
                              SliverList.list(children: widget.children),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (settings.swipeBack && Navigator.canPop(context))
            Positioned(
              left: 0,
              top: MediaQuery.paddingOf(context).top + 64,
              bottom: 0,
              width: 18,
              child: GestureDetector(
                key: const ValueKey('edge-back-gesture'),
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => drag = 0,
                onHorizontalDragUpdate: (value) => drag += value.delta.dx,
                onHorizontalDragEnd: (value) {
                  if (drag > 64 || (value.primaryVelocity ?? 0) > 450) {
                    Navigator.maybePop(context);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactSettingsHeader extends StatelessWidget {
  const _CompactSettingsHeader({
    required this.title,
    required this.back,
    required this.color,
    required this.blurred,
  });

  final String title;
  final Widget back;
  final Color color;
  final bool blurred;

  static final _filter = ui.ImageFilter.blur(
    sigmaX: AppHeader.blur,
    sigmaY: AppHeader.blur,
    tileMode: ui.TileMode.clamp,
  );

  @override
  Widget build(BuildContext context) => ClipRect(
    child: BackdropFilter(
      filter: _filter,
      enabled: blurred,
      child: Material(
        color: color,
        child: SafeArea(
          bottom: false,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
            child: Row(
              children: [
                SizedBox(width: AppLayout.minTap, child: back),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium!.copyWith(fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(width: AppLayout.minTap),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget settingsGroup(List<Widget> children) => Padding(
  padding: const EdgeInsets.only(bottom: AppSpace.lg),
  child: QuietCard(
    cornerRadius: 24,
    insideMargin: EdgeInsets.zero,
    child: Column(children: children),
  ),
);
