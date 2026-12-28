import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import '../../domain/classroom_live.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import '../common/school_loading_view.dart';
import '../common/visual_policy.dart';

/// Standalone live-stream status panel for a single course detail.
///
/// The panel only renders state; the caller owns the query/watch/sign-in flow
/// via the callbacks below. `synthetic` takes precedence over [phase] and
/// hides every school-facing action, so a sample course never touches the
/// school network or a personal session.
class ClassroomLivePanel extends ConsumerWidget {
  const ClassroomLivePanel({
    super.key,
    required this.phase,
    required this.synthetic,
    this.slot,
    this.watchButtonKey,
    required this.onRefresh,
    required this.onWatch,
    required this.onSignIn,
    required this.onOpenCourseCenter,
    required this.onCancel,
  });

  final ClassroomLivePhase phase;
  final bool synthetic;
  final ClassroomLiveSlot? slot;
  final GlobalKey? watchButtonKey;
  final VoidCallback? onRefresh;
  final VoidCallback? onWatch;
  final VoidCallback? onSignIn;
  final VoidCallback? onOpenCourseCenter;
  final VoidCallback? onCancel;

  static const _refreshKey = ValueKey('classroom-live-refresh');
  static const _watchKey = ValueKey('classroom-live-watch');
  static const _signInKey = ValueKey('classroom-live-signin');
  static const _cancelKey = ValueKey('classroom-live-cancel');
  static const _openCenterKey = ValueKey('classroom-live-open-center');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    if (synthetic) {
      return QuietCard(
        child: Padding(
          padding: const EdgeInsets.all(AppLayout.compactCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PanelHeader(
                icon: AppIcons.mediaLibrary,
                title: '示例课程不连接学校直播',
                highContrast: policy.highContrast,
              ),
              const SizedBox(height: AppSpace.sm),
              const _PanelSubtitle(
                '合成示例课程不会访问学校网络或读取个人会话，请导入本人课表后在真实课程页查看当日直播。',
              ),
            ],
          ),
        ),
      );
    }

    return switch (phase) {
      ClassroomLivePhase.loading => _buildLoading(
        policy: policy,
        title: '正在查询今日直播',
        subtitle: '正在连接轻新课堂课程中心核对当日场次，仅支持 HTTPS 直连。',
      ),
      ClassroomLivePhase.preparing => _buildLoading(
        policy: policy,
        title: '正在核对直播权限并准备画面',
        subtitle: '正在复核本场直播权限与媒体流，请稍候。',
      ),
      ClassroomLivePhase.ready => _buildReady(context, policy: policy),
      ClassroomLivePhase.authentication => _buildAuthentication(
        context,
        policy: policy,
      ),
      ClassroomLivePhase.idle => _buildStatusCard(
        icon: AppIcons.mediaLibrary,
        title: '查看本节课堂直播',
        subtitle: '切换至此页签后可查询本人当日有权限的 HTTPS 直连直播场次。',
        highContrast: policy.highContrast,
        actions: [
          AppActionButton(
            key: _refreshKey,
            label: '查询直播',
            icon: AppIcons.refresh,
            onPressed: onRefresh,
          ),
          _openCourseCenterButton(context),
        ],
      ),
      ClassroomLivePhase.upcoming => _buildStatusCard(
        icon: AppIcons.clock,
        title: '本节直播尚未开始',
        subtitle: '今日已匹配到本课程安排，请在上课时段内重新查询。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context),
      ),
      ClassroomLivePhase.ended => _buildStatusCard(
        icon: AppIcons.mediaLibrary,
        title: '本节直播已结束',
        subtitle: '今日对应场次已下播，可切换至「录播」查看课程回放。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context),
      ),
      ClassroomLivePhase.noMatch => _buildStatusCard(
        icon: AppIcons.search,
        title: '今日暂无匹配直播',
        subtitle: '仅支持查看当日且与当前课表名称、学期和时段一致的直播场次。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context),
      ),
      ClassroomLivePhase.ambiguous => _buildStatusCard(
        icon: AppIcons.swapHorizontal,
        title: '存在多场同名直播',
        subtitle: '当前时段存在多条同名场次无法唯一确定，请打开官方课程中心手动选择。',
        highContrast: policy.highContrast,
        actions: [
          _openCourseCenterButton(context, prominent: true),
          AppActionButton(
            key: _refreshKey,
            label: '重新查询',
            icon: AppIcons.refresh,
            outlined: true,
            onPressed: onRefresh,
          ),
        ],
      ),
      ClassroomLivePhase.forbidden => _buildStatusCard(
        icon: AppIcons.info,
        title: '暂无直播观看权限',
        subtitle: '学校平台返回当前账号无本场直播观看权限。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context),
      ),
      ClassroomLivePhase.centerFailure => _buildStatusCard(
        icon: AppIcons.globe,
        title: '课程中心加载失败',
        subtitle: '轻新课堂课程中心加载失败、超时或当前客户端不兼容，请重新查询或打开官方课程中心。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context, prominentRefresh: true),
      ),
      ClassroomLivePhase.permissionFailure => _buildStatusCard(
        icon: AppIcons.info,
        title: '无法核实直播权限',
        subtitle: '未能从学校平台核实本场直播权限，暂无法确认观看资格，请重新查询或打开官方课程中心。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context, prominentRefresh: true),
      ),
      ClassroomLivePhase.scheduleFailure => _buildStatusCard(
        icon: AppIcons.calendar,
        title: '无法获取直播课时',
        subtitle: '未能获取或核对今日直播课时数据，请重新查询或打开官方课程中心查看。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context, prominentRefresh: true),
      ),
      ClassroomLivePhase.changed => _buildStatusCard(
        icon: AppIcons.refresh,
        title: '直播场次已变化',
        subtitle: '原匹配的直播场次状态或时段已发生变化，请重新查询最新安排。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context, prominentRefresh: true),
      ),
      ClassroomLivePhase.mediaFailure => _buildStatusCard(
        icon: AppIcons.mediaLibrary,
        title: '直播媒体准备失败',
        subtitle: '直播媒体流查询或播放准备失败，请重新查询后再试，或打开官方课程中心观看。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context, prominentRefresh: true),
      ),
      ClassroomLivePhase.watermarkFailure => _buildStatusCard(
        icon: AppIcons.info,
        title: '水印配置暂不可用',
        subtitle: '未能获取可用的学校直播水印配置，暂无法进入播放，请重新查询或打开官方课程中心。',
        highContrast: policy.highContrast,
        actions: _requeryActions(context, prominentRefresh: true),
      ),
      ClassroomLivePhase.unavailable => _buildStatusCard(
        icon: AppIcons.sync,
        title: '暂无法读取直播',
        subtitle: '当前网络、学校直连服务或水印/流信息暂不可用（首版暂不支持 WebVPN 直播）。',
        highContrast: policy.highContrast,
        actions: [
          AppActionButton(
            key: _refreshKey,
            label: '重试',
            icon: AppIcons.refresh,
            prominent: true,
            onPressed: onRefresh,
          ),
          _openCourseCenterButton(context),
        ],
      ),
    };
  }

  AppActionButton _openCourseCenterButton(
    BuildContext context, {
    bool prominent = false,
  }) {
    final compact =
        MediaQuery.sizeOf(context).width <= 360 &&
        MediaQuery.textScalerOf(context).scale(AppType.label) >= 22;
    return AppActionButton(
      key: _openCenterKey,
      label: '打开官方课程中心',
      icon: AppIcons.globe,
      prominent: prominent,
      outlined: !prominent,
      horizontalInset: compact ? AppSpace.sm : null,
      onPressed: onOpenCourseCenter,
    );
  }

  List<Widget> _requeryActions(
    BuildContext context, {
    bool prominentRefresh = false,
  }) => [
    AppActionButton(
      key: _refreshKey,
      label: '重新查询',
      icon: AppIcons.refresh,
      prominent: prominentRefresh,
      outlined: !prominentRefresh,
      onPressed: onRefresh,
    ),
    _openCourseCenterButton(context),
  ];

  Widget _buildLoading({
    required AppVisualPolicy policy,
    required String title,
    required String subtitle,
  }) => QuietCard(
    child: SchoolPageLoadingView(
      compact: true,
      icon: AppIcons.mediaLibrary,
      animate: !policy.reducedMotion,
      title: title,
      subtitle: subtitle,
      openSchoolButtonKey: _openCenterKey,
      openSchoolLabel: '打开官方课程中心',
      onOpenSchoolPage: onOpenCourseCenter,
      secondaryAction: AppActionButton(
        key: _cancelKey,
        label: '取消',
        icon: AppIcons.close,
        outlined: true,
        onPressed: onCancel,
      ),
    ),
  );

  Widget _buildReady(BuildContext context, {required AppVisualPolicy policy}) {
    final currentSlot = slot;
    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PanelHeader(
                    icon: AppIcons.play,
                    title: '可进入直播',
                    highContrast: policy.highContrast,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  _LiveReadyPill(highContrast: policy.highContrast),
                ],
              ),
            ),
            if (currentSlot != null) ...[
              const SizedBox(height: AppSpace.md),
              _SlotMeta(slot: currentSlot, highContrast: policy.highContrast),
            ],
            const SizedBox(height: AppSpace.md),
            const _PanelSubtitle('点击观看前会复核本场权限与学校水印配置；仅支持 HTTPS 直连观看。'),
            const SizedBox(height: AppSpace.lg),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppActionButton(
                  key: watchButtonKey ?? _watchKey,
                  label: '进入直播',
                  icon: AppIcons.play,
                  prominent: true,
                  onPressed: onWatch,
                ),
                AppActionButton(
                  key: _refreshKey,
                  label: '重新查询',
                  icon: AppIcons.refresh,
                  outlined: true,
                  onPressed: onRefresh,
                ),
                _openCourseCenterButton(context),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthentication(
    BuildContext context, {
    required AppVisualPolicy policy,
  }) {
    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PanelHeader(
                    icon: AppIcons.logOut,
                    title: '需要登录校园账号',
                    highContrast: policy.highContrast,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  const _PanelSubtitle(
                    '当前学校会话不可用，请完成官方登录后再查看当日直播（直播不会自动提交已保存密码）。',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppActionButton(
                  key: _signInKey,
                  label: '登录校园账号',
                  icon: AppIcons.logOut,
                  prominent: true,
                  onPressed: onSignIn,
                ),
                _openCourseCenterButton(context),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard({
    required AppIconData icon,
    required String title,
    required String subtitle,
    required bool highContrast,
    required List<Widget> actions,
  }) => QuietCard(
    child: Padding(
      padding: const EdgeInsets.all(AppLayout.compactCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelHeader(icon: icon, title: title, highContrast: highContrast),
          const SizedBox(height: AppSpace.sm),
          _PanelSubtitle(subtitle),
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: actions,
          ),
        ],
      ),
    ),
  );
}

/// Boosts dark-mode accent contrast on dark tinted/elevated surfaces so status
/// pills, icons and session timestamps keep WCAG AA contrast without altering
/// light mode or high-contrast fallbacks (aligned with DESIGN.md dark dock tint).
Color _liveAccent(ThemeData theme, {required bool highContrast}) {
  final colors = theme.colorScheme;
  if (highContrast) return colors.onSurface;
  if (theme.brightness == Brightness.dark) {
    return Color.lerp(colors.primary, Colors.white, .34)!;
  }
  return colors.primary;
}

/// Header row shared by every non-loading card: a rounded icon badge plus a
/// weight-600 title, matching [ClassroomConnectionCard]'s directory header.
class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.icon,
    required this.title,
    required this.highContrast,
  });

  final AppIconData icon;
  final String title;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: highContrast
                ? colors.surfaceContainerHighest
                : colors.primaryContainer.withValues(alpha: .78),
            borderRadius: BorderRadius.circular(13),
            border: highContrast ? Border.all(color: colors.outline) : null,
          ),
          child: AppIcon(
            icon,
            size: 20,
            color: _liveAccent(theme, highContrast: highContrast),
          ),
        ),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _PanelSubtitle extends StatelessWidget {
  const _PanelSubtitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.45,
      ),
    );
  }
}

/// Subtle "live is ready" status pill. The text always carries the meaning, so
/// the dot colour is decorative and the pill degrades cleanly under high
/// contrast without ever relying on colour alone.
class _LiveReadyPill extends StatelessWidget {
  const _LiveReadyPill({required this.highContrast});

  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = _liveAccent(theme, highContrast: highContrast);
    final dotColor = accent;
    final textColor = highContrast
        ? colors.onSurface
        : (theme.brightness == Brightness.dark
              ? accent
              : colors.onPrimaryContainer);
    return Align(
      alignment: Alignment.centerLeft,
      child: DecoratedBox(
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '直播已就绪',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only matched-session metadata for the ready state: the time window and,
/// when present, the teacher and room joined with a middle dot.
class _SlotMeta extends StatelessWidget {
  const _SlotMeta({required this.slot, required this.highContrast});

  final ClassroomLiveSlot slot;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final people = [
      if (slot.teacher.trim().isNotEmpty) slot.teacher.trim(),
      if (slot.room.trim().isNotEmpty) slot.room.trim(),
    ].join(' · ');
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.onSurface.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.control,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${slot.begin}–${slot.end}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: _liveAccent(theme, highContrast: highContrast),
                fontWeight: FontWeight.w600,
                fontFeatures: tabularTime,
              ),
            ),
            if (people.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                people,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
