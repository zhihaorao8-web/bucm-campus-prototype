import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/appearance_controller.dart';
import '../config/network_policy.dart';
import '../design/app_tokens.dart';
import '../domain/teaching_exam.dart';
import '../platform/campus_login_navigation.dart';
import '../platform/school_adapter.dart';
import '../platform/teaching_exam_session.dart';
import '../platform/teaching_query_session.dart';
import '../platform/webview_identity.dart';
import 'app_controls.dart';
import 'app_icons.dart';
import 'app_theme.dart';
import 'campus_login_page.dart';
import 'course_surface.dart';
import 'school_loading_view.dart';
import 'settings_scaffold.dart';
import 'visual_policy.dart';

typedef TeachingExamSessionFactory = TeachingExamSession Function();
typedef TeachingExamLoginOpener =
    Future<bool> Function(
      BuildContext context, {
      required CampusLoginTarget target,
      required String reason,
    });
typedef TeachingExamOfficialPageBuilder =
    Widget Function(
      BuildContext context,
      TeachingExamSession session,
      CampusLoginTarget target,
    );

/// Read-only undergraduate final exam query page backed by [TeachingExamSession].
/// Never triggers automatic queries or persists school records.
class TeachingExamPage extends ConsumerStatefulWidget {
  const TeachingExamPage({
    super.key,
    this.demo = false,
    this.onExitDemo,
    this.sessionFactory,
    this.loginOpener,
    this.officialPageBuilder,
    this.autoConnect = true,
  });

  final bool demo;
  final VoidCallback? onExitDemo;
  final TeachingExamSessionFactory? sessionFactory;
  final TeachingExamLoginOpener? loginOpener;
  final TeachingExamOfficialPageBuilder? officialPageBuilder;
  final bool autoConnect;

  @override
  ConsumerState<TeachingExamPage> createState() => _TeachingExamPageState();
}

class _TeachingExamPageState extends ConsumerState<TeachingExamPage> {
  TeachingExamSession? _session;
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  String? _selectedTerm;
  String? _displayedResultTerm;
  bool _connecting = false;
  bool _querying = false;
  bool _openingLogin = false;
  bool _openingOfficial = false;
  int _connectToken = 0;
  int _queryToken = 0;
  int _actionToken = 0;

  bool get _canRunSession =>
      widget.sessionFactory != null ||
      defaultTargetPlatform == TargetPlatform.android;

  bool get _isLoading =>
      _connecting ||
      _querying ||
      _session?.status == TeachingExamStatus.loading;

  bool get _isBusy => _isLoading || _openingLogin || _openingOfficial;

  TeachingExamStatus get _effectiveStatus {
    final session = _session;
    if (session == null) return TeachingExamStatus.idle;
    if (_isLoading) return TeachingExamStatus.loading;
    final status = session.status;
    if (status == TeachingExamStatus.results ||
        status == TeachingExamStatus.empty) {
      final sessionTerm = session.selectedTerm;
      if (_displayedResultTerm == null ||
          _displayedResultTerm != _selectedTerm ||
          (sessionTerm != null && sessionTerm != _selectedTerm)) {
        return TeachingExamStatus.ready;
      }
    }
    return status;
  }

  @override
  void initState() {
    super.initState();
    SchoolAdapter.sessionChanges.addListener(_onSchoolSessionChanged);
    if (!widget.demo && _canRunSession) {
      _initSession(scheduleConnect: widget.autoConnect);
    }
  }

  @override
  void didUpdateWidget(covariant TeachingExamPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.demo && !widget.demo && _session == null && _canRunSession) {
      _initSession(scheduleConnect: widget.autoConnect);
    } else if (!oldWidget.demo && widget.demo && _session != null) {
      _disposeSession();
    }
  }

  void _initSession({required bool scheduleConnect}) {
    final session = (widget.sessionFactory ?? TeachingExamSession.new)();
    _session = session;
    _target =
        session.target == CampusLoginTarget.vpn ||
            session.target == CampusLoginTarget.teaching
        ? session.target
        : CampusLoginTarget.teaching;
    session.addListener(_onSessionChanged);
    _syncFromSession(bindResult: true);
    if (scheduleConnect && session.status == TeachingExamStatus.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.demo || !identical(_session, session)) return;
        if (session.status == TeachingExamStatus.idle && !_isBusy) {
          unawaited(_connect(_target));
        }
      });
    }
  }

  void _disposeSession() {
    _connectToken++;
    _queryToken++;
    _actionToken++;
    _connecting = false;
    _querying = false;
    _openingLogin = false;
    _openingOfficial = false;
    _selectedTerm = null;
    _displayedResultTerm = null;
    final session = _session;
    _session = null;
    if (session != null) {
      session.removeListener(_onSessionChanged);
      session.dispose();
    }
  }

  @override
  void dispose() {
    SchoolAdapter.sessionChanges.removeListener(_onSchoolSessionChanged);
    _disposeSession();
    super.dispose();
  }

  void _onSchoolSessionChanged() {
    _connectToken++;
    _queryToken++;
    _actionToken++;
    _connecting = false;
    _querying = false;
    _selectedTerm = null;
    _displayedResultTerm = null;
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (!mounted || _session == null) return;
    _syncFromSession(
      bindResult:
          !_connecting && !_querying && !_openingLogin && !_openingOfficial,
    );
    setState(() {});
  }

  void _syncFromSession({bool bindResult = false, String? queriedTerm}) {
    final session = _session;
    if (session == null) return;
    final status = session.status;
    final terms = session.terms;
    final sessionTerm = session.selectedTerm;

    if (session.target == CampusLoginTarget.teaching ||
        session.target == CampusLoginTarget.vpn) {
      _target = session.target;
    }

    switch (status) {
      case TeachingExamStatus.ready:
        _displayedResultTerm = null;
        if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : (terms.isNotEmpty ? terms.first : null);
        }
      case TeachingExamStatus.results:
      case TeachingExamStatus.empty:
        if (sessionTerm != null && terms.contains(sessionTerm)) {
          _selectedTerm ??= sessionTerm;
        }
        if (bindResult &&
            _selectedTerm != null &&
            (queriedTerm == null || queriedTerm == _selectedTerm) &&
            (sessionTerm == null || sessionTerm == _selectedTerm)) {
          _displayedResultTerm = _selectedTerm;
        } else if (sessionTerm != null &&
            _selectedTerm != null &&
            sessionTerm != _selectedTerm) {
          _displayedResultTerm = null;
        }
      case TeachingExamStatus.idle:
      case TeachingExamStatus.loading:
      case TeachingExamStatus.login:
      case TeachingExamStatus.unavailable:
      case TeachingExamStatus.unsupported:
        _displayedResultTerm = null;
        if (terms.isEmpty) {
          _selectedTerm = null;
        } else if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : terms.first;
        }
    }
  }

  Future<void> _connect(CampusLoginTarget target) async {
    final session = _session;
    if (!mounted || widget.demo || session == null) return;
    final token = ++_connectToken;
    _queryToken++;
    setState(() {
      _target = target;
      _selectedTerm = null;
      _displayedResultTerm = null;
      _connecting = true;
      _querying = false;
    });
    try {
      await session.connect(target);
    } finally {
      if (mounted && token == _connectToken && identical(_session, session)) {
        _connecting = false;
        _syncFromSession();
        setState(() {});
      }
    }
  }

  void _selectTarget(CampusLoginTarget target) {
    if (target == _target ||
        _querying ||
        _openingLogin ||
        _openingOfficial ||
        widget.demo ||
        _session == null) {
      return;
    }
    unawaited(_connect(target));
  }

  void _selectTerm(String term) {
    if (term == _selectedTerm) return;
    setState(() {
      _selectedTerm = term;
      _displayedResultTerm = null;
    });
  }

  Future<void> _pickTerm() async {
    final session = _session;
    if (_isBusy ||
        session == null ||
        session.status == TeachingExamStatus.login ||
        session.terms.isEmpty) {
      return;
    }
    final picked = await showTeachingTermSheet(
      context,
      terms: session.terms,
      selected: _selectedTerm,
    );
    if (!mounted || picked == null) return;
    _selectTerm(picked);
  }

  Future<void> _querySelectedTerm() async {
    final session = _session;
    final term = _selectedTerm;
    if (_isBusy ||
        session == null ||
        term == null ||
        session.status == TeachingExamStatus.login ||
        !session.terms.contains(term)) {
      return;
    }
    final token = ++_queryToken;
    setState(() {
      _querying = true;
      _displayedResultTerm = null;
    });
    try {
      await session.query(term);
    } finally {
      if (mounted && token == _queryToken && identical(_session, session)) {
        _querying = false;
        _syncFromSession(bindResult: true, queriedTerm: term);
        setState(() {});
      }
    }
  }

  void _cancel() {
    final session = _session;
    if (session == null) return;
    _connectToken++;
    _queryToken++;
    setState(() {
      _connecting = false;
      _querying = false;
      _displayedResultTerm = null;
    });
    session.cancel();
  }

  Future<void> _openLogin() async {
    final session = _session;
    if (!mounted ||
        widget.demo ||
        session == null ||
        _openingLogin ||
        _openingOfficial) {
      return;
    }
    if (_isLoading) _cancel();
    final target = _target;
    final revision = SchoolAdapter.sessionChanges.value;
    final action = ++_actionToken;
    setState(() {
      _openingLogin = true;
      _displayedResultTerm = null;
    });
    var available = false;
    try {
      available =
          await (widget.loginOpener?.call(
                context,
                target: target,
                reason: '登录后返回期末考试查询',
              ) ??
              openCampusLogin(
                context,
                target: target,
                reason: '登录后返回期末考试查询',
              ));
    } finally {
      if (mounted) setState(() => _openingLogin = false);
    }
    if (!mounted ||
        action != _actionToken ||
        revision != SchoolAdapter.sessionChanges.value) {
      return;
    }
    if (!available) {
      showAppNotice(context, '已取消登录，未发起考试查询');
      return;
    }
    showAppNotice(context, '校园账号登录成功，正在准备可选学期', success: true);
    await _connect(target);
  }

  Future<void> _openOfficialPage() async {
    final session = _session;
    if (!mounted ||
        widget.demo ||
        session == null ||
        _openingOfficial ||
        _openingLogin) {
      return;
    }
    final target = _target;
    final revision = SchoolAdapter.sessionChanges.value;
    final action = ++_actionToken;
    _connectToken++;
    _queryToken++;
    setState(() {
      _openingOfficial = true;
      _connecting = false;
      _querying = false;
      _displayedResultTerm = null;
    });
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (routeContext) =>
              widget.officialPageBuilder?.call(routeContext, session, target) ??
              TeachingExamOfficialPage(session: session, target: target),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingOfficial = false);
    }
    if (!mounted ||
        action != _actionToken ||
        revision != SchoolAdapter.sessionChanges.value) {
      return;
    }
    setState(() {
      _selectedTerm = null;
      _displayedResultTerm = null;
    });
    await _connect(target);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.demo) {
      return SettingsScaffold(
        title: '期末考试查询',
        children: [
          TeachingQueryNoticeCard(
            cardKey: const ValueKey('teaching-exam-demo-card'),
            icon: AppIcons.info,
            title: '合成示例模式',
            detail: '合成示例模式下不访问学校教务系统，退出示例后可查询本人期末考试安排。',
            actions: [
              if (widget.onExitDemo != null)
                AppActionButton(
                  key: const ValueKey('teaching-exam-exit-demo'),
                  label: '退出示例',
                  icon: AppIcons.check,
                  onPressed: widget.onExitDemo,
                ),
            ],
          ),
        ],
      );
    }

    if (!_canRunSession || _session == null) {
      return const SettingsScaffold(
        title: '期末考试查询',
        children: [
          TeachingQueryNoticeCard(
            cardKey: ValueKey('teaching-exam-platform-card'),
            icon: AppIcons.info,
            title: '期末考试查询',
            detail: '期末考试查询目前仅支持 Android。',
          ),
        ],
      );
    }

    final session = _session!;
    final status = _effectiveStatus;
    final canPickTerm =
        !_isBusy &&
        status != TeachingExamStatus.login &&
        session.terms.isNotEmpty;
    final canQuery =
        !_isBusy &&
        status != TeachingExamStatus.login &&
        _selectedTerm != null &&
        session.terms.contains(_selectedTerm);

    return SettingsScaffold(
      title: '期末考试查询',
      children: [
        _buildControlsCard(
          context,
          session: session,
          status: status,
          canPickTerm: canPickTerm,
          canQuery: canQuery,
        ),
        const SizedBox(height: AppSpace.lg),
        _buildStatusBody(context, session: session, status: status),
      ],
    );
  }

  Widget _buildControlsCard(
    BuildContext context, {
    required TeachingExamSession session,
    required TeachingExamStatus status,
    required bool canPickTerm,
    required bool canQuery,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final canSwitchTarget = !_querying && !_openingLogin && !_openingOfficial;

    return QuietCard(
      key: const ValueKey('teaching-exam-controls'),
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                    AppIcons.calendarWeek,
                    size: 20,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('本科期末考试安排', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '仅本人点击查询，不保存在本机',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              '访问线路',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                ChoiceChip(
                  key: const ValueKey('teaching-exam-target-teaching'),
                  label: const Text('校内直连'),
                  selected: _target == CampusLoginTarget.teaching,
                  onSelected: canSwitchTarget
                      ? (_) => _selectTarget(CampusLoginTarget.teaching)
                      : null,
                ),
                ChoiceChip(
                  key: const ValueKey('teaching-exam-target-vpn'),
                  label: const Text('学校 WebVPN'),
                  selected: _target == CampusLoginTarget.vpn,
                  onSelected: canSwitchTarget
                      ? (_) => _selectTarget(CampusLoginTarget.vpn)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            TeachingTermSelector(
              selectorKey: const ValueKey('teaching-exam-term-selector'),
              fieldLabel: '学年学期',
              displayText: _selectedTerm ?? '连接后获取学校可选学期',
              hasSelection: _selectedTerm != null,
              semanticsLabel: _selectedTerm == null
                  ? '学年学期，尚未获取'
                  : '学年学期，$_selectedTerm，点击切换',
              enabled: canPickTerm,
              highContrast: policy.highContrast,
              onTap: _pickTerm,
            ),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppActionButton(
                  key: const ValueKey('teaching-exam-query-button'),
                  label: _querying ? '正在查询期末考试' : '查询期末考试',
                  icon: AppIcons.search,
                  onPressed: canQuery ? _querySelectedTerm : null,
                ),
                if (status != TeachingExamStatus.loading)
                  AppActionButton(
                    key: const ValueKey('teaching-exam-open-official'),
                    label: '打开学校页面',
                    icon: AppIcons.globe,
                    outlined: status != TeachingExamStatus.unsupported,
                    onPressed: (_openingOfficial || _openingLogin)
                        ? null
                        : _openOfficialPage,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBody(
    BuildContext context, {
    required TeachingExamSession session,
    required TeachingExamStatus status,
  }) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    switch (status) {
      case TeachingExamStatus.loading:
        return QuietCard(
          key: const ValueKey('teaching-exam-loading-card'),
          cornerRadius: AppRadius.card,
          insideMargin: EdgeInsets.zero,
          child: SchoolPageLoadingView(
            compact: true,
            animate: !policy.reducedMotion,
            icon: AppIcons.calendarWeek,
            badge: _target.label,
            title: _querying
                ? '正在查询 ${_selectedTerm ?? ''} 期末考试'
                : '正在连接${_target.label}',
            subtitle: _querying
                ? '正在读取学校官方期末考试安排，请稍候。'
                : '正在准备学校可选学期，不会自动提交考试查询。',
            openSchoolButtonKey: const ValueKey('teaching-exam-open-official'),
            onOpenSchoolPage: (_openingOfficial || _openingLogin)
                ? null
                : _openOfficialPage,
            secondaryAction: AppActionButton(
              key: const ValueKey('teaching-exam-cancel'),
              label: '取消',
              icon: AppIcons.close,
              outlined: true,
              onPressed: _cancel,
            ),
          ),
        );

      case TeachingExamStatus.idle:
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-exam-idle-card'),
          icon: AppIcons.calendarWeek,
          title: '准备期末考试查询',
          detail: '默认使用校内直连，校外可切换学校 WebVPN。连接后仅获取学校可选学期，点击「查询期末考试」后才会读取考试安排。',
          actions: [
            AppActionButton(
              key: const ValueKey('teaching-exam-connect-button'),
              label: '连接教务系统',
              icon: AppIcons.sync,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingExamStatus.ready:
        final term = _selectedTerm;
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-exam-ready-card'),
          icon: AppIcons.calendar,
          title: term != null ? '已就绪 · $term 学期' : '已获取可选学期',
          detail:
              '已从${_target.label}获取 ${session.terms.length} 个可选学期。点击上方「查询期末考试」读取学校安排，切换学期后需再次点击查询。',
        );

      case TeachingExamStatus.login:
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-exam-login-card'),
          icon: AppIcons.info,
          title: '需要登录校园账号',
          detail: '当前${_target.label}会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起考试查询。',
          actions: [
            AppActionButton(
              key: const ValueKey('teaching-exam-login-button'),
              label: '登录校园账号',
              icon: AppIcons.globe,
              onPressed: (_openingLogin || _openingOfficial)
                  ? null
                  : _openLogin,
            ),
          ],
        );

      case TeachingExamStatus.empty:
        final term = _displayedResultTerm ?? _selectedTerm ?? '';
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-exam-empty-card'),
          icon: AppIcons.info,
          title: '未查询到期末考试安排',
          detail: '$term 学期在学校页面返回空记录。如需核对，可切换其他学期后重新查询，或打开学校页面确认。',
          actions: [
            if (_selectedTerm != null && session.terms.contains(_selectedTerm))
              AppActionButton(
                key: const ValueKey('teaching-exam-requery-button'),
                label: '重新查询',
                icon: AppIcons.refresh,
                outlined: true,
                onPressed: _isBusy ? null : _querySelectedTerm,
              ),
          ],
        );

      case TeachingExamStatus.unavailable:
        final canRetryQuery =
            session.terms.isNotEmpty &&
            _selectedTerm != null &&
            session.terms.contains(_selectedTerm);
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-exam-unavailable-card'),
          icon: AppIcons.info,
          errorTone: true,
          title: '暂时无法连接学校服务',
          detail: '连接${_target.label}失败或响应超时，请检查网络连接；校外可切换学校 WebVPN 后重试。',
          actions: [
            if (canRetryQuery)
              AppActionButton(
                key: const ValueKey('teaching-exam-retry-query'),
                label: '重试查询',
                icon: AppIcons.refresh,
                onPressed: _isBusy ? null : _querySelectedTerm,
              ),
            AppActionButton(
              key: const ValueKey('teaching-exam-reconnect'),
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: canRetryQuery,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingExamStatus.unsupported:
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-exam-unsupported-card'),
          icon: AppIcons.info,
          errorTone: true,
          title: '暂时无法读取该学校页面',
          detail: '当前学校页面结构、表头或分页状态无法完整读取，已停止自动解析。请点击上方「打开学校页面」直接查看学校原始考试安排。',
          actions: [
            AppActionButton(
              key: const ValueKey('teaching-exam-reconnect'),
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: true,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingExamStatus.results:
        return _buildResults(context, session: session, policy: policy);
    }
  }

  Widget _buildResults(
    BuildContext context, {
    required TeachingExamSession session,
    required AppVisualPolicy policy,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final term = _displayedResultTerm ?? _selectedTerm ?? '';
    final records = session.records;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text('$term 期末考试', style: theme.textTheme.titleMedium),
              ),
              Text(
                '共 ${records.length} 条安排',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabularTime,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        for (var i = 0; i < records.length; i++) ...[
          _ExamRecordCard(
            key: ValueKey('teaching-exam-card-$i'),
            exam: records[i],
            highContrast: policy.highContrast,
          ),
          if (i < records.length - 1) const SizedBox(height: AppSpace.md),
        ],
        const SizedBox(height: AppSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Text(
            '以上安排读取自学校教务页面，时间保留学校原文；离开页面后不留存本机记录。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class TeachingTermSelector extends StatelessWidget {
  const TeachingTermSelector({
    super.key,
    this.selectorKey,
    required this.fieldLabel,
    required this.displayText,
    required this.hasSelection,
    required this.semanticsLabel,
    required this.enabled,
    required this.highContrast,
    required this.onTap,
  });

  final Key? selectorKey;
  final String fieldLabel;
  final String displayText;
  final bool hasSelection;
  final String semanticsLabel;
  final bool enabled;
  final bool highContrast;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerHighest.withValues(alpha: .55);
    final border = highContrast ? colors.outline : colors.outlineVariant;

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          side: BorderSide(width: highContrast ? 1.1 : .7, color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: selectorKey,
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppLayout.minTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.control,
              ),
              child: Row(
                children: [
                  AppIcon(
                    AppIcons.calendar,
                    size: AppControl.icon,
                    color: enabled ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          fieldLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          displayText,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: hasSelection
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                            fontWeight: hasSelection
                                ? FontWeight.w600
                                : FontWeight.w400,
                            fontFeatures: tabularTime,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppIcon(
                    AppIcons.chevronDown,
                    size: 18,
                    color: enabled
                        ? colors.onSurfaceVariant
                        : colors.onSurfaceVariant.withValues(alpha: .45),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> showTeachingTermSheet(
  BuildContext context, {
  required List<String> terms,
  required String? selected,
  String title = '选择学年学期',
  String Function(String term)? formatTerm,
}) => showQuietSheet<String>(
  context,
  builder: (sheetContext) {
    final theme = Theme.of(sheetContext);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(sheetContext);
    final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.72;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: '关闭学期选择',
                    icon: const AppIcon(AppIcons.close),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: terms.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.sm),
                  itemBuilder: (_, index) {
                    final term = terms[index];
                    final label = formatTerm?.call(term) ?? term;
                    final isSelected = term == selected;
                    return Semantics(
                      button: true,
                      selected: isSelected,
                      child: Material(
                        color: isSelected
                            ? colors.primaryContainer.withValues(alpha: .72)
                            : colors.surfaceContainerLow.withValues(
                                alpha: highContrast ? 1.0 : .75,
                              ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          side: BorderSide(
                            width: isSelected || highContrast ? 1.2 : .7,
                            color: isSelected
                                ? colors.primary
                                : (highContrast
                                      ? colors.outline
                                      : colors.outlineVariant),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.of(sheetContext).pop(term),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: AppLayout.minTap,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.lg,
                                vertical: AppSpace.md,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      label,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: isSelected
                                                ? colors.primary
                                                : colors.onSurface,
                                            fontFeatures: tabularTime,
                                          ),
                                    ),
                                  ),
                                  if (isSelected)
                                    AppIcon(
                                      AppIcons.check,
                                      size: AppControl.icon,
                                      color: colors.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  },
);

class TeachingQueryNoticeCard extends StatelessWidget {
  const TeachingQueryNoticeCard({
    super.key,
    required this.cardKey,
    required this.icon,
    required this.title,
    required this.detail,
    this.errorTone = false,
    this.actions = const [],
  });

  final Key cardKey;
  final AppIconData icon;
  final String title;
  final String detail;
  final bool errorTone;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final badgeBg = errorTone
        ? colors.errorContainer.withValues(alpha: .72)
        : colors.primaryContainer.withValues(alpha: .78);
    final badgeFg = errorTone ? colors.error : colors.primary;

    return QuietCard(
      key: cardKey,
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: AppIcon(icon, size: 20, color: badgeFg),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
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
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExamRecordCard extends StatelessWidget {
  const _ExamRecordCard({
    super.key,
    required this.exam,
    required this.highContrast,
  });

  final TeachingExam exam;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timeText = exam.time.trim().isEmpty ? '时间待学校补充' : exam.time;
    final details = <(String label, String value)>[
      if (exam.campus.trim().isNotEmpty) ('校区', exam.campus),
      if (exam.room.trim().isNotEmpty) ('考场', exam.room),
      if (exam.examiner.trim().isNotEmpty) ('主考', exam.examiner),
      if (exam.note.trim().isNotEmpty) ('备注', exam.note),
    ];

    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(exam.course, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpace.sm),
            DecoratedBox(
              decoration: BoxDecoration(
                color: highContrast
                    ? colors.surfaceContainerHighest
                    : colors.primaryContainer.withValues(alpha: .58),
                borderRadius: BorderRadius.circular(AppRadius.small),
                border: Border.all(
                  width: highContrast ? 1 : .7,
                  color: highContrast
                      ? colors.outline
                      : colors.primary.withValues(alpha: .22),
                ),
              ),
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
                      child: AppIcon(
                        AppIcons.clock,
                        size: AppControl.icon,
                        color: highContrast ? colors.onSurface : colors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        timeText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: highContrast
                              ? colors.onSurface
                              : colors.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabularTime,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(1.0);
                  final stacked = constraints.maxWidth < 260 || scale > 1.4;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < details.length; i++) ...[
                        _ExamFieldRow(
                          label: details[i].$1,
                          value: details[i].$2,
                          stacked: stacked,
                        ),
                        if (i < details.length - 1)
                          const SizedBox(height: AppSpace.xs),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExamFieldRow extends StatelessWidget {
  const _ExamFieldRow({
    required this.label,
    required this.value,
    required this.stacked,
  });

  final String label;
  final String value;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: tabularTime,
    );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: labelStyle),
          Text(value, style: valueStyle),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 56, child: Text(label, style: labelStyle)),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(value, style: valueStyle)),
      ],
    );
  }
}

typedef TeachingExamOfficialPage = TeachingQueryOfficialPage;

/// Visible official-page fallback route bounded strictly to [session.allowsNavigation].
class TeachingQueryOfficialPage extends StatefulWidget {
  const TeachingQueryOfficialPage({
    super.key,
    required this.session,
    required this.target,
    this.icon = AppIcons.calendarWeek,
    this.reloadButtonKey = const ValueKey('teaching-exam-official-reload'),
    this.revealButtonKey = const ValueKey('teaching-exam-official-reveal'),
  });

  final TeachingQuerySession<Object?> session;
  final CampusLoginTarget target;
  final AppIconData icon;
  final Key reloadButtonKey;
  final Key revealButtonKey;

  @override
  State<TeachingQueryOfficialPage> createState() =>
      _TeachingQueryOfficialPageState();
}

class _TeachingQueryOfficialPageState extends State<TeachingQueryOfficialPage> {
  InAppWebViewController? _web;
  bool _loading = true;
  bool _revealWhileLoading = false;
  bool _canGoBack = false;
  bool _goingBack = false;
  int _historyRevision = 0;
  int _httpsUpgrades = 0;
  final Set<String> _upgradedHttpUrls = <String>{};
  String? _error;
  String? _blockedNotice;

  void _showError(InAppWebViewController? web, String message) {
    if (!mounted) return;
    if (web != null && _web != null && !sameWebViewController(web, _web)) {
      return;
    }
    setState(() {
      _historyRevision++;
      _web = null;
      _canGoBack = false;
      _loading = false;
      _error = message;
    });
  }

  bool _checkDocument(InAppWebViewController web, WebUri? url) {
    if (!mounted || !sameWebViewController(web, _web)) return false;
    final address = url?.toString();
    if (address == null || _upgradedHttpUrls.contains(address)) return true;
    if (widget.session.allowsNavigation(address)) return true;
    _showError(web, '已停止加载非学校官方 HTTPS 来源。');
    return false;
  }

  Future<void> _updateHistory(InAppWebViewController web) async {
    final revision = ++_historyRevision;
    try {
      final history = await web.getCopyBackForwardList();
      if (!mounted ||
          !sameWebViewController(web, _web) ||
          revision != _historyRevision) {
        return;
      }
      final entries = history?.list;
      final index = history?.currentIndex ?? -1;
      final canGoBack =
          entries != null &&
          index > 0 &&
          index < entries.length &&
          widget.session.allowsNavigation(entries[index].url?.toString()) &&
          widget.session.allowsNavigation(entries[index - 1].url?.toString()) &&
          !campusLoginDocument(entries[index - 1].url?.toString());
      if (canGoBack != _canGoBack) setState(() => _canGoBack = canGoBack);
    } catch (_) {
      // Test platform controllers may not implement back/forward history queries.
    }
  }

  Future<void> _goBack() async {
    final web = _web;
    if (web == null || _goingBack) return;
    _goingBack = true;
    try {
      await web.goBack();
    } finally {
      _goingBack = false;
    }
  }

  void _reloadOfficial() {
    setState(() {
      _error = null;
      _blockedNotice = null;
      _loading = true;
      _revealWhileLoading = false;
      _httpsUpgrades = 0;
      _upgradedHttpUrls.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final initialUrl = widget.session.officialEntry;
    final trustedEntry = widget.session.allowsNavigation(initialUrl);

    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canGoBack) unawaited(_goBack());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('学校页面 · ${widget.target.label}'),
          leading: IconButton(
            tooltip: '返回',
            icon: const AppIcon(AppIcons.arrowBack),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('返回查询'),
            ),
          ],
          bottom:
              _loading &&
                  trustedEntry &&
                  defaultTargetPlatform == TargetPlatform.android &&
                  _error == null
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: SafeArea(
          child: defaultTargetPlatform != TargetPlatform.android
              ? _buildUnsupportedPlatform(context)
              : !trustedEntry
              ? _buildRecovery(context, '当前学校入口来源不受信任，已停止加载。', allowReload: false)
              : _error != null
              ? _buildRecovery(context, _error!)
              : _buildWebContent(context, initialUrl),
        ),
      ),
    );
  }

  Widget _buildUnsupportedPlatform(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.comfortable),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('学校官方网页目前仅支持 Android。', textAlign: TextAlign.center),
          const SizedBox(height: AppSpace.md),
          AppActionButton(
            label: '返回查询',
            icon: AppIcons.arrowBack,
            outlined: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  Widget _buildRecovery(
    BuildContext context,
    String message, {
    bool allowReload = true,
  }) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.comfortable),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpace.comfortable),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              if (allowReload)
                AppActionButton(
                  key: widget.reloadButtonKey,
                  label: '重新加载学校页面',
                  icon: AppIcons.refresh,
                  onPressed: _reloadOfficial,
                ),
              AppActionButton(
                label: '返回查询',
                icon: AppIcons.arrowBack,
                outlined: allowReload,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildWebContent(BuildContext context, String initialUrl) {
    final covered = _loading && !_revealWhileLoading;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      children: [
        if (_blockedNotice != null)
          Material(
            color: colors.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg,
                vertical: AppSpace.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _blockedNotice!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭提示',
                    icon: AppIcon(
                      AppIcons.close,
                      size: 18,
                      color: colors.onErrorContainer,
                    ),
                    onPressed: () => setState(() => _blockedNotice = null),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                excluding: covered,
                child: ExcludeFocus(
                  excluding: covered,
                  child: IgnorePointer(
                    ignoring: covered,
                    child: _buildWebView(initialUrl),
                  ),
                ),
              ),
              if (covered)
                Positioned.fill(
                  child: ColoredBox(
                    color: colors.surface,
                    child: SchoolPageLoadingView(
                      title: '正在连接${widget.target.label}',
                      subtitle: '加载完成后将显示学校官方页面，返回查询页后会自动重新准备可选学期。',
                      icon: widget.icon,
                      openSchoolButtonKey: widget.revealButtonKey,
                      openSchoolLabel: '立即显示网页',
                      onOpenSchoolPage: () =>
                          setState(() => _revealWhileLoading = true),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWebView(String initialUrl) => InAppWebView(
    initialUrlRequest: URLRequest(url: WebUri(initialUrl)),
    initialSettings: InAppWebViewSettings(
      preferredContentMode: UserPreferredContentMode.DESKTOP,
      useWideViewPort: true,
      loadWithOverviewMode: true,
      supportZoom: true,
      builtInZoomControls: true,
      displayZoomControls: false,
      javaScriptEnabled: true,
      domStorageEnabled: true,
      useShouldOverrideUrlLoading: true,
      supportMultipleWindows: true,
      javaScriptCanOpenWindowsAutomatically: false,
      allowFileAccess: false,
      allowContentAccess: false,
      allowFileAccessFromFileURLs: false,
      allowUniversalAccessFromFileURLs: false,
      thirdPartyCookiesEnabled: false,
      cacheEnabled: false,
      saveFormData: false,
      isInspectable: false,
      mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
    ),
    onWebViewCreated: (web) => _web = web,
    shouldOverrideUrlLoading: (web, action) async {
      if (!mounted || !sameWebViewController(web, _web)) {
        return NavigationActionPolicy.CANCEL;
      }
      final address = action.request.url?.toString();
      final upgraded = widget.target.upgradeSameHostHttps(address);
      if (upgraded != null &&
          action.isForMainFrame &&
          widget.session.allowsNavigation(upgraded.toString())) {
        if (++_httpsUpgrades <= CampusLoginPolicy.maxHttpsUpgrades) {
          if (address != null) _upgradedHttpUrls.add(address);
          await web.loadUrl(urlRequest: URLRequest(url: WebUri.uri(upgraded)));
        } else {
          _showError(web, '学校页面重定向次数过多，已停止加载。');
        }
        return NavigationActionPolicy.CANCEL;
      }
      if (widget.session.allowsNavigation(address)) {
        return NavigationActionPolicy.ALLOW;
      }
      if (action.isForMainFrame || action.hasGesture == true) {
        if (mounted) {
          setState(
            () => _blockedNotice = '已拦截非学校官方 HTTPS 页面，仅允许访问当前线路的学校入口。',
          );
          showAppNotice(context, '已拦截非学校官方 HTTPS 页面');
        }
      }
      return NavigationActionPolicy.CANCEL;
    },
    onCreateWindow: (_, _) async => false,
    onLoadStart: (web, url) {
      if (!_checkDocument(web, url)) return;
      setState(() {
        _historyRevision++;
        _loading = true;
        _canGoBack = false;
      });
    },
    onLoadStop: (web, url) {
      if (!_checkDocument(web, url)) return;
      setState(() => _loading = false);
      unawaited(_updateHistory(web));
    },
    onUpdateVisitedHistory: (web, url, _) {
      if (_checkDocument(web, url)) unawaited(_updateHistory(web));
    },
    onReceivedError: (web, request, _) {
      final address = request.url.toString();
      if (request.isForMainFrame == true &&
          !_upgradedHttpUrls.contains(address) &&
          widget.target.upgradeSameHostHttps(address) == null) {
        _showError(web, '学校页面加载失败，请检查网络连接或返回查询页切换线路。');
      }
    },
    onReceivedHttpError: (web, request, _) {
      if (request.isForMainFrame == true) {
        _showError(web, '学校页面暂时无法访问，请稍后重试或返回查询页切换线路。');
      }
    },
    onReceivedServerTrustAuthRequest: (web, _) async {
      _showError(web, '学校页面安全证书校验未通过，已取消加载。');
      return ServerTrustAuthResponse(
        action: ServerTrustAuthResponseAction.CANCEL,
      );
    },
    onPermissionRequest: (_, request) async => PermissionResponse(
      resources: request.resources,
      action: PermissionResponseAction.DENY,
    ),
  );
}
