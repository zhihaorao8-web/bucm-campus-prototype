import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_header_layout.dart';
import '../common/app_icons.dart';
import '../common/app_skeleton.dart';
import '../common/app_theme.dart' show tabularTime;
import '../common/course_surface.dart';
import '../common/visual_policy.dart';
import 'classroom_recording_timeline.dart';

class ClassroomRecordingSkeleton extends ConsumerWidget {
  const ClassroomRecordingSkeleton({
    super.key,
    required this.date,
    required this.statusLabel,
    required this.openSchoolPage,
  });
  final String statusLabel;
  final DateTime? date;
  final VoidCallback openSchoolPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    return AppSkeletonScope(
      reducedMotion: policy.reducedMotion,
      child: Builder(
        builder: (context) {
          final tint = appSkeletonTint(
            context,
            highContrast: policy.highContrast,
          );
          final text = Theme.of(context).textTheme;
          final scale = MediaQuery.textScalerOf(context).scale(1);
          // Reserve the formatted timestamp's width so a wide font moves the
          // action to the next line before the directory arrives.
          final timestampWidth = AppHeaderLayout.measureText(
            context,
            '更新于 0000-00-00 00:00',
            text.bodyMedium!.copyWith(fontFeatures: tabularTime),
          ).width;
          final count = date == null
              ? appSkeletonCount(context).clamp(2, 5)
              : 2;
          Widget line(double width, TextStyle? style) =>
              AppSkeletonLine(fraction: width, style: style, tint: tint);
          Widget dateBar(int i) => Padding(
            padding: ClassroomRecordingHeading.datePadding(i),
            child: AppSkeletonMask(
              child: line(scale > 1.4 ? .42 : .25, text.titleSmall),
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.sm,
                children: [
                  Semantics(
                    label: statusLabel,
                    liveRegion: true,
                    container: true,
                    excludeSemantics: true,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: timestampWidth),
                      child: Align(
                        widthFactor: 1,
                        alignment: AlignmentDirectional.centerStart,
                        child: SizedBox(
                          width: 168 * scale,
                          child: AppSkeletonMask(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                line(.57, text.titleSmall),
                                AppSkeletonText(
                                  fraction: .89,
                                  expectedEm: 11.5,
                                  style: text.bodyMedium,
                                  tint: tint,
                                ),
                                line(.64, text.bodySmall),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('classroom-loading-open-school'),
                    label: const Text('打开学校页面'),
                    icon: const AppIcon(AppIcons.globe, size: 18),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: openSchoolPage,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClassroomRecordingHeading(date: date),
              const SizedBox(height: 10),
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < count; i++) ...[
                        if (date == null) dateBar(i),
                        _RecordingPlaceholder(index: i, tint: tint),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RecordingPlaceholder extends StatelessWidget {
  const _RecordingPlaceholder({required this.index, required this.tint});
  final int index;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final text = Theme.of(context).textTheme;
    Widget line(double width, TextStyle? style) =>
        AppSkeletonLine(fraction: width, style: style, tint: tint);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.control),
      child: QuietCard(
        key: ValueKey('recording-skeleton-$index'),
        cornerRadius: 22,
        child: AppSkeletonMask(
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.sm,
              14,
              AppSpace.sm,
            ),
            title: LayoutBuilder(
              builder: (context, box) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // A narrow title can wrap across separate lines for the week and both times.
                  if (box.maxWidth <
                      6 * scale * (text.titleMedium?.fontSize ?? 17))
                    line(.63, text.titleMedium),
                  AppSkeletonText(
                    fraction: const [.83, .74, .86][index % 3],
                    expectedEm: 11,
                    style: text.titleMedium,
                    tint: tint,
                  ),
                ],
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSkeletonText(
                    fraction: index.isEven ? .66 : .55,
                    expectedEm: 9,
                    style: text.bodySmall,
                    tint: tint,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 82 * scale,
                        child: line(.95, text.bodySmall),
                      ),
                      Container(
                        width: 53 * scale,
                        height: 6 + 16 * scale,
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            trailing: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    );
  }
}
