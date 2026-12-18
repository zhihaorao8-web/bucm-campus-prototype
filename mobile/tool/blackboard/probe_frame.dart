import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Minimal SafeArea debug diagnostic shell hosting an official WebView child.
///
/// Renders a compact top bar with a fixed non-quiz reminder, an anonymous
/// status line driven by [status], and manual inspect/exit actions while
/// reserving all remaining space for [child]. Status updates rebuild only the
/// status text and never rebuild or recreate [child].
class ProbeFrame extends StatelessWidget {
  const ProbeFrame({
    super.key,
    required this.child,
    required this.status,
    required this.onInspect,
    required this.onExit,
  });

  static const String reminderText = '仅复查，勿开始测验';
  static const String inspectLabel = '读取本页';
  static const String exitLabel = '退出';

  final Widget child;
  final ValueListenable<String> status;
  final VoidCallback onInspect;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProbeHeader(status: status, onInspect: onInspect, onExit: onExit),
            Divider(
              height: 1,
              thickness: 1,
              color: highContrast
                  ? colorScheme.onSurface
                  : colorScheme.outlineVariant,
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _ProbeHeader extends StatelessWidget {
  const _ProbeHeader({
    required this.status,
    required this.onInspect,
    required this.onExit,
  });

  static const double _compactRowMinWidth = 360;
  static const double _stackedScaledBodyThreshold = 16.8;

  final ValueListenable<String> status;
  final VoidCallback onInspect;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final scaledBody = MediaQuery.textScalerOf(context).scale(14);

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
        minimumSize: const Size(48, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      child: const Text(ProbeFrame.inspectLabel),
    );

    final exitButton = OutlinedButton(
      onPressed: onExit,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 40),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: highContrast ? BorderSide(color: colorScheme.onSurface) : null,
      ),
      child: const Text(ProbeFrame.exitLabel),
    );

    final statusColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(ProbeFrame.reminderText, softWrap: true, style: reminderStyle),
        ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (context, value, _) {
            if (value.trim().isEmpty) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 2),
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

    return Material(
      color: colorScheme.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useStacked =
              constraints.maxWidth < _compactRowMinWidth ||
              scaledBody > _stackedScaledBodyThreshold;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: useStacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      statusColumn,
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [inspectButton, exitButton],
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: statusColumn),
                      const SizedBox(width: 8),
                      inspectButton,
                      const SizedBox(width: 6),
                      exitButton,
                    ],
                  ),
          );
        },
      ),
    );
  }
}
