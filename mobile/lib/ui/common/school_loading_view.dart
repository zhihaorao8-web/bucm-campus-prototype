import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import 'app_controls.dart';
import 'app_icons.dart';
import 'visual_policy.dart';

/// Shared animated loading surface used while keeping underlying school
/// WebViews hidden until ready or explicitly opened by the user.
class SchoolPageLoadingView extends StatelessWidget {
  const SchoolPageLoadingView({
    super.key,
    required this.title,
    this.subtitle,
    this.badge,
    this.icon = AppIcons.globe,
    this.onOpenSchoolPage,
    this.openSchoolLabel = '打开学校页面',
    this.openSchoolButtonKey,
    this.secondaryAction,
    this.animate = true,
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final String? badge;
  final AppIconData icon;
  final VoidCallback? onOpenSchoolPage;
  final String openSchoolLabel;
  final Key? openSchoolButtonKey;
  final Widget? secondaryAction;
  final bool animate;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final badgeText = badge?.trim();
    final subtitleText = subtitle?.trim();

    final content = Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SchoolOrbitalLoader(
            size: compact ? 52 : 64,
            iconSize: compact ? 20 : 24,
            icon: icon,
            animate: animate,
          ),
          if (badgeText != null && badgeText.isNotEmpty) ...[
            SizedBox(height: compact ? AppSpace.sm : AppSpace.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: highContrast
                    ? colors.surfaceContainerHighest
                    : colors.primaryContainer.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  color: highContrast
                      ? colors.outline
                      : colors.primary.withValues(alpha: .22),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: 3,
                ),
                child: Text(
                  badgeText,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: highContrast
                        ? colors.onSurface
                        : colors.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          SizedBox(height: compact ? AppSpace.sm : AppSpace.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitleText != null && subtitleText.isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              subtitleText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
          if (onOpenSchoolPage != null || secondaryAction != null) ...[
            SizedBox(height: compact ? AppSpace.md : AppSpace.lg),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                if (onOpenSchoolPage != null)
                  AppActionButton(
                    key: openSchoolButtonKey,
                    label: openSchoolLabel,
                    icon: AppIcons.globe,
                    outlined: true,
                    onPressed: onOpenSchoolPage,
                  ),
                ?secondaryAction,
              ],
            ),
          ],
        ],
      ),
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.md,
        ),
        child: SizedBox(width: double.infinity, child: content),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: content,
        ),
      ),
    );
  }
}

class _SchoolOrbitalLoader extends StatefulWidget {
  const _SchoolOrbitalLoader({
    required this.size,
    required this.iconSize,
    required this.icon,
    required this.animate,
  });

  final double size;
  final double iconSize;
  final AppIconData icon;
  final bool animate;

  @override
  State<_SchoolOrbitalLoader> createState() => _SchoolOrbitalLoaderState();
}

class _SchoolOrbitalLoaderState extends State<_SchoolOrbitalLoader>
    with SingleTickerProviderStateMixin {
  final _progress = ValueNotifier<double>(0);
  final _cadence = AmbientRepaintCadence();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..addListener(_sampleProgress);

  void _sampleProgress() {
    final elapsed = _controller.lastElapsedDuration;
    if (elapsed != null && _cadence.shouldRepaint(elapsed)) {
      _progress.value = _controller.value;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(_SchoolOrbitalLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final shouldAnimate =
        widget.animate &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (shouldAnimate) {
      if (!_controller.isAnimating) {
        _cadence.reset();
        _controller.repeat();
      }
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final staticMode =
        !widget.animate || MediaQuery.disableAnimationsOf(context);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _OrbitalRingPainter(
                progress: staticMode ? null : _progress,
                center: colors.primaryContainer.withValues(
                  alpha: highContrast ? 0.88 : 0.42,
                ),
                primary: colors.primary,
                track: highContrast
                    ? colors.outline
                    : colors.outlineVariant.withValues(alpha: 0.55),
                secondary: colors.primary.withValues(
                  alpha: highContrast ? 0.72 : 0.36,
                ),
                strokeWidth: widget.size >= 60 ? 2.8 : 2.4,
              ),
            ),
          ),
          AppIcon(widget.icon, size: widget.iconSize, color: colors.primary),
        ],
      ),
    );
  }
}

class _OrbitalRingPainter extends CustomPainter {
  _OrbitalRingPainter({
    required this.progress,
    required Color center,
    required this.primary,
    required this.track,
    required this.secondary,
    required this.strokeWidth,
  }) : _centerPaint = (Paint()..color = center),
       _trackPaint = (Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = 1.2
         ..color = track),
       _outerPaint = (Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth
         ..strokeCap = StrokeCap.round
         ..color = primary),
       _innerPaint = (Paint()
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth * 0.75
         ..strokeCap = StrokeCap.round
         ..color = secondary),
       super(repaint: progress);

  final ValueListenable<double>? progress;
  final Color primary, track, secondary;
  final double strokeWidth;
  final Paint _centerPaint, _trackPaint, _outerPaint, _innerPaint;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = progress?.value ?? 0.18;
    final angle = phase * math.pi * 2;
    final pulse = progress == null ? 1.0 : 0.92 + 0.08 * math.sin(angle);
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final innerRadius = outerRadius * 0.78;

    canvas.drawCircle(center, size.shortestSide * 0.36 * pulse, _centerPaint);
    canvas.drawCircle(center, outerRadius, _trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerRadius),
      -math.pi / 2 + angle,
      math.pi * 0.62,
      false,
      _outerPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: innerRadius),
      math.pi / 2 - angle * 1.35,
      math.pi * 0.45,
      false,
      _innerPaint,
    );
  }

  @override
  bool shouldRepaint(_OrbitalRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate._centerPaint.color != _centerPaint.color ||
      oldDelegate.primary != primary ||
      oldDelegate.track != track ||
      oldDelegate.secondary != secondary ||
      oldDelegate.strokeWidth != strokeWidth;
}
