import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/library_seat_queries.dart';
import '../../design/app_tokens.dart';
import '../../design/app_semantic_colors.dart';
import '../common/app_inline_alert.dart';
import '../../domain/library_seats.dart';
import '../../domain/schedule.dart';
import '../../platform/library_seat_reader.dart';
import '../common/acrylic_surface.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';
import '../common/course_surface.dart';
import 'library_seat_time.dart';

class LibrarySeatStatusCard extends StatelessWidget {
  const LibrarySeatStatusCard({
    super.key,
    required this.title,
    required this.detail,
    required this.actions,
    this.isError = false,
  });
  final String title;
  final String detail;
  final List<Widget> actions;
  final bool isError;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: isError ? colors.error : colors.primary,
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              detail,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.md),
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
}

class LibraryEmbeddedNotice extends StatelessWidget {
  const LibraryEmbeddedNotice({
    super.key,
    required this.contentInsets,
    required this.scrollController,
    required this.title,
    required this.detail,
    this.actions = const [],
  });
  final EdgeInsets? contentInsets;
  final ScrollController? scrollController;
  final String title;
  final String detail;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final insets = contentInsets ?? EdgeInsets.zero;
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return CustomScrollView(
      key: const PageStorageKey('library-tab-page'),
      controller: scrollController,
      slivers: [
        PinnedHeaderSliver(child: SizedBox(height: insets.top)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg + insets.left,
            AppSpace.md,
            AppSpace.lg + insets.right,
            insets.bottom + AppSpace.xxl,
          ),
          sliver: SliverList.list(
            children: [
              if (actions.isNotEmpty)
                LibrarySeatStatusCard(
                  title: title,
                  detail: detail,
                  actions: actions,
                )
              else
                QuietCard(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class LibrarySubmissionCard extends StatelessWidget {
  const LibrarySubmissionCard({
    super.key,
    required this.state,
    required this.busy,
    required this.openBookingsFor,
    required this.clearSubmission,
    required this.openOfficial,
    required this.loadSeats,
    required this.authenticate,
  });
  final LibrarySubmissionState state;
  final bool busy;
  final void Function(DateTime, {bool reload}) openBookingsFor;
  final VoidCallback clearSubmission;
  final VoidCallback openOfficial;
  final Future<void> Function() loadSeats;
  final VoidCallback authenticate;
  @override
  Widget build(BuildContext context) {
    final request = state.request;
    switch (state.kind) {
      case LibrarySubmissionKind.confirmed:
        final booking = state.booking!;
        final labels = libraryBookingStatusLabels(booking.status);
        final statusText = labels.isEmpty ? '已登记' : labels.join(' · ');
        return LibrarySeatStatusCard(
          title: '预约已核对',
          detail:
              '${booking.room.isEmpty ? booking.seat : '${booking.room} · ${booking.seat}'}'
              '（${booking.begin} 至 ${booking.end}）\n状态：$statusText · 预约编号 ${booking.id}',
          actions: [
            AppActionButton(
              label: '查看“我的预约”',
              icon: AppIcons.chevronRight,
              onPressed: busy
                  ? null
                  : () => openBookingsFor(request.date, reload: false),
            ),
            AppActionButton(
              label: '继续浏览座位',
              icon: AppIcons.refresh,
              outlined: true,
              onPressed: busy ? null : clearSubmission,
            ),
          ],
        );
      case LibrarySubmissionKind.submittedUnverified:
      case LibrarySubmissionKind.uncertain:
        final accepted =
            state.kind == LibrarySubmissionKind.submittedUnverified;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppInlineAlert(
              tone: AppTone.warning,
              liveRegion: true,
              title: accepted ? '申请已提交，待核对' : '提交结果未确认',
              message: !accepted
                  ? '未自动重发 · 请核对「我的预约」'
                  : state.bookingId.isEmpty
                  ? '未自动重发 · 请查看「我的预约」'
                  : '编号 ${state.bookingId} · 未自动重发',
            ),
            const SizedBox(height: AppSpace.md),
            AppActionButton(
              label: '查看我的预约',
              icon: AppIcons.chevronRight,
              prominent: true,
              onPressed: busy ? null : () => openBookingsFor(request.date),
            ),
            const SizedBox(height: AppSpace.sm),
            AppActionButton(
              label: '打开学校预约网页',
              icon: AppIcons.globe,
              outlined: true,
              onPressed: busy ? null : openOfficial,
            ),
          ],
        );
      case LibrarySubmissionKind.availabilityChanged:
        return LibrarySeatStatusCard(
          title: '余位已变化，未提交',
          detail: '已刷新座位列表',
          isError: true,
          actions: [
            AppActionButton(
              label: '关闭提示',
              icon: AppIcons.check,
              outlined: true,
              onPressed: clearSubmission,
            ),
          ],
        );
      case LibrarySubmissionKind.rejected:
        return LibrarySeatStatusCard(
          title: '学校未受理预约',
          detail: state.message.isEmpty ? '未自动重发' : '${state.message} · 未自动重发',
          isError: true,
          actions: [
            AppActionButton(
              label: '去“我的预约”确认',
              icon: AppIcons.chevronRight,
              outlined: true,
              onPressed: busy ? null : () => openBookingsFor(request.date),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
              ),
              onPressed: clearSubmission,
              child: const Text('关闭'),
            ),
          ],
        );
      case LibrarySubmissionKind.webRequired:
        final reasonText = switch (state.reason) {
          'captcha' => '当前学校系统启用了预约验证码',
          'notice' => '当前区域要求确认预约须知',
          'theme' => '当前区域要求填写预约主题',
          'memo' => '当前区域要求填写预约备注',
          _ => '当前学校规则要求在官方网页确认步骤',
        };
        return LibrarySeatStatusCard(
          title: '需要前往学校网页完成确认',
          detail: '$reasonText，请打开学校预约网页继续操作；原生端尚未发送写入请求。',
          actions: [
            AppActionButton(
              label: '打开学校预约网页',
              icon: AppIcons.chevronRight,
              onPressed: busy ? null : openOfficial,
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
              ),
              onPressed: clearSubmission,
              child: const Text('关闭'),
            ),
          ],
        );
      case LibrarySubmissionKind.precheckFailed:
        return LibrarySeatStatusCard(
          title: '未完成提交前核验，已停止提交',
          detail: '未能读取学校最新余位或规则配置，本次尚未发送预约请求。请检查网络后重试，或打开学校预约网页查看。',
          isError: true,
          actions: [
            AppActionButton(
              label: '刷新座位',
              icon: AppIcons.refresh,
              onPressed: busy
                  ? null
                  : () {
                      clearSubmission();
                      unawaited(loadSeats());
                    },
            ),
            AppActionButton(
              label: '打开学校预约网页',
              icon: AppIcons.chevronRight,
              outlined: true,
              onPressed: busy ? null : openOfficial,
            ),
          ],
        );
      case LibrarySubmissionKind.authInterrupted:
        return LibrarySeatStatusCard(
          title: '登录状态已中断，已停止本次提交',
          detail: '学校认证已过期或中断，已清空当前数据。请重新登录后先核对“我的预约”与座位状态；系统不会自动重发写请求。',
          actions: [
            AppActionButton(
              label: '登录校园账号',
              icon: AppIcons.chevronRight,
              onPressed: busy ? null : authenticate,
            ),
          ],
        );
    }
  }
}

class LibrarySelectedSeatCapsule extends StatelessWidget {
  const LibrarySelectedSeatCapsule({
    super.key,
    required this.seat,
    required this.start,
    required this.end,
    required this.area,
    required this.date,
    required this.busy,
    required this.clear,
    required this.confirm,
  });
  final LibrarySeat seat;
  final TimeOfDay start;
  final TimeOfDay end;
  final LibraryArea? area;
  final DateTime date;
  final bool busy;
  final VoidCallback clear;
  final VoidCallback confirm;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final duration = formatLibraryDuration(
      libraryTimeMinutes(end) - libraryTimeMinutes(start),
    );
    final stacked =
        MediaQuery.sizeOf(context).width <= 360 ||
        MediaQuery.textScalerOf(context).scale(AppType.body) >
            AppType.body * 1.3;
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurface,
      fontFeatures: tabularTime,
    );
    final summary = Column(
      key: ValueKey((seat.id, date, start, end)),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          area == null ? seat.label : '${area!.name} · ${seat.label}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontFeatures: tabularTime,
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          children: [
            Text(isoDate(date), style: detailStyle),
            Text(
              '${formatLibraryTime(start)}–${formatLibraryTime(end)}',
              style: detailStyle,
            ),
            Text(duration, style: detailStyle),
          ],
        ),
      ],
    );
    final details = Row(
      children: [
        Expanded(
          child: MediaQuery.disableAnimationsOf(context)
              ? summary
              : AnimatedSwitcher(
                  duration: AppMotion.popoverExit,
                  switchInCurve: AppMotion.fluidCurve,
                  switchOutCurve: AppMotion.fluidCurve,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      for (final old in previous) ExcludeSemantics(child: old),
                      ?current,
                    ],
                  ),
                  child: summary,
                ),
        ),
        IconButton(
          tooltip: '清除选择',
          constraints: const BoxConstraints.tightFor(
            width: AppLayout.minTap,
            height: AppLayout.minTap,
          ),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.standard,
          icon: const AppIcon(AppIcons.close, size: AppControl.icon),
          onPressed: busy ? null : clear,
        ),
      ],
    );
    final action = FilledButton(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
      ),
      onPressed: busy ? null : confirm,
      child: const Text('核对预约'),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: AcrylicSurface(
          key: const ValueKey('library-selected-capsule'),
          radius: AppRadius.card,
          blurKey: const ValueKey('library-selected-blur'),
          liquidGlass: true,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: stacked
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      details,
                      const SizedBox(height: AppSpace.sm),
                      action,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: details),
                      const SizedBox(width: AppSpace.xs),
                      action,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class LibraryCancellationCard extends StatelessWidget {
  const LibraryCancellationCard({
    super.key,
    required this.result,
    required this.needsLogin,
    required this.busy,
    required this.loading,
    required this.loadBookings,
    required this.authenticate,
    required this.openOfficial,
  });
  final LibraryCancellationState result;
  final bool needsLogin;
  final bool busy;
  final bool loading;
  final VoidCallback loadBookings;
  final VoidCallback authenticate;
  final VoidCallback openOfficial;
  @override
  Widget build(BuildContext context) {
    final (title, detail) = switch (result.status) {
      LibraryWriteStatus.ok when result.removed => (
        '取消已核对',
        '学校接受了取消请求，已从当前预约列表移除。',
      ),
      LibraryWriteStatus.ok => ('学校已接受取消请求', '请刷新预约列表或到学校网页核对最终状态。'),
      LibraryWriteStatus.notEligible => (
        '当前无法取消',
        '预约可能已开始、已结束、发生变更或不属于当前账号。请刷新后查看。',
      ),
      LibraryWriteStatus.rejected => ('学校拒绝取消', '请到学校网页查看该预约的状态和适用规则。'),
      LibraryWriteStatus.webRequired => ('请在学校网页办理', '此预约需要在学校网页确认取消。'),
      LibraryWriteStatus.precheckFailed => ('取消未提交', '未能读取最新预约。请刷新列表后再确认。'),
      LibraryWriteStatus.login => ('学校会话已失效', '重新登录后请先查看预约状态。应用不会自动重发。'),
      LibraryWriteStatus.uncertain => ('取消结果待核对', '暂未收到学校的明确答复。请先查单。应用不会自动重发。'),
    };
    return LibrarySeatStatusCard(
      title: title,
      detail: needsLogin ? detail : [result.booking.seat, detail].join(' · '),
      isError: result.status != LibraryWriteStatus.ok,
      actions: [
        if (!needsLogin)
          AppActionButton(
            label: '核对预约',
            icon: AppIcons.refresh,
            onPressed: busy || loading ? null : loadBookings,
          ),
        AppActionButton(
          label: needsLogin ? '登录校园账号' : '打开学校预约网页',
          icon: AppIcons.chevronRight,
          outlined: true,
          onPressed: busy ? null : (needsLogin ? authenticate : openOfficial),
        ),
      ],
    );
  }
}

class LibrarySessionReuseFailureCard extends StatelessWidget {
  const LibrarySessionReuseFailureCard({
    super.key,
    required this.result,
    required this.hasPendingWriteVerification,
    required this.busy,
    required this.loading,
    required this.onRetry,
    required this.onManualLogin,
    required this.onOpenOfficial,
  });

  final LibraryReuseResult result;
  final bool hasPendingWriteVerification;
  final bool busy;
  final bool loading;
  final VoidCallback onRetry;
  final VoidCallback onManualLogin;
  final VoidCallback onOpenOfficial;

  @override
  Widget build(BuildContext context) {
    final (title, detail) = switch (result) {
      LibraryReuseResult.network => (
        '网络连接异常',
        hasPendingWriteVerification
            ? '当前无法连接图书馆服务，请确认已接入校园网后重试核对预约；系统不会自动重发写请求。'
            : '当前无法连接图书馆服务，请确认已接入校园网后重试；原操作内容已保留，未触发自动登录。',
      ),
      LibraryReuseResult.timeout => (
        '会话检查超时',
        hasPendingWriteVerification
            ? '学校页面响应较慢，本次检查已停止。请稍后重试核对预约，或手动登录；系统不会自动重发写请求。'
            : '学校页面响应较慢，本次检查已停止并保留原操作上下文。可稍后重试，或手动登录。',
      ),
      LibraryReuseResult.unavailable => (
        '图书馆服务暂不可用',
        hasPendingWriteVerification
            ? '学校预约服务暂时不可用，已停止自动登录。可稍后重试核对预约，或打开学校预约网页；系统不会自动重发写请求。'
            : '学校预约服务暂时不可用，已停止自动登录并保留原操作上下文。可稍后重试，或打开学校预约网页。',
      ),
      LibraryReuseResult.forbidden => (
        '当前账号暂无访问权限',
        hasPendingWriteVerification
            ? '学校平台拒绝了本次访问，未触发自动登录。可手动登录或打开学校预约网页核对预约；系统不会自动重发写请求。'
            : '学校平台拒绝了本次访问，未触发自动登录。可手动登录确认账号，或打开学校预约网页查看权限。',
      ),
      LibraryReuseResult.unknown ||
      LibraryReuseResult.ready ||
      LibraryReuseResult.authentication ||
      LibraryReuseResult.cancelled => (
        '页面状态暂无法确认',
        hasPendingWriteVerification
            ? '学校返回了未识别的跳转或页面内容，未触发自动登录。可重试核对、手动登录或打开学校预约网页；系统不会自动重发写请求。'
            : '学校返回了未识别的跳转或页面内容，未触发自动登录。可重试检查、手动登录或打开学校预约网页。',
      ),
    };
    return LibrarySeatStatusCard(
      key: const ValueKey('library-reuse-failure-card'),
      title: title,
      detail: detail,
      isError: true,
      actions: [
        AppActionButton(
          key: const ValueKey('library-reuse-retry-button'),
          label: hasPendingWriteVerification ? '重试核对' : '重试检查',
          icon: AppIcons.refresh,
          onPressed: busy || loading ? null : onRetry,
        ),
        AppActionButton(
          key: const ValueKey('library-manual-login-button'),
          label: '手动登录',
          icon: AppIcons.chevronRight,
          outlined: true,
          onPressed: busy || loading ? null : onManualLogin,
        ),
        AppActionButton(
          key: const ValueKey('library-reuse-official-button'),
          label: '打开学校预约网页',
          icon: AppIcons.globe,
          outlined: true,
          onPressed: busy ? null : onOpenOfficial,
        ),
      ],
    );
  }
}

class LibraryCampusNetworkNotice extends StatelessWidget {
  const LibraryCampusNetworkNotice({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return CourseSurface(
      key: const ValueKey('library-campus-network-notice'),
      dense: true,
      radius: AppRadius.input,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: AppIcon(AppIcons.info, size: 16, color: colors.primary),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                '图书馆座位查询功能目前仅在校园网环境下开放',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LibraryEmptySeatCard extends StatelessWidget {
  const LibraryEmptySeatCard({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onPressed,
  });
  final String message, actionLabel;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QuietCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton(onPressed: onPressed, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
