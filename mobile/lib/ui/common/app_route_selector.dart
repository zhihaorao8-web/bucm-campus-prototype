import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import 'app_icons.dart';
import 'visual_policy.dart';

class AppRouteSelector extends ConsumerStatefulWidget {
  const AppRouteSelector({
    super.key,
    required this.label,
    required this.onOpen,
    this.buttonKey,
    this.iconOnly = false,
    this.preferLabel = false,
    this.maxWidth = AppHeader.routeMenuMaxWidth,
  }) : assert(maxWidth >= AppLayout.minTap);
  final String label;
  final ValueChanged<BuildContext>? onOpen;
  final Key? buttonKey;
  final bool iconOnly;

  /// Keep the label when the parent provides an independent, flexible row.
  final bool preferLabel;
  final double maxWidth;
  @override
  ConsumerState<AppRouteSelector> createState() => _AppRouteSelectorState();
}

class _AppRouteSelectorState extends ConsumerState<AppRouteSelector> {
  final _anchorKey = GlobalKey();
  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final onOpen = widget.onOpen;
    final buttonKey = widget.buttonKey;
    final maxWidth = widget.maxWidth;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final scaler = MediaQuery.textScalerOf(context);
    final labelStyle = theme.textTheme.labelMedium!.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );
    final painter = TextPainter(
      text: TextSpan(text: label, style: labelStyle),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final compact = painter.width + 52 > maxWidth;
    final iconOnly =
        widget.iconOnly ||
        painter.width + 44 > maxWidth ||
        (!widget.preferLabel &&
            (width < 340 ||
                painter.height > AppHeader.routeMenuHeight - AppSpace.xs));
    final height =
        widget.preferLabel &&
            !iconOnly &&
            painter.height + AppSpace.sm > AppHeader.routeMenuHeight
        ? painter.height + AppSpace.sm
        : AppHeader.routeMenuHeight;
    painter.dispose();
    final enabled = onOpen != null;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final highContrast = policy.highContrast;
    final anchorKey = _anchorKey;
    final fill = policy.opaque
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

    void open() {
      final anchor = anchorKey.currentContext;
      if (anchor != null) onOpen?.call(anchor);
    }

    return Tooltip(
      excludeFromSemantics: true,
      message: '访问线路：$label',
      child: Semantics(
        button: true,
        enabled: enabled,
        label: enabled ? '访问线路，$label，点击切换' : '访问线路，$label',
        excludeSemantics: true,
        onTap: enabled ? open : null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: buttonKey,
            borderRadius: radius,
            onTap: enabled ? open : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: AppLayout.minTap,
                minHeight: AppLayout.minTap,
                maxWidth: iconOnly ? AppLayout.minTap : maxWidth,
              ),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                child: Ink(
                  key: anchorKey,
                  height: height,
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
                      horizontal: iconOnly || compact
                          ? AppSpace.xs
                          : AppSpace.sm,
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
                              style: labelStyle.copyWith(color: fg),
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
  }
}
