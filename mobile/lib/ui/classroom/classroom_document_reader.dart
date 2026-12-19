part of 'classroom_course_page.dart';

extension _ClassroomDocumentReader on _ClassroomCoursePageState {
  void watchPageLoad(ClassroomSchoolTab tab, String address) {
    tab.dedicatedTarget = dedicatedClassroomEntry(address);
    if (tab.dedicatedTarget == null) {
      tab.ccLoads = 0;
    } else if (++tab.ccLoads >= 6 && !tab.dedicatedRecovered) {
      recoverPageLoad(tab);
      return;
    }
    armPageLoadTimeout(tab);
  }

  void armPageLoadTimeout(ClassroomSchoolTab tab) {
    tab.loadTimer ??= Timer(ClassroomLimits.documentTimeout, () {
      tab.loadTimer = null;
      unawaited(checkPageLoadTimeout(tab));
    });
  }

  bool pageLoadPending(ClassroomSchoolTab tab) =>
      mounted &&
      foreground &&
      tabs.contains(tab) &&
      tabs[active] == tab &&
      loading &&
      !tab.loadTimedOut;

  void completeDocumentLoad(ClassroomSchoolTab tab) {
    tab.loadTimer?.cancel();
    tab.loadTimer = null;
    tab.ccLoads = 0;
    if (loading) _updatePage(() => loading = false);
  }

  void stopDocumentReads(ClassroomSchoolTab tab) {
    tab.readsStopped = true;
    tab.loadTimer?.cancel();
    tab.loadTimer = null;
    connection.advance();
  }

  Future<void> checkPageLoadTimeout(ClassroomSchoolTab tab) async {
    if (!pageLoadPending(tab)) return;
    if (_liveCourseCenter) {
      _updatePage(() {
        loading = false;
        message = '官方课程中心加载超时，可返回课程后重试。';
      });
      return;
    }
    final ticket = generation;
    await connection.inspectOnce(() => probeAtDeadline(tab, ticket));
    if (pageLoadPending(tab) && ticket == generation) recoverPageLoad(tab);
  }

  Future<void> probeAtDeadline(ClassroomSchoolTab tab, int ticket) async {
    try {
      // A slow optional resource may keep WebView's load-stop pending after
      // the official SPA is already usable. Check its bounded state once.
      final data = await script(tab, {
        'action': 'snapshot',
      }).timeout(ClassroomLimits.readyTimeout);
      if (!pageLoadPending(tab) || ticket != generation) return;
      if (const {
        'catalog',
        'records',
        'authentication',
        'forbidden',
        'error',
        'serviceUnavailable',
      }.contains(data['state'])) {
        await inspect(tab, snapshot: data);
        return;
      }
    } catch (_) {
      // A stalled or unreadable document still uses the existing recovery UI.
    }
  }

  void recoverPageLoad(ClassroomSchoolTab tab) {
    if (!mounted || !foreground || !tabs.contains(tab) || tabs[active] != tab) {
      return;
    }
    tab.loadTimer?.cancel();
    tab.loadTimer = null;
    connection.cancelPoll();
    final target = tab.dedicatedTarget;
    if (target != null && !tab.dedicatedRecovered) {
      connection.advance();
      automaticEntry = true;
      automaticPath = automaticPath && !target.startsWith(vpnEntry);
      readProgress.reset();
      collection.clearPages();
      _updatePage(() {
        // Replace the looping document rather than competing with its script
        // redirects. WebView keeps its normal shared school session.
        tabs.clearTabs(cache);
        active = recordTab = catalogTab = 0;
        entry = target;
        catalog = null;
        selected = null;
        rememberedAttempted = false;
        tabs.add(
          ClassroomSchoolTab(purpose: ClassroomTabPurpose.browse)
            ..dedicatedRecovered = true,
        );
        authVisible = showWeb = true;
        busy = loading = true;
        connectionPhase = ClassroomConnectionPhase.platform;
        message = '学校首页加载未完成，正在通过专用课程入口继续导入…';
      });
    } else {
      stopDocumentReads(tab);
      tab.loadTimedOut = true;
      tab.navigationStopped = true;
      _updatePage(() {
        authVisible = showWeb = true;
        busy = loading = false;
        connectionPhase = ClassroomConnectionPhase.failed;
        message = '学校页面加载超时。点击继续导入可重新加载，已完成的导入保留。';
      });
    }
  }

  void reportServiceUnavailable(ClassroomSchoolTab tab) {
    TestDiagnostics.shared.record(TestEvent.upstreamConnectionFailed);
    connection.cancelPoll();
    tab.loadTimer?.cancel();
    tab.loadTimer = null;
    // Explicit retry reloads the failed proxy document. Keep archived data and
    // do not misclassify an upstream failure as an expired school session.
    tab.loadTimedOut = true;
    tab.advancing = false;
    freshReadPending = false;
    _updatePage(() {
      busy = false;
      loading = false;
      authVisible = showWeb = true;
      connectionPhase = ClassroomConnectionPhase.unavailable;
      message = '学校服务暂时无法连接。可稍后点击继续导入重新加载，或返回学校入口检查；已导入内容保留。';
      if (bulk) {
        importProgress.update(importIndex, ImportTaskStatus.failed, message);
      }
    });
  }

  Future<void> inspect(
    ClassroomSchoolTab tab, {
    Map<String, dynamic>? snapshot,
  }) async {
    if (!mounted ||
        !foreground ||
        campusLoginOpen ||
        !tabs.contains(tab) ||
        tabs[active] != tab ||
        tab.controller == null) {
      return;
    }
    final ticket = generation;
    if (_directTicket == ticket) {
      // While the catalog API is running, notifications can signal login.
      // Do not consume the normal read budget or start another collection.
      try {
        final data = snapshot ?? await script(tab, {'action': 'snapshot'});
        if (currentDocument(tab, ticket) &&
            _directTicket == ticket &&
            data['state'] == 'authentication') {
          requireAuthentication(tab);
        }
      } catch (_) {
        // The direct request still has its own timeout and error handling.
      }
      return;
    }
    attempts++;
    try {
      final data = snapshot ?? await script(tab, {'action': 'snapshot'});
      if (!currentDocument(tab, ticket)) return;
      if (const {
        'catalog',
        'records',
        'authentication',
        'forbidden',
        'error',
        'serviceUnavailable',
      }.contains(data['state'])) {
        completeDocumentLoad(tab);
      }
      if (data['state'] == 'serviceUnavailable') {
        reportServiceUnavailable(tab);
        return;
      }
      if (data['state'] == 'authentication') {
        requireAuthentication(tab);
        return;
      }
      if (data['state'] == 'forbidden' || data['state'] == 'error') {
        TestDiagnostics.shared.failure(data['state'] as String?);
        if (pending != null) {
          stopPlaybackRecovery(
            data['state'] == 'forbidden'
                ? ClassroomConnectionPhase.forbidden
                : ClassroomConnectionPhase.failed,
            data['state'] == 'forbidden'
                ? '学校提示当前账号没有查看权限。'
                : '学校请求失败，请检查官方页面或稍后重试。',
          );
          return;
        }
        fetchedAt = null;
        freshReadPending = false;
        if (bulk) {
          importProgress.update(
            importIndex,
            ImportTaskStatus.failed,
            '学校请求失败或当前账号没有权限',
          );
        }
        _updatePage(() {
          busy = false;
          connectionPhase = data['state'] == 'forbidden'
              ? ClassroomConnectionPhase.forbidden
              : ClassroomConnectionPhase.failed;
          message = data['state'] == 'forbidden'
              ? '学校提示当前账号没有查看权限。'
              : '学校请求失败，请检查官方页面或稍后重试。';
        });
        return;
      }
      if (data['state'] != 'navigate' && !allowRead(ClassroomReadStage.data)) {
        return;
      }
      if (needsCatalog &&
          (data['state'] == 'catalog' || data['state'] == 'records')) {
        needsCatalog = false;
        await navigateOfficial(tab, {
          'action': 'catalogRoute',
        }, ClassroomTabPurpose.browse);
        return;
      }
      if (data['state'] == 'catalog' &&
          tab.purpose != ClassroomTabPurpose.records) {
        authVisible = false;
        final courses = (data['courses'] as List)
            .map(
              (v) =>
                  ClassroomCourse.fromJson(Map<String, dynamic>.from(v as Map)),
            )
            .where((v) => v.semester == localCourse.semester)
            .toList();
        if (courses.isEmpty && attempts < 4) {
          scheduleRead(tab);
          return;
        }
        if (!mounted ||
            ticket != generation ||
            tab.purpose == ClassroomTabPurpose.records) {
          return;
        }
        _updatePage(() {
          catalog = courses;
          catalogTab = tabs.indexOf(tab);
          showWeb = false;
          manualWeb = false;
          busy = false;
          connectionPhase = ClassroomConnectionPhase.reading;
          final sameNames = courses
              .where((course) => course.matches(localCourse))
              .length;
          message = courses.isEmpty
              ? '当前页面没有该学期的课程。请在官方平台切换学期后重新读取。'
              : sameNames > 1
              ? '已按课程名称匹配 $sameNames 门学校课程，正在汇总全部回放…'
              : sameNames == 0
              ? '未找到该学期的同名课程，请检查课程名称或学校学期。'
              : rememberedAttempted
              ? '请选择与课表对应的学校课程。'
              : '已按课程名称匹配，正在获取录播…';
        });
        final matches = matchingClassroomCourses(localCourse, courses);
        if ((bulk && !importFinished) ||
            (pending == null && !rememberedAttempted)) {
          if (courses.isEmpty) return;
          try {
            await importCoordinator.readOnce(
              () => collectNameMatches(tab, matches),
            );
          } finally {
            // A poll may have seen the authenticated catalog while the old
            // read still held the collection lock. Resume after releasing it.
            if (mounted &&
                foreground &&
                ticket != generation &&
                tabs.contains(tab) &&
                !importFinished) {
              scheduleRead(tab);
            }
          }
          return;
        }
        final match = matches
            .where((c) => c.id == pending?.identity.courseId)
            .firstOrNull;
        if (!rememberedAttempted && match != null) {
          rememberedAttempted = true;
          await choose(tab, match);
        } else if (pending != null && match == null) {
          _updatePage(() {
            courseController.cancelPlayback();
            busy = false;
            connectionPhase = ClassroomConnectionPhase.forbidden;
            message = '原回放所属的同名课程已不可访问，请刷新回放目录后重试。';
          });
        }
        return;
      }
      if (data['state'] == 'records') {
        if (selected == null &&
            busy &&
            tab.purpose == ClassroomTabPurpose.browse) {
          scheduleRead(tab);
          return;
        }
        final page = RecordingPage.fromJson(data);
        if (selected == null ||
            page.course.id != selected!.id ||
            page.course.semester != localCourse.semester) {
          _updatePage(() {
            fetchedAt = null;
            message = '请先返回选择课表对应的学校课程。';
            busy = false;
          });
          return;
        }
        if (page.records.isEmpty && page.total == 0 && attempts < 4) {
          scheduleRead(tab);
          return;
        }
        _updatePage(() {
          if (bulk || archive == null || recordings == null) recordings = page;
          courseController.setDocument(page.course, page.page);
          if (freshReadPending) {
            fetchedAt = DateTime.now();
            freshReadPending = false;
          }
          recordTab = tabs.indexOf(tab);
          showWeb = false;
          manualWeb = false;
          busy = collecting;
          connectionPhase = collecting
              ? ClassroomConnectionPhase.reading
              : ClassroomConnectionPhase.updated;
          message = null;
        });
        if (collecting) {
          await importRecordPage(tab, page);
          return;
        }
        final request = pending;
        if (request != null) {
          if (request.stepFor(page.course, page.page) ==
              ClassroomPlaybackStep.changePage) {
            await changePage(request.source.page);
            return;
          }
          final record = request.resolve(page);
          if (record != null) {
            unawaited(preparePlayback(request, record));
          } else {
            courseController.cancelPlayback();
            _updatePage(() => message = '录播列表已变化，请刷新后重新选择。');
          }
        }
        return;
      }
      if (data['state'] == 'navigate' &&
          tab.purpose == ClassroomTabPurpose.browse) {
        final entryResult = await advanceEntry(tab);
        final state = entryResult['state'];
        if (!currentDocument(tab, ticket)) return;
        if (state == 'serviceUnavailable') {
          reportServiceUnavailable(tab);
          return;
        }
        if (state == 'authentication' || state == 'serviceAuthentication') {
          completeDocumentLoad(tab);
          requireAuthentication(
            tab,
            stayOnService: state == 'serviceAuthentication',
          );
          return;
        }
        if (state == 'blocked' || state == 'untrusted') {
          if (bulk) {
            importProgress.update(
              importIndex,
              ImportTaskStatus.failed,
              '学校入口路径或跳转未通过校验',
            );
          }
          _updatePage(() {
            busy = false;
            authVisible = showWeb = true;
            connectionPhase = ClassroomConnectionPhase.failed;
            message = state == 'untrusted'
                ? '当前页面不属于已支持的学校入口路径。请在官方页面进入教学平台后点击继续导入。'
                : '平台入口跳转未通过校验。请在官方页面手动进入，或切换学校 WebVPN 后继续导入。';
          });
          return;
        }
        final stage = entryResult['stage'] == 'platform'
            ? ClassroomReadStage.platform
            : ClassroomReadStage.portal;
        if (!allowRead(stage)) return;
        connectionPhase = stage == ClassroomReadStage.portal
            ? ClassroomConnectionPhase.portal
            : ClassroomConnectionPhase.platform;
        if (state == 'opening') {
          _updatePage(() {
            busy = true;
            message = '正在自动进入学校课程平台…';
          });
        } else {
          _updatePage(() {
            busy = true;
            message = entryResult['reason'] == 'modal'
                ? '学校页面有弹窗，请处理后继续导入。'
                : stage == ClassroomReadStage.portal
                ? '正在等待 WebVPN 门户入口；可在官方页面手动进入教学平台。'
                : '正在等待课程平台入口；可在官方页面手动进入课程平台。';
          });
        }
      }
      if (tab.purpose == ClassroomTabPurpose.records && !tab.routed) {
        final result = await script(tab, {'action': 'recordsRoute'});
        if (result['state'] == 'opening') tab.routed = true;
      }
      scheduleRead(tab);
    } on TimeoutException {
      if (currentDocument(tab, ticket)) {
        freshReadPending = false;
        fetchedAt = null;
        _updatePage(() {
          busy = loading = false;
          connectionPhase = ClassroomConnectionPhase.failed;
          message = readProgress.timeoutMessage;
          if (bulk) {
            importProgress.update(
              importIndex,
              ImportTaskStatus.failed,
              message,
            );
          }
        });
      }
    } catch (_) {
      if (currentDocument(tab, ticket)) {
        fetchedAt = null;
        freshReadPending = false;
        _updatePage(() {
          busy = false;
          connectionPhase = ClassroomConnectionPhase.failed;
          message = '学校页面结构暂不支持读取，请在官方页面检查登录、权限及当前学期后重试。';
          if (bulk) {
            importProgress.update(
              importIndex,
              ImportTaskStatus.failed,
              message,
            );
          }
        });
      }
    } finally {
      if (currentDocument(tab, ticket) &&
          (connectionPhase == ClassroomConnectionPhase.failed ||
              connectionPhase == ClassroomConnectionPhase.forbidden ||
              connectionPhase == ClassroomConnectionPhase.unavailable)) {
        stopDocumentReads(tab);
        if (loading) _updatePage(() => loading = false);
      }
    }
  }

  Future<void> navigateOfficial(
    ClassroomSchoolTab tab,
    Map<String, dynamic> command,
    ClassroomTabPurpose purpose,
  ) async {
    connection.cancelPoll();
    final ticket = generation;
    _updatePage(() {
      showWeb = true;
      busy = true;
      message = '正在打开学校官方页面…';
    });
    try {
      tab.purpose = purpose;
      final result = await script(tab, command);
      if (!currentDocument(tab, ticket)) {
        return;
      }
      if (command['action'] == 'catalogRoute' &&
          const {
            'navigate',
            'authentication',
            'loading',
          }.contains(result['state'])) {
        needsCatalog = true;
        automaticEntry = true;
        tab.routed = false;
        _updatePage(() {
          authVisible = showWeb = true;
          message = '正在恢复学校课程页面，请在需要时完成官方认证。';
        });
        if (result['state'] == 'authentication') {
          requireAuthentication(tab);
        } else {
          scheduleRead(tab, restart: true);
        }
        return;
      }
      if (result['state'] != 'opening') throw const FormatException();
      if (purpose == ClassroomTabPurpose.playback) {
        _updatePage(() {
          busy = false;
          loading = false;
          message = '正在使用学校官方播放器。';
        });
      } else {
        scheduleRead(tab, restart: true);
      }
    } catch (_) {
      if (currentDocument(tab, ticket)) {
        _updatePage(() {
          busy = false;
          showWeb = false;
          manualWeb = false;
          message = '学校数据已变化，请刷新列表后重试。';
        });
      }
    }
  }
}
