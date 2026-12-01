import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/appearance_controller.dart';
import '../design/app_tokens.dart';
import '../domain/teaching_grade.dart';
import '../platform/campus_login_navigation.dart';
import '../platform/school_adapter.dart';
import '../platform/teaching_grade_session.dart';
import 'app_controls.dart';
import 'app_icons.dart';
import 'app_theme.dart';
import 'campus_login_page.dart';
import 'course_surface.dart';
import 'school_loading_view.dart';
import 'settings_scaffold.dart';
import 'teaching_exam_page.dart';
import 'visual_policy.dart';

typedef TeachingGradeSessionFactory = TeachingGradeSession Function();
typedef TeachingGradeLoginOpener =
    Future<bool> Function(
      BuildContext context, {
      required CampusLoginTarget target,
      required String reason,
    });
typedef TeachingGradeOfficialPageBuilder =
    Widget Function(
      BuildContext context,
      TeachingGradeSession session,
      CampusLoginTarget target,
    );

/// Formats a school course-grade term option. Empty string represents official
/// "all terms" (`全部学期`), whereas null in session state means unprepared.
String formatTeachingGradeTerm(String term) => term.isEmpty ? '全部学期' : term;

/// Read-only undergraduate course grade query page backed by [TeachingGradeSession].
/// Never triggers automatic queries, persists school records, or infers GPA.
class TeachingGradePage extends ConsumerStatefulWidget {
  const TeachingGradePage({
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
  final TeachingGradeSessionFactory? sessionFactory;
  final TeachingGradeLoginOpener? loginOpener;
  final TeachingGradeOfficialPageBuilder? officialPageBuilder;
  final bool autoConnect;

  @override
  ConsumerState<TeachingGradePage> createState() => _TeachingGradePageState();
}

class _TeachingGradePageState extends ConsumerState<TeachingGradePage> {
  TeachingGradeSession? _session;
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
      _session?.status == TeachingQueryStatus.loading;

  bool get _isBusy => _isLoading || _openingLogin || _openingOfficial;

  TeachingQueryStatus get _effectiveStatus {
    final session = _session;
    if (session == null) return TeachingQueryStatus.idle;
    if (_isLoading) return TeachingQueryStatus.loading;
    final status = session.status;
    if (status == TeachingQueryStatus.results ||
        status == TeachingQueryStatus.empty) {
      final sessionTerm = session.selectedTerm;
      if (_displayedResultTerm == null ||
          _displayedResultTerm != _selectedTerm ||
          (sessionTerm != null && sessionTerm != _selectedTerm)) {
        return TeachingQueryStatus.ready;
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
  void didUpdateWidget(covariant TeachingGradePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.demo && !widget.demo && _session == null && _canRunSession) {
      _initSession(scheduleConnect: widget.autoConnect);
    } else if (!oldWidget.demo && widget.demo && _session != null) {
      _disposeSession();
    }
  }

  void _initSession({required bool scheduleConnect}) {
    final session = (widget.sessionFactory ?? TeachingGradeSession.new)();
    _session = session;
    _target =
        session.target == CampusLoginTarget.vpn ||
            session.target == CampusLoginTarget.teaching
        ? session.target
        : CampusLoginTarget.teaching;
    session.addListener(_onSessionChanged);
    _syncFromSession(bindResult: true);
    if (scheduleConnect && session.status == TeachingQueryStatus.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.demo || !identical(_session, session)) return;
        if (session.status == TeachingQueryStatus.idle && !_isBusy) {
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
      case TeachingQueryStatus.ready:
        _displayedResultTerm = null;
        if (_selectedTerm == null || !terms.contains(_selectedTerm)) {
          _selectedTerm = (sessionTerm != null && terms.contains(sessionTerm))
              ? sessionTerm
              : (terms.isNotEmpty ? terms.first : null);
        }
      case TeachingQueryStatus.results:
      case TeachingQueryStatus.empty:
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
      case TeachingQueryStatus.idle:
      case TeachingQueryStatus.loading:
      case TeachingQueryStatus.login:
      case TeachingQueryStatus.unavailable:
      case TeachingQueryStatus.unsupported:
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
        session.status == TeachingQueryStatus.login ||
        session.terms.isEmpty) {
      return;
    }
    final picked = await showTeachingTermSheet(
      context,
      terms: session.terms,
      selected: _selectedTerm,
      title: '选择开课学期',
      formatTerm: formatTeachingGradeTerm,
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
        session.status == TeachingQueryStatus.login ||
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
                reason: '登录后返回课程成绩查询',
              ) ??
              openCampusLogin(
                context,
                target: target,
                reason: '登录后返回课程成绩查询',
                recoverSavedCredentials: false,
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
      showAppNotice(context, '已取消登录，未发起成绩查询');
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
              TeachingQueryOfficialPage(
                session: session,
                target: target,
                icon: AppIcons.book,
                reloadButtonKey: const ValueKey(
                  'teaching-grade-official-reload',
                ),
                revealButtonKey: const ValueKey(
                  'teaching-grade-official-reveal',
                ),
              ),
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
        title: '课程成绩查询',
        children: [
          TeachingQueryNoticeCard(
            cardKey: const ValueKey('teaching-grade-demo-card'),
            icon: AppIcons.info,
            title: '合成示例模式',
            detail: '合成示例模式下不访问学校教务系统，退出示例后可查询本人课程成绩。',
            actions: [
              if (widget.onExitDemo != null)
                AppActionButton(
                  key: const ValueKey('teaching-grade-exit-demo'),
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
        title: '课程成绩查询',
        children: [
          TeachingQueryNoticeCard(
            cardKey: ValueKey('teaching-grade-platform-card'),
            icon: AppIcons.info,
            title: '课程成绩查询',
            detail: '课程成绩查询目前仅支持 Android。',
          ),
        ],
      );
    }

    final session = _session!;
    final status = _effectiveStatus;
    final canPickTerm =
        !_isBusy &&
        status != TeachingQueryStatus.login &&
        session.terms.isNotEmpty;
    final canQuery =
        !_isBusy &&
        status != TeachingQueryStatus.login &&
        _selectedTerm != null &&
        session.terms.contains(_selectedTerm);

    return SettingsScaffold(
      title: '课程成绩查询',
      children: [
        _buildControlsCard(
          context,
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
    required TeachingQueryStatus status,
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
    final selectedTerm = _selectedTerm;
    final termDisplay = selectedTerm == null
        ? '连接后获取学校可选学期'
        : formatTeachingGradeTerm(selectedTerm);
    final termSemantics = selectedTerm == null
        ? '开课学期，尚未获取'
        : '开课学期，$termDisplay，点击切换';

    return QuietCard(
      key: const ValueKey('teaching-grade-controls'),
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
                  child: AppIcon(AppIcons.book, size: 20, color: colors.primary),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('本科课程成绩', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '仅本人点击查询，不保存在本机；不自动换算 GPA',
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
                  key: const ValueKey('teaching-grade-target-teaching'),
                  label: const Text('校内直连'),
                  selected: _target == CampusLoginTarget.teaching,
                  onSelected: canSwitchTarget
                      ? (_) => _selectTarget(CampusLoginTarget.teaching)
                      : null,
                ),
                ChoiceChip(
                  key: const ValueKey('teaching-grade-target-vpn'),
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
              selectorKey: const ValueKey('teaching-grade-term-selector'),
              fieldLabel: '开课学期',
              displayText: termDisplay,
              hasSelection: selectedTerm != null,
              semanticsLabel: termSemantics,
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
                  key: const ValueKey('teaching-grade-query-button'),
                  label: _querying ? '正在查询课程成绩' : '查询课程成绩',
                  icon: AppIcons.search,
                  onPressed: canQuery ? _querySelectedTerm : null,
                ),
                if (status != TeachingQueryStatus.loading)
                  AppActionButton(
                    key: const ValueKey('teaching-grade-open-official'),
                    label: '打开学校页面',
                    icon: AppIcons.globe,
                    outlined: status != TeachingQueryStatus.unsupported,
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
    required TeachingGradeSession session,
    required TeachingQueryStatus status,
  }) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    switch (status) {
      case TeachingQueryStatus.loading:
        final queryLabel = _selectedTerm == null
            ? ''
            : formatTeachingGradeTerm(_selectedTerm!);
        return QuietCard(
          key: const ValueKey('teaching-grade-loading-card'),
          cornerRadius: AppRadius.card,
          insideMargin: EdgeInsets.zero,
          child: SchoolPageLoadingView(
            compact: true,
            animate: !policy.reducedMotion,
            icon: AppIcons.book,
            badge: _target.label,
            title: _querying
                ? (_selectedTerm == ''
                      ? '正在查询全部学期课程成绩'
                      : '正在查询 $queryLabel 课程成绩')
                : '正在连接${_target.label}',
            subtitle: _querying
                ? '正在读取学校官方课程成绩记录，请稍候。'
                : '正在准备学校可选学期，不会自动提交成绩查询。',
            openSchoolButtonKey: const ValueKey('teaching-grade-open-official'),
            onOpenSchoolPage: (_openingOfficial || _openingLogin)
                ? null
                : _openOfficialPage,
            secondaryAction: AppActionButton(
              key: const ValueKey('teaching-grade-cancel'),
              label: '取消',
              icon: AppIcons.close,
              outlined: true,
              onPressed: _cancel,
            ),
          ),
        );

      case TeachingQueryStatus.idle:
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-grade-idle-card'),
          icon: AppIcons.book,
          title: '准备课程成绩查询',
          detail: '默认使用校内直连，校外可切换学校 WebVPN。连接后仅获取学校可选学期，点击「查询课程成绩」后才会读取成绩。',
          actions: [
            AppActionButton(
              key: const ValueKey('teaching-grade-connect-button'),
              label: '连接教务系统',
              icon: AppIcons.sync,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingQueryStatus.ready:
        final term = _selectedTerm;
        final termTitle = term == null
            ? '已获取可选学期'
            : (term.isEmpty ? '已就绪 · 全部学期' : '已就绪 · $term 学期');
        final filterLabel = term == null
            ? '未选择'
            : formatTeachingGradeTerm(term);
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-grade-ready-card'),
          icon: AppIcons.calendar,
          title: termTitle,
          detail:
              '已从${_target.label}获取 ${session.terms.length} 个可选学期，当前筛选为「$filterLabel」。点击上方「查询课程成绩」读取学校记录，切换学期后需再次点击查询。',
        );

      case TeachingQueryStatus.login:
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-grade-login-card'),
          icon: AppIcons.info,
          title: '需要登录校园账号',
          detail: '当前${_target.label}会话需要本人完成学校官方认证。登录返回后仅重新准备可选学期，不会自动发起成绩查询。',
          actions: [
            AppActionButton(
              key: const ValueKey('teaching-grade-login-button'),
              label: '登录校园账号',
              icon: AppIcons.globe,
              onPressed: (_openingLogin || _openingOfficial)
                  ? null
                  : _openLogin,
            ),
          ],
        );

      case TeachingQueryStatus.empty:
        final term = _displayedResultTerm ?? _selectedTerm ?? '';
        final scopeText = term.isEmpty ? '全部学期' : '$term 学期';
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-grade-empty-card'),
          icon: AppIcons.info,
          title: '未查询到课程成绩',
          detail: '$scopeText在学校页面返回空记录。如需核对，可切换其他学期后重新查询，或打开学校页面确认。',
          actions: [
            if (_selectedTerm != null && session.terms.contains(_selectedTerm))
              AppActionButton(
                key: const ValueKey('teaching-grade-requery-button'),
                label: '重新查询',
                icon: AppIcons.refresh,
                outlined: true,
                onPressed: _isBusy ? null : _querySelectedTerm,
              ),
          ],
        );

      case TeachingQueryStatus.unavailable:
        final canRetryQuery =
            session.terms.isNotEmpty &&
            _selectedTerm != null &&
            session.terms.contains(_selectedTerm);
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-grade-unavailable-card'),
          icon: AppIcons.info,
          errorTone: true,
          title: '暂时无法连接学校服务',
          detail: '连接${_target.label}失败或响应超时，请检查网络连接；校外可切换学校 WebVPN 后重试。',
          actions: [
            if (canRetryQuery)
              AppActionButton(
                key: const ValueKey('teaching-grade-retry-query'),
                label: '重试查询',
                icon: AppIcons.refresh,
                onPressed: _isBusy ? null : _querySelectedTerm,
              ),
            AppActionButton(
              key: const ValueKey('teaching-grade-reconnect'),
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: canRetryQuery,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingQueryStatus.unsupported:
        return TeachingQueryNoticeCard(
          cardKey: const ValueKey('teaching-grade-unsupported-card'),
          icon: AppIcons.info,
          errorTone: true,
          title: '暂时无法完整读取该学校页面',
          detail: '当前学校页面结构、表头或分页状态无法可靠完整读取，已停止自动解析，不会展示部分样本。请点击上方「打开学校页面」直接查看学校原始课程成绩。',
          actions: [
            AppActionButton(
              key: const ValueKey('teaching-grade-reconnect'),
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: true,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingQueryStatus.results:
        return _buildResults(context, session: session, policy: policy);
    }
  }

  Widget _buildResults(
    BuildContext context, {
    required TeachingGradeSession session,
    required AppVisualPolicy policy,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final term = _displayedResultTerm ?? _selectedTerm ?? '';
    final filterLabel = formatTeachingGradeTerm(term);
    final headerTitle = term.isEmpty ? '全部学期课程成绩' : '$term 课程成绩';
    final records = session.records;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(headerTitle, style: theme.textTheme.titleMedium),
                  ),
                  Text(
                    '共 ${records.length} 条记录',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                      fontFeatures: tabularTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '本次筛选：$filterLabel',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: tabularTime,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.md),
        for (var i = 0; i < records.length; i++) ...[
          _GradeRecordCard(
            key: ValueKey('teaching-grade-card-$i'),
            grade: records[i],
            highContrast: policy.highContrast,
          ),
          if (i < records.length - 1) const SizedBox(height: AppSpace.md),
        ],
        const SizedBox(height: AppSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Text(
            '以上成绩读取自学校教务页面，分数、绩点与标识均保留学校原文，不自动推算 GPA；离开页面后不留存本机记录。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _GradeRecordCard extends StatelessWidget {
  const _GradeRecordCard({
    super.key,
    required this.grade,
    required this.highContrast,
  });

  static const _emptySchoolValue = '未填写';

  final TeachingGrade grade;
  final bool highContrast;

  String _rawOrMissing(String value) =>
      value.trim().isEmpty ? _emptySchoolValue : value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasScore = grade.score.trim().isNotEmpty;
    final hasNature = grade.examNature.trim().isNotEmpty;
    final hasMark = grade.mark.trim().isNotEmpty;
    final hasRetake = grade.retakeTerm.trim().isNotEmpty;

    return QuietCard(
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppLayout.compactCardInset),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1.0);
            final stacked = constraints.maxWidth < 260 || scale > 1.4;

            final headerInfo = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(grade.course, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          AppIcons.calendar,
                          size: 14,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(
                          child: Text(
                            grade.term,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (hasNature)
                      _GradeTagPill(
                        label: grade.examNature,
                        background: highContrast
                            ? colors.surfaceContainerHighest
                            : colors.surfaceContainerHigh,
                        borderColor: highContrast
                            ? colors.outline
                            : colors.outlineVariant,
                        foreground: highContrast
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        highContrast: highContrast,
                      ),
                    if (hasMark)
                      _GradeMarkPill(
                        mark: grade.mark,
                        highContrast: highContrast,
                      ),
                  ],
                ),
              ],
            );

            final scoreBox = _GradeScoreBox(
              value: _rawOrMissing(grade.score),
              hasValue: hasScore,
              highContrast: highContrast,
              fullWidth: stacked,
            );

            final metricsStrip = _GradeMetricsStrip(
              originalScore: _rawOrMissing(grade.originalScore),
              credit: _rawOrMissing(grade.credit),
              gradePoint: _rawOrMissing(grade.gradePoint),
              stacked: stacked,
              highContrast: highContrast,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stacked) ...[
                  headerInfo,
                  const SizedBox(height: AppSpace.sm),
                  scoreBox,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: headerInfo),
                      const SizedBox(width: AppSpace.md),
                      scoreBox,
                    ],
                  ),
                const SizedBox(height: AppSpace.md),
                metricsStrip,
                if (hasRetake) ...[
                  const SizedBox(height: AppSpace.sm),
                  _GradeRetakeRow(
                    retakeTerm: grade.retakeTerm,
                    stacked: stacked,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GradeScoreBox extends StatelessWidget {
  const _GradeScoreBox({
    required this.value,
    required this.hasValue,
    required this.highContrast,
    required this.fullWidth,
  });

  final String value;
  final bool hasValue;
  final bool highContrast;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = hasValue
        ? (highContrast
              ? colors.surfaceContainerHighest
              : colors.primaryContainer.withValues(alpha: .72))
        : colors.surfaceContainerHighest.withValues(alpha: highContrast ? 1 : .6);
    final border = hasValue
        ? (highContrast ? colors.outline : colors.primary.withValues(alpha: .28))
        : (highContrast ? colors.outline : colors.outlineVariant);
    final fg = hasValue
        ? (highContrast ? colors.onSurface : colors.onPrimaryContainer)
        : colors.onSurfaceVariant;

    return Semantics(
      label: '最终成绩：$value',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(width: highContrast ? 1.1 : .7, color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: fullWidth
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '最终成绩',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: hasValue ? fg : colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: (hasValue
                                ? theme.textTheme.titleLarge
                                : theme.textTheme.bodyMedium)
                            ?.copyWith(
                              color: fg,
                              fontWeight: hasValue
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontFeatures: tabularTime,
                            ),
                      ),
                    ),
                  ],
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 72),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '最终成绩',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: hasValue ? fg : colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        style: (hasValue
                                ? theme.textTheme.titleLarge
                                : theme.textTheme.bodyMedium)
                            ?.copyWith(
                              color: fg,
                              fontWeight: hasValue
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontFeatures: tabularTime,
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

class _GradeTagPill extends StatelessWidget {
  const _GradeTagPill({
    required this.label,
    required this.background,
    required this.borderColor,
    required this.foreground,
    required this.highContrast,
  });

  final String label;
  final Color background;
  final Color borderColor;
  final Color foreground;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(
          width: highContrast ? 1 : .6,
          color: borderColor,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: 2,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _GradeMarkPill extends StatelessWidget {
  const _GradeMarkPill({
    required this.mark,
    required this.highContrast,
  });

  final String mark;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = highContrast
        ? colors.surfaceContainerHighest
        : colors.tertiaryContainer.withValues(alpha: .78);
    final fg = highContrast ? colors.onSurface : colors.onTertiaryContainer;
    final border = highContrast
        ? colors.outline
        : colors.tertiary.withValues(alpha: .35);

    return Semantics(
      label: '成绩标识：$mark',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.small),
          border: Border.all(width: highContrast ? 1 : .7, color: border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '成绩标识',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fg.withValues(alpha: .82),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Flexible(
                child: Text(
                  mark,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GradeMetricsStrip extends StatelessWidget {
  const _GradeMetricsStrip({
    required this.originalScore,
    required this.credit,
    required this.gradePoint,
    required this.stacked,
    required this.highContrast,
  });

  final String originalScore;
  final String credit;
  final String gradePoint;
  final bool stacked;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fill = highContrast
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerLow.withValues(alpha: .65);
    final border = highContrast ? colors.outline : colors.outlineVariant;
    final items = [
      ('原始成绩', originalScore),
      ('学分', credit),
      ('绩点', gradePoint),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.small),
        border: Border.all(width: highContrast ? 1 : .6, color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(
                            items[i].$1,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          flex: 3,
                          child: Text(
                            items[i].$2,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (i < items.length - 1)
                      const SizedBox(height: AppSpace.xs),
                  ],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            items[i].$1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            items[i].$2,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabularTime,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (i < items.length - 1) const SizedBox(width: AppSpace.sm),
                  ],
                ],
              ),
      ),
    );
  }
}

class _GradeRetakeRow extends StatelessWidget {
  const _GradeRetakeRow({
    required this.retakeTerm,
    required this.stacked,
  });

  final String retakeTerm;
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
          Text('补重学期', style: labelStyle),
          Text(retakeTerm, style: valueStyle),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 64, child: Text('补重学期', style: labelStyle)),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(retakeTerm, style: valueStyle)),
      ],
    );
  }
}
