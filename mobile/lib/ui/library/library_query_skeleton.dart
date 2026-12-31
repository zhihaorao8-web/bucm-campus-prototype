import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../common/app_skeleton.dart';
import '../common/course_surface.dart';
import '../common/visual_policy.dart';

enum LibrarySkeletonRegion {
  floors('正在加载楼层'),
  seats('正在加载座位'),
  bookings('正在加载我的预约');

  const LibrarySkeletonRegion(this.label);
  final String label;
}

/// A single announcement replaces the decorative shapes and repeated cards.
class LibraryQuerySkeleton extends ConsumerWidget {
  const LibraryQuerySkeleton(this.region, {super.key});
  final LibrarySkeletonRegion region;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final shapes = _LibraryPlaceholders(
      Theme.of(context).textTheme,
      MediaQuery.textScalerOf(context).scale(1),
      appSkeletonTint(context, highContrast: policy.highContrast),
    );
    return Semantics(
      label: region.label,
      liveRegion: true,
      container: true,
      excludeSemantics: true,
      child: IgnorePointer(
        child: switch (region) {
          LibrarySkeletonRegion.floors => shapes.floors(
            MediaQuery.sizeOf(context).height,
          ),
          LibrarySkeletonRegion.seats => shapes.seats(policy.highContrast),
          LibrarySkeletonRegion.bookings => shapes.bookings(),
        },
      ),
    );
  }
}

class _LibraryPlaceholders {
  const _LibraryPlaceholders(this.text, this.scale, this.tint);
  final TextTheme text;
  final double scale;
  final Color tint;

  Widget line(double width, TextStyle? style) =>
      AppSkeletonLine(fraction: width, style: style, tint: tint);
  Widget block(double w, double h, [double r = AppRadius.small]) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(r),
    ),
  );
  Widget floorTile(int i) => QuietCard(
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      child: AppSkeletonMask(
        child: Row(
          children: [
            block(70, 54),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(scale > 1.4 ? .57 : .33, text.titleMedium),
                  const SizedBox(height: 3),
                  line(const [.84, .68, .76][i % 3], text.bodySmall),
                  if (scale > 1.4) line(.50, text.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm + AppControl.icon),
          ],
        ),
      ),
    ),
  );
  Widget booking(int i) => QuietCard(
    child: Padding(
      padding: const EdgeInsets.all(AppLayout.focusInset),
      child: AppSkeletonMask(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                block(
                  (58 * scale).clamp(0.0, 140.0),
                  26 * scale,
                  AppRadius.pill,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: block(108, 26 * scale, AppRadius.pill),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            if (scale > 1.4) ...[
              line(.87, text.headlineSmall),
              const SizedBox(height: AppSpace.xs),
              line(.44, text.titleLarge),
            ] else
              Row(
                children: [
                  Expanded(flex: 3, child: line(.83, text.headlineSmall)),
                  Expanded(child: line(.89, text.titleLarge)),
                ],
              ),
            const SizedBox(height: 2),
            line(.41, text.bodySmall),
            const SizedBox(height: AppSpace.sm),
            line(i.isEven ? .48 : .38, text.titleMedium),
            const SizedBox(height: AppSpace.xs),
            line(.64, text.bodySmall),
            const SizedBox(height: AppSpace.md),
            Divider(height: 1, color: tint),
            const SizedBox(height: AppSpace.sm),
            SizedBox(
              height: AppLayout.minTap,
              child: Row(
                children: [
                  block(80, 17),
                  const SizedBox(width: AppSpace.xl),
                  Expanded(child: line(.56, text.bodyMedium)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget floors(double height) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.all(AppSpace.xs),
        child: Text('选择楼层', style: text.titleMedium),
      ),
      for (int i = 0; i < (height / 210).ceil().clamp(3, 6); i++) ...[
        const SizedBox(height: AppSpace.sm),
        floorTile(i),
      ],
    ],
  );

  Widget bookings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (int i = 0; i < 2; i++) ...[
        if (i > 0) const SizedBox(height: AppSpace.md),
        booking(i),
      ],
    ],
  );

  Widget seats(bool contrast) => QuietCard(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: AppLayout.minTap,
            child: AppSkeletonMask(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: line(.44, text.bodySmall)),
                  block(112, 32),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          AppSkeletonMask(
            child: LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth >= 270 ? 8 : 6;
                // Estimate the same canvas range used by computeLibraryFloorMapLayout.
                const rows = 6;
                const gaps = (rows - 2) * AppSpace.sm + AppSpace.lg;
                final height = (c.maxWidth * .59).clamp(168.0, 320.0);
                return Column(
                  children: [
                    for (int r = 0; r < rows; r++) ...[
                      if (r > 0)
                        SizedBox(
                          height: r == rows ~/ 2 ? AppSpace.lg : AppSpace.sm,
                        ),
                      Row(
                        children: [
                          for (int j = 0; j < cols; j++) ...[
                            if (j != 0)
                              SizedBox(
                                width: j == cols ~/ 2
                                    ? AppSpace.xl
                                    : AppSpace.sm,
                              ),
                            Expanded(
                              child: block(
                                double.infinity,
                                (height - gaps) / rows,
                                6,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          if (contrast) ...[
            const SizedBox(height: AppSpace.sm),
            AppSkeletonMask(
              child: Wrap(
                spacing: AppSpace.md,
                runSpacing: AppSpace.xs,
                children: [
                  for (int i = 0; i < 6; i++)
                    SizedBox(
                      width: 48 * scale,
                      child: line(i.isEven ? .80 : .68, text.bodySmall),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class LibrarySkeletonSummary extends ConsumerWidget {
  const LibrarySkeletonSummary.seats({super.key}) : seat = true;
  const LibrarySkeletonSummary.bookings({super.key}) : seat = false;
  final bool seat;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final tint = appSkeletonTint(context, highContrast: policy.highContrast);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.sm),
        child: AppSkeletonMask(
          child: seat
              ? Wrap(
                  spacing: AppSpace.xs,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final w in const [50.0, 72.0, 82.0, 74.0, 71.0])
                      Container(
                        width: w * scale,
                        height: w == 50 ? 14 * scale : 26 * scale,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            w == 50 ? 4 : AppRadius.pill,
                          ),
                          color: tint,
                        ),
                      ),
                  ],
                )
              : AppSkeletonLine(
                  fraction: .32,
                  style: Theme.of(context).textTheme.bodyMedium,
                  tint: tint,
                ),
        ),
      ),
    );
  }
}
