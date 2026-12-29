part of 'classroom_course_page.dart';

extension _ClassroomWebViewEvents on _ClassroomCoursePageState {
  Future<void> onWebViewCreated(
    ClassroomSchoolTab tab,
    InAppWebViewController web,
  ) async {
    tab.controller = web;
    if (needsCatalog) {
      // A retained view can have returned to an entry or
      // authentication page. Wait for a verified SPA
      // snapshot before issuing its router command.
      scheduleRead(tab, restart: true);
      return;
    }
    if (!validateRestored) return;
    validateRestored = false;
    final ticket = generation;
    var valid = false;
    try {
      final data = await script(tab, {'action': 'snapshot'});
      final page = data['state'] == 'records'
          ? RecordingPage.fromJson(data)
          : null;
      if (!currentDocument(tab, ticket)) {
        return;
      }
      valid =
          page != null &&
          page.course.id == selected?.id &&
          page.course.semester == localCourse.semester;
      if (valid) courseController.setDocument(page.course, page.page);
    } catch (_) {
      /* Reconnect if the retained document was lost. */
    }
    if (currentDocument(tab, ticket) && !valid) {
      await connect();
    }
  }

  Future<NavigationActionPolicy> shouldOverrideUrlLoading(
    ClassroomSchoolTab tab,
    NavigationAction action,
  ) async {
    if (tab.loadTimedOut && action.hasGesture != true) {
      return NavigationActionPolicy.CANCEL;
    }
    final target = action.request.url?.toString() ?? '';
    final allowed =
        classroomNavigation(target) &&
        (!_liveCourseCenter ||
            Uri.tryParse(target)?.host != SchoolEndpoints.vpnHost);
    if (!allowed && mounted && tabs.contains(tab) && tabs[active] == tab) {
      final uri = Uri.tryParse(target);
      if (automaticPath &&
          recordings == null &&
          catalog == null &&
          selected == null &&
          uri?.scheme == 'http' &&
          const {
            'i.bucm.edu.cn',
            'qhz.bucm.edu.cn',
            'cas.bucm.edu.cn',
          }.contains(uri?.host)) {
        unawaited(fallbackToVpn());
        return NavigationActionPolicy.CANCEL;
      }
      tab.cancelTimers();
      _cancelPoll();
      _updatePage(() {
        loading = false;
        busy = false;
        connectionPhase = ClassroomConnectionPhase.failed;
        message = _liveCourseCenter
            ? '已阻止离开 HTTPS 直连课程中心的跳转。'
            : '已阻止非学校或非 HTTPS 跳转，请切换学校 WebVPN。';
        if (bulk) {
          importProgress.update(importIndex, ImportTaskStatus.failed, message);
        }
      });
    }
    return allowed
        ? NavigationActionPolicy.ALLOW
        : NavigationActionPolicy.CANCEL;
  }

  void onLoadStart(ClassroomSchoolTab tab, WebUri? url) {
    tab.advancing = false;
    tab.loadTimedOut = false;
    if (mounted && tabs.isNotEmpty && tabs[active] == tab) {
      connection.advance();
      _cancelPoll();
      _probingTicket = null;
      _updatePage(() => loading = true);
      if (_liveCourseCenter) {
        armPageLoadTimeout(tab);
      } else {
        watchPageLoad(tab, url?.toString() ?? '');
      }
    }
  }

  void onPageCommitVisible(ClassroomSchoolTab tab) {
    if (mounted &&
        foreground &&
        tabs.isNotEmpty &&
        tabs[active] == tab &&
        !tab.loadTimedOut &&
        tab.purpose != ClassroomTabPurpose.playback) {
      // Read the committed document without waiting for
      // every stylesheet/image/analytics request to end.
      scheduleRead(tab, coalesce: true);
    }
  }

  void onLoadStop(ClassroomSchoolTab tab) {
    if (mounted && tabs.isNotEmpty && tabs[active] == tab) {
      tab.loadTimer?.cancel();
      tab.loadTimer = null;
      if (tab.loadTimedOut) return;
      _updatePage(() => loading = false);
      scheduleRead(tab, coalesce: true);
    }
  }

  void onUpdateVisitedHistory(ClassroomSchoolTab tab) {
    if (mounted &&
        tabs.isNotEmpty &&
        tabs[active] == tab &&
        tab.purpose != ClassroomTabPurpose.playback) {
      scheduleRead(tab, coalesce: true);
    }
  }

  void onTitleChanged(ClassroomSchoolTab tab) {
    if (mounted &&
        tabs.isNotEmpty &&
        tabs[active] == tab &&
        tab.purpose == ClassroomTabPurpose.browse) {
      scheduleRead(tab, coalesce: true);
    }
  }

  Future<bool> onCreateWindow(
    ClassroomSchoolTab tab,
    CreateWindowAction action,
  ) async {
    if (!mounted ||
        !tabs.contains(tab) ||
        tabs[active] != tab ||
        tabs.length >= 9 ||
        action.hasGesture != true) {
      return false;
    }
    _updatePage(() {
      tabs.add(
        ClassroomSchoolTab(
          windowId: action.windowId,
          purpose: ClassroomTabPurpose.browse,
        ),
      );
      active = tabs.length - 1;
      manualWeb = showWeb = true;
      busy = false;
    });
    return true;
  }

  void onCloseWindow(ClassroomSchoolTab tab) {
    if (mounted && tabs.contains(tab)) closeWeb();
  }

  void onTrustFailure(ClassroomSchoolTab tab) {
    if (mounted && tabs.contains(tab) && tabs[active] == tab) {
      tab.cancelTimers();
      _cancelPoll();
      connection.advance();
      tab.loadTimedOut = true;
      _updatePage(() {
        loading = false;
        busy = false;
        connectionPhase = ClassroomConnectionPhase.failed;
        message = '学校连接证书校验失败，已停止加载。';
        if (bulk) {
          importProgress.update(importIndex, ImportTaskStatus.failed, message);
        }
      });
    }
  }

  void onGateError(ClassroomSchoolTab tab, Object error) {
    if (mounted && tabs.contains(tab) && tabs[active] == tab) {
      tab.cancelTimers();
      _cancelPoll();
      connection.advance();
      tab.loadTimedOut = true;
      _updatePage(() {
        loading = false;
        busy = false;
        connectionPhase = ClassroomConnectionPhase.failed;
        message = _liveCourseCenter
            ? '官方课程中心初始化失败，可返回课程后重试。'
            : '学校网页组件未能初始化，请点击继续导入或重新连接。';
        if (bulk) {
          importProgress.update(importIndex, ImportTaskStatus.failed, message);
        }
      });
    }
  }

  void onDownloadBlocked(String notice) {
    if (mounted) {
      _updatePage(() => message = notice);
    }
  }

  void onReceivedError(
    ClassroomSchoolTab tab,
    WebResourceRequest request,
    WebResourceError error,
  ) {
    if (mounted &&
        tabs.contains(tab) &&
        tabs[active] == tab &&
        request.isForMainFrame == true) {
      if (error.type != WebResourceErrorType.FAILED_SSL_HANDSHAKE &&
          automaticPath &&
          recordings == null &&
          catalog == null &&
          selected == null) {
        unawaited(fallbackToVpn());
        return;
      }
      tab.cancelTimers();
      _cancelPoll();
      connection.advance();
      tab.loadTimedOut = true;
      _updatePage(() {
        loading = false;
        busy = false;
        connectionPhase = ClassroomConnectionPhase.failed;
        message = _liveCourseCenter
            ? '官方课程中心未能加载，可返回课程后重试。'
            : '学校页面未能加载，请检查网络或切换 WebVPN。';
        if (bulk) {
          importProgress.update(importIndex, ImportTaskStatus.failed, message);
        }
      });
    }
  }
}
