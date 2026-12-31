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
  }) : assert(fillChild == null || children.length == 0),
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
                      navigationIcon: IconButton(
                        tooltip: '返回',
                        icon: const AppIcon(AppIcons.arrowBack),
                        onPressed: () => Navigator.maybePop(context),
                      ),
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
                                  AppSpace.lg -
                                  insets.bottom -
                                  AppSpace.xxl,
                            );
                            return SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                AppSpace.lg + insets.left,
                                AppSpace.lg,
                                AppSpace.lg + insets.right,
                                insets.bottom + AppSpace.xxl,
                              ),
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
                          padding: EdgeInsets.fromLTRB(
                            AppSpace.lg + insets.left,
                            AppSpace.lg,
                            AppSpace.lg + insets.right,
                            insets.bottom + AppSpace.xxl,
                          ),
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

Widget settingsGroup(List<Widget> children) => Padding(
  padding: const EdgeInsets.only(bottom: AppSpace.lg),
  child: QuietCard(
    cornerRadius: 24,
    insideMargin: EdgeInsets.zero,
    child: Column(children: children),
  ),
);
