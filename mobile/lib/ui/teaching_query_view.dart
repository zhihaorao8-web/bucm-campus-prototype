import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/appearance_controller.dart';
import '../design/app_tokens.dart';
import '../platform/campus_login_navigation.dart';
import '../platform/school_adapter.dart';
import '../platform/teaching_query_session.dart';
import 'app_controls.dart';
import 'app_icons.dart';
import 'campus_login_page.dart';
import 'course_surface.dart';
import 'school_loading_view.dart';
import 'settings_scaffold.dart';
import 'teaching_exam_page.dart';
import 'visual_policy.dart';

typedef TeachingQueryLoginOpener =
    Future<bool> Function(
      BuildContext context, {
      required CampusLoginTarget target,
      required String reason,
    });

typedef TeachingQueryOfficialPageBuilder<
  S extends TeachingQuerySession<Object?>
> =
    Widget Function(
      BuildContext context,
      S session,
      CampusLoginTarget target,
    );

typedef TeachingQueryResultsBuilder<T, S extends TeachingQuerySession<T>> =
    Widget Function(
      BuildContext context, {
      required S session,
      required String selectedTerm,
      required AppVisualPolicy policy,
    });

/// Consistent key namespace for read-only undergraduate teaching query pages.
class TeachingQueryKeys {
  const TeachingQueryKeys(this.prefix);

  final String prefix;

  Key get demoCard => ValueKey('$prefix-demo-card');
  Key get exitDemo => ValueKey('$prefix-exit-demo');
  Key get platformCard => ValueKey('$prefix-platform-card');
  Key get controls => ValueKey('$prefix-controls');
  Key get targetTeaching => ValueKey('$prefix-target-teaching');
  Key get targetVpn => ValueKey('$prefix-target-vpn');
  Key get termSelector => ValueKey('$prefix-term-selector');
  Key get queryButton => ValueKey('$prefix-query-button');
  Key get openOfficial => ValueKey('$prefix-open-official');
  Key get loadingCard => ValueKey('$prefix-loading-card');
  Key get cancel => ValueKey('$prefix-cancel');
  Key get idleCard => ValueKey('$prefix-idle-card');
  Key get connectButton => ValueKey('$prefix-connect-button');
  Key get readyCard => ValueKey('$prefix-ready-card');
  Key get loginCard => ValueKey('$prefix-login-card');
  Key get loginButton => ValueKey('$prefix-login-button');
  Key get emptyCard => ValueKey('$prefix-empty-card');
  Key get requeryButton => ValueKey('$prefix-requery-button');
  Key get unavailableCard => ValueKey('$prefix-unavailable-card');
  Key get retryQuery => ValueKey('$prefix-retry-query');
  Key get reconnect => ValueKey('$prefix-reconnect');
  Key get unsupportedCard => ValueKey('$prefix-unsupported-card');
  Key get officialReload => ValueKey('$prefix-official-reload');
  Key get officialReveal => ValueKey('$prefix-official-reveal');
}

/// Page-specific copy and optional term formatter for [TeachingQueryView].
class TeachingQueryCopy {
  const TeachingQueryCopy({
    required this.pageTitle,
    required this.cardTitle,
    required this.cardSubtitle,
    required this.demoDetail,
    required this.platformDetail,
    required this.termFieldLabel,
    required this.termSheetTitle,
    required this.termUnreadyPlaceholder,
    required this.queryLabel,
    required this.queryingLabel,
    required this.loginReason,
    required this.loginCancelledNotice,
    required this.loginSuccessNotice,
    required this.loadingConnectSubtitle,
    required this.loadingQuerySubtitle,
    required this.loadingQueryTitle,
    required this.idleTitle,
    required this.idleDetail,
    required this.readyTitle,
    required this.readyDetail,
    required this.loginDetail,
    required this.emptyTitle,
    required this.emptyDetail,
    required this.unavailableDetail,
    required this.unsupportedTitle,
    required this.unsupportedDetail,
    this.formatTerm,
  });

  final String pageTitle;
  final String cardTitle;
  final String cardSubtitle;
  final String demoDetail;
  final String platformDetail;
  final String termFieldLabel;
  final String termSheetTitle;
  final String termUnreadyPlaceholder;
  final String queryLabel;
  final String queryingLabel;
  final String loginReason;
  final String loginCancelledNotice;
  final String loginSuccessNotice;
  final String loadingConnectSubtitle;
  final String loadingQuerySubtitle;
  final String Function(String termLabel) loadingQueryTitle;
  final String idleTitle;
  final String idleDetail;
  final String Function(String? termLabel) readyTitle;
  final String Function(String targetLabel, int termCount) readyDetail;
  final String Function(String targetLabel) loginDetail;
  final String emptyTitle;
  final String Function(String termLabel) emptyDetail;
  final String Function(String targetLabel) unavailableDetail;
  final String unsupportedTitle;
  final String unsupportedDetail;
  final String Function(String term)? formatTerm;

  String displayTerm(String term) => formatTerm?.call(term) ?? term;
}

/// Shared state-flow, route/term controls, and status surfaces for read-only
/// undergraduate teaching queries backed by [TeachingQuerySession].
class TeachingQueryView<T, S extends TeachingQuerySession<T>>
    extends ConsumerStatefulWidget {
  const TeachingQueryView({
    super.key,
    required this.demo,
    this.onExitDemo,
    required this.autoConnect,
    required this.icon,
    required this.keys,
    required this.copy,
    required this.sessionFactory,
    required this.hasCustomSessionFactory,
    this.loginOpener,
    this.officialPageBuilder,
    required this.resultsBuilder,
  });

  final bool demo;
  final VoidCallback? onExitDemo;
  final bool autoConnect;
  final AppIconData icon;
  final TeachingQueryKeys keys;
  final TeachingQueryCopy copy;
  final S Function() sessionFactory;
  final bool hasCustomSessionFactory;
  final TeachingQueryLoginOpener? loginOpener;
  final TeachingQueryOfficialPageBuilder<S>? officialPageBuilder;
  final TeachingQueryResultsBuilder<T, S> resultsBuilder;

  @override
  ConsumerState<TeachingQueryView<T, S>> createState() =>
      _TeachingQueryViewState<T, S>();
}

class _TeachingQueryViewState<T, S extends TeachingQuerySession<T>>
    extends ConsumerState<TeachingQueryView<T, S>> {
  S? _session;
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  String? _selectedTerm;
  String? _displayedResultTerm;
  String? _allowedResultTerm;
  int _allowedResultRevision = 0;
  bool _acceptingConnect = false;
  bool _connecting = false;
  bool _querying = false;
  bool _openingLogin = false;
  bool _openingOfficial = false;
  int _connectToken = 0;
  int _queryToken = 0;
  int _actionToken = 0;

  bool get _canRunSession =>
      widget.hasCustomSessionFactory ||
      defaultTargetPlatform == TargetPlatform.android;

  bool get _isLoading =>
      _connecting ||
      _querying ||
      (_acceptingConnect &&
          _session != null &&
          _session!.target == _target &&
          _session!.status == TeachingQueryStatus.loading);

  bool get _isBusy => _isLoading || _openingLogin || _openingOfficial;

  TeachingQueryStatus get _effectiveStatus {
    final session = _session;
    if (session == null) return TeachingQueryStatus.idle;
    if (_isLoading) return TeachingQueryStatus.loading;
    if (!_acceptingConnect || session.target != _target) {
      return TeachingQueryStatus.idle;
    }
    final status = session.status;
    if (status == TeachingQueryStatus.results ||
        status == TeachingQueryStatus.empty) {
      final sessionTerm = session.selectedTerm;
      if (_displayedResultTerm == null ||
          _displayedResultTerm != _selectedTerm ||
          (sessionTerm != null && sessionTerm != _selectedTerm)) {
        return session.terms.isEmpty || _selectedTerm == null
            ? TeachingQueryStatus.idle
            : TeachingQueryStatus.ready;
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
  void didUpdateWidget(covariant TeachingQueryView<T, S> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.demo && !widget.demo && _session == null && _canRunSession) {
      _initSession(scheduleConnect: widget.autoConnect);
    } else if (!oldWidget.demo && widget.demo && _session != null) {
      _disposeSession();
    }
  }

  void _initSession({required bool scheduleConnect}) {
    final session = widget.sessionFactory();
    _session = session;
    _target =
        session.target == CampusLoginTarget.vpn ||
            session.target == CampusLoginTarget.teaching
        ? session.target
        : CampusLoginTarget.teaching;
    _acceptingConnect = session.status != TeachingQueryStatus.idle;
    if (session.status == TeachingQueryStatus.results ||
        session.status == TeachingQueryStatus.empty) {
      _allowedResultTerm = session.selectedTerm;
      _allowedResultRevision = SchoolAdapter.sessionChanges.value;
    } else {
      _allowedResultTerm = null;
    }
    session.addListener(_onSessionChanged);
    _syncFromSession();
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
    _acceptingConnect = false;
    _connecting = false;
    _querying = false;
    _openingLogin = false;
    _openingOfficial = false;
    _selectedTerm = null;
    _displayedResultTerm = null;
    _allowedResultTerm = null;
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
    _acceptingConnect = false;
    _connecting = false;
    _querying = false;
    _selectedTerm = null;
    _displayedResultTerm = null;
    _allowedResultTerm = null;
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (!mounted || _session == null) return;
    _syncFromSession();
    setState(() {});
  }

  void _syncFromSession({String? queriedTerm}) {
    final session = _session;
    if (session == null || !_acceptingConnect || session.target != _target) {
      _displayedResultTerm = null;
      return;
    }
    final status = session.status;
    final terms = session.terms;
    final sessionTerm = session.selectedTerm;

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
        final canBindResult =
            (!_connecting &&
                !_querying &&
                !_openingLogin &&
                !_openingOfficial) &&
            _selectedTerm != null &&
            _selectedTerm == _allowedResultTerm &&
            _allowedResultRevision == SchoolAdapter.sessionChanges.value &&
            (queriedTerm == null || queriedTerm == _selectedTerm) &&
            (sessionTerm == null || sessionTerm == _selectedTerm);
        _displayedResultTerm = canBindResult ? _selectedTerm : null;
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
      _acceptingConnect = true;
      _selectedTerm = null;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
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
      _allowedResultTerm = null;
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
      title: widget.copy.termSheetTitle,
      formatTerm: widget.copy.formatTerm,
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
      _allowedResultTerm = term;
      _allowedResultRevision = SchoolAdapter.sessionChanges.value;
    });
    try {
      await session.query(term);
    } finally {
      if (mounted && token == _queryToken && identical(_session, session)) {
        _querying = false;
        _syncFromSession(queriedTerm: term);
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
      _acceptingConnect = false;
      _connecting = false;
      _querying = false;
      _selectedTerm = null;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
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
      _allowedResultTerm = null;
    });
    var available = false;
    try {
      available =
          await (widget.loginOpener?.call(
                context,
                target: target,
                reason: widget.copy.loginReason,
              ) ??
              openCampusLogin(
                context,
                target: target,
                reason: widget.copy.loginReason,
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
      showAppNotice(context, widget.copy.loginCancelledNotice);
      return;
    }
    showAppNotice(context, widget.copy.loginSuccessNotice, success: true);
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
    // Keep session entry/WebVPN prefix intact while viewing the official page.
    setState(() {
      _openingOfficial = true;
      _connecting = false;
      _querying = false;
      _displayedResultTerm = null;
      _allowedResultTerm = null;
    });
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (routeContext) =>
              widget.officialPageBuilder?.call(routeContext, session, target) ??
              TeachingQueryOfficialPage(
                session: session,
                target: target,
                icon: widget.icon,
                reloadButtonKey: widget.keys.officialReload,
                revealButtonKey: widget.keys.officialReveal,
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
      _allowedResultTerm = null;
    });
    await _connect(target);
  }

  @override
  Widget build(BuildContext context) {
    final keys = widget.keys;
    final copy = widget.copy;

    if (widget.demo) {
      return SettingsScaffold(
        title: copy.pageTitle,
        children: [
          TeachingQueryNoticeCard(
            cardKey: keys.demoCard,
            icon: AppIcons.info,
            title: '合成示例模式',
            detail: copy.demoDetail,
            actions: [
              if (widget.onExitDemo != null)
                AppActionButton(
                  key: keys.exitDemo,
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
      return SettingsScaffold(
        title: copy.pageTitle,
        children: [
          TeachingQueryNoticeCard(
            cardKey: keys.platformCard,
            icon: AppIcons.info,
            title: copy.pageTitle,
            detail: copy.platformDetail,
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
      title: copy.pageTitle,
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
    final keys = widget.keys;
    final copy = widget.copy;
    final canSwitchTarget = !_querying && !_openingLogin && !_openingOfficial;
    final selectedTerm = _selectedTerm;
    final termDisplay = selectedTerm == null
        ? copy.termUnreadyPlaceholder
        : copy.displayTerm(selectedTerm);
    final termSemantics = selectedTerm == null
        ? '${copy.termFieldLabel}，尚未获取'
        : '${copy.termFieldLabel}，$termDisplay，点击切换';

    return QuietCard(
      key: keys.controls,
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
                  child: AppIcon(widget.icon, size: 20, color: colors.primary),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(copy.cardTitle, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        copy.cardSubtitle,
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
                  key: keys.targetTeaching,
                  label: const Text('校内直连'),
                  selected: _target == CampusLoginTarget.teaching,
                  onSelected: canSwitchTarget
                      ? (_) => _selectTarget(CampusLoginTarget.teaching)
                      : null,
                ),
                ChoiceChip(
                  key: keys.targetVpn,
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
              selectorKey: keys.termSelector,
              fieldLabel: copy.termFieldLabel,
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
                  key: keys.queryButton,
                  label: _querying ? copy.queryingLabel : copy.queryLabel,
                  icon: AppIcons.search,
                  onPressed: canQuery ? _querySelectedTerm : null,
                ),
                if (status != TeachingQueryStatus.loading)
                  AppActionButton(
                    key: keys.openOfficial,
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
    required S session,
    required TeachingQueryStatus status,
  }) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final keys = widget.keys;
    final copy = widget.copy;

    switch (status) {
      case TeachingQueryStatus.loading:
        final queryLabel = _selectedTerm == null
            ? ''
            : copy.displayTerm(_selectedTerm!);
        return QuietCard(
          key: keys.loadingCard,
          cornerRadius: AppRadius.card,
          insideMargin: EdgeInsets.zero,
          child: SchoolPageLoadingView(
            compact: true,
            animate: !policy.reducedMotion,
            icon: widget.icon,
            badge: _target.label,
            title: _querying
                ? copy.loadingQueryTitle(queryLabel)
                : '正在连接${_target.label}',
            subtitle: _querying
                ? copy.loadingQuerySubtitle
                : copy.loadingConnectSubtitle,
            openSchoolButtonKey: keys.openOfficial,
            onOpenSchoolPage: (_openingOfficial || _openingLogin)
                ? null
                : _openOfficialPage,
            secondaryAction: AppActionButton(
              key: keys.cancel,
              label: '取消',
              icon: AppIcons.close,
              outlined: true,
              onPressed: _cancel,
            ),
          ),
        );

      case TeachingQueryStatus.idle:
        return TeachingQueryNoticeCard(
          cardKey: keys.idleCard,
          icon: widget.icon,
          title: copy.idleTitle,
          detail: copy.idleDetail,
          actions: [
            AppActionButton(
              key: keys.connectButton,
              label: '连接教务系统',
              icon: AppIcons.sync,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingQueryStatus.ready:
        final termLabel = _selectedTerm == null
            ? null
            : copy.displayTerm(_selectedTerm!);
        return TeachingQueryNoticeCard(
          cardKey: keys.readyCard,
          icon: AppIcons.calendar,
          title: copy.readyTitle(termLabel),
          detail: copy.readyDetail(_target.label, session.terms.length),
        );

      case TeachingQueryStatus.login:
        return TeachingQueryNoticeCard(
          cardKey: keys.loginCard,
          icon: AppIcons.info,
          title: '需要登录校园账号',
          detail: copy.loginDetail(_target.label),
          actions: [
            AppActionButton(
              key: keys.loginButton,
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
        final termLabel = copy.displayTerm(term);
        return TeachingQueryNoticeCard(
          cardKey: keys.emptyCard,
          icon: AppIcons.info,
          title: copy.emptyTitle,
          detail: copy.emptyDetail(termLabel),
          actions: [
            if (_selectedTerm != null && session.terms.contains(_selectedTerm))
              AppActionButton(
                key: keys.requeryButton,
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
          cardKey: keys.unavailableCard,
          icon: AppIcons.info,
          errorTone: true,
          title: '暂时无法连接学校服务',
          detail: copy.unavailableDetail(_target.label),
          actions: [
            if (canRetryQuery)
              AppActionButton(
                key: keys.retryQuery,
                label: '重试查询',
                icon: AppIcons.refresh,
                onPressed: _isBusy ? null : _querySelectedTerm,
              ),
            AppActionButton(
              key: keys.reconnect,
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: canRetryQuery,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingQueryStatus.unsupported:
        return TeachingQueryNoticeCard(
          cardKey: keys.unsupportedCard,
          icon: AppIcons.info,
          errorTone: true,
          title: copy.unsupportedTitle,
          detail: copy.unsupportedDetail,
          actions: [
            AppActionButton(
              key: keys.reconnect,
              label: '重新连接',
              icon: AppIcons.sync,
              outlined: true,
              onPressed: _isBusy ? null : () => unawaited(_connect(_target)),
            ),
          ],
        );

      case TeachingQueryStatus.results:
        return widget.resultsBuilder(
          context,
          session: session,
          selectedTerm: _displayedResultTerm ?? _selectedTerm ?? '',
          policy: policy,
        );
    }
  }
}
