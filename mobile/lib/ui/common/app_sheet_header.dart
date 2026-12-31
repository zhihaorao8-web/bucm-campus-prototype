import 'package:flutter/material.dart';
import '../../design/app_tokens.dart';
import 'app_icons.dart';

class AppSheetHeader extends StatelessWidget {
  const AppSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.info,
    this.onClose,
    this.closeLabel = '关闭',
    this.showDragHandle = true,
  });
  final String title, closeLabel;
  final String? subtitle;
  final Widget? info;
  final VoidCallback? onClose;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showDragHandle)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outline,
                    borderRadius: BorderRadius.circular(AppSheetHandle.radius),
                  ),
                  child: const SizedBox(
                    width: AppSheetHandle.width,
                    height: AppSheetHandle.height,
                  ),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppLayout.minTap,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title, style: theme.textTheme.titleLarge),
                        ),
                        ?info,
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: closeLabel,
                constraints: const BoxConstraints.tightFor(
                  width: AppLayout.minTap,
                  height: AppLayout.minTap,
                ),
                onPressed: onClose ?? () => Navigator.maybePop(context),
                icon: const AppIcon(AppIcons.close),
              ),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Text(subtitle!, style: theme.textTheme.bodyMedium),
            ),
        ],
      ),
    );
  }
}
