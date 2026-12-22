import 'dart:math' as math;

import 'package:campus_schedule/design/app_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Minimal SafeArea debug shell for P6.3 live instruction-page inspection.
///
/// Renders a compact top bar with a fixed boundary reminder, an anonymous
/// status line driven by [status], and manual inspect-and-destroy / exit
/// actions while reserving all remaining space for [child]. Status updates
/// rebuild only the status text and never rebuild or recreate [child].
class AttemptLiveFrame extends StatelessWidget {
  const AttemptLiveFrame({
    super.key,
    required this.status,
    required this.child,
    required this.onInspect,
    required this.onExit,
  });

  static const String reminderText = '只到已有测验说明页，不点开始或继续';
  static const String inspectLabel = '核验并销毁';
  static const String exitLabel = '退出';

  static const double _dividerHeight = 1;
  static const double _minChildHeight = 120;
  static const double _minChildHeightRatio = 0.4;

  final ValueListenable<String> status;
  final Widget child;
  final VoidCallback? onInspect;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableHeight = constraints.maxHeight;
            final maxHeaderHeight = availableHeight.isFinite
                ? math.max(
                    0.0,
                    availableHeight -
                        math.min(
                          _minChildHeight,
                          availableHeight * _minChildHeightRatio,
                        ) -
                        _dividerHeight,
                  )
                : double.infinity;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: colorScheme.surfaceContainerLow,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeaderHeight),
                    child: SingleChildScrollView(
                      primary: false,
                      child: _AttemptLiveHeader(
                        maxWidth: constraints.maxWidth,
                        status: status,
                        onInspect: onInspect,
                        onExit: onExit,
                      ),
                    ),
                  ),
                ),
                Divider(
                  height: _dividerHeight,
                  thickness: _dividerHeight,
                  color: highContrast
                      ? colorScheme.onSurface
                      : colorScheme.outlineVariant,
                ),
                Expanded(child: child),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AttemptLiveHeader extends StatelessWidget {
  const _AttemptLiveHeader({
    required this.maxWidth,
    required this.status,
    required this.onInspect,
    required this.onExit,
  });

  static const double _compactRowMinWidth = 360;
  static const double _stackedScaledBodyThreshold = 16.8;
  static const double _compactButtonHeight = 40;
  static const double _statusTopGap = 2;

  final double maxWidth;
  final ValueListenable<String> status;
  final VoidCallback? onInspect;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final scaledBody = MediaQuery.textScalerOf(context).scale(AppType.label);

    final reminderStyle = textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: colorScheme.onSurface,
    );
    final statusStyle = textTheme.bodySmall?.copyWith(
      color: highContrast
          ? colorScheme.onSurface
          : colorScheme.onSurfaceVariant,
    );

    final inspectButton = FilledButton.tonal(
      onPressed: onInspect,
      style: FilledButton.styleFrom(
        minimumSize: const Size(AppLayout.minTap, _compactButtonHeight),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.control,
          vertical: AppSpace.compact,
        ),
        side: highContrast
            ? BorderSide(
                color: onInspect == null
                    ? colorScheme.outline
                    : colorScheme.onSurface,
              )
            : null,
      ),
      child: const Text(AttemptLiveFrame.inspectLabel),
    );

    final exitButton = OutlinedButton(
      onPressed: onExit,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(AppLayout.minTap, _compactButtonHeight),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.control,
          vertical: AppSpace.compact,
        ),
        side: highContrast ? BorderSide(color: colorScheme.onSurface) : null,
      ),
      child: const Text(AttemptLiveFrame.exitLabel),
    );

    final statusColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AttemptLiveFrame.reminderText,
          softWrap: true,
          style: reminderStyle,
        ),
        ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (context, value, _) {
            if (value.trim().isEmpty) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: _statusTopGap),
              child: Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                softWrap: true,
                style: statusStyle,
              ),
            );
          },
        ),
      ],
    );

    final useStacked =
        maxWidth < _compactRowMinWidth ||
        scaledBody > _stackedScaledBodyThreshold;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      child: useStacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                statusColumn,
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  children: [inspectButton, exitButton],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: statusColumn),
                const SizedBox(width: AppSpace.sm),
                inspectButton,
                const SizedBox(width: AppSpace.compact),
                exitButton,
              ],
            ),
    );
  }
}
