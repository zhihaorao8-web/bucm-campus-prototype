import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_shape.dart';
import '../../design/app_tokens.dart';
import 'app_icons.dart';
import 'app_sheet_header.dart';
import 'course_surface.dart';
import 'app_anchored_menu.dart';
import 'visual_policy.dart';

enum AppInfoMode { tooltip, popover, sheet }

class AppInfoDisclosure extends StatefulWidget {
  const AppInfoDisclosure({
    super.key,
    required this.label,
    required this.content,
    this.title,
    this.mode = AppInfoMode.popover,
    this.enabled = true,
  });
  final String label, content;
  final String? title;
  final AppInfoMode mode;
  final bool enabled;

  @override
  State<AppInfoDisclosure> createState() => _AppInfoDisclosureState();
}

class _AppInfoDisclosureState extends State<AppInfoDisclosure> {
  final _tooltip = GlobalKey<TooltipState>();
  final _focus = FocusNode();
  bool _showing = false;
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_showing || !widget.enabled) return;
    if (widget.mode == AppInfoMode.tooltip) {
      _tooltip.currentState?.ensureTooltipVisible();
      return;
    }
    final title = widget.title ?? widget.label;
    final content = widget.content;
    final media = MediaQuery.of(context);
    final availableHeight =
        media.size.height - media.padding.vertical - media.viewInsets.vertical;
    final painter =
        TextPainter(
          text: TextSpan(
            text: content,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          textDirection: Directionality.of(context),
          textScaler: media.textScaler,
          locale: Localizations.maybeLocaleOf(context),
        )..layout(
          maxWidth: (media.size.width - media.padding.horizontal - 56).clamp(
            0.0,
            308.0,
          ),
        );
    final sheet =
        widget.mode == AppInfoMode.sheet ||
        painter.height + 96 > availableHeight * .40;
    painter.dispose();
    final restore = _focus.hasFocus;
    _showing = true;
    try {
      if (sheet) {
        await showQuietSheet<void>(
          context,
          headerBuilder: (_) => AppSheetHeader(title: title),
          builder: (_) => SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Text(content),
          ),
        );
      } else {
        await showAppAnchoredInfo(
          context,
          barrierLabel: '关闭$title',
          builder: (context) => Consumer(
            builder: (context, ref, child) {
              final colors = Theme.of(context).colorScheme;
              final policy = AppVisualPolicy.of(
                context,
                ref.watch(currentAppearanceProvider),
              );
              final highContrast = policy.highContrast;
              final dark = colors.brightness == Brightness.dark;
              return Material(
                elevation: highContrast ? 0 : 3,
                shadowColor: Colors.black.withValues(alpha: dark ? .28 : .12),
                surfaceTintColor: Colors.transparent,
                shape: AppShape.rounded(
                  AppRadius.md,
                  side: highContrast
                      ? BorderSide(color: colors.outline, width: 2)
                      : BorderSide(color: colors.outlineVariant),
                ),
                color: highContrast
                    ? colors.surface
                    : colors.surfaceContainerHigh,
                child: child,
              );
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(content, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
            ),
          ),
        );
      }
    } finally {
      _showing = false;
      if (mounted && restore && widget.enabled) _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      label: widget.label,
      hint: widget.mode == AppInfoMode.tooltip ? widget.content : null,
      child: IconButton(
        focusNode: _focus,
        onPressed: widget.enabled ? _open : null,
        icon: const AppIcon(AppIcons.info),
        constraints: const BoxConstraints.tightFor(
          width: AppLayout.minTap,
          height: AppLayout.minTap,
        ),
      ),
    );
    return widget.mode == AppInfoMode.tooltip && widget.enabled
        ? Tooltip(
            key: _tooltip,
            message: widget.content,
            excludeFromSemantics: true,
            triggerMode: TooltipTriggerMode.manual,
            child: button,
          )
        : button;
  }
}
