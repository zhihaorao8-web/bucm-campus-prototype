import 'dart:math' as math;
import '../../design/app_tokens.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_semantic_colors.dart';
import '../common/course_interaction.dart';
import '../common/acrylic_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/schedule.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import 'course_widgets.dart';
import '../common/quiet_backdrop.dart';
import '../common/visual_policy.dart';

double lessonProgress(Occurrence event, DateTime now) =>
    (now.difference(event.start).inMilliseconds /
            event.end.difference(event.start).inMilliseconds)
        .clamp(0, 1);

int remainingMinutes(DateTime end, DateTime now) =>
    (end.difference(now).inMilliseconds / 60000).ceil().clamp(0, 100000);

class FocusCourseCard extends ConsumerWidget {
  const FocusCourseCard({
    super.key,
    required this.event,
    required this.now,
    this.overlaps = 1,
    this.compact = false,
  });
  final Occurrence event;
  final DateTime now;
  final int overlaps;
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final active = event.activeAt(now);
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final motion = !policy.reducedMotion;
    final focusAccent = policy.highContrast
        ? colors.onSurface
        : AppSurface.focusAccent(colors);
    final detailStyle = TextStyle(
      color: policy.highContrast ? colors.onSurface : colors.onSurfaceVariant,
      fontSize: AppType.control,
      fontFeatures: tabularTime,
    );
    final dot = active
        ? appToneOf(context, AppTone.success, policy).accent
        : colors.primary;
    final days = calendarDays(event.date, now);
    final date = switch (days) {
      0 => '今天 · ${shortDate(event.date)}',
      1 => '明天 · ${shortDate(event.date)}',
      _ => '${shortDate(event.date)} · 周${weekdays[event.date.weekday - 1]}',
    };
    return CourseCardLink(
      radius: AppRadius.focus,
      onOpen: (tag) => showCourseDetails(
        context,
        event.course,
        date: event.date,
        transitionTag: tag,
      ),
      child: AcrylicSurface(
        liquidGlass: true,
        child: MiuixCard(
          key: const ValueKey('today-focus'),
          colors: MiuixCardColors(
            color: Colors.transparent,
            contentColor: colors.onSurface,
          ),
          cornerRadius: AppRadius.focus,
          insideMargin: compact
              ? const EdgeInsets.all(AppSpace.lg)
              : const EdgeInsets.symmetric(
                  horizontal: AppLayout.focusInset + 2,
                  vertical: AppLayout.focusInset,
                ),
          child: DefaultTextStyle(
            style: Theme.of(
              context,
            ).textTheme.bodyLarge!.copyWith(color: colors.onSurface),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _LiveStatusDot(
                          color: dot,
                          active: active,
                          policy: policy,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Flexible(
                          child: Text(
                            active ? '正在上课' : '下一节课',
                            style: const TextStyle(
                              fontSize: AppType.control,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.sm + 2,
                        vertical: AppSpace.xs,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.section),
                      ),
                      child: Text(
                        date,
                        style: TextStyle(
                          fontSize: AppType.smallLabel,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: policy.highContrast
                              ? colors.onSurface
                              : AppSurface.textAccent(
                                  colors,
                                  onContainer: true,
                                ),
                          fontFeatures: tabularTime,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm + 2),
                Text(
                  event.segment.start,
                  style: TextStyle(
                    fontSize: AppType.focusTime,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: focusAccent,
                    fontFeatures: tabularTime,
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  event.course.name,
                  style: compact
                      ? Theme.of(context).textTheme.titleMedium
                      : Theme.of(context).textTheme.titleLarge!.copyWith(
                          height: 1.23,
                          fontWeight: FontWeight.w700,
                        ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    AppIcon(
                      AppIcons.map,
                      size: AppType.control,
                      color: detailStyle.color,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        courseLocation(event.course),
                        style: detailStyle,
                      ),
                    ),
                  ],
                ),
                if (active) ...[
                  const SizedBox(height: AppSpace.md + 2),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: lessonProgress(event, now)),
                    duration: motion
                        ? const Duration(milliseconds: 500)
                        : Duration.zero,
                    builder: (context, value, _) => WavyProgressIndicator(
                      key: const ValueKey('today-lesson-progress'),
                      value: value,
                      activeColor: focusAccent,
                      semanticsLabel: '当前授课分段进度',
                      semanticsValue:
                          '${(lessonProgress(event, now) * 100).round()}%',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.xs,
                  children: [
                    Text(
                      '${event.segment.end} ${active ? '下课' : '结束'}',
                      style: detailStyle,
                    ),
                    if (active)
                      Text(
                        '剩 ${remainingMinutes(event.end, now)} 分钟',
                        style: detailStyle.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    else if (days == 0 &&
                        event.start.difference(now).inMinutes < 60)
                      Text(
                        '${remainingMinutes(event.start, now)} 分钟后开始',
                        style: detailStyle.copyWith(color: colors.onSurface),
                      ),
                  ],
                ),
                if (active && overlaps > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Text(
                      '有$overlaps门课程重叠',
                      style: TextStyle(color: colors.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Only uncovered time is a break, including when earlier classes overlap.
List<(DateTime, DateTime)> lessonGaps(List<Occurrence> events) {
  final sorted = [...events]..sort((a, b) => a.start.compareTo(b.start));
  final gaps = <(DateTime, DateTime)>[];
  DateTime? end;
  for (final event in sorted) {
    if (end != null && event.start.difference(end).inMinutes >= 10) {
      gaps.add((end, event.start));
    }
    if (end == null || event.end.isAfter(end)) end = event.end;
  }
  return gaps;
}

class TodayCourseTimeline extends ConsumerWidget {
  const TodayCourseTimeline({
    super.key,
    required this.events,
    required this.now,
    this.hasRecordings,
    this.showRecordingBadges = false,
  });
  final List<Occurrence> events;
  final DateTime now;
  final bool Function(Course)? hasRecordings;
  final bool showRecordingBadges;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (events.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final highContrast = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    ).highContrast;
    final gaps = {for (final gap in lessonGaps(events)) gap.$2: gap.$1};
    final lineColor = highContrast ? colors.outline : colors.outlineVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, event) in events.indexed) ...[
          if (index > 0)
            _segment(
              lineColor,
              child: switch (gaps.remove(event.start)) {
                final start? => _breakRow(colors, start, event.start),
                null => const SizedBox(height: AppSpace.md),
              },
            ),
          _segment(
            lineColor,
            first: index == 0,
            last: index == events.length - 1,
            child: _TimelineEvent(
              event: event,
              now: now,
              colorIndex: index % 5,
              hasRecordings: hasRecordings?.call(event.course) ?? false,
              showRecordingBadge: showRecordingBadges,
              conflict: events.any(
                (other) =>
                    other != event &&
                    other.course.id != event.course.id &&
                    event.overlaps(other),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // Each row sizes its own connector, including wrapped breaks and tall cards.
  Widget _segment(
    Color color, {
    required Widget child,
    bool first = false,
    bool last = false,
  }) {
    if (first && last) return child;
    return Stack(
      children: [
        Positioned(
          left: 9,
          top: 0,
          bottom: 0,
          width: 2,
          child: FractionallySizedBox(
            heightFactor: first || last ? .5 : 1,
            alignment: first ? Alignment.bottomCenter : Alignment.topCenter,
            child: ColoredBox(color: color),
          ),
        ),
        child,
      ],
    );
  }

  Widget _breakRow(ColorScheme colors, DateTime start, DateTime end) {
    final name = switch ((start.hour, end.hour)) {
      (12, 13) => '午休',
      (17, 18) => '晚休',
      _ => '课间休息',
    };
    final line = Expanded(child: Divider(color: colors.outlineVariant));
    return Padding(
      padding: const EdgeInsets.only(left: AppSpace.xxl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpace.xxl),
        child: LayoutBuilder(
          builder: (context, bounds) => Row(
            spacing: AppSpace.sm,
            children: [
              line,
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0, bounds.maxWidth - 2 * AppSpace.xl),
                ),
                child: Text(
                  '$name · ${clock(start)}–${clock(end)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppType.smallLabel,
                    color: colors.onSurfaceVariant,
                    fontFeatures: tabularTime,
                  ),
                ),
              ),
              line,
            ],
          ),
        ),
      ),
    );
  }

  static String clock(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

/// The live halo and lesson wave share visibility rules and a steady pulse.
abstract class _FocusMotionState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T>
    with WidgetsBindingObserver {
  final _phaseClock = SteadyRepaintClock();
  final _tick = ValueNotifier<int>(0);
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _phaseClock.stop();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phaseClock.dispose();
    _tick.dispose();
    super.dispose();
  }

  bool _syncClock(bool enabled) {
    final animate =
        enabled &&
        _foreground &&
        TickerMode.valuesOf(context).enabled &&
        ref.watch(ambientMotionEnabledProvider);
    if (animate) {
      _phaseClock.start(onTick: () => _tick.value++);
    } else {
      _phaseClock.stop();
    }
    return animate;
  }
}

class _LiveStatusDot extends ConsumerStatefulWidget {
  const _LiveStatusDot({
    required this.color,
    required this.active,
    required this.policy,
  });

  final Color color;
  final bool active;
  final AppVisualPolicy policy;

  @override
  ConsumerState<_LiveStatusDot> createState() => _LiveStatusDotState();
}

class _LiveStatusDotState extends _FocusMotionState<_LiveStatusDot> {
  @override
  Widget build(BuildContext context) {
    final breathing = _syncClock(
      widget.active &&
          !widget.policy.reducedMotion &&
          !widget.policy.highContrast,
    );
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        if (breathing)
          Positioned(
            width: AppSpace.sm * 2,
            height: AppSpace.sm * 2,
            child: RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('today-live-halo'),
                painter: _LiveHaloPainter(widget.color, _phaseClock, _tick),
              ),
            ),
          ),
        Container(
          key: const ValueKey('today-status-dot'),
          width: AppSpace.sm,
          height: AppSpace.sm,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
          ),
        ),
      ],
    );
  }
}

class _LiveHaloPainter extends CustomPainter {
  _LiveHaloPainter(this.color, this.clock, Listenable repaint)
    : super(repaint: repaint);

  static const _period = Duration(milliseconds: 2200);
  final Color color;
  final SteadyRepaintClock clock;
  final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final phase =
        (clock.elapsedMicros % _period.inMicroseconds) / _period.inMicroseconds;
    final breath = (1 - math.cos(phase * 2 * math.pi)) / 2;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide * (.32 + .18 * breath),
      _paint..color = color.withValues(alpha: .07 + .10 * breath),
    );
  }

  @override
  bool shouldRepaint(_LiveHaloPainter old) =>
      color != old.color || clock != old.clock;
}

/// Serene Material 3-inspired wavy progress indicator matching the Pen spec.
/// Flows gently while visible in the foreground and freezes under reduced
/// motion, background lifecycle, or inactive [TickerMode].
class WavyProgressIndicator extends ConsumerStatefulWidget {
  const WavyProgressIndicator({
    super.key,
    required this.value,
    this.activeColor,
    this.trackColor,
    this.height = 12.0,
    this.strokeWidth = 2.8,
    this.trackHeight = 3.5,
    this.amplitude = 2.6,
    this.wavelength = 26.0,
    this.gap = 6.0,
    this.semanticsLabel,
    this.semanticsValue,
  });

  final double value;
  final Color? activeColor;
  final Color? trackColor;
  final double height;
  final double strokeWidth;
  final double trackHeight;
  final double amplitude;
  final double wavelength;
  final double gap;
  final String? semanticsLabel;
  final String? semanticsValue;

  /// The wave phase sampled at the latest frame.
  @visibleForTesting
  static double? debugPhase(Element element) {
    if (element case StatefulElement(
      state: _WavyProgressIndicatorState state,
    )) {
      return state._resolvePhase();
    }
    return null;
  }

  @override
  ConsumerState<WavyProgressIndicator> createState() =>
      _WavyProgressIndicatorState();
}

class _WavyProgressIndicatorState
    extends _FocusMotionState<WavyProgressIndicator> {
  double _resolvePhase() {
    final period = AppMotion.wave.inMicroseconds;
    return (_phaseClock.elapsedMicros % period) / period;
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.value.clamp(0.0, 1.0);
    _syncClock(progress > 0 && !MediaQuery.disableAnimationsOf(context));

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final active = widget.activeColor ?? colors.primary;
    final track =
        widget.trackColor ??
        (highContrast
            ? colors.outline
            : active.withValues(alpha: dark ? .20 : .13));

    return Semantics(
      label: widget.semanticsLabel,
      value: widget.semanticsValue,
      child: SizedBox(
        width: double.infinity,
        height: widget.height,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _WavyProgressPainter(
              value: progress,
              repaint: _tick,
              phaseResolver: _resolvePhase,
              activeColor: active,
              trackColor: track,
              strokeWidth: widget.strokeWidth,
              trackHeight: widget.trackHeight,
              amplitude: widget.amplitude,
              wavelength: widget.wavelength,
              gap: widget.gap,
            ),
          ),
        ),
      ),
    );
  }
}

class _WavyProgressPainter extends CustomPainter {
  _WavyProgressPainter({
    required this.value,
    required super.repaint,
    required this.phaseResolver,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
    required this.trackHeight,
    required this.amplitude,
    required this.wavelength,
    required this.gap,
  }) : _activePaint = (Paint()
         ..color = activeColor
         ..style = PaintingStyle.stroke
         ..strokeWidth = strokeWidth
         ..strokeCap = StrokeCap.round
         ..strokeJoin = StrokeJoin.round),
       _trackPaint = (Paint()..color = trackColor);

  final double value;
  final double Function() phaseResolver;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;
  final double trackHeight;
  final double amplitude;
  final double wavelength;
  final double gap;
  final Paint _activePaint;
  final Paint _trackPaint;
  final Path _path = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final halfStroke = strokeWidth / 2;
    final usable = size.width - strokeWidth;
    if (usable <= 0 || size.height <= 0) return;

    final centerY = size.height / 2;
    final maxAmp = math.max(0.0, (size.height - strokeWidth) / 2);
    final effectiveAmp = math.min(amplitude, maxAmp);
    final activeWidth = usable * value;

    if (value > 0) {
      _path.reset();
      final endX = halfStroke + activeWidth;
      final phaseShift = phaseResolver() * math.pi * 2;
      double yAt(double x) =>
          centerY -
          effectiveAmp *
              math.sin(
                (2 * math.pi * (x - halfStroke) / wavelength) - phaseShift,
              );
      _path.moveTo(halfStroke, yAt(halfStroke));
      for (var x = halfStroke + 1.5; x < endX; x += 1.5) {
        _path.lineTo(x, yAt(x));
      }
      _path.lineTo(endX, yAt(endX));
      canvas.drawPath(_path, _activePaint);
    }

    if (value < 1) {
      final trackStart = value <= 0 ? 0.0 : halfStroke + activeWidth + gap;
      final trackEnd = size.width;
      if (trackEnd - trackStart > trackHeight) {
        canvas.drawRRect(
          RRect.fromLTRBR(
            trackStart,
            centerY - trackHeight / 2,
            trackEnd,
            centerY + trackHeight / 2,
            Radius.circular(trackHeight / 2),
          ),
          _trackPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WavyProgressPainter old) =>
      old.value != value ||
      old.activeColor != activeColor ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth ||
      old.trackHeight != trackHeight ||
      old.amplitude != amplitude ||
      old.wavelength != wavelength ||
      old.gap != gap;
}

class _TimelineEvent extends StatelessWidget {
  const _TimelineEvent({
    required this.event,
    required this.now,
    required this.colorIndex,
    required this.hasRecordings,
    required this.showRecordingBadge,
    required this.conflict,
  });
  final Occurrence event;
  final DateTime now;
  final bool hasRecordings, showRecordingBadge, conflict;
  final int colorIndex;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final active = event.activeAt(now), ended = !event.end.isAfter(now);
    final status = active
        ? '进行中'
        : ended
        ? '已结束'
        : '未开始';
    return Semantics(
      label: status,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Container(
            key: ValueKey(
              'timeline-${event.course.id}-${event.segment.start}-$status',
            ),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ended ? colors.primary : colors.surface,
              border: ended
                  ? null
                  : Border.all(color: colors.outline, width: 1.5),
            ),
            alignment: Alignment.center,
            child: ended
                ? AppIcon(AppIcons.check, size: 12, color: colors.onPrimary)
                : active
                ? Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary,
                    ),
                  )
                : null,
          ),
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.xxl),
            child: CourseRow(
              timeline: true,
              event: event,
              now: now,
              colorIndex: colorIndex,
              conflict: conflict,
              hasRecordings: hasRecordings,
              showRecordingBadge: showRecordingBadge,
            ),
          ),
        ],
      ),
    );
  }
}
