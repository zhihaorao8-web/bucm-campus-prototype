import '../../design/app_tokens.dart';
import '../common/liquid_glass_surface.dart';
import '../common/visual_policy.dart';
import '../common/app_icons.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';

@immutable
class GlassNavigationItem {
  const GlassNavigationItem({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final AppIconData icon;
}

/// A bounded backdrop blur: content stays sharp, only the floating dock is frosted.
class GlassNavigation extends ConsumerWidget {
  const GlassNavigation({
    super.key,
    required this.selected,
    required this.onSelect,
    this.position,
    this.items,
  });
  final int selected;
  final double? position;
  final ValueChanged<int> onSelect;
  final List<GlassNavigationItem>? items;

  static final _dockBlurFilter = ui.ImageFilter.blur(
    sigmaX: AppSurface.dockBlur,
    sigmaY: AppSurface.dockBlur,
    tileMode: ui.TileMode.clamp,
  );
  static const _lensBorderRadius = BorderRadius.all(
    Radius.circular(AppLiquidGlass.dockLensRadius),
  );

  static const defaultItems = [
    GlassNavigationItem(id: 'today', label: '今日', icon: AppIcons.sun),
    GlassNavigationItem(
      id: 'schedule',
      label: '课表',
      icon: AppIcons.calendarWeek,
    ),
    GlassNavigationItem(id: 'more', label: '更多', icon: AppIcons.grid),
  ];
  static const libraryItem = GlassNavigationItem(
    id: 'library',
    label: '图书馆',
    icon: AppIcons.book,
  );
  static const examItem = GlassNavigationItem(
    id: 'exam',
    label: '考试',
    icon: AppIcons.calendar,
  );
  static const gradeItem = GlassNavigationItem(
    id: 'grade',
    label: '成绩',
    icon: AppIcons.book,
  );
  static const fitnessItem = GlassNavigationItem(
    id: 'fitness',
    label: '体测',
    icon: AppIcons.clock,
  );

  static GlassNavigationItem? pinnedItemFor(PinnedDockFeature pinned) =>
      switch (pinned) {
        PinnedDockFeature.none => null,
        PinnedDockFeature.library => libraryItem,
        PinnedDockFeature.exam => examItem,
        PinnedDockFeature.grade => gradeItem,
        PinnedDockFeature.fitness => fitnessItem,
      };

  static List<GlassNavigationItem> itemsFor(PinnedDockFeature pinned) {
    final extra = pinnedItemFor(pinned);
    return [defaultItems[0], defaultItems[1], ?extra, defaultItems[2]];
  }

  static const labels = ['今日', '课表', '更多'];
  static const icons = [AppIcons.sun, AppIcons.calendarWeek, AppIcons.grid];
  static List<String> labelsFor(PinnedDockFeature pinned) => [
    for (final item in itemsFor(pinned)) item.label,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(currentAppearanceProvider);
    final activeItems = items ?? itemsFor(settings.pinnedDockFeature);
    final count = activeItems.length;
    assert(count >= 2);
    final safeSelected = selected.clamp(0, count - 1);
    final floating = settings.floating;
    final policy = AppVisualPolicy.of(context, settings);
    final glass = floating && policy.liquidGlass;
    final radius = floating ? 40.0 : 0.0;
    final theme = Theme.of(context), colors = Theme.of(context).colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final opaque = !policy.dockBlur;
    final motion = !policy.reducedMotion;
    final current = (position ?? safeSelected.toDouble()).clamp(
      0.0,
      (count - 1).toDouble(),
    );
    final lens = glass
        ? DecoratedBox(
            key: const ValueKey('dock-lens'),
            decoration: BoxDecoration(
              borderRadius: _lensBorderRadius,
              boxShadow: AppLiquidGlass.lensShadows(
                dark,
                colors.primary,
                colors.onSurface,
              ),
            ),
            child: LiquidGlassSurface(
              radius: AppLiquidGlass.dockLensRadius,
              blur: AppLiquidGlass.dockLensBlur,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0, .48, 1],
                    colors: AppLiquidGlass.lensFill(dark, colors.primary),
                  ),
                  borderRadius: _lensBorderRadius,
                  border: Border.all(
                    color: AppLiquidGlass.lensBorder(dark),
                    width: AppLiquidGlass.lensBorderWidth,
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          )
        : DecoratedBox(
            key: const ValueKey('dock-lens-fallback'),
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(
                alpha: policy.highContrast
                    ? (dark ? .16 : .10)
                    : (dark ? .12 : .065),
              ),
              borderRadius: _lensBorderRadius,
              border: policy.highContrast
                  ? Border.all(color: colors.outline, width: 1)
                  : null,
            ),
          );
    final height =
        70.0 + (MediaQuery.textScalerOf(context).scale(13) - 13).clamp(0, 24);
    return SafeArea(
      top: false,
      minimum: EdgeInsets.only(bottom: floating ? AppSpace.comfortable : 0),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          floating ? AppSpace.xl : 0,
          floating ? AppSpace.md : 0,
          floating ? AppSpace.xl : 0,
          0,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: floating ? 400 : double.infinity,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: floating
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? .28 : .10,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : [],
              ),
              child: BackdropTransitionBuilder(
                builder: (context, suspended) => Stack(
                  fit: StackFit.passthrough,
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(radius),
                            // The moving lens overlaps and samples this painted
                            // dock, so the two filters need independent inputs.
                            child: BackdropFilter(
                              key: const ValueKey('dock-blur'),
                              enabled: !opaque && !suspended,
                              filter: _dockBlurFilter,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color:
                                      (dark
                                              ? AppSurface.dockDark
                                              : Colors.white)
                                          .withValues(
                                            alpha: AppSurface.dockAlpha(
                                              dark,
                                              glass: glass,
                                              opaque: opaque,
                                            ),
                                          ),
                                  gradient: glass
                                      ? LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Colors.white.withValues(
                                              alpha: dark ? .08 : .24,
                                            ),
                                            Colors.transparent,
                                            Colors.white.withValues(alpha: .04),
                                          ],
                                        )
                                      : null,
                                  borderRadius: BorderRadius.circular(radius),
                                  border: Border.all(
                                    color: Colors.white.withValues(
                                      alpha: glass ? (dark ? .16 : .85) : 0,
                                    ),
                                    width: .7,
                                  ),
                                ),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: height,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpace.compact),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: IgnorePointer(
                                child: ExcludeSemantics(
                                  child: AnimatedAlign(
                                    duration: motion && position == null
                                        ? AppMotion.navigation
                                        : Duration.zero,
                                    curve: AppMotion.navigationCurve,
                                    alignment: Alignment(
                                      -1.0 + 2.0 * current / (count - 1),
                                      0,
                                    ),
                                    child: FractionallySizedBox(
                                      widthFactor: 1 / count,
                                      heightFactor: 1,
                                      child: lens,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Retain the foreground as the lens moves beneath it.
                            RepaintBoundary(
                              child: Row(
                                children: [
                                  for (var index = 0; index < count; index++)
                                    Expanded(
                                      child: Semantics(
                                        key: ValueKey('tab-$index'),
                                        button: true,
                                        selected: safeSelected == index,
                                        label: activeItems[index].label,
                                        onTap: () => onSelect(index),
                                        child: ExcludeSemantics(
                                          child: MiuixPressable(
                                            key: ValueKey(
                                              'dock-tab-${activeItems[index].id}',
                                            ),
                                            onPressed: () => onSelect(index),
                                            borderRadius: _lensBorderRadius,
                                            feedbackType:
                                                MiuixPressFeedbackType.none,
                                            child: SizedBox.expand(
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  AppIcon(
                                                    activeItems[index].icon,
                                                    size: 25,
                                                    color: safeSelected == index
                                                        ? colors.primary
                                                        : colors
                                                              .onSurfaceVariant,
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 2,
                                                        ),
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        activeItems[index]
                                                            .label,
                                                        maxLines: 1,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall!
                                                            .copyWith(
                                                              fontSize: AppType
                                                                  .smallLabel,
                                                              height: 1.2,
                                                              fontWeight:
                                                                  safeSelected ==
                                                                      index
                                                                  ? FontWeight
                                                                        .w600
                                                                  : FontWeight
                                                                        .w400,
                                                              color:
                                                                  safeSelected ==
                                                                      index
                                                                  ? colors
                                                                        .primary
                                                                  : colors
                                                                        .onSurfaceVariant,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
