import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../common/app_anchored_menu.dart';
import '../common/app_route_selector.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../application/teaching_query_controller.dart';
import '../../config/network_policy.dart';
import '../../design/app_tokens.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/restricted_webview.dart';
import '../../platform/session_epoch_guard.dart';
import '../../platform/teaching_query_session.dart';
import '../../platform/webview_identity.dart';
import '../common/app_controls.dart';
import '../common/app_header_layout.dart';
import '../common/app_icons.dart';
import '../common/app_info_disclosure.dart';
import '../common/app_theme.dart';
import '../auth/campus_login_page.dart';
import '../common/course_surface.dart';
import '../common/school_loading_view.dart';
import '../common/school_webview_layer.dart';
import '../settings/settings_scaffold.dart';
import '../shell/dock_pin_button.dart';
import '../common/visual_policy.dart';

/// User-facing route label for undergraduate teaching queries.
String teachingTargetLabel(CampusLoginTarget target) => switch (target) {
  CampusLoginTarget.teaching => '校园网直连',
  CampusLoginTarget.vpn => '学校 WebVPN',
  _ => target.label,
};

typedef TeachingQueryLoginOpener =
    Future<bool> Function(
      BuildContext context, {
      required CampusLoginTarget target,
      required String reason,
    });

typedef TeachingQueryOfficialPageBuilder<
  S extends TeachingQuerySession<Object?>
> = Widget Function(BuildContext context, S session, CampusLoginTarget target);

typedef TeachingQueryResultsBuilder<T> =
    Widget Function(
      BuildContext context, {
      required TeachingQueryResult<T> result,
      required AppVisualPolicy policy,
      required VoidCallback? onOpenOfficial,
      required VoidCallback? onOpenLogin,
    });

typedef TeachingQuerySliverResults = ({
  int semanticChildCount,
  List<Widget> slivers,
});

typedef TeachingQuerySliverResultsBuilder<T> =
    TeachingQuerySliverResults Function(
      BuildContext context, {
      required TeachingQueryResult<T> result,
      required AppVisualPolicy policy,
      required VoidCallback? onOpenOfficial,
    });

typedef TeachingQuerySliverLoadingBuilder =
    TeachingQuerySliverResults Function(
      BuildContext context, {
      required String selectedTerm,
      required AppVisualPolicy policy,
    });

/// Custom status notice returned by [TeachingQueryStatusNoticeBuilder].
class TeachingQueryCustomNotice {
  const TeachingQueryCustomNotice({
    required this.child,
    this.includesOfficialAction = false,
    this.requiresLogin = false,
  });

  final Widget child;
  final bool includesOfficialAction;
  final bool requiresLogin;
}

typedef TeachingQueryStatusNoticeBuilder<T> =
    TeachingQueryCustomNotice? Function(
      BuildContext context, {
      required TeachingQueryResult<T>? result,
      required TeachingQueryStatus status,
      required CampusLoginTarget target,
      required bool isBusy,
      required bool canRetryQuery,
      required VoidCallback onQuery,
      required VoidCallback onReconnect,
      required VoidCallback onLogin,
      required VoidCallback? onOpenOfficial,
    });

/// Consistent key namespace for read-only undergraduate teaching query pages.
class TeachingQueryKeys {
  const TeachingQueryKeys(this.prefix);

  final String prefix;

  Key get demoCard => ValueKey('$prefix-demo-card');
  Key get exitDemo => ValueKey('$prefix-exit-demo');
  Key get platformCard => ValueKey('$prefix-platform-card');
  Key get controls => ValueKey('$prefix-controls');
  Key get routeMenu => ValueKey('$prefix-route-menu');
  Key get routeMenuPopup => ValueKey('$prefix-route-menu-popup');
  Key get targetTeaching => ValueKey('$prefix-target-teaching');
  Key get targetVpn => ValueKey('$prefix-target-vpn');
  Key get termSelector => ValueKey('$prefix-term-selector');
  Key get termMenu => ValueKey('$prefix-term-menu');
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
    required this.loadingQueryTitle,
    required this.idleTitle,
    required this.idleDetail,
    required this.readyTitle,
    required this.loginDetail,
    required this.emptyTitle,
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
  final String Function(String termLabel) loadingQueryTitle;
  final String idleTitle;
  final String idleDetail;
  final String Function(String? termLabel) readyTitle;
  final String Function(String targetLabel) loginDetail;
  final String emptyTitle;
  final String Function(String term)? formatTerm;

  String displayTerm(String term) => formatTerm?.call(term) ?? term;
}

typedef TeachingMenuOption<T> = AppMenuOption<T>;

Future<T?> showTeachingAnchoredMenu<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<TeachingMenuOption<T>> options,
  required T? selected,
  required String headerTitle,
  required String barrierLabel,
  Key? menuKey,
  bool alignEnd = false,
  bool matchAnchorWidth = true,
  double minWidth = 188,
  double maxWidth = 340,
}) => showAppAnchoredMenu<T>(
  context: context,
  anchorContext: anchorContext,
  options: options,
  selected: selected,
  headerTitle: headerTitle,
  barrierLabel: barrierLabel,
  menuKey: menuKey,
  alignEnd: alignEnd,
  matchAnchorWidth: matchAnchorWidth,
  minWidth: minWidth,
  maxWidth: maxWidth,
);

/// Anchored compact popover for teaching term lists, keeping empty string `''`
/// selectable for course grade all-terms queries.
Future<String?> showTeachingTermPopover({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<String> terms,
  required String? selected,
  String title = '选择学年学期',
  String Function(String term)? formatTerm,
  Key? menuKey,
}) => showTeachingAnchoredMenu<String>(
  context: context,
  anchorContext: anchorContext,
  menuKey: menuKey,
  headerTitle: title,
  barrierLabel: '关闭$title',
  selected: selected,
  matchAnchorWidth: true,
  minWidth: 204,
  maxWidth: 360,
  options: [
    for (final term in terms)
      TeachingMenuOption<String>(
        value: term,
        label: formatTerm?.call(term) ?? term,
      ),
  ],
);

/// Bridges the embedded teaching tab's current route and busy state to the
/// shell's top-bar route menu action without triggering eager connections.
class TeachingQueryTabController extends ChangeNotifier {
  CampusLoginTarget _target = CampusLoginTarget.teaching;
  bool _canSwitchTarget = true;
  Future<void> Function(BuildContext anchorContext)? _onOpenRouteMenu;
  bool _disposed = false;

  CampusLoginTarget get target => _target;
  bool get canSwitchTarget => _canSwitchTarget;

  void _sync({
    required CampusLoginTarget target,
    required bool canSwitchTarget,
    required Future<void> Function(BuildContext anchorContext) onOpenRouteMenu,
  }) {
    if (_disposed) return;
    _onOpenRouteMenu = onOpenRouteMenu;
    if (_target == target && _canSwitchTarget == canSwitchTarget) return;
    _target = target;
    _canSwitchTarget = canSwitchTarget;
    _notifySafe();
  }

  void _detach(Future<void> Function(BuildContext anchorContext) handler) {
    if (!identical(_onOpenRouteMenu, handler)) return;
    _onOpenRouteMenu = null;
    final changed = _target != CampusLoginTarget.teaching || !_canSwitchTarget;
    _target = CampusLoginTarget.teaching;
    _canSwitchTarget = true;
    if (changed) _notifySafe();
  }

  void _notifySafe() {
    if (_disposed) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  void openRouteMenu(BuildContext anchorContext) {
    final handler = _onOpenRouteMenu;
    if (_disposed || handler == null || !_canSwitchTarget) return;
    unawaited(handler(anchorContext));
  }

  @override
  void dispose() {
    _disposed = true;
    _onOpenRouteMenu = null;
    super.dispose();
  }
}

/// Top-bar route switcher action bound to an embedded [TeachingQueryTabController].
class TeachingQueryRouteMenuAction extends StatelessWidget {
  const TeachingQueryRouteMenuAction({
    super.key,
    required this.controller,
    required this.buttonKey,
    this.visible = true,
    this.enabled = true,
  });
  final TeachingQueryTabController controller;
  final Key buttonKey;
  final bool visible, enabled;
  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => AppRouteSelector(
          buttonKey: buttonKey,
          label: teachingTargetLabel(controller.target),
          onOpen: enabled && controller.canSwitchTarget
              ? controller.openRouteMenu
              : null,
        ),
      ),
    );
  }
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
    required this.purpose,
    required this.dockFeature,
    required this.icon,
    required this.keys,
    required this.copy,
    required this.sessionFactory,
    required this.hasCustomSessionFactory,
    this.loginOpener,
    this.officialPageBuilder,
    this.statusNoticeBuilder,
    this.resultsShowOfficialAction,
    this.resultsBuilder,
    this.sliverResultsBuilder,
    this.sliverQueryLoadingBuilder,
    this.embedded = false,
    this.active = true,
    this.scrollController,
    this.contentInsets,
    this.tabController,
  }) : assert((resultsBuilder == null) != (sliverResultsBuilder == null));

  final bool demo;
  final VoidCallback? onExitDemo;
  final bool autoConnect;
  final TeachingQueryPurpose purpose;
  final PinnedDockFeature dockFeature;
  final AppIconData icon;
  final TeachingQueryKeys keys;
  final TeachingQueryCopy copy;
  final S Function() sessionFactory;
  final bool hasCustomSessionFactory;
  final TeachingQueryLoginOpener? loginOpener;
  final TeachingQueryOfficialPageBuilder<S>? officialPageBuilder;
  final TeachingQueryStatusNoticeBuilder<T>? statusNoticeBuilder;
  final bool Function(TeachingQueryResult<T> result)? resultsShowOfficialAction;
  final TeachingQueryResultsBuilder<T>? resultsBuilder;
  final TeachingQuerySliverResultsBuilder<T>? sliverResultsBuilder;
  final TeachingQuerySliverLoadingBuilder? sliverQueryLoadingBuilder;
  final bool embedded;
  final bool active;
  final ScrollController? scrollController;
  final EdgeInsets? contentInsets;
  final TeachingQueryTabController? tabController;

  @override
  ConsumerState<TeachingQueryView<T, S>> createState() =>
      _TeachingQueryViewState<T, S>();
}

class _TeachingQueryViewState<T, S extends TeachingQuerySession<T>>
    extends ConsumerState<TeachingQueryView<T, S>> {
  final GlobalKey _termAnchorKey = GlobalKey();
  ScrollController? _ownedScrollController;

  ScrollController get _effectiveScrollController =>
      widget.scrollController ??
      (_ownedScrollController ??= ScrollController());

  S? _session;
  final _query = TeachingQueryController<T>();
  CampusLoginTarget get _target => _query.target;
  String? get _selectedTerm => _query.selectedTerm;
  bool get _querying => _query.querying;
  bool _hasSubmittedQuery = false;
  bool _openingLogin = false;
  bool _openingOfficial = false;
  int _actionToken = 0;

  bool get _canRunSession =>
      widget.hasCustomSessionFactory ||
      defaultTargetPlatform == TargetPlatform.android;

  bool get _effectiveAutoConnect =>
      widget.embedded ? false : widget.autoConnect;

  bool get _isInactiveEmbedded => widget.embedded && !widget.active;

  bool get _canRecoverTeachingLogin {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return mounted &&
        !widget.demo &&
        !_isInactiveEmbedded &&
        defaultTargetPlatform == TargetPlatform.android &&
        ModalRoute.of(context)?.isCurrent == true &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  bool get _canSwitchTargetNow =>
      !_isInactiveEmbedded &&
      !_querying &&
      !_openingLogin &&
      !_openingOfficial &&
      !widget.demo &&
      _canRunSession;

  double get _noticeBottomInset => widget.embedded
      ? ((widget.contentInsets?.bottom ?? 0) -
                MediaQuery.paddingOf(context).bottom)
            .clamp(0.0, 200.0)
      : 0.0;

  bool get _isBusy => _query.isLoading || _openingLogin || _openingOfficial;

  Future<void> _openRouteMenuForAnchor(BuildContext anchorContext) =>
      _openRouteMenu(anchorContext: anchorContext);

  void _syncTabController() {
    widget.tabController?._sync(
      target: _target,
      canSwitchTarget:
          !_querying &&
          !_openingLogin &&
          !_openingOfficial &&
          !widget.demo &&
          _canRunSession,
      onOpenRouteMenu: _openRouteMenuForAnchor,
    );
  }

  S _ensureSession() {
    final existing = _session;
    if (existing != null) return existing;
    final session = widget.sessionFactory();
    _session = session;
    session.addListener(_onSessionChanged);
    return session;
  }

  late final VoidCallback _stopSessionListener;

  @override
  void initState() {
    super.initState();
    _stopSessionListener = schoolSessionEpoch.listen(_onSchoolSessionChanged);
    if (!widget.embedded && !widget.demo && _canRunSession) {
      _initSession(scheduleConnect: _effectiveAutoConnect);
    } else {
      _syncTabController();
    }
  }

  @override
  void didUpdateWidget(covariant TeachingQueryView<T, S> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.tabController, widget.tabController)) {
      oldWidget.tabController?._detach(_openRouteMenuForAnchor);
    }
    if (widget.embedded) {
      if ((oldWidget.active && !widget.active) ||
          (!oldWidget.demo && widget.demo)) {
        _deactivateEmbedded();
        return;
      }
      _syncTabController();
      return;
    }
    if (oldWidget.demo && !widget.demo && _session == null && _canRunSession) {
      _initSession(scheduleConnect: _effectiveAutoConnect);
    } else if (!oldWidget.demo && widget.demo && _session != null) {
      _disposeSession();
    }
    _syncTabController();
  }

  void _deactivateEmbedded() {
    _disposeSession();
    final externalScroll = widget.scrollController;
    if (externalScroll != null &&
        externalScroll.hasClients &&
        externalScroll.offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.embedded &&
            !widget.active &&
            externalScroll.hasClients &&
            externalScroll.offset > 0) {
          externalScroll.jumpTo(0);
        }
      });
    }
    _syncTabController();
  }

  void _initSession({required bool scheduleConnect}) {
    final session = _ensureSession();
    _query.initialize(session);
    _hasSubmittedQuery = _query.result != null;
    _syncTabController();
    if (scheduleConnect && session.status == TeachingQueryStatus.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            widget.demo ||
            _isInactiveEmbedded ||
            !identical(_session, session)) {
          return;
        }
        if (session.status == TeachingQueryStatus.idle && !_isBusy) {
          unawaited(_connect(_target, allowAutoRecovery: true));
        }
      });
    }
  }

  void _disposeSession() {
    _actionToken++;
    _hasSubmittedQuery = false;
    _openingLogin = false;
    _openingOfficial = false;
    _query.reset(resetTarget: true);
    final session = _session;
    _session = null;
    if (session != null) {
      session.removeListener(_onSessionChanged);
      session.dispose();
    }
  }

  @override
  void dispose() {
    widget.tabController?._detach(_openRouteMenuForAnchor);
    _stopSessionListener();
    _disposeSession();
    _ownedScrollController?.dispose();
    super.dispose();
  }

  void _onSchoolSessionChanged() {
    if (widget.embedded) {
      _disposeSession();
    } else {
      _actionToken++;
      _query.reset();
      _openingLogin = false;
      _openingOfficial = false;
    }
    _syncTabController();
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    final session = _session;
    if (!mounted || session == null || _isInactiveEmbedded) return;
    setState(() => _query.accept(session));
    _syncTabController();
  }

  void _finishRequest(S session, Object request) {
    if (mounted &&
        !_isInactiveEmbedded &&
        identical(_session, session) &&
        _query.finish(request, session)) {
      _syncTabController();
      setState(() {});
    }
  }

  Future<void> _connect(
    CampusLoginTarget target, {
    bool allowAutoRecovery = false,
  }) async {
    if (!mounted || widget.demo || !_canRunSession || _isInactiveEmbedded) {
      return;
    }
    final session = _ensureSession();
    final revision = schoolSessionEpoch.capture();
    final action = ++_actionToken;
    final request = _query.beginConnect(target);
    setState(() {});
    _syncTabController();
    try {
      await session.connect(target, requestId: request);
    } finally {
      _finishRequest(session, request);
    }
    if (!allowAutoRecovery ||
        target != CampusLoginTarget.teaching ||
        _query.status != TeachingQueryStatus.login) {
      return;
    }
    await _maybeAutoRecoverLogin(
      session: session,
      action: action,
      revision: revision,
    );
  }

  Future<void> _maybeAutoRecoverLogin({
    required S session,
    required int action,
    required int revision,
  }) async {
    bool canContinue() =>
        _canRecoverTeachingLogin &&
        action == _actionToken &&
        identical(_session, session) &&
        schoolSessionEpoch.isCurrent(revision) &&
        _target == CampusLoginTarget.teaching &&
        !_isBusy &&
        _query.status == TeachingQueryStatus.login;

    if (!canContinue()) return;
    final consent = await CampusNativeLogin.teachingConsentForRecovery();
    if (consent == null || !consent.authorized || !canContinue()) return;
    await _openLogin(
      teachingQuery: (purpose: widget.purpose, consent: consent),
    );
  }

  void _selectTarget(CampusLoginTarget target) {
    if (target == _target ||
        _isInactiveEmbedded ||
        _querying ||
        _openingLogin ||
        _openingOfficial ||
        widget.demo ||
        !_canRunSession ||
        (!widget.embedded && _session == null)) {
      return;
    }
    unawaited(_connect(target, allowAutoRecovery: true));
  }

  Future<void> _openRouteMenu({required BuildContext anchorContext}) async {
    if (!_canSwitchTargetNow || (!widget.embedded && _session == null)) {
      return;
    }
    final action = _actionToken;
    final picked = await showAppRouteMenu<CampusLoginTarget>(
      context: context,
      anchorContext: anchorContext,
      menuKey: widget.keys.routeMenuPopup,

      selected: _target,
      options: [
        TeachingMenuOption<CampusLoginTarget>(
          value: CampusLoginTarget.teaching,
          label: teachingTargetLabel(CampusLoginTarget.teaching),
          itemKey: widget.keys.targetTeaching,
        ),
        TeachingMenuOption<CampusLoginTarget>(
          value: CampusLoginTarget.vpn,
          label: teachingTargetLabel(CampusLoginTarget.vpn),
          itemKey: widget.keys.targetVpn,
        ),
      ],
    );
    if (!mounted ||
        picked == null ||
        _isInactiveEmbedded ||
        action != _actionToken) {
      return;
    }
    _selectTarget(picked);
  }

  Future<void> _pickTerm() async {
    final session = _session;
    final anchorContext = _termAnchorKey.currentContext;
    if (_isInactiveEmbedded ||
        _isBusy ||
        session == null ||
        !_query.canPickTerm ||
        anchorContext == null) {
      return;
    }
    final action = _actionToken;
    final picked = await showTeachingTermPopover(
      context: context,
      anchorContext: anchorContext,
      menuKey: widget.keys.termMenu,
      terms: _query.terms,
      selected: _selectedTerm,
      title: widget.copy.termSheetTitle,
      formatTerm: widget.copy.formatTerm,
    );
    if (!mounted ||
        picked == null ||
        _isInactiveEmbedded ||
        action != _actionToken ||
        !identical(_session, session)) {
      return;
    }
    setState(() => _query.selectTerm(picked));
  }

  Future<void> _querySelectedTerm() async {
    final session = _session;
    final term = _selectedTerm;
    if (_isInactiveEmbedded || _isBusy || session == null || term == null) {
      return;
    }
    final request = _query.beginQuery();
    if (request == null) return;
    final wasCompact = _hasSubmittedQuery;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final scroll = _effectiveScrollController;
    setState(() => _hasSubmittedQuery = true);
    _syncTabController();
    if (!wasCompact && scroll.hasClients && scroll.offset > 0) {
      if (reducedMotion) {
        scroll.jumpTo(0);
      } else {
        unawaited(
          scroll.animateTo(
            0,
            duration: AppMotion.segment,
            curve: AppMotion.segmentCurve,
          ),
        );
      }
    }
    try {
      await session.query(term, requestId: request);
    } finally {
      _finishRequest(session, request);
    }
  }

  void _cancel() {
    final session = _session;
    if (session == null) return;
    _actionToken++;
    setState(() => _query.reset());
    session.cancel();
    _syncTabController();
  }

  Future<void> _openLogin({TeachingQueryRecovery? teachingQuery}) async {
    final session = _session;
    if (!mounted ||
        widget.demo ||
        _isInactiveEmbedded ||
        session == null ||
        _openingLogin ||
        _openingOfficial) {
      return;
    }
    if (_query.isLoading) _cancel();
    final target = _target;
    final revision = schoolSessionEpoch.capture();
    final action = ++_actionToken;
    setState(() {
      _openingLogin = true;
      _query.detachResult();
    });
    _syncTabController();
    var available = false;
    try {
      final opener = widget.loginOpener;
      if (opener != null) {
        available = await opener(
          context,
          target: target,
          reason: widget.copy.loginReason,
        );
      } else {
        var recovery = teachingQuery;
        if (recovery == null &&
            target == CampusLoginTarget.teaching &&
            _canRecoverTeachingLogin) {
          final consent = await CampusNativeLogin.teachingConsentForRecovery();
          if (!mounted ||
              _isInactiveEmbedded ||
              action != _actionToken ||
              !identical(_session, session) ||
              !schoolSessionEpoch.isCurrent(revision)) {
            return;
          }
          if (consent != null && consent.authorized) {
            recovery = (purpose: widget.purpose, consent: consent);
          }
        }
        if (recovery != null &&
            (target != CampusLoginTarget.teaching ||
                !_canRecoverTeachingLogin ||
                !recovery.consent.authorized)) {
          if (teachingQuery != null) return;
          recovery = null;
        }
        available = await openCampusLogin(
          context,
          target: target,
          reason: widget.copy.loginReason,
          recoverSavedCredentials: recovery != null,
          teachingQuery: recovery,
        );
      }
    } finally {
      if (mounted && action == _actionToken) {
        setState(() => _openingLogin = false);
        _syncTabController();
      }
    }
    if (!mounted ||
        _isInactiveEmbedded ||
        action != _actionToken ||
        !identical(_session, session) ||
        !schoolSessionEpoch.isCurrent(revision)) {
      return;
    }
    final bottomInset = _noticeBottomInset;
    if (!available) {
      showAppNotice(
        context,
        widget.copy.loginCancelledNotice,
        bottomInset: bottomInset,
      );
      return;
    }
    showAppNotice(
      context,
      widget.copy.loginSuccessNotice,
      success: true,
      bottomInset: bottomInset,
    );
    await _connect(target, allowAutoRecovery: false);
  }

  Future<void> _openOfficialPage() async {
    if (!mounted ||
        widget.demo ||
        _isInactiveEmbedded ||
        !_canRunSession ||
        _openingOfficial ||
        _openingLogin) {
      return;
    }
    final wasAcceptingConnect = _query.connected;
    final session = _session ?? _ensureSession();
    final target = _target;
    final revision = schoolSessionEpoch.capture();
    final action = ++_actionToken;
    // Keep the official entry and VPN prefix while detaching visible data.
    setState(() {
      _openingOfficial = true;
      _query.detachResult();
    });
    _syncTabController();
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
      if (mounted && action == _actionToken) {
        setState(() => _openingOfficial = false);
        _syncTabController();
      }
    }
    if (!mounted ||
        _isInactiveEmbedded ||
        action != _actionToken ||
        !identical(_session, session) ||
        !schoolSessionEpoch.isCurrent(revision)) {
      return;
    }
    if (widget.embedded && !wasAcceptingConnect) {
      _disposeSession();
      setState(() {});
      _syncTabController();
      return;
    }
    await _connect(target, allowAutoRecovery: false);
  }

  static const double _maxContentWidth = 560;

  Widget _buildEmbeddedScrollBody({
    Widget? fillChild,
    List<Widget> children = const [],
    Widget? contentSliver,
    int? semanticChildCount,
  }) {
    final insets = widget.contentInsets ?? EdgeInsets.zero;
    return FocusTraversalGroup(
      child: CustomScrollView(
        key: ValueKey('embedded-${widget.keys.prefix}-page'),
        controller: _effectiveScrollController,
        semanticChildCount: semanticChildCount,
        slivers: [
          PinnedHeaderSliver(child: SizedBox(height: insets.top)),
          if (fillChild != null)
            SliverLayoutBuilder(
              builder: (context, sliverConstraints) {
                final minHeight = math.max(
                  0.0,
                  sliverConstraints.viewportMainAxisExtent -
                      insets.top -
                      AppSpace.md -
                      insets.bottom -
                      AppSpace.xxl,
                );
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.lg + insets.left,
                    AppSpace.md,
                    AppSpace.lg + insets.right,
                    insets.bottom + AppSpace.xxl,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minHeight),
                      child: fillChild,
                    ),
                  ),
                );
              },
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                AppSpace.lg + insets.left,
                AppSpace.md,
                AppSpace.lg + insets.right,
                insets.bottom + AppSpace.xxl,
              ),
              sliver: contentSliver ?? SliverList.list(children: children),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = widget.keys;
    final copy = widget.copy;

    if (widget.demo) {
      final notice = TeachingQueryNoticeCard(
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
      );
      if (widget.embedded) {
        return _buildEmbeddedScrollBody(children: [notice]);
      }
      return SettingsScaffold(
        title: copy.pageTitle,
        actions: [DockPinButton(widget.dockFeature)],
        children: [notice],
      );
    }

    if (!_canRunSession || (!widget.embedded && _session == null)) {
      final notice = TeachingQueryNoticeCard(
        cardKey: keys.platformCard,
        icon: AppIcons.info,
        title: copy.pageTitle,
        detail: copy.platformDetail,
      );
      if (widget.embedded) {
        return _buildEmbeddedScrollBody(children: [notice]);
      }
      return SettingsScaffold(
        title: copy.pageTitle,
        actions: [DockPinButton(widget.dockFeature)],
        children: [notice],
      );
    }

    final status = _query.status;
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final interactive = !_isBusy && !_isInactiveEmbedded;
    final canPickTerm = interactive && _query.canPickTerm;
    final canQuery = interactive && _query.canQuery;
    final canSwitchTarget = _canSwitchTargetNow;
    final compact = _hasSubmittedQuery;
    final sliverQueryLoadingBuilder = widget.sliverQueryLoadingBuilder;
    final useSliverQueryLoading =
        status == TeachingQueryStatus.loading &&
        _querying &&
        _selectedTerm != null &&
        sliverQueryLoadingBuilder != null;
    final compactQueryLoading =
        useSliverQueryLoading &&
        MediaQuery.sizeOf(context).width <= 360 &&
        MediaQuery.textScalerOf(context).scale(1.0) >= 1.75;

    final custom = _customNotice(context, status);
    // Keep a filter for recoverable query errors, but let the notice own
    // the sole retry/login action. An empty string is a valid all-terms ID.
    final hasTerm =
        _selectedTerm != null && _query.terms.contains(_selectedTerm);
    final showQuery =
        _querying ||
        (hasTerm &&
            (status == TeachingQueryStatus.ready ||
                status == TeachingQueryStatus.results));
    final showFilter =
        showQuery ||
        (hasTerm &&
            canPickTerm &&
            custom?.requiresLogin != true &&
            (status == TeachingQueryStatus.unavailable ||
                status == TeachingQueryStatus.unsupported ||
                status == TeachingQueryStatus.empty));
    Widget enter(Widget child, {bool sliver = false}) {
      if (policy.reducedMotion) return child;
      // Replace stale actions/results immediately. Only paint the new state.
      return TweenAnimationBuilder<double>(
        key: ValueKey(status),
        tween: Tween(begin: 0, end: 1),
        duration: AppMotion.contentEnter,
        curve: AppMotion.fluidCurve,
        child: child,
        builder: (context, opacity, content) => sliver
            ? SliverOpacity(
                opacity: opacity,
                alwaysIncludeSemantics: true,
                sliver: content,
              )
            : Opacity(
                opacity: opacity,
                alwaysIncludeSemantics: true,
                child: content,
              ),
      );
    }

    final controlsAndStatus = Column(
      key: showFilter ? null : keys.controls,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showFilter)
          _buildControlsCard(
            context,
            showQuery: showQuery,
            policy: policy,
            compact: compact,
            canPickTerm: canPickTerm,
            canQuery: canQuery,
            compactQueryLabel: compactQueryLoading,
          ),
        if (useSliverQueryLoading) ...[
          const SizedBox(height: AppSpace.xs),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                key: keys.cancel,
                onPressed: _cancel,
                style: TextButton.styleFrom(
                  minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
                  padding: compactQueryLoading
                      ? const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm,
                          vertical: AppSpace.sm,
                        )
                      : null,
                ),
                child: Text(
                  compactQueryLoading ? '取消' : '取消查询',
                  semanticsLabel: compactQueryLoading ? '取消查询' : null,
                ),
              ),
              _buildLowWeightOfficialButton(
                context,
                policy,
                compactLabel: compactQueryLoading,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
        ] else
          enter(
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _buildStatusAndOfficialWidgets(
                context,
                status: status,
                custom: custom,
                policy: policy,
              ),
            ),
          ),
      ],
    );

    Widget? fillChild;
    Widget? contentSliver;
    final sliverResultsBuilder = widget.sliverResultsBuilder;
    final sliverResults = useSliverQueryLoading
        ? sliverQueryLoadingBuilder(
            context,
            selectedTerm: _selectedTerm!,
            policy: policy,
          )
        : status == TeachingQueryStatus.results && sliverResultsBuilder != null
        ? sliverResultsBuilder(
            context,
            result: _query.result!,
            policy: policy,
            onOpenOfficial: _openingOfficial || _openingLogin
                ? null
                : _openOfficialPage,
          )
        : null;
    if (sliverResults != null) {
      final content = SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: controlsAndStatus),
          if (useSliverQueryLoading || policy.reducedMotion)
            ...sliverResults.slivers
          else
            enter(
              SliverMainAxisGroup(slivers: sliverResults.slivers),
              sliver: true,
            ),
        ],
      );
      contentSliver = SliverLayoutBuilder(
        builder: (context, constraints) => SliverPadding(
          padding: EdgeInsets.symmetric(
            horizontal: math.max(
              0.0,
              (constraints.crossAxisExtent - _maxContentWidth) / 2,
            ),
          ),
          sliver: content,
        ),
      );
    } else {
      final alignedContent = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        child: controlsAndStatus,
      );
      final alignment = compact ? Alignment.topCenter : Alignment.center;
      fillChild = policy.reducedMotion
          ? Align(alignment: alignment, child: alignedContent)
          : AnimatedAlign(
              alignment: alignment,
              duration: AppMotion.navigation,
              curve: AppMotion.navigationCurve,
              child: alignedContent,
            );
    }

    if (widget.embedded) {
      return _buildEmbeddedScrollBody(
        fillChild: fillChild,
        contentSliver: contentSliver,
        semanticChildCount: sliverResults?.semanticChildCount,
      );
    }

    return SettingsScaffold(
      title: copy.pageTitle,
      scrollController: _effectiveScrollController,
      actions: [
        AppRouteSelector(
          buttonKey: keys.routeMenu,
          label: teachingTargetLabel(_target),
          onOpen: canSwitchTarget ? _openRouteMenuForAnchor : null,
        ),
        const SizedBox(width: AppSpace.sm),
        DockPinButton(widget.dockFeature),
      ],
      fillChild: fillChild,
      contentSliver: contentSliver,
      semanticChildCount: sliverResults?.semanticChildCount,
    );
  }

  Widget _buildControlsCard(
    BuildContext context, {
    required AppVisualPolicy policy,
    required bool showQuery,
    required bool compact,
    required bool canPickTerm,
    required bool canQuery,
    bool compactQueryLabel = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final keys = widget.keys;
    final copy = widget.copy;
    final selectedTerm = _selectedTerm;
    final termDisplay = selectedTerm == null
        ? copy.termUnreadyPlaceholder
        : copy.displayTerm(selectedTerm);
    final termSemantics = selectedTerm == null
        ? '${copy.termFieldLabel}，尚未获取'
        : '${copy.termFieldLabel}，$termDisplay，点击切换';

    final termSelector = TeachingTermSelector(
      anchorKey: _termAnchorKey,
      selectorKey: keys.termSelector,
      fieldLabel: copy.termFieldLabel,
      displayText: termDisplay,
      hasSelection: selectedTerm != null,
      semanticsLabel: termSemantics,
      enabled: canPickTerm,
      compact: compact,
      highContrast: policy.highContrast,
      onTap: _pickTerm,
    );

    final Widget cardBody;
    if (!showQuery) {
      cardBody = termSelector;
    } else if (compact) {
      cardBody = LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(1.0);
          final stacked = constraints.maxWidth < 320 || scale >= 1.35;
          final queryButton = AppActionButton(
            key: keys.queryButton,
            label: _querying
                ? (stacked && !compactQueryLabel ? copy.queryingLabel : '查询中')
                : copy.queryLabel,
            icon: AppIcons.search,
            prominent: true,
            expand: stacked,
            horizontalInset: stacked ? AppControl.inset : AppSpace.md,
            onPressed: canQuery ? _querySelectedTerm : null,
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                termSelector,
                const SizedBox(height: AppSpace.sm),
                queryButton,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: termSelector),
              const SizedBox(width: AppSpace.sm),
              queryButton,
            ],
          );
        },
      );
    } else {
      cardBody = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
                child: AppIcon(widget.icon, size: 20, color: colors.primary),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Text(copy.cardTitle, style: theme.textTheme.titleMedium),
              ),
              AppInfoDisclosure(label: '查询说明', content: copy.cardSubtitle),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          termSelector,
          const SizedBox(height: AppSpace.md),
          AppActionButton(
            key: keys.queryButton,
            label: _querying ? copy.queryingLabel : copy.queryLabel,
            icon: AppIcons.search,
            prominent: true,
            expand: true,
            onPressed: canQuery ? _querySelectedTerm : null,
          ),
        ],
      );
    }

    final cardPadding = EdgeInsets.all(
      compact ? AppSpace.md : AppLayout.compactCardInset,
    );
    return QuietCard(
      key: keys.controls,
      cornerRadius: AppRadius.card,
      insideMargin: EdgeInsets.zero,
      child: policy.reducedMotion
          ? Padding(padding: cardPadding, child: cardBody)
          : AnimatedPadding(
              padding: cardPadding,
              duration: AppMotion.segment,
              curve: AppMotion.segmentCurve,
              child: AnimatedSize(
                duration: AppMotion.segment,
                curve: AppMotion.segmentCurve,
                alignment: Alignment.topCenter,
                child: cardBody,
              ),
            ),
    );
  }

  TeachingQueryCustomNotice? _customNotice(
    BuildContext context,
    TeachingQueryStatus status,
  ) {
    final builder = widget.statusNoticeBuilder;
    if (_session == null ||
        builder == null ||
        status == TeachingQueryStatus.loading ||
        (status == TeachingQueryStatus.results &&
            widget.sliverResultsBuilder == null)) {
      return null;
    }
    return builder(
      context,
      result: _query.result,
      status: status,
      target: _target,
      isBusy: _isBusy,
      canRetryQuery: _query.canQuery,
      onQuery: _querySelectedTerm,
      onReconnect: () => unawaited(_connect(_target, allowAutoRecovery: true)),
      onLogin: _openLogin,
      onOpenOfficial: _openingOfficial || _openingLogin
          ? null
          : _openOfficialPage,
    );
  }

  List<Widget> _buildStatusAndOfficialWidgets(
    BuildContext context, {
    required TeachingQueryStatus status,
    required TeachingQueryCustomNotice? custom,
    required AppVisualPolicy policy,
  }) {
    final keys = widget.keys;
    final copy = widget.copy;
    final targetLabel = teachingTargetLabel(_target);
    final terms = _query.terms;
    final canRetryQuery =
        terms.isNotEmpty &&
        _selectedTerm != null &&
        terms.contains(_selectedTerm);
    final officialCallback = (_openingOfficial || _openingLogin)
        ? null
        : _openOfficialPage;

    if (custom != null) {
      return [
        const SizedBox(height: AppSpace.md),
        custom.child,
        if (!custom.includesOfficialAction) ...[
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ],
      ];
    }

    switch (status) {
      case TeachingQueryStatus.loading:
        final queryLabel = _selectedTerm == null
            ? ''
            : copy.displayTerm(_selectedTerm!);
        return [
          const SizedBox(height: AppSpace.md),
          QuietCard(
            key: keys.loadingCard,
            cornerRadius: AppRadius.card,
            insideMargin: EdgeInsets.zero,
            child: SchoolPageLoadingView(
              compact: true,
              animate: !policy.reducedMotion,
              icon: widget.icon,
              badge: targetLabel,
              title: _querying
                  ? copy.loadingQueryTitle(queryLabel)
                  : '正在连接$targetLabel',
              subtitle: _querying ? '读取官方记录' : '获取可选学期',
              openSchoolButtonKey: keys.openOfficial,
              onOpenSchoolPage: officialCallback,
              secondaryAction: AppActionButton(
                key: keys.cancel,
                label: '取消',
                icon: AppIcons.close,
                outlined: true,
                onPressed: _cancel,
              ),
            ),
          ),
        ];

      case TeachingQueryStatus.idle:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.idleCard,
            icon: widget.icon,
            title: copy.idleTitle,
            detail: '线路 · $targetLabel',
            infoDisclosure: AppInfoDisclosure(
              label: '查询说明',
              content: copy.idleDetail,
            ),
            actions: [
              AppActionButton(
                key: keys.connectButton,
                label: '连接教务系统',
                icon: AppIcons.sync,
                prominent: true,
                expand: true,
                onPressed: _isBusy
                    ? null
                    : () =>
                          unawaited(_connect(_target, allowAutoRecovery: true)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.ready:
        if (terms.isEmpty) {
          return [
            TeachingQueryNoticeCard(
              cardKey: keys.unavailableCard,
              icon: AppIcons.info,
              title: '未获取可选学期',
              actions: [
                AppActionButton(
                  key: keys.reconnect,
                  label: '重新连接',
                  prominent: true,
                  icon: AppIcons.sync,
                  onPressed: _isBusy
                      ? null
                      : () => unawaited(
                          _connect(_target, allowAutoRecovery: true),
                        ),
                ),
              ],
            ),
            Center(child: _buildLowWeightOfficialButton(context, policy)),
          ];
        }
        final termLabel = _selectedTerm == null
            ? null
            : copy.displayTerm(_selectedTerm!);
        return [
          const SizedBox(height: AppSpace.md),
          _TeachingReadyStrip(
            key: keys.readyCard,
            title: copy.readyTitle(termLabel),
          ),
          const SizedBox(height: AppSpace.xs),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.login:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.loginCard,
            icon: AppIcons.info,
            title: '需要登录校园账号',
            detail: targetLabel,
            infoDisclosure: AppInfoDisclosure(
              label: '登录说明',
              content: copy.loginDetail(targetLabel),
            ),
            actions: [
              AppActionButton(
                key: keys.loginButton,
                label: '登录校园账号',
                icon: AppIcons.globe,
                prominent: true,
                expand: true,
                onPressed: (_openingLogin || _openingOfficial)
                    ? null
                    : _openLogin,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.empty:
        final term = _query.result!.term;
        final termLabel = copy.displayTerm(term);
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.emptyCard,
            icon: AppIcons.info,
            title: copy.emptyTitle,
            detail: termLabel,
            actions: [
              if (_selectedTerm != null && terms.contains(_selectedTerm))
                AppActionButton(
                  key: keys.requeryButton,
                  label: '重新查询',
                  icon: AppIcons.refresh,
                  prominent: true,
                  onPressed: _isBusy ? null : _querySelectedTerm,
                ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Center(child: _buildLowWeightOfficialButton(context, policy)),
        ];

      case TeachingQueryStatus.unavailable:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.unavailableCard,
            icon: AppIcons.info,
            errorTone: true,
            title: canRetryQuery ? '本次查询未完成' : '连接失败',
            detail: '$targetLabel · 连接失败或超时',
            actions: [
              if (canRetryQuery)
                AppActionButton(
                  key: keys.retryQuery,
                  label: '重试查询',
                  icon: AppIcons.refresh,
                  prominent: true,
                  onPressed: _isBusy ? null : _querySelectedTerm,
                ),
              AppActionButton(
                key: keys.reconnect,
                label: '重新连接',
                icon: AppIcons.sync,
                outlined: canRetryQuery,
                prominent: !canRetryQuery,
                onPressed: _isBusy
                    ? null
                    : () =>
                          unawaited(_connect(_target, allowAutoRecovery: true)),
              ),
              AppActionButton(
                key: keys.openOfficial,
                label: '打开学校页面',
                icon: AppIcons.globe,
                outlined: true,
                onPressed: officialCallback,
              ),
            ],
          ),
        ];

      case TeachingQueryStatus.unsupported:
        return [
          const SizedBox(height: AppSpace.md),
          TeachingQueryNoticeCard(
            cardKey: keys.unsupportedCard,
            icon: AppIcons.info,
            errorTone: true,
            title: '暂不支持解析此页面',
            detail: '请打开学校页面查看',
            actions: [
              AppActionButton(
                key: keys.openOfficial,
                label: '打开学校页面',
                icon: AppIcons.globe,
                prominent: true,
                onPressed: officialCallback,
              ),
              AppActionButton(
                key: keys.reconnect,
                label: '重新连接',
                icon: AppIcons.sync,
                outlined: true,
                onPressed: _isBusy
                    ? null
                    : () =>
                          unawaited(_connect(_target, allowAutoRecovery: true)),
              ),
            ],
          ),
        ];

      case TeachingQueryStatus.results:
        final result = _query.result!;
        final includesOfficial =
            widget.resultsShowOfficialAction?.call(result) ?? false;
        final resultsBuilder = widget.resultsBuilder;
        return [
          if (!includesOfficial) ...[
            const SizedBox(height: AppSpace.xs),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _buildLowWeightOfficialButton(context, policy),
            ),
            const SizedBox(height: AppSpace.xs),
          ] else
            const SizedBox(height: AppSpace.md),
          if (resultsBuilder != null)
            resultsBuilder(
              context,
              result: result,
              policy: policy,
              onOpenOfficial: officialCallback,
              onOpenLogin: (_openingLogin || _openingOfficial)
                  ? null
                  : _openLogin,
            ),
        ];
    }
  }

  Widget _buildLowWeightOfficialButton(
    BuildContext context,
    AppVisualPolicy policy, {
    bool compactLabel = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final disabled = _openingOfficial || _openingLogin;
    final fg = disabled
        ? colors.onSurface.withValues(alpha: .38)
        : (policy.highContrast ? colors.onSurface : colors.onSurfaceVariant);

    return TextButton.icon(
      key: widget.keys.openOfficial,
      onPressed: disabled ? null : _openOfficialPage,
      style: TextButton.styleFrom(
        minimumSize: const Size(AppLayout.minTap, AppLayout.minTap),
        padding: EdgeInsets.symmetric(
          horizontal: compactLabel ? AppSpace.sm : AppSpace.md,
          vertical: AppSpace.sm,
        ),
        foregroundColor: fg,
      ),
      icon: AppIcon(AppIcons.globe, size: 16, color: fg),
      label: Text(
        compactLabel ? '学校页面' : '打开学校页面',
        semanticsLabel: compactLabel ? '打开学校页面' : null,
      ),
    );
  }
}

class _TeachingReadyStrip extends StatelessWidget {
  const _TeachingReadyStrip({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: AppIcon(AppIcons.calendar, size: 16, color: colors.primary),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: tabularTime,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TeachingTermSelector extends StatelessWidget {
  const TeachingTermSelector({
    super.key,
    this.anchorKey,
    this.selectorKey,
    required this.fieldLabel,
    required this.displayText,
    required this.hasSelection,
    required this.semanticsLabel,
    required this.enabled,
    required this.highContrast,
    required this.onTap,
    this.compact = false,
  });

  final Key? anchorKey;
  final Key? selectorKey;
  final String fieldLabel;
  final String displayText;
  final bool hasSelection;
  final String semanticsLabel;
  final bool enabled;
  final bool highContrast;
  final VoidCallback? onTap;
  final bool compact;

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
        key: anchorKey,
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
              padding: EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: compact ? AppSpace.sm : AppSpace.control,
              ),
              child: Row(
                children: [
                  AppIcon(
                    AppIcons.calendar,
                    size: compact ? 16 : AppControl.icon,
                    color: enabled ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: compact
                        ? Text(
                            displayText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: hasSelection
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                              fontWeight: hasSelection
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              fontFeatures: tabularTime,
                            ),
                          )
                        : Column(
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
                    size: compact ? 16 : 18,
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

/// Loading shows only the heading. Reserve the count line when it will wrap.
class TeachingQuerySectionHeader extends StatelessWidget {
  const TeachingQuerySectionHeader({
    super.key,
    required this.title,
    this.countLabel,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpace.xs,
      0,
      AppSpace.xs,
      AppSpace.md,
    ),
  });

  final String title;
  final String? countLabel;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleMedium!;
    final statusStyle = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.primary,
      fontWeight: FontWeight.w600,
      fontFeatures: tabularTime,
    );
    final heading = Semantics(
      header: true,
      child: Text(title, style: titleStyle),
    );
    final label = countLabel;
    // Measure a single-digit count without rendering or announcing a placeholder.
    final countSize = AppHeaderLayout.measureText(
      context,
      label ?? '共 0 条记录',
      statusStyle,
    );
    final count = label == null
        ? null
        : Text(label, textAlign: TextAlign.end, style: statusStyle);
    final inlineWidth =
        AppHeaderLayout.measureText(context, title, titleStyle).width +
        AppSpace.sm +
        countSize.width;
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (inlineWidth > constraints.maxWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: AppSpace.xs),
                count ?? SizedBox(height: countSize.height),
              ],
            );
          }
          if (count == null) return heading;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: heading),
              const SizedBox(width: AppSpace.sm),
              count,
            ],
          );
        },
      ),
    );
  }
}

class TeachingQueryNoticeCard extends StatelessWidget {
  const TeachingQueryNoticeCard({
    super.key,
    required this.cardKey,
    required this.icon,
    required this.title,
    this.detail,
    this.infoDisclosure,
    this.errorTone = false,
    this.actions = const [],
  });

  final Key cardKey;
  final AppIconData icon;
  final String title;
  final String? detail;
  final Widget? infoDisclosure;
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
              children: [
                if (infoDisclosure == null) ...[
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
                ],
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
                ?infoDisclosure,
              ],
            ),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: AppSpace.xs),
              Text(
                detail!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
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
  bool _exiting = false;
  int _historyRevision = 0;
  int _httpsUpgrades = 0;
  final Set<String> _upgradedHttpUrls = <String>{};
  String? _error;
  String? _blockedNotice;

  bool get _acceptWebEvents => mounted && !_exiting;

  void _showError(InAppWebViewController? web, String message) {
    if (!_acceptWebEvents) return;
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
    if (!_acceptWebEvents || !sameWebViewController(web, _web)) return false;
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
      if (!_acceptWebEvents ||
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
    final routeLabel = teachingTargetLabel(widget.target);

    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          // The route remains mounted while the exit animation runs.
          _exiting = true;
        } else if (_canGoBack) {
          unawaited(_goBack());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('学校页面 · $routeLabel'),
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
              ? _buildRecovery(
                  context,
                  '当前学校入口来源不受信任，已停止加载。',
                  allowReload: false,
                )
              : _error != null
              ? _buildRecovery(context, _error!)
              : _buildWebContent(context, initialUrl, routeLabel),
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

  Widget _buildWebContent(
    BuildContext context,
    String initialUrl,
    String routeLabel,
  ) {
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
              SchoolWebViewLayer(
                covered: covered,
                child: _buildWebView(initialUrl),
              ),
              if (covered)
                Positioned.fill(
                  child: ColoredBox(
                    color: colors.surface,
                    child: SchoolPageLoadingView(
                      title: '正在连接$routeLabel',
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

  Widget _buildWebView(String initialUrl) => RestrictedWebViewGate(
    builder: (_) => InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(initialUrl)),
      initialSettings: restrictedWebViewSettings(
        preferredContentMode: UserPreferredContentMode.DESKTOP,
        supportMultipleWindows: true,
        cacheEnabled: false,
      ),
      onWebViewCreated: (web) => _web = web,
      shouldOverrideUrlLoading: (web, action) async {
        if (!_acceptWebEvents || !sameWebViewController(web, _web)) {
          return NavigationActionPolicy.CANCEL;
        }
        final address = action.request.url?.toString();
        final upgraded = widget.target.upgradeSameHostHttps(address);
        if (upgraded != null &&
            action.isForMainFrame &&
            widget.session.allowsNavigation(upgraded.toString())) {
          if (++_httpsUpgrades <= CampusLoginPolicy.maxHttpsUpgrades) {
            if (address != null) _upgradedHttpUrls.add(address);
            await web.loadUrl(
              urlRequest: URLRequest(url: WebUri.uri(upgraded)),
            );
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
      onReceivedServerTrustAuthRequest: (web, challenge) async {
        _showError(web, '学校页面安全证书校验未通过，已取消加载。');
        return cancelWebViewServerTrust(web, challenge);
      },
      onPermissionRequest: denyWebViewPermission,
    ),
  );
}
