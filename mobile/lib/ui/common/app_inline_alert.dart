import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_semantic_colors.dart';
import '../../design/app_shape.dart';
import '../../design/app_tokens.dart';
import 'app_icons.dart';
import 'app_theme.dart';
import 'visual_policy.dart';

class AppInlineAlert extends ConsumerWidget {
  const AppInlineAlert({
    super.key,
    required this.tone,
    required this.message,
    this.title,
    this.compact = false,
    this.actionLabel,
    this.onAction,
    this.liveRegion = false,
  }) : assert((actionLabel == null) == (onAction == null));
  final AppTone tone;
  final String message;
  final String? title, actionLabel;
  final bool compact, liveRegion;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final colors = appToneOf(context, tone, policy);
    final theme = Theme.of(context);
    final level = switch (tone) {
      AppTone.info => '提示',
      AppTone.success => '成功',
      AppTone.warning => '注意',
      AppTone.danger => '错误',
    };
    final body = theme.textTheme.bodyMedium!.copyWith(color: colors.foreground);
    const radius = AppRadius.md;
    return LayoutBuilder(
      builder: (context, constraints) {
        var single =
            compact &&
            title == null &&
            onAction == null &&
            !policy.highContrast;
        if (single) {
          final painter =
              TextPainter(
                text: TextSpan(text: message, style: body),
                textDirection: Directionality.of(context),
                locale: Localizations.maybeLocaleOf(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout(
                maxWidth:
                    (constraints.maxWidth -
                            AppSpace.md * 2 -
                            AppControl.icon -
                            AppSpace.sm)
                        .clamp(0, double.infinity),
              );
          single = !painter.didExceedMaxLines;
          painter.dispose();
        }
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.container,
            shape: AppShape.rounded(
              radius,
              side: BorderSide(
                color: colors.border,
                width: policy.highContrast ? 2 : 1,
              ),
            ),
          ),
          child: Padding(
            padding: single
                ? const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  )
                : const EdgeInsets.all(AppSpace.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  liveRegion: liveRegion,
                  excludeSemantics: true,
                  label: [level, ?title, message].join('，'),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIcon(
                        tone == AppTone.success
                            ? AppIcons.check
                            : AppIcons.info,
                        size: AppControl.icon,
                        color: colors.foreground,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (title != null || policy.highContrast) ...[
                              Text(
                                [
                                  if (policy.highContrast) level,
                                  ?title,
                                ].join(' · '),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: colors.foreground,
                                ),
                              ),
                              const SizedBox(height: AppSpace.xs),
                            ],
                            Text(message, style: body),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (actionLabel != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  OutlinedButton(
                    onPressed: onAction,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.foreground,
                      side: BorderSide(color: colors.border),
                      minimumSize: const Size.square(AppLayout.minTap),
                      shape: AppShape.rounded(
                        AppRadius.concentric(radius, AppSpace.md),
                      ),
                    ),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
