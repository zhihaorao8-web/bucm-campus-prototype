import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../design/app_tokens.dart';
import 'app_icons.dart';
import 'app_motion_primitives.dart';

/// MIUIX row behavior with the same locally bundled chevron as the rest of UI.
class AppArrowPreference extends StatelessWidget {
  const AppArrowPreference({
    super.key,
    required this.title,
    this.summary,
    this.startAction,
    this.insideMargin = MiuixBasicComponentDefaults.insideMargin,
    this.onClick,
    this.enabled = true,
    this.destructive = false,
  });
  final String title;
  final String? summary;
  final Widget? startAction;
  final EdgeInsetsGeometry insideMargin;
  final VoidCallback? onClick;
  final bool enabled;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = MiuixTheme.of(context).colors;
    final error = Theme.of(context).colorScheme.error;
    return MiuixBasicComponent(
      title: title,
      titleColor: destructive
          ? MiuixBasicComponentColors(
              color: error,
              disabledColor: colors.disabledOnSecondaryVariant,
            )
          : null,
      summary: summary,
      startAction: startAction,
      insideMargin: insideMargin,
      onClick: onClick,
      enabled: enabled,
      endActions: [
        AppIcon(
          AppIcons.chevronRight,
          size: 20,
          color: enabled
              ? (destructive ? error : colors.onSurfaceVariantActions)
              : colors.disabledOnSecondaryVariant,
        ),
      ],
    );
  }
}

/// Preserve ExpansionTile behavior while replacing its implicit Material glyph.
class AppExpansionTile extends StatefulWidget {
  const AppExpansionTile({
    super.key,
    required this.title,
    required this.children,
    this.tilePadding,
  });
  final Widget title;
  final List<Widget> children;
  final EdgeInsetsGeometry? tilePadding;

  @override
  State<AppExpansionTile> createState() => _AppExpansionTileState();
}

class _AppExpansionTileState extends State<AppExpansionTile> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ExpansionTile(
      title: widget.title,
      tilePadding: widget.tilePadding,
      expansionAnimationStyle: reduced
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.segment,
              curve: AppMotion.fluidCurve,
            ),
      onExpansionChanged: (value) {
        AppHaptics.selection();
        setState(() => expanded = value);
      },
      trailing: FluidSpringValue(
        target: expanded ? math.pi : 0,
        spring: AppMotion.snappySpring,
        reducedMotion: reduced,
        builder: (context, angle, child) =>
            Transform.rotate(angle: angle, child: child),
        child: const AppIcon(AppIcons.chevronDown),
      ),
      children: widget.children,
    );
  }
}
