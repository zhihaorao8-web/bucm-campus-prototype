import 'package:flutter/material.dart';

import '../../application/school_session_controller.dart';
import '../../design/app_tokens.dart';
import '../../platform/campus_native_login.dart';

Future<bool> confirmPrivacyAction(
  BuildContext context, {
  required String title,
  required List<(String, String)> details,
  required String confirmLabel,
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, (label, value)) in details.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpace.lg),
              Semantics(
                header: true,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(value),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            style: destructive
                ? TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> confirmSchoolLogout(BuildContext context) => confirmPrivacyAction(
  context,
  title: '退出学校会话？',
  details: const [
    ('将清除', '学校网页会话、已保存的校园账号密码、教务查询授权、录播目录和本机观看进度'),
    ('会保留', '离线课表'),
  ],
  confirmLabel: '确认退出',
);

String _logoutFailure(SessionClearFailure failure) {
  final items = [
    if (!failure.libraryCleared) '录播目录',
    if (!failure.progressCleared) '观看进度',
    if (failure.native == NativeSessionClear.credentialsFailed) '已保存的账密',
    if (failure.native == NativeSessionClear.webViewFailed) '网页会话',
  ];
  if (failure.native == NativeSessionClear.unknown) {
    return items.isEmpty ? '无法确认学校会话是否已清除' : '退出和录播数据清理未完成';
  }
  return '${items.join('、')}清理未完成';
}

/// Both entry points wait for native cleanup and check its credential receipt.
/// Privacy already has a queued refresh, so it can share the same read.
Future<String?> clearSchoolSessionVerified(
  SchoolSessionController controller, {
  Future<bool?> Function()? savedStatus,
}) async {
  String? issue;
  try {
    await controller.clearSession();
  } on SessionClearFailure catch (failure) {
    issue = _logoutFailure(failure);
  } catch (_) {
    issue = '无法确认学校会话是否已清除';
  }
  bool? saved;
  try {
    saved = await (savedStatus == null
        ? CampusNativeLogin.hasSaved()
        : savedStatus());
  } catch (_) {
    // No reliable status receipt. Do not report a successful logout.
  }
  if (issue != null) return issue;
  return switch (saved) {
    true => '已保存的账密清理未完成',
    false => null,
    null => '无法确认账密是否已清除',
  };
}
