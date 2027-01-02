import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../application/campus_login_recovery.dart';
import '../../config/network_policy.dart';
import '../../design/app_tokens.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/classroom_page_scripts.dart';
import '../../platform/restricted_webview.dart';
import '../../platform/session_epoch_guard.dart';
import '../../platform/webview_identity.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import 'campus_login_forms.dart';

class _CampusLoginRoute extends MaterialPageRoute<bool> {
  _CampusLoginRoute({required super.builder, required this.onDisposed});

  final VoidCallback onDisposed;

  @override
  void dispose() {
    onDisposed();
    super.dispose();
  }
}

/// Completes when the selected service is usable in the official WebView.
/// Callers retain their own task context and receive only a success result.
Future<bool> openCampusLogin(
  BuildContext context, {
  required CampusLoginTarget target,
  required String reason,
  bool classroomLive = false,
  bool recoverSavedCredentials = false,
  TeachingQueryRecovery? teachingQuery,
}) => CampusLoginCoordinator.run(
  target,
  () {
    if (!context.mounted) return Future<bool>.value(false);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return Future<bool>.value(false);
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return Future<bool>.value(false);
    }
    final result = Completer<bool>();
    final pageRoute = _CampusLoginRoute(
      onDisposed: () {
        if (!result.isCompleted) result.complete(false);
      },
      builder: (_) => CampusLoginPage(
        target: target,
        reason: reason,
        classroomLive: classroomLive,
        recoverSavedCredentials: recoverSavedCredentials,
        teachingQuery: teachingQuery,
      ),
    );
    Navigator.of(context)
        .push<bool>(pageRoute)
        .then(
          (value) {
            if (!result.isCompleted) result.complete(value ?? false);
          },
          onError: (Object error, StackTrace trace) {
            if (!result.isCompleted) result.completeError(error, trace);
          },
        );
    return result.future;
  },
  recoverSavedCredentials: recoverSavedCredentials,
  classroomLive: classroomLive,
);

class CampusLoginPage extends StatefulWidget {
  const CampusLoginPage({
    super.key,
    required this.target,
    required this.reason,
    this.classroomLive = false,
    this.recoverSavedCredentials = false,
    this.teachingQuery,
  });

  final CampusLoginTarget target;
  final String reason;
  final bool classroomLive;
  final bool recoverSavedCredentials;
  final TeachingQueryRecovery? teachingQuery;

  @override
  State<CampusLoginPage> createState() => _CampusLoginPageState();
}

class _PasswordAttempt {
  _PasswordAttempt(
    this.service,
    this.savedCandidate,
    this.credentialRevision,
    this.sessionEpoch, {
    this.automaticRecovery = false,
    this.recoveryPermit,
  });

  final String service;
  final CampusCredentials? savedCandidate;
  final int credentialRevision;
  final int sessionEpoch;
  final bool automaticRecovery;
  final CampusRecoveryPermit? recoveryPermit;
  bool authenticatedReturn = false;
  bool passwordDispatched = false;
  bool challenged = false;
  bool smsSubmitted = false;
  bool smsDispatched = false;
  bool recoveryConfirmed = false;
  int? submittingDocument;

  bool canContinueSmsOn(int document) =>
      passwordDispatched ||
      (automaticRecovery &&
          (challenged ||
              (submittingDocument != null && submittingDocument != document)));

  bool get isVerified =>
      authenticatedReturn &&
      passwordDispatched &&
      (!challenged || smsDispatched);

  CampusCredentials? get verifiedCandidate =>
      isVerified ? savedCandidate : null;

  CampusRecoveryPermit? takeConfirmablePermit({
    required int currentCredentialRevision,
  }) {
    final permit = recoveryPermit;
    if (permit == null ||
        !automaticRecovery ||
        recoveryConfirmed ||
        !isVerified ||
        credentialRevision != currentCredentialRevision ||
        !schoolSessionEpoch.isCurrent(sessionEpoch)) {
      return null;
    }
    recoveryConfirmed = true;
    return permit;
  }
}

enum _MobilePendingAction { none, sendSms, submitLogin }

class _CampusLoginPageState extends State<CampusLoginPage>
    with WidgetsBindingObserver {
  InAppWebViewController? _web;
  Timer? _timeout;
  Timer? _poll;
  Timer? _qrPoll;
  Timer? _mobilePoll;
  VoidCallback? _abortRecoveryWait;
  final _requestedHttpsUpgrades = <Uri>{};
  final _classroomScripts = ClassroomPageScripts();
  int _document = 0;
  int _probeSeq = 0;
  int _httpsUpgrades = 0;
  bool _openedLiveCenter = false;
  int? _liveLandingDocument;
  bool get _liveLogin =>
      widget.classroomLive && widget.target == CampusLoginTarget.classroom;
  bool _loading = true;
  bool _inspectingDestination = false;
  bool _switching = false;
  bool _retryDefaultSelect = false;
  bool _succeeded = false;
  bool _poppedWithTrue = false;
  // Cleanup can clear the last waiting flag before the reverse animation ends.
  bool? _waitingAtExit;
  bool _cancelled = false;
  bool _finishing = false;
  int _finishSeq = 0;
  bool _staleSaveRevoked = false;
  bool _routeCovered = false;
  bool _needsResumeRecheck = false;
  bool _sessionClearedError = false;
  int? _pendingPopSessionEpoch;
  int? _pendingPopFinishSeq;
  String? _pendingFinishNotice;
  late final int _sessionEpoch;
  final int _entryCredentialRevision = CampusNativeLogin.revision;
  Future<void>? _pendingSubmit;
  CampusLoginMethod? _method;
  String? _error;
  ({
    CampusNativeForm form,
    String address,
    String service,
    String? notice,
    bool expired,
  })?
  _nativeForm;
  _PasswordAttempt? _passwordAttempt;
  CampusLoginRecovery _recovery = CampusLoginRecovery.initial;
  ({String address, String service})? _pendingRecoveryPasswordForm;
  bool _nativeBusy = false;
  bool _probingNative = false;
  bool _manualWeb = false;
  String? _nativeError;
  int _clearPasswordToken = 0;
  int _smsResetCount = 0;
  CampusQrState _qrState = CampusQrState.loading;
  Uint8List? _qrBytes;
  bool _qrSaving = false;
  bool _qrRefreshing = false;
  String? _qrNotice;
  String? _qrError;
  Set<CampusScanClient>? _availableScanClients;
  bool _clientsQueried = false;
  int _qrLoadingPolls = 0;
  Uint8List? _captchaBytes;
  bool _captchaLoading = false;
  bool _mobileSmsSending = false;
  int _mobileCooldownSeconds = 0;
  bool _mobileCanSendSms = true;
  bool _mobileSmsSent = false;
  _MobilePendingAction _mobileAction = _MobilePendingAction.none;
  String? _mobileNotice;
  String? _mobileError;
  int _clearCaptchaToken = 0;
  int _mobileWaitPolls = 0;

  bool get _completionActive =>
      _succeeded || _finishing || _pendingPopSessionEpoch != null;

  bool _isActiveFinish(int finishOp, int sessionRevision) =>
      mounted &&
      !_cancelled &&
      !_succeeded &&
      _finishSeq == finishOp &&
      schoolSessionEpoch.isCurrent(sessionRevision);

  bool _current(InAppWebViewController web, int document) =>
      mounted &&
      !_completionActive &&
      !_cancelled &&
      schoolSessionEpoch.isCurrent(_sessionEpoch) &&
      sameWebViewController(web, _web) &&
      document == _document;

  bool get _isForegroundLifecycle {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  bool get _isForegroundAndCurrentRoute {
    if (!mounted || _cancelled || !_isForegroundLifecycle) return false;
    return ModalRoute.of(context)?.isCurrent == true;
  }

  bool get _waitingForSchool {
    if (_manualWeb || _nativeForm != null) return false;
    if (widget.target == CampusLoginTarget.vpn) {
      return _loading ||
          _inspectingDestination ||
          _finishing ||
          _pendingPopSessionEpoch != null;
    }
    return _loading ||
        _switching ||
        _probingNative ||
        _recovery.reading ||
        _nativeBusy ||
        _passwordAttempt != null ||
        _inspectingDestination ||
        _finishing ||
        _pendingPopSessionEpoch != null;
  }

  (String, String) _waitingCopy() {
    if (_inspectingDestination ||
        _finishing ||
        _pendingPopSessionEpoch != null) {
      return ('正在确认学校登录状态', '认证已完成，正在核对${widget.target.label}就绪状态，完成后将自动返回。');
    }
    if (_recovery.reading) {
      return ('正在读取并自动登录', '正在使用本机已保存的校园凭据登录，如需短信验证将继续在本页完成。');
    }
    if (_switching) {
      return ('正在切换登录方式', '正在准备所选校园登录方式，请稍候。');
    }
    if (widget.target == CampusLoginTarget.vpn) {
      return ('正在连接学校 WebVPN', '页面就绪后将显示官方二维码，如需也可直接打开学校页面。');
    }
    return ('正在连接学校统一身份认证…', '页面就绪后将自动进入登录界面，如需也可直接打开学校页面。');
  }

  late final VoidCallback _stopSessionListener;

  @override
  void initState() {
    super.initState();
    _sessionEpoch = schoolSessionEpoch.capture();
    WidgetsBinding.instance.addObserver(this);
    _stopSessionListener = schoolSessionEpoch.listen(_sessionCleared);
    CampusNativeLogin.changes.addListener(_credentialsChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.of(context)?.isCurrent == true;
    if (!isCurrent) {
      _routeCovered = true;
      _interruptSavedRecovery(
        disableFuture: true,
        revealPasswordForm: true,
        notify: false,
      );
      _discardPasswordAttempt(revealOfficialIfSms: true, notify: false);
      return;
    }
    final wasCovered = _routeCovered;
    _routeCovered = false;
    if (!schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      if (!_sessionClearedError && !_succeeded && !_cancelled) {
        _enterSessionClearedState();
      }
      return;
    }
    if (_tryCompletePendingPop(deferToPostFrame: true)) {
      return;
    }
    if ((wasCovered || _needsResumeRecheck) && _isForegroundAndCurrentRoute) {
      _needsResumeRecheck = false;
      final web = _web;
      if (web != null &&
          !_completionActive &&
          !_cancelled &&
          _error == null) {
        final document = _document;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _current(web, document) &&
              _error == null &&
              _isForegroundAndCurrentRoute) {
            unawaited(_recheckAfterResume(web, document));
          }
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopSessionListener();
    CampusNativeLogin.changes.removeListener(_credentialsChanged);
    _finishSeq++;
    _cancelTimers();
    _cancelRecoveryWait();
    _markCancelled();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Lifecycle return must never auto-resubmit credentials or auto-send SMS.
    if (state != AppLifecycleState.resumed) {
      _interruptSavedRecovery(disableFuture: true, revealPasswordForm: true);
      _discardPasswordAttempt(revealOfficialIfSms: true);
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached) {
        _cancelTimers();
        _needsResumeRecheck = true;
      }
      return;
    }
    if (!schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      if (!_sessionClearedError && !_succeeded && !_cancelled) {
        _enterSessionClearedState();
      }
      return;
    }
    if (_tryCompletePendingPop(deferToPostFrame: false)) {
      return;
    }
    if (!_isForegroundAndCurrentRoute) {
      _needsResumeRecheck = true;
      return;
    }
    _needsResumeRecheck = false;
    final web = _web;
    if (web != null && !_completionActive && !_cancelled && _error == null) {
      unawaited(_recheckAfterResume(web, _document));
    }
  }

  bool _tryCompletePendingPop({required bool deferToPostFrame}) {
    final pendingPop = _pendingPopSessionEpoch;
    final pendingSeq = _pendingPopFinishSeq;
    if (pendingPop == null || pendingSeq == null) return false;
    if (!mounted || _cancelled || _succeeded || _finishSeq != pendingSeq) {
      _pendingPopSessionEpoch = null;
      _pendingPopFinishSeq = null;
      _pendingFinishNotice = null;
      return true;
    }
    if (!schoolSessionEpoch.isCurrent(pendingPop) ||
        !schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      _pendingPopSessionEpoch = null;
      _pendingPopFinishSeq = null;
      _pendingFinishNotice = null;
      _enterSessionClearedState();
      return true;
    }
    if (!_isForegroundAndCurrentRoute) return true;
    _pendingPopSessionEpoch = null;
    _pendingPopFinishSeq = null;
    final notice = _pendingFinishNotice;
    _pendingFinishNotice = null;
    void finishPop() {
      if (!mounted || _cancelled || _succeeded || _finishSeq != pendingSeq) {
        return;
      }
      if (!schoolSessionEpoch.isCurrent(pendingPop) ||
          !schoolSessionEpoch.isCurrent(_sessionEpoch)) {
        _enterSessionClearedState();
        return;
      }
      if (!_isForegroundAndCurrentRoute) {
        _pendingPopSessionEpoch = pendingPop;
        _pendingPopFinishSeq = pendingSeq;
        _pendingFinishNotice = notice;
        return;
      }
      _completeWithSuccess(notice: notice);
    }

    if (deferToPostFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) => finishPop());
    } else {
      finishPop();
    }
    return true;
  }

  ({bool popped, bool popAttempted}) _completeWithSuccess({String? notice}) {
    if (!mounted ||
        _cancelled ||
        _succeeded ||
        !_isForegroundAndCurrentRoute ||
        !schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      return (popped: false, popAttempted: false);
    }
    final route = ModalRoute.of(context);
    final navigator = Navigator.maybeOf(context);
    if (route == null ||
        !route.isCurrent ||
        !route.isActive ||
        navigator == null ||
        !navigator.canPop()) {
      return (popped: false, popAttempted: false);
    }
    _poppedWithTrue = false;
    navigator.pop(true);
    if (!_poppedWithTrue || _cancelled) {
      return (popped: false, popAttempted: true);
    }
    _succeeded = true;
    _finishing = false;
    _finishSeq++;
    _pendingPopSessionEpoch = null;
    _pendingPopFinishSeq = null;
    _pendingFinishNotice = null;
    _needsResumeRecheck = false;
    _passwordAttempt = null;
    _cancelTimers();
    if (notice != null && mounted) {
      showAppNotice(context, notice);
    }
    return (popped: true, popAttempted: true);
  }

  void _cancelRecoveryWait() {
    final abort = _abortRecoveryWait;
    _abortRecoveryWait = null;
    abort?.call();
  }

  void _markCancelled() {
    if (_cancelled || _succeeded) return;
    _waitingAtExit = _waitingForSchool;
    _cancelled = true;
    _finishing = false;
    _finishSeq++;
    _pendingPopSessionEpoch = null;
    _pendingPopFinishSeq = null;
    _pendingFinishNotice = null;
    _needsResumeRecheck = false;
    _staleSaveRevoked = false;
    _document++;
    _probeSeq++;
    _interruptSavedRecovery(
      disableFuture: true,
      revealPasswordForm: false,
      notify: false,
    );
    _cancelTimers();
    _cancelRecoveryWait();
    _passwordAttempt = null;
    _clearQrState();
    _clearMobileState();
  }

  void _discardPasswordAttempt({
    required bool revealOfficialIfSms,
    bool notify = true,
  }) {
    final attempt = _passwordAttempt;
    if (attempt == null) return;
    _passwordAttempt = null;
    final wasSms = _nativeForm?.form == CampusNativeForm.sms;
    void apply() {
      _nativeBusy = false;
      if (revealOfficialIfSms && wasSms && !_completionActive && !_cancelled) {
        _manualWeb = true;
        _nativeForm = null;
        _nativeError = null;
      }
    }

    if (notify && mounted && (wasSms || _nativeBusy)) {
      setState(apply);
    } else {
      apply();
    }
  }

  void _cancelTimers() {
    _timeout?.cancel();
    _poll?.cancel();
    _qrPoll?.cancel();
    _mobilePoll?.cancel();
  }

  void _clearQrState() {
    _qrPoll?.cancel();
    _qrState = CampusQrState.loading;
    _qrBytes = null;
    _qrSaving = false;
    _qrRefreshing = false;
    _qrNotice = null;
    _qrError = null;
    _qrLoadingPolls = 0;
  }

  void _clearMobileState() {
    _mobilePoll?.cancel();
    _captchaBytes = null;
    _captchaLoading = false;
    _mobileSmsSending = false;
    _mobileCooldownSeconds = 0;
    _mobileCanSendSms = true;
    _mobileSmsSent = false;
    _mobileAction = _MobilePendingAction.none;
    _mobileNotice = null;
    _mobileError = null;
    _mobileWaitPolls = 0;
  }

  void _credentialsChanged() {
    if (_succeeded || _cancelled) return;
    final read = _recovery.read;
    if (CampusNativeLogin.revision != _entryCredentialRevision ||
        read?.teachingQuery?.consent.authorized == false) {
      _interruptSavedRecovery(disableFuture: true, revealPasswordForm: true);
    }
    final attempt = _passwordAttempt;
    if (attempt != null &&
        attempt.credentialRevision != CampusNativeLogin.revision) {
      if (attempt.savedCandidate != null) {
        _staleSaveRevoked = true;
      }
      _discardPasswordAttempt(revealOfficialIfSms: true);
    }
  }

  void _sessionCleared() {
    if (_succeeded || _cancelled) return;
    _enterSessionClearedState();
  }

  void _enterSessionClearedState() {
    if (_succeeded || _cancelled) return;
    _finishing = false;
    _finishSeq++;
    _pendingPopSessionEpoch = null;
    _pendingPopFinishSeq = null;
    _pendingFinishNotice = null;
    _needsResumeRecheck = false;
    _recovery = CampusLoginRecovery.consumed;
    _passwordAttempt = null;
    _staleSaveRevoked = false;
    _cancelTimers();
    _cancelRecoveryWait();
    _probeSeq++;
    _document++;
    _web = null;
    _httpsUpgrades = 0;
    _requestedHttpsUpgrades.clear();
    _loading = false;
    _inspectingDestination = false;
    _method = null;
    _nativeForm = null;
    _nativeBusy = false;
    _probingNative = false;
    _nativeError = null;
    _clearQrState();
    _clearMobileState();
    _switching = false;
    _retryDefaultSelect = false;
    _sessionClearedError = true;
    _error = '学校会话已清除，请重新登录。';
    if (mounted) {
      setState(() {});
    }
  }

  void _fail(InAppWebViewController web, String message) {
    if (!mounted ||
        !sameWebViewController(web, _web) ||
        _completionActive ||
        _cancelled) {
      return;
    }
    _interruptSavedRecovery(
      disableFuture: false,
      revealPasswordForm: false,
      notify: false,
    );
    _cancelTimers();
    _probeSeq++;
    _staleSaveRevoked = false;
    setState(() {
      _web = null;
      _document++;
      _openedLiveCenter = false;
      _liveLandingDocument = null;
      _httpsUpgrades = 0;
      _requestedHttpsUpgrades.clear();
      _loading = false;
      _inspectingDestination = false;
      _method = null;
      _nativeForm = null;
      _passwordAttempt = null;
      _nativeBusy = false;
      _probingNative = false;
      _nativeError = null;
      _clearQrState();
      _clearMobileState();
      _switching = false;
      _retryDefaultSelect = false;
      _sessionClearedError = false;
      _error = message;
    });
  }

  void _waitForPage(InAppWebViewController web, String message) {
    _timeout?.cancel();
    final document = _document;
    _timeout = Timer(CampusLoginPolicy.pageTimeout, () {
      if (widget.target == CampusLoginTarget.vpn) {
        // A visible WebVPN form can precede both Android page callbacks.
        unawaited(_inspectPage(web, document, timeoutError: message));
      } else {
        _fail(web, message);
      }
    });
  }

  void _scheduleSubmitCheck(InAppWebViewController web, int document) {
    if (!_isForegroundLifecycle || _cancelled || _completionActive) return;
    _poll?.cancel();
    _poll = Timer(
      CampusLoginPolicy.readinessPoll,
      () => unawaited(_probeNativeForm(web, document, afterSubmit: true)),
    );
  }

  bool _isReplacedHttpNavigation(String? address) => _requestedHttpsUpgrades
      .contains(widget.target.upgradeSameHostHttps(address));

  bool _checkDocument(InAppWebViewController web, WebUri? url) {
    if (!mounted ||
        !sameWebViewController(web, _web) ||
        _completionActive ||
        _cancelled ||
        !schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      return false;
    }
    if (url == null) return false;
    final address = url.toString();
    if (widget.target.allows(address)) return true;
    // Android can deliver a page callback for the canceled HTTP request while
    // the replacement HTTPS document is loading.
    if (_isReplacedHttpNavigation(address)) return false;
    _fail(web, '已停止打开非当前学校服务或统一身份认证的页面。');
    return false;
  }

  Future<void> _inspectPage(
    InAppWebViewController web,
    int document, {
    String? timeoutError,
  }) async {
    if (!_current(web, document)) return;
    bool ready;
    bool vpnLogin = false;
    try {
      if (widget.target == CampusLoginTarget.classroom) {
        final result = await _classroomScripts
            .command(web, {'action': 'snapshot'})
            .timeout(CampusLoginPolicy.readinessPoll);
        ready = result['state'] == 'catalog';
      } else if (widget.target.asyncReadiness) {
        final result = await web
            .callAsyncJavaScript(functionBody: widget.target.readinessScript)
            .timeout(CampusLoginPolicy.asyncReadinessTimeout);
        ready = result?.error == null && result?.value == true;
      } else {
        ready =
            await web
                .evaluateJavascript(source: widget.target.readinessScript)
                .timeout(CampusLoginPolicy.readinessPoll) ==
            true;
      }
      if (!ready &&
          widget.target == CampusLoginTarget.vpn &&
          _current(web, document)) {
        vpnLogin =
            await web
                .evaluateJavascript(source: campusVpnLoginScript)
                .timeout(CampusLoginPolicy.readinessPoll) ==
            true;
      }
    } catch (_) {
      ready = false;
    }
    if (!mounted || !_current(web, document)) return;
    if (vpnLogin) {
      _timeout?.cancel();
      if (_loading || _inspectingDestination) {
        setState(() {
          _loading = false;
          _inspectingDestination = false;
        });
      }
    } else if (!ready && timeoutError != null) {
      _fail(web, timeoutError);
      return;
    }
    if (ready && _isForegroundAndCurrentRoute) {
      await _finishLogin();
      return;
    }
    if (!_isForegroundAndCurrentRoute) {
      _needsResumeRecheck = true;
      return;
    }
    _poll?.cancel();
    _poll = Timer(
      CampusLoginPolicy.readinessPoll,
      () => _inspectPage(web, document),
    );
  }

  Future<void> _finishLogin() async {
    if (!_isForegroundAndCurrentRoute || _completionActive || _cancelled) {
      return;
    }
    if (!schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      _enterSessionClearedState();
      return;
    }
    final finishOp = ++_finishSeq;
    final sessionRevision = _sessionEpoch;
    if (mounted) {
      setState(() => _finishing = true);
    } else {
      _finishing = true;
    }
    try {
      final pendingSubmit = _pendingSubmit;
      if (pendingSubmit != null) {
        try {
          await pendingSubmit.timeout(CampusLoginPolicy.asyncReadinessTimeout);
        } catch (_) {
          // Bounded wait; subsequent checks validate attempt and state.
        }
      }
      if (!_isActiveFinish(finishOp, sessionRevision)) {
        if (mounted &&
            !_cancelled &&
            !_succeeded &&
            !schoolSessionEpoch.isCurrent(sessionRevision)) {
          _enterSessionClearedState();
        }
        return;
      }
      if (!_isForegroundAndCurrentRoute) {
        _needsResumeRecheck = true;
        return;
      }

      final attempt = _passwordAttempt;
      final permit = attempt?.takeConfirmablePermit(
        currentCredentialRevision: CampusNativeLogin.revision,
      );
      final candidate = attempt?.verifiedCandidate;
      final saveRevision = attempt?.credentialRevision;
      final staleSaveRevoked = _staleSaveRevoked;
      _staleSaveRevoked = false;
      _interruptSavedRecovery(
        disableFuture: true,
        revealPasswordForm: false,
        notify: false,
      );
      _cancelTimers();
      if (permit == null) {
        _passwordAttempt = null;
      }
      _clearQrState();
      _clearMobileState();

      if (permit != null && attempt != null) {
        final confirmation = await _confirmRecoveryBeforeExit(
          permit,
          attempt: attempt,
          finishOp: finishOp,
          sessionRevision: sessionRevision,
        );
        if (identical(_passwordAttempt, attempt)) {
          _passwordAttempt = null;
        }
        if (confirmation.committed || confirmation.popAttempted) {
          return;
        }
        if (!_isActiveFinish(finishOp, sessionRevision)) {
          if (mounted &&
              !_cancelled &&
              !_succeeded &&
              !schoolSessionEpoch.isCurrent(sessionRevision)) {
            _enterSessionClearedState();
          }
          return;
        }
      }

      String? saveNotice;
      if (candidate != null && saveRevision != null) {
        if (saveRevision != CampusNativeLogin.revision ||
            !_isForegroundAndCurrentRoute) {
          saveNotice = '已登录，校园账号密码未保存。';
        } else {
          var saveAllowed = true;
          var saveStarted = false;
          final saveFuture = CampusNativeLogin.save(
            candidate,
            revision: saveRevision,
            canStart: () {
              final allowed =
                  saveAllowed &&
                  _isActiveFinish(finishOp, sessionRevision) &&
                  _isForegroundAndCurrentRoute;
              if (allowed) {
                saveStarted = true;
              }
              return allowed;
            },
          );
          unawaited(
            saveFuture.then<void>(
              (_) {},
              onError: (Object _, StackTrace _) {},
            ),
          );
          try {
            final saved = await saveFuture.timeout(
              CampusLoginPolicy.asyncReadinessTimeout,
            );
            if (!saved) {
              saveNotice = '已登录，校园账号密码未保存。';
            }
          } on TimeoutException {
            saveAllowed = false;
            saveNotice = saveStarted
                ? '已登录，暂无法确认校园账号密码是否已保存。'
                : '已登录，校园账号密码未保存。';
          } catch (_) {
            saveAllowed = false;
            saveNotice = '已登录，未能在本机保存校园账号密码。';
          }
        }
      } else if (staleSaveRevoked) {
        saveNotice = '已登录，校园账号密码未保存。';
      }

      if (!_isActiveFinish(finishOp, sessionRevision)) {
        if (mounted &&
            !_cancelled &&
            !_succeeded &&
            !schoolSessionEpoch.isCurrent(sessionRevision)) {
          _enterSessionClearedState();
        }
        return;
      }
      if (_isForegroundAndCurrentRoute) {
        _completeWithSuccess(notice: saveNotice);
      } else {
        _pendingPopSessionEpoch = sessionRevision;
        _pendingPopFinishSeq = finishOp;
        _pendingFinishNotice = saveNotice;
      }
    } catch (_) {
      if (_isActiveFinish(finishOp, sessionRevision)) {
        final web = _web;
        if (_finishSeq == finishOp) {
          _finishing = false;
        }
        if (web != null) {
          _fail(web, '登录确认未能完成，请重试。');
        }
      }
    } finally {
      if (_finishSeq == finishOp) {
        _finishing = false;
      }
    }
  }

  void _cancelLogin() {
    if (_succeeded) return;
    _markCancelled();
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(false);
    }
  }

  Future<({bool committed, bool popAttempted})> _confirmRecoveryBeforeExit(
    CampusRecoveryPermit permit, {
    required _PasswordAttempt attempt,
    required int finishOp,
    required int sessionRevision,
  }) async {
    var confirmAllowed = true;
    var exitCommitted = false;
    var popAttempted = false;
    final waitDone = Completer<void>();
    Timer? waitTimer;

    late final VoidCallback abortWait;
    void finishWait() {
      waitTimer?.cancel();
      waitTimer = null;
      if (identical(_abortRecoveryWait, abortWait)) {
        _abortRecoveryWait = null;
      }
      if (!waitDone.isCompleted) {
        waitDone.complete();
      }
    }

    abortWait = () {
      confirmAllowed = false;
      if (identical(_passwordAttempt, attempt)) {
        _passwordAttempt = null;
      }
      finishWait();
    };

    _cancelRecoveryWait();
    _abortRecoveryWait = abortWait;
    waitTimer = Timer(CampusLoginPolicy.asyncReadinessTimeout, abortWait);

    final confirmFuture = CampusNativeLogin.confirmRecovery(
      permit,
      commitExit: () {
        if (!confirmAllowed ||
            exitCommitted ||
            !identical(_passwordAttempt, attempt) ||
            attempt.credentialRevision != CampusNativeLogin.revision ||
            !_isActiveFinish(finishOp, sessionRevision) ||
            !_isForegroundAndCurrentRoute) {
          return false;
        }
        confirmAllowed = false;
        final result = _completeWithSuccess();
        if (result.popAttempted) {
          popAttempted = true;
        }
        if (!result.popped) {
          finishWait();
          return false;
        }
        exitCommitted = true;
        finishWait();
        return schoolSessionEpoch.isCurrent(sessionRevision) &&
            attempt.credentialRevision == CampusNativeLogin.revision;
      },
    );

    unawaited(
      confirmFuture.then<void>(
        (_) => finishWait(),
        onError: (Object _, StackTrace _) => finishWait(),
      ),
    );

    try {
      if (!waitDone.isCompleted) {
        await waitDone.future;
      }
    } finally {
      confirmAllowed = false;
      finishWait();
    }
    return (committed: exitCommitted, popAttempted: popAttempted);
  }

  void _observeServiceReturn(String? address) {
    if (_cancelled ||
        _completionActive ||
        !_isForegroundAndCurrentRoute ||
        !schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      return;
    }
    final attempt = _passwordAttempt;
    if (attempt != null &&
        CampusNativeLogin.isServiceReturn(address, attempt.service)) {
      attempt.authenticatedReturn = true;
    }
  }

  Future<void> _probeNativeForm(
    InAppWebViewController web,
    int document, {
    bool afterSubmit = false,
  }) async {
    if (_manualWeb ||
        !_current(web, document) ||
        (!afterSubmit &&
            (_recovery.reading ||
                (_nativeBusy &&
                    _passwordAttempt?.submittingDocument == document)))) {
      return;
    }
    final seq = ++_probeSeq;
    if (!afterSubmit && _nativeForm == null && !_probingNative) {
      setState(() => _probingNative = true);
    }
    try {
      final address = (await web.getUrl())?.toString();
      if (address == null || !_current(web, document) || _manualWeb) return;
      final attempt = _passwordAttempt;
      final passwordService = CampusNativeLogin.serviceFor(
        address,
        widget.target,
      );
      final service =
          passwordService ??
          (attempt != null && attempt.canContinueSmsOn(document)
              ? CampusNativeLogin.smsServiceFor(
                  address,
                  widget.target,
                  attempt.service,
                )
              : null);
      if (service == null) {
        if (afterSubmit) {
          _scheduleSubmitCheck(web, document);
          return;
        }
        if (attempt != null) _openOfficialForm();
        return;
      }
      final result = await CampusNativeLogin.perform(
        web,
        address: address,
        service: service,
      ).timeout(CampusLoginPolicy.readinessPoll);
      if (seq != _probeSeq || !_current(web, document) || _manualWeb) return;
      final probe = CampusNativeLogin.parseProbe(result);
      if (probe == null) {
        if (afterSubmit) {
          _scheduleSubmitCheck(web, document);
          return;
        }
        if (attempt != null) _openOfficialForm();
        return;
      }

      if (probe.form == CampusNativeForm.password) {
        if (passwordService != service ||
            (_method != CampusLoginMethod.password && attempt == null)) {
          if (afterSubmit) {
            _scheduleSubmitCheck(web, document);
            return;
          }
          if (attempt != null) _openOfficialForm();
          return;
        }
        if (afterSubmit && probe.errorKind == CampusNativeErrorKind.none) {
          _scheduleSubmitCheck(web, document);
          return;
        }
        final attemptedHere = attempt != null && attempt.service == service;
        if (_recovery.reading) return;
        _recovery = _recovery.onPasswordForm(
          _recoveryCheck(web, document),
          afterSubmit: afterSubmit,
          form: probe.form,
          error: probe.errorKind,
          credentialRevision: CampusNativeLogin.revision,
        );
        if (_recovery.read case final read?) {
          unawaited(
            _attemptSavedRecovery(
              web,
              document,
              address: address,
              service: service,
              read: read,
            ),
          );
          return;
        }
        if (afterSubmit) _cancelTimers();
        setState(() {
          _probingNative = false;
          _nativeForm = (
            form: CampusNativeForm.password,
            address: address,
            service: service,
            notice: null,
            expired: false,
          );
          _nativeBusy = false;
          if (attemptedHere) {
            _method = CampusLoginMethod.password;
            _passwordAttempt = null;
            if (probe.errorKind == CampusNativeErrorKind.invalidPassword) {
              _nativeError = '账号或密码错误，请修改密码后重试。';
              _clearPasswordToken++;
            } else if (attempt.challenged) {
              _nativeError = '短信验证已过期或失效，请重新登录。';
              _clearPasswordToken++;
            } else {
              _nativeError = '学校未完成账号验证，请核对后重试。';
            }
          } else if (probe.errorKind == CampusNativeErrorKind.invalidPassword) {
            _nativeError = '账号或密码错误，请修改密码后重试。';
          }
        });
        return;
      }

      if (probe.form == CampusNativeForm.qr) {
        if (passwordService != service ||
            _method != CampusLoginMethod.qr ||
            attempt != null) {
          if (attempt != null) _openOfficialForm();
          return;
        }
        _qrPoll?.cancel();
        var shouldPollSoon = false;
        var shouldWatchExpiry = false;
        String? nextError;
        if (probe.qrState == CampusQrState.loading) {
          if (++_qrLoadingPolls < 12) {
            shouldPollSoon = true;
          } else {
            nextError = '暂未获取到二维码，请点击刷新或打开学校官方页面。';
          }
        } else if (probe.qrState == CampusQrState.ready) {
          _qrLoadingPolls = 0;
          shouldWatchExpiry = true;
        } else {
          _qrLoadingPolls = 0;
        }
        setState(() {
          _probingNative = false;
          _nativeBusy = false;
          _nativeError = null;
          _qrRefreshing = false;
          _qrState = probe.qrState;
          _qrBytes = probe.qrState == CampusQrState.ready
              ? probe.qrBytes
              : null;
          if (probe.qrState == CampusQrState.expired) {
            _qrNotice = null;
            _qrError = null;
          } else if (nextError != null) {
            _qrError = nextError;
          }
          _nativeForm = (
            form: CampusNativeForm.qr,
            address: address,
            service: service,
            notice: null,
            expired: probe.qrState == CampusQrState.expired,
          );
        });
        if (_isForegroundLifecycle) {
          if (shouldPollSoon) {
            _qrPoll = Timer(
              CampusLoginPolicy.readinessPoll,
              () => unawaited(_probeNativeForm(web, document)),
            );
          } else if (shouldWatchExpiry) {
            _qrPoll = Timer(
              const Duration(seconds: 2),
              () => unawaited(_probeNativeForm(web, document)),
            );
          }
        }
        return;
      }

      if (probe.form == CampusNativeForm.mobile) {
        if (passwordService != service ||
            _method != CampusLoginMethod.mobile ||
            attempt != null) {
          if (afterSubmit) {
            _scheduleSubmitCheck(web, document);
            return;
          }
          if (attempt != null) _openOfficialForm();
          return;
        }
        if (probe.requiresAccountChoice) {
          _openOfficialForm();
          if (mounted && _isForegroundAndCurrentRoute) {
            showAppNotice(context, '该手机号绑定了多个校园账号，请在官方页面选择账号完成登录。');
          }
          return;
        }
        _mobilePoll?.cancel();
        var nextAction = _mobileAction;
        var nextSmsSending = _mobileSmsSending;
        var nextBusy = _nativeBusy;
        var nextNotice = _mobileNotice;
        var nextError = _mobileError;
        var clearCaptcha = false;
        var nextCaptchaLoading = _captchaLoading;
        Timer? followUp;

        if (nextAction == _MobilePendingAction.sendSms) {
          if (probe.errorKind != CampusNativeErrorKind.none) {
            nextAction = _MobilePendingAction.none;
            nextSmsSending = false;
            _mobileWaitPolls = 0;
            clearCaptcha = true;
            nextNotice = null;
            nextError = _mobileErrorMessage(probe.errorKind, forSmsSend: true);
          } else if (probe.smsSent ||
              probe.smsCooldownSeconds > 0 ||
              !probe.canSendSms) {
            nextAction = _MobilePendingAction.none;
            nextSmsSending = false;
            _mobileWaitPolls = 0;
            nextError = null;
            nextNotice = '短信验证码已发送，请注意查收。';
          } else if (++_mobileWaitPolls < 20) {
            followUp = Timer(
              CampusLoginPolicy.readinessPoll,
              () => unawaited(_probeNativeForm(web, document)),
            );
          } else {
            nextAction = _MobilePendingAction.none;
            nextSmsSending = false;
            _mobileWaitPolls = 0;
            nextNotice = null;
            nextError = '学校暂未返回短信发送结果，请重试或打开学校官方页面。';
          }
        } else if (nextAction == _MobilePendingAction.submitLogin) {
          if (probe.errorKind != CampusNativeErrorKind.none) {
            _cancelTimers();
            nextAction = _MobilePendingAction.none;
            nextBusy = false;
            _mobileWaitPolls = 0;
            nextNotice = null;
            nextError = _mobileErrorMessage(probe.errorKind, forSmsSend: false);
          } else if (afterSubmit) {
            followUp = Timer(
              CampusLoginPolicy.readinessPoll,
              () =>
                  unawaited(_probeNativeForm(web, document, afterSubmit: true)),
            );
          }
        }

        if (probe.captchaBytes != null) {
          nextCaptchaLoading = false;
          if (nextAction == _MobilePendingAction.none) {
            _mobileWaitPolls = 0;
          }
        } else if (clearCaptcha ||
            (nextAction == _MobilePendingAction.none &&
                _captchaBytes == null &&
                !nextSmsSending)) {
          if (++_mobileWaitPolls < 12) {
            nextCaptchaLoading = true;
            followUp ??= Timer(
              CampusLoginPolicy.readinessPoll,
              () => unawaited(_probeNativeForm(web, document)),
            );
          } else {
            nextCaptchaLoading = false;
          }
        }
        if (nextAction == _MobilePendingAction.none &&
            probe.smsCooldownSeconds > 0) {
          followUp ??= Timer(
            const Duration(seconds: 1),
            () => unawaited(_probeNativeForm(web, document)),
          );
        }

        setState(() {
          _probingNative = false;
          _nativeBusy = nextBusy;
          _nativeError = null;
          _mobileAction = nextAction;
          _mobileSmsSending = nextSmsSending;
          _mobileNotice = nextNotice;
          _mobileError = nextError;
          _captchaLoading = nextCaptchaLoading;
          if (probe.captchaBytes != null) {
            _captchaBytes = probe.captchaBytes;
          }
          _mobileCooldownSeconds = probe.smsCooldownSeconds;
          _mobileCanSendSms = probe.canSendSms;
          if (probe.smsSent || probe.smsCooldownSeconds > 0) {
            _mobileSmsSent = true;
          }
          if (clearCaptcha) {
            _clearCaptchaToken++;
          }
          _nativeForm = (
            form: CampusNativeForm.mobile,
            address: address,
            service: service,
            notice: null,
            expired: false,
          );
        });
        if (followUp != null) {
          if (_isForegroundLifecycle) {
            _mobilePoll = followUp;
          } else {
            followUp.cancel();
          }
        }
        return;
      }

      if (probe.form != CampusNativeForm.sms) {
        if (afterSubmit) {
          _scheduleSubmitCheck(web, document);
          return;
        }
        if (attempt != null) _openOfficialForm();
        return;
      }

      // SMS challenge form.
      if (attempt == null ||
          attempt.service != service ||
          !attempt.canContinueSmsOn(document)) {
        if (afterSubmit) {
          _scheduleSubmitCheck(web, document);
          return;
        }
        if (attempt != null) _openOfficialForm();
        return;
      }
      if (afterSubmit &&
          attempt.smsDispatched &&
          probe.errorKind == CampusNativeErrorKind.none) {
        _scheduleSubmitCheck(web, document);
        return;
      }
      if (afterSubmit) _cancelTimers();
      attempt.challenged = true;
      final baseNotice = switch ((probe.maskedPhone, probe.smsSent)) {
        (final phone?, true) => '验证码已发送至 $phone',
        (final phone?, false) => '验证手机号：$phone',
        (null, true) => '学校已发送短信验证码，请查收。',
        (null, false) => null,
      };
      var expired = false;
      String? extraNotice;
      String? errorMessage;
      switch (probe.errorKind) {
        case CampusNativeErrorKind.smsExpired:
          expired = true;
          errorMessage = '短信验证码或本次验证已过期，请取消后重新登录。';
        case CampusNativeErrorKind.smsRateLimited:
          errorMessage = '短信验证次数受限或操作过于频繁，请稍后再试。';
        case CampusNativeErrorKind.smsSendFailed:
          errorMessage = '学校未能发送短信验证码，请稍后重试或打开学校官方页面。';
        case CampusNativeErrorKind.invalidSmsCode:
          errorMessage = '短信验证码错误，请核对后重试。';
        case CampusNativeErrorKind.generic:
        case CampusNativeErrorKind.invalidPassword:
        case CampusNativeErrorKind.invalidPhone:
        case CampusNativeErrorKind.invalidCaptcha:
          if (attempt.smsSubmitted) {
            errorMessage = '学校未通过短信验证，请核对验证码后重试。';
          } else {
            extraNotice = '学校页面有额外提示，如需查看详情可打开学校官方页面。';
          }
        case CampusNativeErrorKind.none:
          if (attempt.smsDispatched) {
            errorMessage = '学校未通过短信验证，请核对验证码后重试。';
          }
      }
      final notice = switch ((baseNotice, extraNotice)) {
        (final base?, final extra?) => '$base\n$extra',
        (final base?, null) => base,
        (null, final extra?) => extra,
        (null, null) => null,
      };
      setState(() {
        _probingNative = false;
        _nativeForm = (
          form: CampusNativeForm.sms,
          address: address,
          service: service,
          notice: notice,
          expired: expired,
        );
        _nativeBusy = false;
        _nativeError = errorMessage;
        if (expired) {
          _passwordAttempt = null;
        }
        if (attempt.smsDispatched) {
          attempt.smsDispatched = false;
          _smsResetCount++;
        }
      });
    } catch (_) {
      if (afterSubmit && _current(web, document)) {
        _scheduleSubmitCheck(web, document);
      } else if (_current(web, document) && _nativeForm == null) {
        _openOfficialForm();
      }
    } finally {
      if (mounted && seq == _probeSeq && _probingNative) {
        setState(() => _probingNative = false);
      }
    }
  }

  CampusRecoveryCheck _recoveryCheck(
    InAppWebViewController web,
    int document,
  ) => CampusRecoveryCheck(
    target: widget.target,
    requested: !widget.classroomLive && widget.recoverSavedCredentials,
    teachingQuery: widget.teachingQuery,
    currentDocument: _current(web, document),
    foregroundRoute: _isForegroundAndCurrentRoute,
    method: _method,
    manualWeb: _manualWeb,
    switching: _switching,
    busy: _nativeBusy,
    hasForm: _nativeForm != null,
    hasAttempt: _passwordAttempt != null,
    hasError: _error != null || _nativeError != null,
  );

  void _interruptSavedRecovery({
    required bool disableFuture,
    required bool revealPasswordForm,
    bool notify = true,
  }) {
    final wasRecovering = _recovery.reading;
    final pending = _pendingRecoveryPasswordForm;
    _recovery = _recovery.interrupt(disableFuture: disableFuture);
    _pendingRecoveryPasswordForm = null;
    if (!wasRecovering) return;
    final showManual =
        revealPasswordForm &&
        pending != null &&
        !_completionActive &&
        !_manualWeb &&
        _error == null &&
        _method == CampusLoginMethod.password &&
        _nativeForm == null &&
        _passwordAttempt == null &&
        !_switching;
    void apply() {
      _probingNative = false;
      if (showManual) {
        _nativeBusy = false;
        _nativeForm = (
          form: CampusNativeForm.password,
          address: pending.address,
          service: pending.service,
          notice: null,
          expired: false,
        );
      }
    }

    if (notify && mounted) {
      setState(apply);
    } else {
      apply();
    }
  }

  void _completeNativeSubmit(
    InAppWebViewController web,
    int document,
    _PasswordAttempt attempt, {
    required bool dispatched,
    required bool isPassword,
  }) {
    if (!mounted ||
        _succeeded ||
        _pendingPopSessionEpoch != null ||
        _cancelled ||
        !schoolSessionEpoch.isCurrent(_sessionEpoch) ||
        !identical(attempt, _passwordAttempt)) {
      return;
    }
    if (!dispatched) {
      final confirmedAutoSms =
          isPassword &&
          attempt.automaticRecovery &&
          !_current(web, document) &&
          attempt.challenged &&
          _nativeForm?.form == CampusNativeForm.sms &&
          _nativeForm?.service == attempt.service;
      if (confirmedAutoSms) {
        attempt.passwordDispatched = true;
        return;
      }
      final confirmedAutoReturn =
          isPassword &&
          attempt.automaticRecovery &&
          !_current(web, document) &&
          !attempt.challenged &&
          attempt.authenticatedReturn;
      if (confirmedAutoReturn) {
        attempt.passwordDispatched = true;
        return;
      }
      _openOfficialForm();
      return;
    }
    if (isPassword) {
      attempt.passwordDispatched = true;
    } else {
      attempt.smsSubmitted = true;
      attempt.smsDispatched = true;
    }
    if (_current(web, document)) {
      _waitForPage(web, '学校暂未确认登录，请重新尝试。');
      _scheduleSubmitCheck(web, document);
    }
  }

  Future<void> _attemptSavedRecovery(
    InAppWebViewController web,
    int document, {
    required String address,
    required String service,
    required CampusRecoveryRead read,
  }) async {
    final sessionEpoch = schoolSessionEpoch.capture();
    _pendingRecoveryPasswordForm = (address: address, service: service);
    setState(() {
      _probingNative = false;
    });

    _PasswordAttempt? attempt;
    Completer<void>? submitDone;
    late final CampusRecoveryPermit permit;
    try {
      final submission = await CampusNativeLogin.submitSavedRecovery(
        web,
        address: address,
        target: read.target,
        teachingQuery: read.teachingQuery,
        isCurrent: () =>
            mounted &&
            !_completionActive &&
            !_cancelled &&
            schoolSessionEpoch.isCurrent(sessionEpoch) &&
            _recovery.canSubmit(
              read,
              _recoveryCheck(web, document),
              credentialRevision: CampusNativeLogin.revision,
            ),
        canReleaseUnsubmitted: () =>
            mounted &&
            !_cancelled &&
            !_completionActive &&
            _isForegroundAndCurrentRoute &&
            _error != null &&
            _web == null,
        onReserved: (reservation) => permit = reservation,
        beforeSubmit: (resolvedService) {
          final done = Completer<void>();
          submitDone = done;
          _pendingSubmit = done.future;
          final nextAttempt = _PasswordAttempt(
            resolvedService,
            null,
            read.credentialRevision,
            sessionEpoch,
            automaticRecovery: true,
            recoveryPermit: permit,
          )..submittingDocument = document;
          attempt = nextAttempt;
          _passwordAttempt = nextAttempt;
          _pendingRecoveryPasswordForm = null;
          _recovery = CampusLoginRecovery.consumed;
          if (mounted) {
            setState(() {
              _probingNative = false;
              _nativeBusy = true;
              _nativeError = null;
            });
          }
        },
      );

      if (!mounted || _cancelled) return;
      if (submission == CampusRecoverySubmission.unavailable) {
        if (!identical(_recovery.read, read)) return;
        _recovery = CampusLoginRecovery.consumed;
        _pendingRecoveryPasswordForm = null;
        if (!_current(web, document) ||
            _manualWeb ||
            _error != null ||
            _method != CampusLoginMethod.password ||
            _nativeForm != null ||
            _passwordAttempt != null ||
            _switching) {
          setState(() {
            _probingNative = false;
            _nativeBusy = false;
          });
          return;
        }
        setState(() {
          _probingNative = false;
          _nativeBusy = false;
          _nativeForm = (
            form: CampusNativeForm.password,
            address: address,
            service: service,
            notice: null,
            expired: false,
          );
        });
        return;
      }

      final submittedAttempt = attempt;
      if (submittedAttempt == null) return;
      _completeNativeSubmit(
        web,
        document,
        submittedAttempt,
        dispatched: submission == CampusRecoverySubmission.submitted,
        isPassword: true,
      );
    } finally {
      final done = submitDone;
      if (done != null) {
        if (!done.isCompleted) done.complete();
        if (identical(_pendingSubmit, done.future)) {
          _pendingSubmit = null;
        }
      }
    }
  }

  Future<void> _submitNative({
    CampusCredentials? credentials,
    bool remember = false,
    String? code,
  }) async {
    final web = _web;
    final form = _nativeForm;
    if (web == null ||
        form == null ||
        _nativeBusy ||
        _completionActive ||
        _cancelled ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    if (form.form == CampusNativeForm.sms && form.expired) {
      setState(() {
        _nativeError = '短信验证码或本次验证已过期，请取消后重新登录。';
      });
      return;
    }
    final document = _document;
    final isPassword =
        credentials != null && form.form == CampusNativeForm.password;
    final attempt = isPassword
        ? _PasswordAttempt(
            form.service,
            remember ? credentials : null,
            CampusNativeLogin.revision,
            schoolSessionEpoch.capture(),
          )
        : _passwordAttempt;
    if (attempt == null) return;
    if (isPassword) {
      _staleSaveRevoked = false;
    }
    _interruptSavedRecovery(
      disableFuture: true,
      revealPasswordForm: false,
      notify: false,
    );
    attempt.submittingDocument = document;
    _passwordAttempt = attempt;
    final submitDone = Completer<void>();
    _pendingSubmit = submitDone.future;
    setState(() {
      _nativeBusy = true;
      _nativeError = null;
    });
    var dispatched = false;
    try {
      try {
        dispatched =
            await CampusNativeLogin.perform(
              web,
              address: form.address,
              service: form.service,
              credentials: credentials,
              code: code,
            ).timeout(CampusLoginPolicy.readinessPoll) ==
            true;
      } catch (_) {
        // The official page is the safe recovery path for an unknown result.
      }
      _completeNativeSubmit(
        web,
        document,
        attempt,
        dispatched: dispatched,
        isPassword: isPassword,
      );
    } finally {
      if (!submitDone.isCompleted) submitDone.complete();
      if (identical(_pendingSubmit, submitDone.future)) {
        _pendingSubmit = null;
      }
    }
  }

  String _mobileErrorMessage(
    CampusNativeErrorKind kind, {
    required bool forSmsSend,
  }) => switch (kind) {
    CampusNativeErrorKind.invalidPhone => '手机号格式错误或未在学校登记。',
    CampusNativeErrorKind.invalidCaptcha => '图形验证码错误，请重新输入。',
    CampusNativeErrorKind.invalidSmsCode =>
      forSmsSend ? '图形验证码错误，已刷新，请重新输入。' : '短信验证码错误，请核对后重试。',
    CampusNativeErrorKind.smsRateLimited => '短信发送过于频繁或次数已达上限，请稍后再试。',
    CampusNativeErrorKind.smsSendFailed => '学校未能发送短信验证码，请稍后重试。',
    CampusNativeErrorKind.smsExpired => '短信验证码已过期，请重新获取。',
    CampusNativeErrorKind.generic ||
    CampusNativeErrorKind.invalidPassword ||
    CampusNativeErrorKind.none =>
      forSmsSend ? '未能发送短信验证码，请核对后重试。' : '学校未完成手机登录，请核对后重试。',
  };

  Future<void> _recheckAfterResume(
    InAppWebViewController web,
    int document,
  ) async {
    if (!_current(web, document) || !_isForegroundAndCurrentRoute) {
      return;
    }
    final address = (await web.getUrl())?.toString();
    if (address == null ||
        !_current(web, document) ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    if (widget.target.isDestination(address)) {
      _observeServiceReturn(address);
      if (mounted &&
          !_manualWeb &&
          widget.target != CampusLoginTarget.vpn &&
          !_inspectingDestination) {
        setState(() => _inspectingDestination = true);
      }
      final nextDocument = ++_document;
      _waitForPage(web, '学校服务暂未就绪，请检查网络后重试。');
      unawaited(_inspectPage(web, nextDocument));
      return;
    }
    if (!_manualWeb &&
        widget.target != CampusLoginTarget.vpn &&
        campusCasForm(address) &&
        (_method == CampusLoginMethod.qr ||
            _method == CampusLoginMethod.mobile ||
            (_method == CampusLoginMethod.password && _nativeForm == null))) {
      unawaited(_probeNativeForm(web, document));
    }
  }

  Future<void> _loadScanClients() async {
    final clients = await CampusNativeLogin.availableScanClients();
    if (mounted) {
      setState(() => _availableScanClients = clients);
    }
  }

  Future<void> _saveQr() async {
    final form = _nativeForm;
    final bytes = _qrBytes;
    if (form == null ||
        form.form != CampusNativeForm.qr ||
        _qrState != CampusQrState.ready ||
        bytes == null ||
        _qrSaving ||
        _qrRefreshing ||
        _completionActive ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    setState(() {
      _qrSaving = true;
      _qrError = null;
      _qrNotice = null;
    });
    try {
      await CampusNativeLogin.saveQrImage(bytes);
      if (!mounted ||
          _completionActive ||
          _cancelled ||
          !schoolSessionEpoch.isCurrent(_sessionEpoch) ||
          _method != CampusLoginMethod.qr) {
        return;
      }
      setState(() {
        _qrSaving = false;
        _qrNotice = '二维码已保存到系统相册，请在企业微信或微信扫一扫中从相册选择。';
      });
    } on PlatformException catch (error) {
      if (!mounted ||
          _completionActive ||
          _cancelled ||
          !schoolSessionEpoch.isCurrent(_sessionEpoch) ||
          _method != CampusLoginMethod.qr) {
        return;
      }
      setState(() {
        _qrSaving = false;
        _qrError =
            error.code == 'QR_PERMISSION_DENIED' &&
                (error.message?.isNotEmpty ?? false)
            ? error.message!
            : '无法保存二维码到系统相册，请重试或使用另一台设备扫码。';
      });
    } catch (_) {
      if (!mounted ||
          _completionActive ||
          _cancelled ||
          !schoolSessionEpoch.isCurrent(_sessionEpoch) ||
          _method != CampusLoginMethod.qr) {
        return;
      }
      setState(() {
        _qrSaving = false;
        _qrError = '无法保存二维码到系统相册，请重试或使用另一台设备扫码。';
      });
    }
  }

  Future<void> _refreshQr() async {
    final web = _web;
    final form = _nativeForm;
    if (web == null ||
        form == null ||
        form.form != CampusNativeForm.qr ||
        _qrSaving ||
        _qrRefreshing ||
        _completionActive ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    final document = _document;
    final seq = ++_probeSeq;
    _qrPoll?.cancel();
    setState(() {
      _qrRefreshing = true;
      _qrBytes = null;
      _qrState = CampusQrState.loading;
      _qrNotice = null;
      _qrError = null;
      _qrLoadingPolls = 0;
    });
    CampusNativeProbe? probe;
    try {
      final raw = await CampusNativeLogin.perform(
        web,
        address: form.address,
        service: form.service,
        action: 'refreshQr',
      ).timeout(CampusLoginPolicy.readinessPoll);
      probe = CampusNativeLogin.parseProbe(raw);
    } catch (_) {
      probe = null;
    }
    if (seq != _probeSeq ||
        !_current(web, document) ||
        _manualWeb ||
        _method != CampusLoginMethod.qr) {
      return;
    }
    if (probe != null && probe.form == CampusNativeForm.qr) {
      final resolved = probe;
      setState(() {
        _qrRefreshing = false;
        _qrState = resolved.qrState;
        _qrBytes = resolved.qrState == CampusQrState.ready
            ? resolved.qrBytes
            : null;
        _nativeForm = (
          form: CampusNativeForm.qr,
          address: form.address,
          service: form.service,
          notice: null,
          expired: resolved.qrState == CampusQrState.expired,
        );
      });
      if (_isForegroundLifecycle) {
        if (resolved.qrState == CampusQrState.loading) {
          _qrPoll = Timer(
            CampusLoginPolicy.readinessPoll,
            () => unawaited(_probeNativeForm(web, document)),
          );
        } else if (resolved.qrState == CampusQrState.ready) {
          _qrPoll = Timer(
            const Duration(seconds: 2),
            () => unawaited(_probeNativeForm(web, document)),
          );
        }
      }
      return;
    }
    setState(() {
      _qrRefreshing = false;
      _qrError = '未能刷新二维码，请重试或打开学校官方页面。';
    });
  }

  Future<void> _launchScanClient(CampusScanClient client) async {
    if (_qrSaving || _completionActive || !_isForegroundAndCurrentRoute) {
      return;
    }
    final result = await CampusNativeLogin.launchScanClient(client);
    if (!mounted ||
        _completionActive ||
        _cancelled ||
        !schoolSessionEpoch.isCurrent(_sessionEpoch) ||
        _method != CampusLoginMethod.qr) {
      return;
    }
    setState(() {
      switch (result) {
        case CampusScanLaunchResult.launched:
          _qrError = null;
          _qrNotice = '已打开${client.label}，请在扫一扫中从相册选择刚保存的二维码，完成后返回本页。';
        case CampusScanLaunchResult.notInstalled:
          _qrError = '当前设备未安装${client.label}，可先保存二维码或使用另一台设备扫码。';
        case CampusScanLaunchResult.failed:
          _qrError = '未能打开${client.label}，请手动打开并从相册选择二维码，或用另一台设备扫码。';
      }
    });
  }

  Future<void> _refreshMobileCaptcha() async {
    final web = _web;
    final form = _nativeForm;
    if (web == null ||
        form == null ||
        form.form != CampusNativeForm.mobile ||
        _nativeBusy ||
        _mobileSmsSending ||
        _captchaLoading ||
        _completionActive ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    final document = _document;
    final seq = ++_probeSeq;
    setState(() {
      _captchaLoading = true;
      _mobileError = null;
    });
    try {
      final raw = await CampusNativeLogin.perform(
        web,
        address: form.address,
        service: form.service,
        action: 'refreshCaptcha',
      ).timeout(const Duration(seconds: 6));
      if (seq != _probeSeq ||
          !_current(web, document) ||
          _manualWeb ||
          _method != CampusLoginMethod.mobile) {
        return;
      }
      final probe = CampusNativeLogin.parseProbe(raw);
      setState(() {
        _captchaLoading = false;
        if (probe != null && probe.form == CampusNativeForm.mobile) {
          if (probe.captchaBytes != null) {
            _captchaBytes = probe.captchaBytes;
          } else {
            _mobileError = '暂未获取到新图形验证码，请重试。';
          }
        } else {
          _mobileError = '未能刷新图形验证码，请重试。';
        }
      });
    } catch (_) {
      if (mounted && seq == _probeSeq && _method == CampusLoginMethod.mobile) {
        setState(() {
          _captchaLoading = false;
          _mobileError = '未能刷新图形验证码，请重试。';
        });
      }
    }
  }

  Future<void> _requestMobileSms(String phone, String captcha) async {
    final web = _web;
    final form = _nativeForm;
    if (web == null ||
        form == null ||
        form.form != CampusNativeForm.mobile ||
        _nativeBusy ||
        _mobileSmsSending ||
        !_mobileCanSendSms ||
        _mobileCooldownSeconds > 0 ||
        _completionActive ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    final document = _document;
    final seq = ++_probeSeq;
    _interruptSavedRecovery(
      disableFuture: true,
      revealPasswordForm: false,
      notify: false,
    );
    _mobilePoll?.cancel();
    setState(() {
      _mobileSmsSending = true;
      _mobileAction = _MobilePendingAction.sendSms;
      _mobileWaitPolls = 0;
      _mobileError = null;
      _mobileNotice = null;
    });
    var dispatched = false;
    try {
      dispatched =
          await CampusNativeLogin.perform(
            web,
            address: form.address,
            service: form.service,
            action: 'sendMobileSms',
            phone: phone,
            captcha: captcha,
          ).timeout(CampusLoginPolicy.readinessPoll) ==
          true;
    } catch (_) {
      dispatched = false;
    }
    if (seq != _probeSeq ||
        !_current(web, document) ||
        _manualWeb ||
        _method != CampusLoginMethod.mobile) {
      return;
    }
    if (!dispatched) {
      setState(() {
        _mobileSmsSending = false;
        _mobileAction = _MobilePendingAction.none;
        _mobileError = '未能发起短信发送，请核对后重试或打开学校官方页面。';
      });
      return;
    }
    if (_isForegroundLifecycle) {
      _mobilePoll = Timer(
        CampusLoginPolicy.readinessPoll,
        () => unawaited(_probeNativeForm(web, document)),
      );
    }
  }

  Future<void> _submitMobile(String phone, String smsCode) async {
    final web = _web;
    final form = _nativeForm;
    if (web == null ||
        form == null ||
        form.form != CampusNativeForm.mobile ||
        _nativeBusy ||
        _mobileSmsSending ||
        _completionActive ||
        !_isForegroundAndCurrentRoute) {
      return;
    }
    final document = _document;
    final seq = ++_probeSeq;
    _interruptSavedRecovery(
      disableFuture: true,
      revealPasswordForm: false,
      notify: false,
    );
    _mobilePoll?.cancel();
    _passwordAttempt = null;
    setState(() {
      _nativeBusy = true;
      _mobileAction = _MobilePendingAction.submitLogin;
      _mobileWaitPolls = 0;
      _mobileError = null;
      _mobileNotice = null;
    });
    var dispatched = false;
    try {
      dispatched =
          await CampusNativeLogin.perform(
            web,
            address: form.address,
            service: form.service,
            action: 'submitMobile',
            phone: phone,
            mobileCode: smsCode,
          ).timeout(CampusLoginPolicy.readinessPoll) ==
          true;
    } catch (_) {
      dispatched = false;
    }
    if (seq != _probeSeq ||
        !_current(web, document) ||
        _manualWeb ||
        _method != CampusLoginMethod.mobile) {
      return;
    }
    if (!dispatched) {
      _openOfficialForm();
      return;
    }
    _waitForPage(web, '学校暂未确认登录，请重新尝试。');
    _scheduleSubmitCheck(web, document);
  }

  void _openOfficialForm() {
    if (_succeeded || _cancelled) return;
    _finishing = false;
    _finishSeq++;
    _pendingPopSessionEpoch = null;
    _pendingPopFinishSeq = null;
    _pendingFinishNotice = null;
    _needsResumeRecheck = false;
    _document++;
    _interruptSavedRecovery(
      disableFuture: true,
      revealPasswordForm: false,
      notify: false,
    );
    _cancelTimers();
    _cancelRecoveryWait();
    _probeSeq++;
    _staleSaveRevoked = false;
    setState(() {
      _manualWeb = true;
      _inspectingDestination = false;
      _passwordAttempt = null;
      _nativeForm = null;
      _nativeBusy = false;
      _probingNative = false;
      _nativeError = null;
      _clearQrState();
      _clearMobileState();
    });
  }

  Future<void> _select(
    CampusLoginMethod method, {
    bool userInitiated = false,
  }) async {
    final web = _web;
    if (web == null || _switching || _completionActive || _cancelled) return;
    if (userInitiated && !_isForegroundAndCurrentRoute) return;
    if (method == _method &&
        (_manualWeb || _nativeForm != null || _recovery.reading)) {
      return;
    }
    final document = _document;
    if (userInitiated || _recovery.reading) {
      _interruptSavedRecovery(
        disableFuture: true,
        revealPasswordForm: false,
        notify: false,
      );
    }
    _cancelTimers();
    _probeSeq++;
    _staleSaveRevoked = false;
    setState(() {
      _switching = true;
      _inspectingDestination = false;
      _passwordAttempt = null;
      _nativeForm = null;
      _nativeBusy = false;
      _probingNative = false;
      _nativeError = null;
      _clearQrState();
      _clearMobileState();
    });
    bool selected;
    try {
      selected =
          await web.evaluateJavascript(source: method.selectScript) == true;
    } catch (_) {
      selected = false;
    }
    if (!_current(web, document)) return;
    final shouldRetry =
        !selected &&
        _retryDefaultSelect &&
        method == CampusLoginMethod.password;
    setState(() {
      _method = selected ? method : null;
      _switching = false;
      _retryDefaultSelect = false;
    });
    if (shouldRetry) {
      unawaited(_select(CampusLoginMethod.password));
    } else if (selected && !_manualWeb) {
      if (method == CampusLoginMethod.qr && !_clientsQueried) {
        _clientsQueried = true;
        unawaited(_loadScanClients());
      }
      unawaited(_probeNativeForm(web, document));
    }
  }

  void _loaded(
    InAppWebViewController web,
    WebUri? url, {
    required bool complete,
  }) {
    if (!_checkDocument(web, url)) return;
    _cancelTimers();
    final address = url.toString();
    final isDestination = widget.target.isDestination(address);
    final isLiveLanding =
        _liveLogin &&
        url?.host == SchoolEndpoints.classroomHost &&
        url?.path == '/cc/';
    setState(() {
      _loading = false;
      _inspectingDestination = isDestination || isLiveLanding;
    });
    if (widget.target != CampusLoginTarget.vpn && campusCasForm(address)) {
      if (_passwordAttempt != null || _method != null) {
        if (!_manualWeb) {
          unawaited(_probeNativeForm(web, _document));
        }
      } else {
        if (_switching && complete) {
          _retryDefaultSelect = true;
        } else {
          unawaited(_select(CampusLoginMethod.password));
        }
      }
    } else if (isLiveLanding) {
      // CAS returns to the school landing page. Only the existing catalog
      // readiness check can complete login, never the landing URL itself.
      _waitForPage(web, '学校服务暂未就绪，请检查网络后重试。');
      if (!_openedLiveCenter && _liveLandingDocument != _document) {
        _liveLandingDocument = _document;
        unawaited(_openLiveCenter(web, _document));
      }
    } else if (isDestination) {
      _observeServiceReturn(address);
      final document = ++_document;
      _waitForPage(web, '学校服务暂未就绪，请检查网络后重试。');
      unawaited(_inspectPage(web, document));
    }
  }

  Future<void> _openLiveCenter(InAppWebViewController web, int document) async {
    try {
      while (_current(web, document) && _isForegroundAndCurrentRoute) {
        final ready = await web.evaluateJavascript(
          source:
              '''
          location.origin === 'https://${SchoolEndpoints.classroomHost}' &&
          location.pathname === '/cc/' &&
          document.body?.innerText.includes('课程平台') === true
        ''',
        );
        if (!_current(web, document) || !_isForegroundAndCurrentRoute) return;
        if (ready == true) {
          _openedLiveCenter = true;
          await web.loadUrl(
            urlRequest: URLRequest(
              url: WebUri(SchoolEndpoints.classroomCourses),
            ),
          );
          return;
        }
        await Future<void>.delayed(CampusLoginPolicy.readinessPoll);
      }
    } catch (_) {
      if (_current(web, document)) _fail(web, '学校服务暂未就绪，请检查网络后重试。');
    }
  }

  Widget? _buildNativeForm() {
    if (widget.target == CampusLoginTarget.vpn || _manualWeb) return null;
    final form = _nativeForm;
    if (form == null) return null;
    final child = switch (form.form) {
      CampusNativeForm.password => CampusPasswordForm(
        key: const ValueKey('campus-login-password-form'),
        busy: _nativeBusy,
        error: _nativeError,
        clearPasswordToken: _clearPasswordToken,
        onSubmit: (account, password, remember) => unawaited(
          _submitNative(
            credentials: CampusCredentials(
              account: account,
              password: password,
            ),
            remember: remember,
          ),
        ),
      ),
      CampusNativeForm.sms => CampusSmsForm(
        key: ValueKey('campus-login-sms-form-$_smsResetCount'),
        busy: _nativeBusy,
        error: _nativeError,
        notice: form.notice,
        onRequestCode: null,
        onSubmit: (code) => unawaited(_submitNative(code: code)),
        onCancel: _cancelLogin,
      ),
      CampusNativeForm.qr => CampusQrForm(
        key: const ValueKey('campus-login-qr-form'),
        state: _qrState,
        qrBytes: _qrBytes,
        saving: _qrSaving,
        refreshing: _qrRefreshing,
        notice: _qrNotice,
        error: _qrError,
        availableClients: _availableScanClients,
        onSave: () => unawaited(_saveQr()),
        onRefresh: () => unawaited(_refreshQr()),
        onLaunchClient: (client) => unawaited(_launchScanClient(client)),
      ),
      CampusNativeForm.mobile => CampusMobileForm(
        key: const ValueKey('campus-login-mobile-form'),
        busy: _nativeBusy,
        sendingSms: _mobileSmsSending,
        captchaLoading: _captchaLoading,
        captchaBytes: _captchaBytes,
        cooldownSeconds: _mobileCooldownSeconds,
        canSendSms: _mobileCanSendSms,
        smsSent: _mobileSmsSent,
        clearCaptchaToken: _clearCaptchaToken,
        notice: _mobileNotice,
        error: _mobileError,
        onRefreshCaptcha: () => unawaited(_refreshMobileCaptcha()),
        onRequestSms: (phone, captcha) =>
            unawaited(_requestMobileSms(phone, captcha)),
        onSubmit: (phone, code) => unawaited(_submitMobile(phone, code)),
      ),
    };
    final reduced = MediaQuery.disableAnimationsOf(context);
    // Keep the opaque cover and the offstage WebView outside the transition.
    final switcher = AnimatedSwitcher(
      key: const ValueKey('campus-login-form-switcher'),
      duration: reduced ? Duration.zero : AppMotion.contentEnter,
      reverseDuration: reduced ? Duration.zero : AppMotion.contentExit,
      switchInCurve: AppMotion.fluidCurve,
      switchOutCurve: AppMotion.fluidCurve,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          if (!reduced)
            for (final old in previous)
              ExcludeSemantics(
                child: ExcludeFocus(
                  // Unmount old fields and images even during the exit clock.
                  child: IgnorePointer(
                    child: Visibility(visible: false, child: old),
                  ),
                ),
              ),
          ?current,
        ],
      ),
      transitionBuilder: reduced ? _staticForm : _fadeForm,
      child: child,
    );
    // An asynchronous probe can show the waiting page between methods.
    // AnimatedSwitcher starts with its first child fully visible on remount.
    if (reduced) return switcher;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.contentEnter,
      curve: AppMotion.fluidCurve,
      child: switcher,
      builder: (_, opacity, content) => Opacity(
        opacity: opacity,
        alwaysIncludeSemantics: true,
        child: content,
      ),
    );
  }

  static Widget _staticForm(Widget child, Animation<double> animation) => child;

  static Widget _fadeForm(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        alwaysIncludeSemantics: true,
        child: child,
      );

  Widget _buildWeb() => RestrictedWebViewGate(
    builder: (_) => InAppWebView(
      initialUrlRequest: URLRequest(
        url: WebUri(
          _liveLogin
              ? SchoolEndpoints.classroomLiveCas
              : widget.target.loginEntry,
        ),
      ),
      initialSettings: restrictedWebViewSettings(
        supportMultipleWindows: true,
        cacheEnabled: false,
      ),
      onWebViewCreated: (web) {
        if (!mounted || _cancelled || _succeeded) return;
        if (!schoolSessionEpoch.isCurrent(_sessionEpoch)) {
          _enterSessionClearedState();
          return;
        }
        _web = web;
        _waitForPage(web, '学校页面加载超时，请检查网络后重试。');
      },
      shouldOverrideUrlLoading: (web, action) async {
        if (!_current(web, _document)) return NavigationActionPolicy.CANCEL;
        final raw = action.request.url?.toString();
        if (widget.target.allows(raw)) {
          if (action.isForMainFrame && action.hasGesture != true) {
            _observeServiceReturn(raw);
          }
          return NavigationActionPolicy.ALLOW;
        }
        if (action.isForMainFrame && action.hasGesture != true) {
          final upgraded = widget.target.upgradeSameHostHttps(raw);
          if (upgraded != null &&
              _httpsUpgrades < CampusLoginPolicy.maxHttpsUpgrades) {
            _httpsUpgrades++;
            _requestedHttpsUpgrades.add(upgraded);
            _document++;
            _poll?.cancel();
            _waitForPage(web, '学校页面加载超时，请检查网络后重试。');
            unawaited(
              web.loadUrl(urlRequest: URLRequest(url: WebUri.uri(upgraded))),
            );
          } else {
            _fail(web, '已停止打开非当前学校服务或统一身份认证的页面。');
          }
        }
        return NavigationActionPolicy.CANCEL;
      },
      onLoadStart: (web, url) {
        if (!_checkDocument(web, url)) return;
        final address = url?.toString();
        _observeServiceReturn(address);
        _interruptSavedRecovery(
          disableFuture: false,
          revealPasswordForm: false,
          notify: false,
        );
        _document++;
        _probeSeq++;
        _poll?.cancel();
        _waitForPage(web, '学校页面加载超时，请检查网络后重试。');
        final preserveForm =
            _passwordAttempt != null &&
            _nativeForm != null &&
            !_manualWeb &&
            !widget.target.isDestination(address);
        setState(() {
          _loading = true;
          _inspectingDestination = widget.target.isDestination(address);
          if (preserveForm) {
            _nativeBusy = true;
            _probingNative = false;
          } else {
            _nativeForm = null;
            _nativeBusy = false;
            _probingNative = false;
            _clearQrState();
            _clearMobileState();
          }
          _nativeError = null;
          _method = null;
          _switching = false;
          _retryDefaultSelect = false;
        });
      },
      // Android can paint the official form while a subresource is still loading.
      onPageCommitVisible: (web, url) => _loaded(web, url, complete: false),
      onLoadStop: (web, url) => _loaded(web, url, complete: true),
      onReceivedError: (web, request, _) {
        if (request.isForMainFrame == true &&
            !_isReplacedHttpNavigation(request.url.toString())) {
          _fail(web, '学校页面无法加载，请检查网络后重试。');
        }
      },
      onReceivedHttpError: (web, request, _) {
        if (request.isForMainFrame == true) {
          _fail(web, '学校服务暂时无法打开，请稍后重试。');
        }
      },
      onCreateWindow: (_, _) async => false,
      onReceivedServerTrustAuthRequest: (web, challenge) async {
        _fail(web, '学校连接的证书未通过校验，已停止加载。');
        return cancelWebViewServerTrust(web, challenge);
      },
      onPermissionRequest: denyWebViewPermission,
    ),
  );

  void _retryInPage() {
    if (_succeeded || _cancelled) return;
    if (!schoolSessionEpoch.isCurrent(_sessionEpoch)) {
      _enterSessionClearedState();
      return;
    }
    _interruptSavedRecovery(
      disableFuture: false,
      revealPasswordForm: false,
      notify: false,
    );
    _cancelTimers();
    _probeSeq++;
    setState(() {
      _error = null;
      _sessionClearedError = false;
      _loading = true;
      _inspectingDestination = false;
      _httpsUpgrades = 0;
      _retryDefaultSelect = false;
      _manualWeb = false;
      _nativeForm = null;
      _passwordAttempt = null;
      _nativeBusy = false;
      _probingNative = false;
      _nativeError = null;
      _clearQrState();
      _clearMobileState();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessionInvalidated =
        _sessionClearedError || !schoolSessionEpoch.isCurrent(_sessionEpoch);
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          if (result == true) {
            _waitingAtExit = _waitingForSchool;
            _poppedWithTrue = true;
          } else {
            _markCancelled();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('校园账号登录'),
          bottom: _loading && defaultTargetPlatform == TargetPlatform.android
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(AppSpace.xs),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: SafeArea(
          child: defaultTargetPlatform != TargetPlatform.android
              ? const Center(child: Text('校园账号登录目前支持 Android。'))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Material(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.lg,
                          vertical: AppSpace.sm,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.reason),
                            Text(
                              '学校官方页面 · ${widget.target.label}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (_method != null &&
                                _nativeForm?.form != CampusNativeForm.sms)
                              Wrap(
                                spacing: AppSpace.sm,
                                children: [
                                  for (final method in CampusLoginMethod.values)
                                    ChoiceChip(
                                      selected: method == _method,
                                      label: Text(method.label),
                                      onSelected:
                                          _switching ||
                                              _nativeBusy ||
                                              _mobileSmsSending ||
                                              _qrSaving ||
                                              _qrRefreshing ||
                                              _completionActive
                                          ? null
                                          : (_) => _select(
                                              method,
                                              userInitiated: true,
                                            ),
                                    ),
                                ],
                              ),
                            if (widget.target == CampusLoginTarget.vpn ||
                                (_method == CampusLoginMethod.qr &&
                                    _nativeForm?.form != CampusNativeForm.qr))
                              const Text('用另一台设备的企业微信扫描官方页面二维码。'),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: _error == null
                          ? Builder(
                              builder: (context) {
                                final (waitingTitle, waitingSubtitle) =
                                    _waitingCopy();
                                return CampusLoginContent(
                                  webView: _buildWeb(),
                                  nativeForm: _buildNativeForm(),
                                  waitingForSchool:
                                      _waitingAtExit ?? _waitingForSchool,
                                  waitingTitle: waitingTitle,
                                  waitingSubtitle: waitingSubtitle,
                                  waitingBadge: widget.target.label,
                                  onOpenOfficialPage: _manualWeb
                                      ? null
                                      : _openOfficialForm,
                                );
                              },
                            )
                          : Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(AppSpace.lg),
                                child: Column(
                                  children: [
                                    Text(_error!, textAlign: TextAlign.center),
                                    const SizedBox(height: AppSpace.lg),
                                    if (sessionInvalidated)
                                      AppActionButton(
                                        key: const ValueKey(
                                          'campus-login-return-relogin',
                                        ),
                                        label: '返回重新登录',
                                        icon: AppIcons.arrowBack,
                                        onPressed: _cancelLogin,
                                      )
                                    else
                                      AppActionButton(
                                        key: const ValueKey(
                                          'campus-login-retry',
                                        ),
                                        label: '重试',
                                        icon: AppIcons.refresh,
                                        onPressed: _retryInPage,
                                      ),
                                  ],
                                ),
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
