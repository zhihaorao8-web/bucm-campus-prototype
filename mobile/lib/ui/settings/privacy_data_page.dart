import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/schedule_controller.dart';
import '../../application/school_session_controller.dart';
import '../../design/app_tokens.dart';
import '../../platform/campus_native_login.dart';
import '../common/app_controls.dart';
import '../common/app_icon_controls.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import 'settings_scaffold.dart';

/// Privacy boundary explanation and independent local cleanup confirmations.
class PrivacyDataPage extends ConsumerStatefulWidget {
  const PrivacyDataPage({
    super.key,
    required this.demo,
    required this.onScheduleCleared,
  });

  final bool demo;
  final VoidCallback onScheduleCleared;

  @override
  ConsumerState<PrivacyDataPage> createState() => _PrivacyDataPageState();
}

class _PrivacyDataPageState extends ConsumerState<PrivacyDataPage> {
  static const _teachingConsentTitle = '教务查询单独授权';

  bool _busy = false;
  bool? _hasSavedCredentials;
  bool _checkingCredentials = true;
  int _credentialRequestId = 0;
  late Future<void> _credentialCheck;
  TeachingRecoveryConsent? _teachingConsent;
  bool _checkingTeachingConsent = true;
  bool _confirmingTeachingConsent = false;
  bool _updatingTeachingConsent = false;
  int _consentRequestId = 0;
  late Future<void> _consentCheck;
  String? _logoutIssue;

  bool get _actionBusy =>
      _busy || _confirmingTeachingConsent || _updatingTeachingConsent;

  @override
  void initState() {
    super.initState();
    CampusNativeLogin.changes.addListener(_onCredentialsChanged);
    _credentialCheck = _refreshSavedCredentials();
    _consentCheck = _refreshTeachingConsent();
  }

  @override
  void dispose() {
    CampusNativeLogin.changes.removeListener(_onCredentialsChanged);
    super.dispose();
  }

  void _onCredentialsChanged() {
    if (!mounted) return;
    setState(() {
      _checkingCredentials = true;
      _checkingTeachingConsent = true;
    });
    _credentialCheck = _refreshSavedCredentials();
    _consentCheck = _refreshTeachingConsent();
  }

  Future<void> _refreshSavedCredentials() async {
    final requestId = ++_credentialRequestId;
    final expected = CampusNativeLogin.revision;
    bool? saved;
    try {
      saved = await CampusNativeLogin.hasSaved();
    } catch (_) {
      // No status receipt. Keep the independent clear action available.
    }
    if (!mounted ||
        requestId != _credentialRequestId ||
        expected != CampusNativeLogin.revision) {
      return;
    }
    setState(() {
      _hasSavedCredentials = saved;
      _checkingCredentials = false;
    });
  }

  Future<void> _refreshTeachingConsent() async {
    final requestId = ++_consentRequestId;
    final expectedRevision = CampusNativeLogin.revision;
    final expectedChange = CampusNativeLogin.changes.value;
    TeachingRecoveryConsent? consent;
    try {
      consent = await CampusNativeLogin.teachingConsent();
    } catch (_) {
      // Consent unavailable. Keep existing credential clearing independent.
    }
    if (!mounted ||
        requestId != _consentRequestId ||
        expectedRevision != CampusNativeLogin.revision ||
        expectedChange != CampusNativeLogin.changes.value) {
      return;
    }
    setState(() {
      _teachingConsent = consent;
      _checkingTeachingConsent = false;
    });
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (!mounted || _actionBusy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) showAppNotice(context, '操作未完成，原有数据保留，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm({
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

  Future<void> _clearSession() async {
    if (!await _confirm(
      title: '退出学校会话？',
      details: const [
        ('将清除', '学校网页会话、已保存的校园账号密码、教务查询授权、录播目录和本机观看进度'),
        ('会保留', '离线课表'),
      ],
      confirmLabel: '确认退出',
    )) {
      return;
    }
    await _runAction(() async {
      String? issue;
      try {
        await ref.read(schoolSessionControllerProvider).clearSession();
      } on SessionClearFailure catch (failure) {
        issue = _logoutFailure(failure);
      } catch (_) {
        issue = '无法确认学校会话是否已清除';
      }
      if (!mounted) return;
      // The credential listener queues this read behind native cleanup.
      await _credentialCheck;
      if (!mounted) return;
      if (issue == null && _hasSavedCredentials != false) {
        issue = _hasSavedCredentials == true ? '已保存的账密清理未完成' : '无法确认账密是否已清除';
      }
      setState(() {
        _logoutIssue = issue;
        if (_hasSavedCredentials == false &&
            _checkingTeachingConsent &&
            (_teachingConsent?.hasSaved ?? false)) {
          _teachingConsent = null;
        }
      });
      if (issue == null) {
        showAppNotice(context, '已清除本机学校会话');
      } else {
        showAppNotice(context, '退出未完成，部分数据可能已清除。请再次点击「退出学校会话」重试。');
      }
    });
  }

  Future<void> _clearCredentials() async {
    if (!await _confirm(
      title: '清除已保存的校园账号密码？',
      details: const [
        ('将清除', '本机加密保存的校园账号密码及关联的教务查询授权'),
        ('会保留', '当前学校会话、离线课表'),
      ],
      confirmLabel: '确认清除',
    )) {
      return;
    }
    await _runAction(() async {
      await CampusNativeLogin.clear();
      if (mounted) {
        setState(() {
          _hasSavedCredentials = false;
          _checkingCredentials = false;
          if (_checkingTeachingConsent &&
              (_teachingConsent?.hasSaved ?? false)) {
            _teachingConsent = null;
          }
        });
        showAppNotice(context, '已清除已保存的校园账号密码');
      }
    });
  }

  Future<void> _onTeachingConsentChanged(bool nextEnabled) async {
    final snapshot = _teachingConsent;
    if (!mounted ||
        _actionBusy ||
        _checkingTeachingConsent ||
        snapshot == null ||
        !snapshot.hasSaved ||
        nextEnabled == snapshot.enabled) {
      return;
    }
    final expectedRevision = CampusNativeLogin.revision;
    final expectedChange = CampusNativeLogin.changes.value;
    if (nextEnabled) {
      setState(() => _confirmingTeachingConsent = true);
      final confirmed = await _confirm(
        title: '开启教务查询单独授权？',
        details: const [
          ('适用查询', '直连考试安排、课程成绩和体测成绩。不覆盖课表导入、通用登录或 WebVPN。'),
          ('触发条件', '仅限本人前台主动直连，现有会话与学校单点登录均不可用时，使用当前已保存的校园账号密码，每次至多提交一次。'),
          ('本人验证', '短信等学校验证仍由本人完成。登录后仅准备可选学期，查询需本人点击。'),
          ('撤销授权', '关闭开关可单独撤销，保留已保存的账密。清除、替换账密或退出学校会话后需重新授权。'),
        ],
        confirmLabel: '确认授权',
      );
      if (!mounted) return;
      if (!confirmed) {
        setState(() => _confirmingTeachingConsent = false);
        return;
      }
      if (expectedRevision != CampusNativeLogin.revision ||
          expectedChange != CampusNativeLogin.changes.value ||
          !identical(_teachingConsent, snapshot)) {
        setState(() => _confirmingTeachingConsent = false);
        await _consentCheck;
        if (mounted) {
          showAppNotice(context, '已保存账密状态已变化，请确认后重试');
        }
        return;
      }
      setState(() {
        _confirmingTeachingConsent = false;
        _updatingTeachingConsent = true;
      });
    } else {
      setState(() => _updatingTeachingConsent = true);
    }

    final beforeChange = CampusNativeLogin.changes.value;
    var ok = false;
    try {
      ok = await CampusNativeLogin.setTeachingConsent(
        snapshot,
        enabled: nextEnabled,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (CampusNativeLogin.changes.value == beforeChange) {
      _consentCheck = _refreshTeachingConsent();
    }
    await _consentCheck;
    if (!mounted) return;
    setState(() => _updatingTeachingConsent = false);

    final updated = _teachingConsent;
    if (!ok) {
      if (updated == null) {
        showAppNotice(context, '操作结果未确认，请核对当前授权状态');
      } else if (!updated.hasSaved) {
        showAppNotice(context, '当前没有已保存账密，授权已关闭');
      } else if (updated.enabled == nextEnabled) {
        showAppNotice(
          context,
          nextEnabled ? '当前已开启教务查询单独授权' : '当前已关闭教务查询单独授权，已保存账密仍保留',
        );
      } else {
        showAppNotice(
          context,
          nextEnabled ? '未能开启教务查询授权，当前仍为关闭，请重试' : '未能撤销教务查询授权，当前仍为开启，请重试',
        );
      }
      return;
    }
    if (updated == null) {
      showAppNotice(context, '操作结果未确认，请核对当前授权状态');
      return;
    }
    if (!updated.hasSaved) {
      showAppNotice(context, '当前没有已保存账密，授权已关闭');
      return;
    }
    if (updated.enabled != nextEnabled) {
      showAppNotice(context, '已保存账密状态已变化，请核对当前授权状态');
      return;
    }
    if (nextEnabled) {
      showAppNotice(context, '已开启教务查询单独授权', success: true);
    } else {
      showAppNotice(context, '已撤销教务查询单独授权，已保存账密仍保留');
    }
  }

  Future<void> _clearSchedule() async {
    if (!await _confirm(
      title: '清空本地课表？',
      details: const [('将清除', '本机所有学期的课表'), ('会保留', '学校会话和已保存的校园账号密码')],
      confirmLabel: '确认清空',
      destructive: true,
    )) {
      return;
    }
    await _runAction(() async {
      await ref.read(scheduleProvider.notifier).clear();
      widget.onScheduleCleared();
      if (mounted) showAppNotice(context, '已清空本地课表');
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasCourses =
        ref.watch(scheduleProvider).asData?.value.courses.isNotEmpty ?? false;
    final colors = Theme.of(context).colorScheme;
    final actionBusy = _actionBusy;
    final canClearCredentials =
        !actionBusy && !_checkingCredentials && _hasSavedCredentials != false;
    final teachingConsent = _teachingConsent;
    final teachingConsentValue =
        (teachingConsent?.hasSaved ?? false) &&
        (teachingConsent?.enabled ?? false);
    final canToggleTeachingConsent =
        !actionBusy &&
        !_checkingTeachingConsent &&
        (teachingConsent?.hasSaved ?? false);
    final String teachingConsentSummary;
    if (_updatingTeachingConsent) {
      teachingConsentSummary = '正在保存教务查询授权状态';
    } else if (_checkingTeachingConsent) {
      teachingConsentSummary = '正在检查教务查询授权状态';
    } else if (teachingConsent == null) {
      teachingConsentSummary = '无法确认教务查询授权状态，暂不可修改';
    } else if (!teachingConsent.hasSaved) {
      teachingConsentSummary = '需先保存校园账号密码';
    } else if (teachingConsent.enabled) {
      teachingConsentSummary =
          '已开启。仅限本人前台主动连接直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，登录后仅准备学期，不覆盖课表与 WebVPN，关闭可单独撤销';
    } else {
      teachingConsentSummary =
          '已关闭。仅限本人前台主动连接直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，登录后仅准备学期，不覆盖课表与 WebVPN';
    }
    final canClearSchedule = !actionBusy && !widget.demo && hasCourses;
    Widget rowDivider() => Divider(
      height: 1,
      thickness: 0.5,
      indent: AppSpace.comfortable,
      endIndent: AppSpace.comfortable,
      color: colors.outlineVariant,
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.sm,
        AppSpace.sm,
        AppSpace.sm,
        AppSpace.control,
      ),
      child: Text(text, style: TextStyle(color: colors.onSurfaceVariant)),
    );
    return SettingsScaffold(
      title: '隐私与数据',
      children: [
        settingsGroup([
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: const Row(
              children: [
                Expanded(child: Text('默认不保存密码 · 凭据仅存本机')),
                AppInfoDisclosure(
                  label: '凭据与授权说明',
                  content:
                      '默认不保存密码；仅在本人勾选、完成学校全部验证并匹配本次服务回跳后，在本机加密保存一组账号密码，手机号登录不保存账号密码。\n'
                      '课表与凭据不会上传至开发者服务器。录播与图书馆仅在本人前台访问时按需使用，教务查询须单独授权。\n'
                      '仅限本人前台主动直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，登录后仅准备学期。关闭教务授权不会清除已保存的账号密码。',
                ),
              ],
            ),
          ),
        ]),
        heading('学校会话'),
        settingsGroup([
          AppArrowPreference(
            key: const ValueKey('privacy-clear-session'),
            title: '退出学校会话',
            summary: _logoutIssue == null
                ? '清除账密与录播数据 · 保留课表'
                : '$_logoutIssue，点此重试',
            enabled: !actionBusy,
            startAction: const AppIcon(AppIcons.logOut),
            onClick: _clearSession,
          ),
          rowDivider(),
          AppArrowPreference(
            key: const ValueKey('privacy-clear-credentials'),
            title: '清除已保存的校园账号密码',
            summary: _checkingCredentials
                ? '正在检查本机保存状态'
                : _hasSavedCredentials == null
                ? '无法确认本机保存状态，仍可单独清除账密'
                : _hasSavedCredentials == false
                ? '当前没有已保存的校园账号密码'
                : '保留学校会话与离线课表',
            enabled: canClearCredentials,
            startAction: AppIcon(
              AppIcons.close,
              color: canClearCredentials ? null : colors.onSurfaceVariant,
            ),
            onClick: _clearCredentials,
          ),
          rowDivider(),
          Semantics(
            container: true,
            excludeSemantics: true,
            label: '$_teachingConsentTitle\n$teachingConsentSummary',
            toggled: teachingConsentValue,
            enabled: canToggleTeachingConsent,
            onTap: canToggleTeachingConsent
                ? () => _onTeachingConsentChanged(!teachingConsentValue)
                : null,
            child: MiuixSwitchPreference(
              key: const ValueKey('privacy-teaching-consent'),
              title: _teachingConsentTitle,
              summary:
                  !_checkingTeachingConsent &&
                      !_updatingTeachingConsent &&
                      (teachingConsent?.hasSaved ?? false)
                  ? (teachingConsentValue ? '已开启 · 关闭仅撤销授权' : '已关闭 · 仅限前台直连')
                  : teachingConsentSummary,
              startAction: AppIcon(
                AppIcons.sliders,
                color: canToggleTeachingConsent
                    ? null
                    : colors.onSurfaceVariant,
              ),
              value: teachingConsentValue,
              enabled: canToggleTeachingConsent,
              onChanged: _onTeachingConsentChanged,
            ),
          ),
        ]),
        heading('本地数据'),
        settingsGroup([
          AppArrowPreference(
            key: const ValueKey('privacy-clear-schedule'),
            title: '清空本地课表',
            summary: widget.demo
                ? '退出示例后可管理本人本地课表'
                : hasCourses
                ? '全部学期 · 保留学校会话'
                : '当前没有已保存的本地课表',
            destructive: true,
            enabled: canClearSchedule,
            startAction: AppIcon(
              AppIcons.trash,
              color: canClearSchedule ? colors.error : colors.onSurfaceVariant,
            ),
            onClick: _clearSchedule,
          ),
        ]),
      ],
    );
  }
}
