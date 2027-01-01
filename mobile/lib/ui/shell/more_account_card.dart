import 'package:flutter/material.dart';
import '../../design/app_palette.dart';
import '../../design/app_tokens.dart';
import '../common/acrylic_surface.dart';
import '../common/app_icons.dart';
import '../common/app_theme.dart';

class MoreAccountCard extends StatelessWidget {
  const MoreAccountCard({
    super.key,
    required this.signedIn,
    required this.onPressed,
  });

  final bool signedIn;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final defaultLight =
        !contrast &&
        colors.primaryContainer == AppPalette.primaryContainerLight;
    final statusColor = contrast
        ? colors.onSurface
        : signedIn
        ? AppColors.courseInk(context, 2)
        : colors.onSurfaceVariant;
    final style = FilledButton.styleFrom(
      minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: AppType.body,
        fontWeight: FontWeight.w500,
      ),
      foregroundColor: signedIn
          ? (defaultLight ? AppPalette.courseInk[3] : colors.onErrorContainer)
          : colors.onPrimary,
      backgroundColor: signedIn
          ? (defaultLight ? AppPalette.courseLight[3] : colors.errorContainer)
          : (defaultLight ? AppPalette.moreLogin : colors.primary),
    );
    return AcrylicSurface(
      liquidGlass: true,
      blurKey: const ValueKey('more-account-blur'),
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.focusInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 60,
                  child: signedIn
                      ? const ClipOval(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: AppPalette.moreAvatar,
                              ),
                            ),
                            child: CustomPaint(painter: _AvatarPainter()),
                          ),
                        )
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.primaryContainer,
                          ),
                          child: Center(
                            child: AppIcon(
                              AppIcons.globe,
                              size: 31.2,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '校园账号',
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 21,
                          height: 1.32,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: signedIn || contrast
                                  ? statusColor
                                  : colors.outline,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              signedIn ? '已登录' : '未登录',
                              style: TextStyle(
                                color: statusColor,
                                fontSize: AppType.label,
                                height: 1.32,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.comfortable),
            if (signedIn)
              FilledButton.icon(
                key: const ValueKey('more-campus-logout'),
                style: style,
                onPressed: onPressed,
                icon: const AppIcon(AppIcons.logOut, size: 20),
                label: const Text('退出登录'),
              )
            else
              FilledButton(
                key: const ValueKey('more-campus-login'),
                style: style,
                onPressed: onPressed,
                child: const Text('登录校园账号'),
              ),
          ],
        ),
      ),
    );
  }
}

// Local, anonymous silhouette in the design's 100-unit coordinate system.
class _AvatarPainter extends CustomPainter {
  const _AvatarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawCircle(const Offset(50, 36), 18, paint);
    canvas.drawPath(
      Path()
        ..moveTo(14, 96)
        ..cubicTo(14, 72, 28, 61, 50, 61)
        ..cubicTo(72, 61, 86, 72, 86, 96)
        ..quadraticBezierTo(50, 118, 14, 96)
        ..close(),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AvatarPainter oldDelegate) => false;
}
