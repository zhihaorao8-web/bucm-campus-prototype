import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../common/app_icons.dart';

typedef LibraryTimeSlotSelection = ({
  TimeOfDay start,
  TimeOfDay end,
  bool selectSeat,
});

class LibrarySheetHeader extends StatelessWidget {
  const LibrarySheetHeader({
    super.key,
    required this.title,
    required this.closeTooltip,
    required this.onClose,
  });

  final String title, closeTooltip;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: colors.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
            IconButton(
              tooltip: closeTooltip,
              icon: const AppIcon(AppIcons.close),
              onPressed: onClose,
            ),
          ],
        ),
      ],
    );
  }
}

class LibraryResponsiveSheetActions extends StatelessWidget {
  const LibraryResponsiveSheetActions({
    super.key,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
    this.destructive = false,
  });

  final String secondaryLabel, primaryLabel;
  final VoidCallback onSecondary;
  final VoidCallback? onPrimary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scaled = MediaQuery.textScalerOf(context).scale(14);
    return LayoutBuilder(
      builder: (context, constraints) {
        final primaryButton = FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
            backgroundColor: destructive ? colors.error : null,
            foregroundColor: destructive ? colors.onError : null,
          ),
          onPressed: onPrimary,
          child: Text(primaryLabel),
        );
        final secondaryButton = OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
          ),
          onPressed: onSecondary,
          child: Text(secondaryLabel),
        );

        if (scaled > 22 || constraints.maxWidth < 300) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              primaryButton,
              const SizedBox(height: AppSpace.sm),
              secondaryButton,
            ],
          );
        }

        return Row(
          children: [
            secondaryButton,
            const SizedBox(width: AppSpace.sm),
            Expanded(child: primaryButton),
          ],
        );
      },
    );
  }
}
