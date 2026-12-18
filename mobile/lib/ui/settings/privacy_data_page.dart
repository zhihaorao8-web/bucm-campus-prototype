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
    required String detail,
    required String confirmLabel,
    bool destructive = false,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(detail)),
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
      detail: '将清除学校网页会话、已保存的校园账号密码、已导入的录播目录和本机观看进度，离线课表继续保留。',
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
      detail: '将删除本机加密保存的校园账号密码，不会退出当前学校会话，也不会删除离线课表。',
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
        detail:
            '仅限本人在前台直连查询考试安排、课程成绩和体测成绩时使用当前已保存的校园账号密码，每次至多提交一次，短信等学校验证仍由本人完成，不覆盖课表导入、通用登录或 WebVPN。\n\n'
            '当前阶段仅保存授权状态，尚未接入教务自动登录。清除、替换已保存账密或退出学校会话后需重新授权，可随时关闭单独撤销。',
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
          nextEnabled ? '当前已保存教务查询授权，尚未接入自动登录' : '当前已关闭教务查询单独授权，已保存账密仍保留',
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
      showAppNotice(context, '已保存教务查询授权，当前尚未接入自动登录', success: true);
    } else {
      showAppNotice(context, '已撤销教务查询单独授权，已保存账密仍保留');
    }
  }

  Future<void> _clearSchedule() async {
    if (!await _confirm(
      title: '清空本地课表？',
      detail: '将删除本机保存的所有学期课程。之后可以重新从学校导入，不会退出学校会话。',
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
      teachingConsentSummary = '需先勾选保存校园账号密码，才可为考试安排、课程成绩和体测直连查询单独授权';
    } else if (teachingConsent.enabled) {
      teachingConsentSummary =
          '已保存授权（尚未接入自动登录）。仅限本人前台直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，不覆盖课表与 WebVPN，关闭可单独撤销';
    } else {
      teachingConsentSummary =
          '已关闭。仅限本人前台直连考试安排、课程成绩和体测查询，每次至多提交一次，验证由本人完成，不覆盖课表与 WebVPN，当前仅保存授权，暂不触发自动登录';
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
            padding: const EdgeInsets.all(AppSpace.comfortable),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: AppIcon(
                        AppIcons.info,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Text(
                        '凭据与本地数据',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                const Text(
                  '勾选「保存账号密码」并完成学校全部验证后，账号密码才会加密保存在本机。课表与凭据不会上传。',
                  style: TextStyle(fontSize: AppType.body, height: 1.5),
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
                ? '保留离线课表，清除录播目录、本机观看进度与已保存账密'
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
                : '仅清除本机加密保存的账密，保留当前学校会话与离线课表',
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
              summary: teachingConsentSummary,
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
                ? '删除所有学期的本地课程，不影响学校会话'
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
