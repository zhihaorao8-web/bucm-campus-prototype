import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/classroom_bulk_import_queue.dart';
import '../../application/classroom_course_controller.dart';
import '../../application/classroom_connection_status.dart';
import '../../application/classroom_import_collection.dart';
import '../../application/classroom_import_coordinator.dart';
import '../../application/classroom_import_progress.dart';
import '../../application/classroom_live_controller.dart';
import '../../application/classroom_playback_preparation.dart';
import '../../application/classroom_stores.dart';
import '../../config/classroom_limits.dart';
import '../../config/network_policy.dart';
import '../../config/runtime_config.dart';
import '../../data/classroom_library.dart';
import '../../data/classroom_playback_progress.dart';
import '../../domain/classroom.dart';
import '../../domain/schedule.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/campus_native_login.dart';
import '../../platform/classroom_access.dart';
import '../../platform/classroom_api_reader.dart';
import '../../platform/classroom_live_reader.dart';
import '../../platform/classroom_page_scripts.dart';
import '../../platform/classroom_player.dart';
import '../../platform/classroom_policy.dart';
import '../../platform/classroom_read_progress.dart';
import '../../platform/classroom_session_cache.dart';
import '../../platform/session_epoch_guard.dart';
import '../../platform/test_diagnostics.dart';
import '../auth/campus_login_page.dart';
import 'classroom_bulk_import_view.dart';
import 'classroom_live_panel.dart';
import 'classroom_native_view.dart';
import 'classroom_player_page.dart';
import 'classroom_player_route.dart';
import 'classroom_webview_shell.dart';
import '../common/course_information_sheet.dart';
import '../common/app_controls.dart';

part 'classroom_document_reader.dart';
part 'classroom_webview_events.dart';

/// Course UI reuses the official WebView session for bounded entry navigation
/// and metadata. Direct recovery uses the scoped campus login route.
class ClassroomCoursePage extends ConsumerStatefulWidget {
  const ClassroomCoursePage({
    super.key,
    required this.course,
    this.date,
    required this.onDetails,
    this.probe,
    this.library,
    this.importCourses,
    this.onImportResult,
    this.progressStore,
    this.transitionTag,
    this.liveReader,
    this.liveNow,
    this.livePlaybackChannel,
    this.liveSignIn,
    this.onOpenLiveCourseCenter,
  });
  final Course course;
  final Object? transitionTag;
  final DateTime? date;
  final void Function(BuildContext) onDetails;
  final ProbeEndpoint? probe;
  final ClassroomLibrary? library;
  final List<Course>? importCourses;
  final ValueChanged<ClassroomConnectionStatus>? onImportResult;
  final ClassroomPlaybackProgressStore? progressStore;
  final ClassroomLiveReader? liveReader;
  final DateTime Function()? liveNow;
  final MethodChannel? livePlaybackChannel;
  final Future<bool> Function(BuildContext)? liveSignIn;
  final VoidCallback? onOpenLiveCourseCenter;
  @override
  ConsumerState<ClassroomCoursePage> createState() =>
      _ClassroomCoursePageState();
}

class _ClassroomCoursePageState extends ConsumerState<ClassroomCoursePage>
    with WidgetsBindingObserver {
  void _updatePage(VoidCallback update) => setState(update);

  final tabs = <ClassroomSchoolTab>[];
  final scroll = ScrollController();
  List<ClassroomCourse>? catalog;
  ClassroomCourse? selected;
  RecordingPage? recordings;
  int active = 0, recordTab = 0, catalogTab = 0, section = 0, attempts = 0;
  late final courseController = ClassroomCourseController(probe: widget.probe);
  late final connection = courseController.connection;
  ClassroomPlaybackRequest? get pending => courseController.pending;
  bool get campusLoginOpen => courseController.loginOpen;
  int get generation => connection.generation;
  int? _directTicket;
  bool currentDocument(ClassroomSchoolTab tab, int ticket) =>
      mounted &&
      connection.current(ticket) &&
      tabs.contains(tab) &&
      tabs[active] == tab;
  final scripts = ClassroomPageScripts();
  bool _showWeb = false;
  bool get showWeb => _showWeb;
  set showWeb(bool visible) {
    if (visible == _showWeb) return;
    _showWeb = visible;
    if (visible) _cancelLive();
  }

  bool busy = false,
      loading = false,
      rememberedAttempted = false,
      manualWeb = false;
  String? entry, message;
  ClassroomConnectionPhase connectionPhase = ClassroomConnectionPhase.idle;
  ClassroomConnectionStatus get connectionStatus =>
      ClassroomConnectionStatus(connectionPhase, message);
  bool automaticEntry = true, automaticPath = false;
  int timelinePage = 1, lessonPage = 1;
  late final readProgress = connection.readProgress;
  bool _resumed = true;
  bool _popped = false;
  bool get foreground => _resumed && !_popped;
  final cache = ClassroomSessionCache.shared;
  late int cacheRevision;
  late final ClassroomLibrary library =
      widget.library ?? ref.read(classroomLibraryProvider);
  late final ClassroomPlaybackProgressStore progressStore =
      widget.progressStore ?? ref.read(classroomProgressStoreProvider);
  late ClassroomImportCoordinator importCoordinator;
  ClassroomArchive? archive;
  bool _liveCourseCenter = false;
  ClassroomLiveController? _liveController;
  MethodChannel get _liveChannel =>
      widget.livePlaybackChannel ?? classroomPlaybackChannel;
  final GlobalKey liveWatchButtonKey = GlobalKey();
  int _liveEntryRevision = 0;
  GlobalKey? playbackButton;
  bool playbackReducedMotion = false;
  ClassroomImportCollection get collection => importCoordinator.collection;
  bool get collecting => bulk || importCoordinator.collecting;
  bool needsCatalog = false, authVisible = false;
  late final queue = ClassroomBulkImportQueue(importProgress.items.length);
  int get importIndex => queue.index;
  bool get importFinished => queue.finished;
  List<RecordingPage> get importPages => collection.pages;
  Map<String, ClassroomArchive> get completedArchives => collection.completed;
  late final importProgress = ClassroomImportProgress(
    widget.importCourses ?? [widget.course],
  );
  final completedTasksKey = GlobalKey();
  bool get bulk => widget.importCourses != null;
  Course get localCourse =>
      bulk ? importProgress.items[importIndex].course : widget.course;
  bool get browserVisible =>
      manualWeb ||
      (showWeb &&
          tabs.isNotEmpty &&
          tabs[active].purpose == ClassroomTabPurpose.playback);

  DateTime? fetchedAt;
  double lastOffset = 0;
  bool restored = false, validateRestored = false, freshReadPending = false;

  bool get synthetic => localCourse.dataSource == 'synthetic';
  bool get _canUseLive =>
      mounted && foreground && section == 1 && !synthetic && !browserVisible;

  VoidCallback? _stopSessionListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    scroll.addListener(() {
      if (scroll.hasClients) lastOffset = scroll.offset;
    });
    importCoordinator = ClassroomImportCoordinator(library: library);
    _stopSessionListener = schoolSessionEpoch.listen(schoolSessionCleared);
    if (bulk) {
      importProgress.update(0, ImportTaskStatus.running);
      final session = schoolSessionEpoch.capture();
      final workspace = cache.takeWorkspace();
      cache.clear();
      cacheRevision = cache.revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!schoolSessionEpoch.isCurrent(session)) {
          if (workspace != null) cache.release(workspace.view);
          return;
        }
        unawaited(startWorkspace(workspace));
      });
      return;
    }
    cacheRevision = cache.revision;
    final recent = synthetic ? null : cache.take(localCourse);
    if (recent != null) {
      entry = recent.entry;
      recordings = recent.records;
      selected = recent.records.course;
      fetchedAt = recent.fetchedAt;
      courseController.setDocument(
        recent.records.course,
        recent.documentPage ?? recent.records.page,
      );
      restored = true;
      validateRestored = true;
      rememberedAttempted = true;
      tabs.add(
        ClassroomSchoolTab(
          purpose: ClassroomTabPurpose.records,
          retained: recent.view,
        )..routed = true,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) {
          scroll.jumpTo(
            recent.offset.clamp(0.0, scroll.position.maxScrollExtent),
          );
        }
      });
      unawaited(loadArchive(keepLive: true));
      return;
    }
    if (!synthetic) {
      busy = true;
      final session = schoolSessionEpoch.capture();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && schoolSessionEpoch.isCurrent(session)) {
          unawaited(loadArchive());
        }
      });
    }
  }

  Future<void> loadArchive({bool keepLive = false}) async {
    final session = schoolSessionEpoch.capture();
    ClassroomArchive? saved;
    try {
      saved = await library.lookup(localCourse);
    } catch (_) {
      /* Official fetch remains available. */
    }
    if (!mounted || !schoolSessionEpoch.isCurrent(session)) return;
    if (saved != null &&
        (!keepLive || saved.courses.any((c) => c.id == selected?.id))) {
      setState(() {
        archive = saved;
        if (!keepLive) {
          recordings = saved!.pages.first;
          selected = saved.course;
          busy = false;
        }
      });
    } else if (!keepLive) {
      await connect();
    }
  }

  Future<void> startWorkspace(ClassroomSession? workspace) async {
    if (!mounted) {
      if (workspace != null) cache.release(workspace.view);
      return;
    }
    if (workspace == null) {
      await connect();
      return;
    }
    final tab = ClassroomSchoolTab(
      purpose: ClassroomTabPurpose.browse,
      retained: workspace.view,
    )..dedicatedTarget = dedicatedClassroomEntry(workspace.entry);
    setState(() {
      entry = workspace.entry;
      active = recordTab = catalogTab = 0;
      selected = null;
      needsCatalog = true;
      busy = true;
      loading = true;
      connectionPhase = ClassroomConnectionPhase.reading;
      showWeb = true;
      tabs.add(tab);
      message = '正在读取学校课程目录…';
    });
    if (mounted && foreground && tabs.isNotEmpty && tabs[active] == tab) {
      armPageLoadTimeout(tab);
    }
  }

  Future<void> nextImport(ClassroomSchoolTab tab) async {
    if (!mounted || !tabs.contains(tab)) return;
    collection.reset();
    if (!bulk) {
      tab.cancelTimers();
      // Late SPA notifications must not start another import of the same group.
      connection.cancelPoll();
      tab.readsStopped = true;
      setState(() {
        recordings = archive!.pages.first;
        selected = recordings!.course;
        busy = loading = showWeb = manualWeb = false;
        connectionPhase = ClassroomConnectionPhase.updated;
        message = null;
      });
      return;
    }
    if (!queue.advance()) {
      tab.cancelTimers();
      tab.readsStopped = true;
      setState(() {
        busy = false;
        loading = false;
        showWeb = false;
        manualWeb = false;
        message = null;
        connectionPhase = ClassroomConnectionPhase.updated;
      });
      connection.cancelPoll();
      return;
    }
    setState(() {
      importProgress.update(importIndex, ImportTaskStatus.running);
      selected = null;
      recordings = null;
      catalog = null;
      rememberedAttempted = false;
      fetchedAt = null;
    });
    await navigateOfficial(tab, {
      'action': 'catalogRoute',
    }, ClassroomTabPurpose.browse);
  }

  Future<void> importRecordPage(
    ClassroomSchoolTab tab,
    RecordingPage page,
  ) async {
    if (!mounted || importFinished) return;
    final ticket = generation;
    await importCoordinator.readOnce(() async {
      try {
        await followImportStep(tab, importCoordinator.acceptPage(page));
      } catch (_) {
        if (!currentDocument(tab, ticket)) {
          return;
        }
        setState(() {
          fetchedAt = null;
          busy = false;
          connectionPhase = ClassroomConnectionPhase.failed;
          message = '本门课程未能完整导入，已完成的课程保留。可重试当前课程。';
          if (bulk) {
            importProgress.update(
              importIndex,
              ImportTaskStatus.failed,
              message,
            );
          }
        });
      }
    });
  }

  Future<void> followImportStep(
    ClassroomSchoolTab tab,
    ClassroomImportStep step,
  ) async {
    switch (step) {
      case ReadSource(:final course):
        await choose(tab, course);
      case ReadSourcePage(:final page):
        await changePage(page);
      case ReopenCatalog():
        await navigateOfficial(tab, {
          'action': 'catalogRoute',
        }, ClassroomTabPurpose.browse);
      case SaveSourceGroup():
        final ticket = generation;
        final saved = await importCoordinator.commit(
          localCourse,
          active: () => currentDocument(tab, ticket),
        );
        if (!mounted || saved == null) return;
        if (!bulk) archive = saved;
        if (bulk) {
          importProgress.update(importIndex, ImportTaskStatus.completed);
        }
        await nextImport(tab);
    }
  }

  Future<void> collectNameMatches(
    ClassroomSchoolTab tab,
    List<ClassroomCourse> matches,
  ) async {
    if (matches.isEmpty) {
      TestDiagnostics.shared.record(TestEvent.unmatched);
      if (bulk) {
        importProgress.update(
          importIndex,
          ImportTaskStatus.unmatched,
          '学校该学期未找到精确同名课程',
        );
        await nextImport(tab);
      }
      return;
    }
    final ticket = generation;
    bool activeRead() =>
        currentDocument(tab, ticket) &&
        foreground &&
        connectionPhase != ClassroomConnectionPhase.authentication &&
        importCoordinator.valid;
    final tryDirect = AppFeatures.directCatalog && !collection.complete;
    if (tryDirect) {
      _directTicket = ticket;
      connection.finishInspection();
    }
    final ClassroomImportStep? step;
    try {
      step = await importCoordinator.startGroup(
        matches: matches,
        direct: tryDirect
            ? (command) => scripts.directory(tab.controller!, command)
            : null,
        active: activeRead,
      );
      if (!activeRead() || step == null) return;
    } on ClassroomApiFailure catch (error) {
      if (!activeRead()) return;
      if (error.state == 'authentication') {
        requireAuthentication(tab);
        return;
      }
      setState(() {
        busy = false;
        fetchedAt = null;
        connectionPhase = switch (error.state) {
          'forbidden' => ClassroomConnectionPhase.forbidden,
          'serviceUnavailable' ||
          'unavailable' => ClassroomConnectionPhase.unavailable,
          _ => ClassroomConnectionPhase.failed,
        };
        message = switch (error.state) {
          'forbidden' => '学校提示当前账号没有查看权限，原目录保留。请确认权限或打开学校页面查看。',
          'timeout' => '读取学校录播目录超时，原目录保留。请稍后重试。',
          'serviceUnavailable' || 'unavailable' => '学校服务暂时无法连接，原目录保留。请稍后重试。',
          'unknown' => '学校返回了未识别的页面内容，原目录保留。请重试连接或打开学校页面查看。',
          _ => '学校录播目录未能完整读取，原目录保留。请重新连接后重试。',
        };
        if (bulk) {
          importProgress.update(importIndex, ImportTaskStatus.failed, message);
        }
      });
      return;
    } finally {
      if (_directTicket == ticket) _directTicket = null;
    }
    if (tryDirect) {
      assert(() {
        debugPrint(
          step is SaveSourceGroup
              ? 'CampusDirectoryTransport=direct'
              : 'CampusDirectoryTransport=fallback',
        );
        return true;
      }());
      if (step is SaveSourceGroup) courseController.forgetDocument();
    }
    await followImportStep(tab, step);
  }

  Future<void> refreshRecordings() async {
    final revision = library.revision;
    bool discardClearedDirectory() {
      if (revision == library.revision) return false;
      setState(() {
        tabs.clearTabs(cache);
        active = recordTab = catalogTab = 0;
        archive = null;
        recordings = null;
        selected = null;
        catalog = null;
        fetchedAt = null;
        showWeb = busy = manualWeb = false;
        connectionPhase = ClassroomConnectionPhase.paused;
        message = '学校会话或目录已清除，请重新连接并导入。';
      });
      return true;
    }

    courseController.cancelPlayback();
    if (archive == null) {
      await changePage(recordings!.page);
      return;
    }
    ClassroomConnectionStatus? outcome;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ClassroomCoursePage(
          course: localCourse,
          onDetails: (_) {},
          importCourses: [localCourse],
          library: library,
          probe: widget.probe,
          onImportResult: (value) => outcome = value,
          progressStore: progressStore,
        ),
      ),
    );
    if (!mounted) return;
    if (discardClearedDirectory()) return;
    setState(() {
      tabs.clearTabs(cache);
      active = recordTab = catalogTab = 0;
      fetchedAt = null;
      restored = false;
      busy = false;
      showWeb = false;
      manualWeb = false;
      cacheRevision = cache.revision;
      connectionPhase = outcome?.phase ?? ClassroomConnectionPhase.paused;
      message = outcome?.detail;
    });
    // Keep the readable old archive if the task was cancelled or re-reading
    // storage fails. The route owns its WebView; no new connection is implied.
    try {
      final saved = await library.lookup(localCourse);
      if (!mounted) return;
      if (discardClearedDirectory()) return;
      if (saved != null) {
        setState(() {
          archive = saved;
          recordings = saved.pages.first;
          selected = recordings!.course;
        });
      }
    } catch (_) {
      if (!mounted || discardClearedDirectory()) return;
      if (mounted) {
        setState(() {
          connectionPhase = ClassroomConnectionPhase.failed;
          message = '未能重新读取目录，继续显示此前的本地列表。';
        });
      }
    }
  }

  void reportImportResult() {
    if (bulk) {
      widget.onImportResult?.call(
        importProgress.count(ImportTaskStatus.completed) ==
                importProgress.items.length
            ? const ClassroomConnectionStatus(ClassroomConnectionPhase.updated)
            : connectionStatus.needsRecovery
            ? connectionStatus
            : const ClassroomConnectionStatus(
                ClassroomConnectionPhase.paused,
                '导入未完成，已导入目录保留。',
              ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopSessionListener?.call();
    _liveController
      ?..removeListener(_liveChanged)
      ..dispose();
    for (final tab in tabs) {
      tab.cancelTimers();
    }
    courseController.dispose();
    final index = recordTab;
    ClassroomSchoolTab? retained;
    if (!bulk &&
        !synthetic &&
        !busy &&
        !loading &&
        !showWeb &&
        (archive == null || archive!.courses.length == 1) &&
        recordings != null &&
        selected != null &&
        fetchedAt != null &&
        entry != null &&
        index < tabs.length &&
        tabs[index].purpose == ClassroomTabPurpose.records) {
      retained = tabs[index];
      final saved = ClassroomSession(
        view: retained.retained,
        records: recordings!,
        entry: entry!,
        fetchedAt: fetchedAt!,
        offset: lastOffset,
        documentPage: courseController.documentPage,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        cache.put(localCourse, saved, revision: cacheRevision);
      });
    }
    if (bulk &&
        importFinished &&
        !busy &&
        retained == null &&
        tabs.isNotEmpty &&
        entry != null &&
        completedArchives.isNotEmpty) {
      retained = tabs[active];
      final saved = completedArchives.values.last;
      final session = ClassroomSession(
        view: retained.retained,
        records: saved.pages.first,
        entry: entry!,
        fetchedAt: saved.importedAt,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        cache.putWorkspace(session, revision: cacheRevision);
      });
    }
    releaseClassroomTabs(tabs.where((tab) => tab != retained), cache);
    scroll.dispose();
    super.dispose();
  }

  Future<void> openSchoolPage() async {
    if (tabs.isEmpty) {
      // A failed route probe creates no WebView. An explicit user action may
      // still open the fixed official HTTPS entry with normal TLS validation.
      await connect(ClassroomAccess.vpn, true);
    } else {
      final tab = tabs[active];
      setState(() => manualWeb = authVisible = showWeb = true);
      if (loading && !tab.loadTimedOut && tab.loadTimer == null) {
        armPageLoadTimeout(tab);
      }
    }
  }

  Future<void> connect([
    ClassroomAccess mode = ClassroomAccess.automatic,
    bool revealWeb = false,
  ]) => _connect(mode, revealWeb);

  int? _accessProbeTicket;

  void _pauseProbe(int ticket) {
    if (_accessProbeTicket != ticket ||
        tabs.isNotEmpty ||
        connectionPhase != ClassroomConnectionPhase.connecting) {
      return;
    }
    _accessProbeTicket = null;
    stopPlaybackRecovery(ClassroomConnectionPhase.paused, '连接已中断，请重试连接。');
  }

  Future<void> _connect(
    ClassroomAccess mode,
    bool revealWeb, {
    bool liveCourseCenter = false,
  }) async {
    if (!importCoordinator.valid) {
      importCoordinator = ClassroomImportCoordinator(library: library);
      cacheRevision = cache.revision;
    }
    _liveCourseCenter = liveCourseCenter;
    fetchedAt = null;
    readProgress.reset();
    freshReadPending = true;
    needsCatalog = false;
    restored = false;
    authVisible = false;
    automaticEntry = !liveCourseCenter;
    automaticPath = mode == ClassroomAccess.automatic;
    final ticket = courseController.reconnect();
    setState(() {
      // A new selection must not display or keep callbacks from the old login.
      showWeb = loading = manualWeb = false;
      if (tabs.isNotEmpty) tabs.clearTabs(cache);
      active = 0;
      busy = true;
      connectionPhase = ClassroomConnectionPhase.connecting;
      message = '正在检查学校服务访问路径…';
    });
    _accessProbeTicket = ticket;
    final decision = await connection.select(mode, ticket: ticket);
    if (!mounted || _accessProbeTicket != ticket) return;
    if (decision == null || ticket != generation || !foreground) {
      _pauseProbe(ticket);
      return;
    }
    _accessProbeTicket = null;
    ClassroomSchoolTab? createdTab;
    setState(() {
      tabs.clearTabs(cache);
      catalog = null;
      recordings = archive == null ? null : pending?.source;
      selected = null;
      rememberedAttempted = false;
      active = recordTab = catalogTab = 0;
      busy = false;
      automaticPath =
          mode == ClassroomAccess.automatic &&
          decision.mode == ClassroomAccess.direct;
      entry = switch ((mode, decision.mode)) {
        _ when liveCourseCenter => SchoolEndpoints.classroomCourses,
        (ClassroomAccess.direct, _) when pending?.loginAttempted == true =>
          SchoolEndpoints.classroomCourses,
        _ => decision.url,
      };
      message = liveCourseCenter ? '轻新课堂 · HTTPS 直连' : decision.message;
      showWeb = entry != null;
      manualWeb = revealWeb && showWeb;
      authVisible = showWeb;
      busy = showWeb && !liveCourseCenter;
      loading = showWeb;
      if (showWeb) {
        createdTab = ClassroomSchoolTab(purpose: ClassroomTabPurpose.browse)
          ..dedicatedTarget = liveCourseCenter
              ? null
              : dedicatedClassroomEntry(entry!);
        tabs.add(createdTab!);
      }
    });
    if (createdTab != null &&
        mounted &&
        foreground &&
        tabs.isNotEmpty &&
        tabs[active] == createdTab) {
      armPageLoadTimeout(createdTab!);
    }
  }

  Future<bool> fallbackToVpn() async {
    if (!automaticPath ||
        (recordings != null && pending == null) ||
        catalog != null ||
        selected != null) {
      return false;
    }
    automaticPath = false;
    await connect(ClassroomAccess.vpn);
    return true;
  }

  void requireAuthentication(
    ClassroomSchoolTab tab, {
    bool stayOnService = false,
  }) {
    // Never combine pages from opposite sides of an authentication break.
    collection.clearPages();
    final hasPendingPlayback = pending != null;
    if (hasPendingPlayback && !stayOnService) {
      unawaited(recoverQueuedPlayback());
      return;
    }
    if (connectionPhase != ClassroomConnectionPhase.authentication) {
      // Login completing quickly must not reactivate a pre-login read.
      connection.advance();
      TestDiagnostics.shared.record(TestEvent.authenticationNeeded);
    }
    tab.cancelTimers();
    tab.ccLoads = 0;
    tab.loadCycles = 0;
    tab.dedicatedTarget = null;
    tab.advancing = false;
    authVisible = true;
    fetchedAt = null;
    freshReadPending = false;
    restored = false;
    setState(() {
      // Authentication is evidence that the selected route is reachable.
      // Keep that route while the user signs in; it is not a VPN fallback.
      automaticPath = false;
      recordings = archive?.pages.first;
      catalog = null;
      selected = recordings?.course;
      rememberedAttempted = false;
      tab.purpose = ClassroomTabPurpose.browse;
      tab.routed = false;
      showWeb = true;
      if (stayOnService) manualWeb = true;
      busy = false;
      loading = false;
      connectionPhase = ClassroomConnectionPhase.authentication;
      message = hasPendingPlayback
          ? '请在当前学校页面完成教学平台认证，登录后继续观看原回放。'
          : '请在学校官方页面完成认证；登录成功后将继续自动获取录播。';
    });
    readProgress.advance(ClassroomReadStage.authentication);
    scheduleRead(tab);
    if (!hasPendingPlayback && !bulk && !stayOnService) {
      unawaited(recoverDirectoryLogin(tab));
    }
  }

  Future<void> recoverDirectoryLogin(ClassroomSchoolTab tab) async {
    final web = tab.controller;
    if (web == null ||
        !courseController.canRecoverDirectory ||
        section != 0 ||
        Uri.tryParse(entry ?? '')?.host != SchoolEndpoints.classroomHost) {
      return;
    }
    final ticket = generation;
    final revision = schoolSessionEpoch.capture();
    bool current({bool returned = false}) =>
        mounted &&
        foreground &&
        section == 0 &&
        (returned || generation == ticket) &&
        schoolSessionEpoch.isCurrent(revision) &&
        tabs.isNotEmpty &&
        tabs[active] == tab &&
        connectionPhase == ClassroomConnectionPhase.authentication &&
        ModalRoute.of(context)?.isCurrent == true;

    if (!current()) return;
    final bool hasSaved;
    try {
      final address = (await web.getUrl().timeout(
        ClassroomLimits.readyTimeout,
      ))?.toString();
      if (address == null ||
          !current() ||
          CampusNativeLogin.serviceFor(address, CampusLoginTarget.classroom) ==
              null) {
        return;
      }
      if (!courseController.claimDirectoryLogin()) return;
      hasSaved = await CampusNativeLogin.hasSavedForRecovery();
      final latest = await web.getUrl().timeout(ClassroomLimits.readyTimeout);
      if (latest?.toString() != address || !current() || campusLoginOpen) {
        return;
      }
    } catch (_) {
      return;
    }

    if (!mounted) return;
    connection.cancelPoll();
    bool available;
    try {
      available = await courseController.login(
        () => openCampusLogin(
          context,
          target: CampusLoginTarget.classroom,
          reason: hasSaved ? '重新认证后继续获取录播' : '登录后继续获取录播',
          recoverSavedCredentials: hasSaved,
        ),
      );
    } catch (_) {
      available = false;
    }
    if (!current(returned: true)) return;
    if (available) {
      try {
        await web.loadUrl(
          urlRequest: URLRequest(url: WebUri(SchoolEndpoints.classroomCourses)),
        );
      } on Exception {
        if (current(returned: true)) scheduleRead(tab);
      }
    } else {
      stopDocumentReads(tab);
      setState(() {
        busy = false;
        loading = false;
        showWeb = false;
        manualWeb = false;
        authVisible = false;
        connectionPhase = ClassroomConnectionPhase.paused;
        message = archive != null
            ? '已取消登录，可以继续查看本地回放目录。'
            : '已取消登录，可点击重试连接或打开学校页面继续。';
      });
    }
  }

  void stopPlaybackRecovery(ClassroomConnectionPhase phase, String? detail) {
    courseController.cancelPlayback();
    courseController.forgetDocument();
    _accessProbeTicket = null;
    connection.advance();
    setState(() {
      playbackButton = null;
      tabs.clearTabs(cache);
      active = recordTab = catalogTab = 0;
      recordings = archive?.pages.first ?? recordings;
      selected = recordings?.course;
      catalog = null;
      fetchedAt = null;
      loading = busy = showWeb = authVisible = manualWeb = false;
      connectionPhase = phase;
      message = detail;
    });
  }

  void schoolSessionCleared() {
    _liveEntryRevision++;
    _liveCourseCenter = false;
    archive = null;
    recordings = null;
    collection.reset();
    stopPlaybackRecovery(ClassroomConnectionPhase.paused, '学校会话已清除，请重新连接录播。');
  }

  Future<void> recoverQueuedPlayback() async {
    final request = pending;
    if (request == null) return;
    if (campusLoginOpen ||
        section != 0 ||
        !foreground ||
        ModalRoute.of(context)?.isCurrent != true) {
      stopPlaybackRecovery(ClassroomConnectionPhase.paused, '请返回录播后重新选择回放。');
      return;
    }
    if (!courseController.claimPlaybackLogin(request)) {
      stopPlaybackRecovery(
        ClassroomConnectionPhase.authentication,
        '学校会话仍不可用，请重新选择回放后再试。',
      );
      return;
    }
    final route = Uri.tryParse(entry ?? '')?.host == SchoolEndpoints.vpnHost
        ? ClassroomAccess.vpn
        : ClassroomAccess.direct;
    connection.advance();
    TestDiagnostics.shared.record(TestEvent.authenticationNeeded);
    setState(() {
      tabs.clearTabs(cache);
      active = recordTab = catalogTab = 0;
      showWeb = loading = false;
      busy = true;
      fetchedAt = null;
      connectionPhase = ClassroomConnectionPhase.authentication;
      message = '登录后继续观看当前回放。';
    });
    bool available;
    try {
      final ticket = generation;
      final canRecover =
          !bulk &&
          route == ClassroomAccess.direct &&
          await CampusNativeLogin.hasSavedForRecovery();
      if (!mounted || pending != request) return;
      if (!connection.current(ticket) ||
          !foreground ||
          section != 0 ||
          ModalRoute.of(context)?.isCurrent != true) {
        stopPlaybackRecovery(ClassroomConnectionPhase.paused, '请返回录播后重新选择回放。');
        return;
      }
      available = await courseController.login(
        () => openCampusLogin(
          context,
          target: route == ClassroomAccess.vpn
              ? CampusLoginTarget.vpn
              : CampusLoginTarget.classroom,
          reason: '重新认证后继续观看当前回放',
          recoverSavedCredentials: canRecover,
        ),
      );
    } catch (_) {
      available = false;
    }
    if (!mounted || pending != request) return;
    if (!available ||
        !foreground ||
        section != 0 ||
        ModalRoute.of(context)?.isCurrent != true) {
      stopPlaybackRecovery(
        ClassroomConnectionPhase.paused,
        '已取消登录，可以继续查看本地回放目录。',
      );
      return;
    }
    await connect(route);
  }

  Future<Map<String, dynamic>> advanceEntry(ClassroomSchoolTab tab) async {
    final web = tab.controller;
    if (web == null ||
        !automaticEntry ||
        tab.navigationStopped ||
        tab.advancing) {
      return {
        'state': 'waiting',
        if (readProgress.stage == ClassroomReadStage.platform)
          'stage': 'platform',
      };
    }
    if (tab.entryHops >= ClassroomLimits.entryHops) {
      tab.navigationStopped = true;
      return {'state': 'blocked'};
    }
    final ticket = generation;
    tab.advancing = true;
    try {
      final data = await scripts
          .entry(web)
          .timeout(ClassroomLimits.requestTimeout);
      if (!currentDocument(tab, ticket)) return {'state': 'waiting'};
      final state = data['state'] as String;
      if (state == 'opening') {
        tab.entryHops++;
      } else {
        tab.advancing = false;
      }
      if (state == 'blocked') tab.navigationStopped = true;
      return Map<String, dynamic>.from(data);
    } on TimeoutException {
      if (currentDocument(tab, ticket)) tab.advancing = false;
      rethrow;
    } catch (_) {
      if (currentDocument(tab, ticket)) tab.advancing = false;
      return {
        'state': 'waiting',
        if (readProgress.stage == ClassroomReadStage.platform)
          'stage': 'platform',
      };
    }
  }

  Future<Map<String, dynamic>> script(
    ClassroomSchoolTab tab,
    Map<String, dynamic> command, {
    Duration timeout = ClassroomLimits.requestTimeout,
  }) {
    final web = tab.controller;
    if (web == null) {
      return Future<Map<String, dynamic>>.error(const FormatException());
    }
    return scripts.command(web, command).timeout(timeout);
  }

  void scheduleRead(ClassroomSchoolTab tab, {bool restart = false}) {
    if (!mounted ||
        !foreground ||
        campusLoginOpen ||
        _liveCourseCenter ||
        tab.loadTimedOut ||
        !tabs.contains(tab) ||
        tabs[active] != tab ||
        tab.purpose == ClassroomTabPurpose.playback) {
      return;
    }
    if (restart) {
      tab.readsStopped = false;
      attempts = 0;
      readProgress.reset();
    } else if (tab.readsStopped || connection.pollScheduled) {
      // A title/history notification must not push an earlier timer back.
      return;
    }
    final ticket = generation;
    connection.schedulePoll(readProgress.stage, () {
      if (currentDocument(tab, ticket) && !tab.readsStopped) {
        unawaited(connection.inspectOnce(() => inspect(tab)));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasForeground = foreground;
    _resumed = state == AppLifecycleState.resumed;
    if (!foreground) {
      _liveEntryRevision++;
      if (_accessProbeTicket case final ticket?) _pauseProbe(ticket);
      connection.advance();
      for (final tab in tabs) {
        tab.cancelTimers();
        tab.advancing = false;
      }
    } else {
      if (tabs.isNotEmpty) {
        final tab = tabs[active];
        if (!tab.loadTimedOut &&
            !tab.readsStopped &&
            tab.purpose != ClassroomTabPurpose.playback) {
          if (loading) armPageLoadTimeout(tab);
          if (automaticEntry) {
            if (busy || loading) armRedirectTimeout(tab);
            scheduleRead(tab);
          } else if (!loading && busy) {
            setState(() => busy = false);
          }
        }
      }
      if (!wasForeground && _canUseLive && _liveController != null) {
        setState(() {});
      }
    }
  }

  bool allowRead(ClassroomReadStage stage) {
    if (readProgress.advance(stage)) {
      attempts = readProgress.attempts;
      return true;
    }
    _failReadStageTimeout();
    return false;
  }

  void _failReadStageTimeout() {
    TestDiagnostics.shared.record(
      TestEvent.readBudgetExhausted,
      count: readProgress.attempts,
    );
    setState(() {
      authVisible = true;
      showWeb = true;
      busy = false;
      loading = false;
      connectionPhase = ClassroomConnectionPhase.failed;
      message = bulk
          ? switch (readProgress.stage) {
              ClassroomReadStage.portal => '尚未从 WebVPN 进入教学平台。可在学校页面手动进入。',
              ClassroomReadStage.platform => '尚未进入课程平台。请检查平台入口或弹窗。',
              _ => '课程数据读取超时。已导入内容保留。',
            }
          : readProgress.timeoutMessage;
      if (bulk) {
        importProgress.update(importIndex, ImportTaskStatus.failed, message);
      }
    });
  }

  Future<void> retryCurrent() async {
    if (bulk) importProgress.update(importIndex, ImportTaskStatus.running);
    collection.reset();
    if (tabs.isEmpty) {
      await connect();
      return;
    }
    final tab = tabs[active];
    tab.readsStopped = false;
    final web = tab.controller;
    if (web == null) {
      await _connect(
        automaticPath
            ? ClassroomAccess.automatic
            : Uri.tryParse(entry ?? '')?.host == SchoolEndpoints.vpnHost
            ? ClassroomAccess.vpn
            : ClassroomAccess.direct,
        manualWeb,
      );
      return;
    }
    if (tab.loadTimedOut) {
      automaticEntry = true;
      tab.loadTimedOut = false;
      tab.navigationStopped = tab.advancing = false;
      tab.entryHops = 0;
      tab.ccLoads = 0;
      tab.loadCycles = 0;
      tab.cancelTimers();
      final ticket = connection.advance();
      readProgress.reset();
      setState(() {
        busy = true;
        loading = true;
        connectionPhase = ClassroomConnectionPhase.connecting;
        message = '正在重新加载学校页面…';
      });
      armPageLoadTimeout(tab);
      armRedirectTimeout(tab);
      try {
        await web.reload().timeout(ClassroomLimits.readyTimeout);
      } catch (_) {
        if (currentDocument(tab, ticket)) {
          stopDocumentReads(tab);
          tab.loadTimedOut = true;
          setState(() {
            busy = false;
            loading = false;
            connectionPhase = ClassroomConnectionPhase.failed;
            message = '页面重新加载未完成，请重新连接学校入口。';
            if (bulk) {
              importProgress.update(
                importIndex,
                ImportTaskStatus.failed,
                message,
              );
            }
          });
        }
      }
      return;
    }
    automaticEntry = true;
    tab.navigationStopped = tab.advancing = false;
    tab.entryHops = 0;
    tab.ccLoads = 0;
    tab.loadCycles = 0;
    tab.cancelTimers();
    final ticket = connection.advance();
    readProgress.reset();
    setState(() {
      authVisible = showWeb = true;
      busy = true;
      loading = false;
      connectionPhase = ClassroomConnectionPhase.reading;
      message = '正在识别当前学校页面并继续导入…';
    });
    try {
      final data = await script(tab, {'action': 'snapshot'});
      if (!currentDocument(tab, ticket)) return;
      // catalogRoute exists only inside the classroom SPA. A portal/login
      // document must re-enter through the entry coordinator instead.
      if (data['state'] == 'catalog' || data['state'] == 'records') {
        selected = null;
        rememberedAttempted = false;
        await navigateOfficial(tab, {
          'action': 'catalogRoute',
        }, ClassroomTabPurpose.browse);
      } else {
        tab.purpose = ClassroomTabPurpose.browse;
        tab.routed = false;
        armRedirectTimeout(tab);
        scheduleRead(tab, restart: true);
      }
    } catch (_) {
      if (currentDocument(tab, ticket)) {
        stopDocumentReads(tab);
        setState(() {
          busy = false;
          loading = false;
          connectionPhase = ClassroomConnectionPhase.failed;
          message = bulk ? '当前学校页面未能读取，请重新加载页面。' : '当前学校页面未能读取，请重新加载页面后点击继续导入。';
          if (bulk) {
            importProgress.update(
              importIndex,
              ImportTaskStatus.failed,
              message,
            );
          }
        });
      }
    }
  }

  Future<void> choose(ClassroomSchoolTab tab, ClassroomCourse course) async {
    if (!mounted || !tabs.contains(tab)) return;
    freshReadPending = true;
    fetchedAt = null;
    final index = tabs.indexOf(tab);
    tabs.trimTabs(index + 1, cache);
    active = index;
    selected = course;
    await navigateOfficial(tab, {
      'action': 'choose',
      'id': course.id,
      'semester': course.semester,
    }, ClassroomTabPurpose.records);
  }

  Future<void> changeCourse() async {
    await refreshRecordings();
  }

  Future<void> changePage(int page) async {
    if (!mounted || (tabs.isEmpty && archive == null)) return;
    if (!bulk && archive != null && pending == null) {
      if (page >= 1 && page <= archive!.pages.length) {
        setState(() => recordings = archive!.pages[page - 1]);
      }
      return;
    }
    if (tabs[recordTab].controller == null) return;
    fetchedAt = null;
    freshReadPending = true;
    restored = false;
    final tab = tabs[recordTab];
    final ticket = generation;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final value = await script(tab, {'action': 'page', 'page': page});
      if (!currentDocument(tab, ticket)) {
        return;
      }
      if (value['state'] != 'opening') throw const FormatException();
      active = recordTab;
      scheduleRead(tab, restart: true);
    } catch (_) {
      if (currentDocument(tab, ticket)) {
        setState(() {
          busy = false;
          message = '录播分页未能加载，请重新读取。';
        });
      }
    }
  }

  Future<void> playNative(
    ClassroomRecording record, {
    String? sourceCourseId,
    GlobalKey? button,
  }) async {
    if (busy) return;
    final targetCourse =
        sourceCourseId ?? recordings?.course.id ?? selected?.id;
    if (targetCourse == null) return;
    final step = courseController.select(
      record: record,
      courseId: targetCourse,
      semester: localCourse.semester,
      archive: archive,
      displayed: recordings,
    );
    if (step == null) return;
    playbackButton = button;
    playbackReducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (tabs.isEmpty) {
      await startWorkspace(cache.takeWorkspace());
      return;
    }
    final request = pending!;
    switch (step) {
      case ClassroomPlaybackStep.selectSource:
        selected = null;
        rememberedAttempted = false;
        await navigateOfficial(tabs[recordTab], {
          'action': 'catalogRoute',
        }, ClassroomTabPurpose.browse);
      case ClassroomPlaybackStep.changePage:
        selected = request.source.course;
        await changePage(request.source.page);
      case ClassroomPlaybackStep.prepare:
        await preparePlayback(request, record);
    }
  }

  Future<void> preparePlayback(
    ClassroomPlaybackRequest request,
    ClassroomRecording record,
  ) async {
    if (pending != request || !foreground || tabs.isEmpty) return;
    final tab = tabs[recordTab];
    final view = tab.controller?.getViewId();
    if (view is! int && view is! String) return;
    selected = request.source.course;
    final preparation = courseController.beginPreparation(
      request,
      (command) => script(tab, command),
    );
    bool current() =>
        mounted && courseController.current(request) && tabs.contains(tab);
    var handedToPlayer = false;
    var requiresLogin = false;
    tab.purpose = ClassroomTabPurpose.playback;
    setState(() {
      busy = true;
      connectionPhase = ClassroomConnectionPhase.media;
      message = '正在准备课堂视频…';
    });
    try {
      final prepared = await preparation.prepare(
        view,
        request.identity.recordId,
      );
      if (prepared == null || !current()) {
        return;
      }
      await script(tab, {'action': 'returnRecords'});
      if (!current()) return;
      courseController.returnToSource(request);
      tab.purpose = ClassroomTabPurpose.records;
      setState(() {
        showWeb = false;
        manualWeb = false;
        connectionPhase = ClassroomConnectionPhase.idle;
        message = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !current() || !foreground) return;
      final navigator = Navigator.of(context);
      final colors = Theme.of(context).colorScheme;
      final origin = playbackButtonRect(playbackButton, navigator);
      playbackButton = null;
      handedToPlayer = true;
      preparation.handoff();
      final controller = ClassroomPlayerController(prepared);
      await navigator.push(
        ClassroomPlayerRoute(
          origin: origin,
          color: colors.primary,
          iconColor: colors.onPrimary,
          reducedMotion:
              playbackReducedMotion || MediaQuery.disableAnimationsOf(context),
          builder: (_) => ClassroomPlayerPage(
            title: record.label,
            controller: controller,
            identity: request.identity,
            progressStore: progressStore,
          ),
        ),
      );
      if (current() &&
          (controller.state.error != null || controller.failure != null)) {
        fetchedAt = null;
      }
    } catch (error) {
      if (!current()) return;
      TestDiagnostics.shared.mediaFailure(
        error is PlatformException ? error.code : null,
      );
      fetchedAt = null;
      freshReadPending = false;
      requiresLogin =
          error == ClassroomPlaybackAccessFailure.authentication ||
          await playbackOnLoginPage(tab, error);
      if (current() && !requiresLogin) {
        final denied = error == ClassroomPlaybackAccessFailure.forbidden;
        setState(() {
          connectionPhase = denied
              ? ClassroomConnectionPhase.forbidden
              : ClassroomConnectionPhase.failed;
          message = denied
              ? '学校提示当前账号没有查看权限。'
              : ClassroomPlaybackPreparation.failureMessage(error);
        });
      }
    } finally {
      await preparation.release();
      if (!requiresLogin && current()) {
        if (tab.purpose == ClassroomTabPurpose.playback) {
          try {
            await script(tab, {'action': 'returnRecords'});
          } catch (_) {
            /* Visible reconnection remains available. */
          }
          tab.purpose = ClassroomTabPurpose.records;
        }
        if (current()) {
          setState(() => busy = false);
          if (handedToPlayer && fetchedAt != null) {
            scheduleRead(tab, restart: true);
          }
        }
      }
      courseController.finish(preparation, retryLogin: requiresLogin);
    }
    if (requiresLogin && mounted && pending == request) {
      await recoverQueuedPlayback();
    }
  }

  Future<bool> playbackOnLoginPage(ClassroomSchoolTab tab, Object error) async {
    if (error is! FormatException &&
        !(error is PlatformException &&
            const {
              'UNTRUSTED_PAGE',
              'PREPARE',
              'POLICY',
            }.contains(error.code))) {
      return false;
    }
    final web = tab.controller;
    if (web == null) return false;
    try {
      final address = await web.getUrl().timeout(ClassroomLimits.readyTimeout);
      if (campusLoginDocument(address?.toString())) return true;
      if (address?.host == SchoolEndpoints.vpnHost &&
          (address?.path == '/' || address?.path == '')) {
        final vpnLogin = await web
            .evaluateJavascript(source: campusVpnLoginScript)
            .timeout(ClassroomLimits.readyTimeout);
        if (vpnLogin == true) return true;
      }
      final snapshot = await script(tab, {
        'action': 'snapshot',
      }, timeout: ClassroomLimits.readyTimeout);
      return snapshot['state'] == 'authentication';
    } catch (_) {
      return false;
    }
  }

  Future<void> closeWeb() async {
    courseController.cancelPlayback();
    playbackButton = null;
    final ticket = connection.advance();
    automaticEntry = false;
    automaticPath = false;
    if (tabs.isNotEmpty &&
        tabs[active].purpose == ClassroomTabPurpose.playback) {
      final tab = tabs[active];
      try {
        final result = await script(tab, {
          'action': 'returnRecords',
        }, timeout: ClassroomLimits.readyTimeout);
        if (!currentDocument(tab, ticket)) return;
        if (result['state'] != 'opening') throw const FormatException();
        tab.purpose = ClassroomTabPurpose.records;
        scheduleRead(tab, restart: true);
      } catch (_) {
        if (!currentDocument(tab, ticket)) return;
        tabs.clearTabs(cache);
        recordings = null;
        catalog = null;
        selected = null;
      }
      if (!mounted) return;
    }
    if (recordings == null && archive != null) {
      recordings = archive!.pages.first;
      selected = recordings!.course;
    }
    if (recordings != null && !_liveCourseCenter) {
      tabs.trimTabs((recordTab + 1).clamp(0, tabs.length), cache);
      active = recordTab;
    } else {
      tabs.clearTabs(cache);
      active = 0;
      catalog = null;
      selected = null;
    }
    setState(() {
      _liveCourseCenter = false;
      showWeb = false;
      manualWeb = false;
      busy = false;
      loading = false;
      if (!connectionStatus.needsRecovery) {
        connectionPhase = ClassroomConnectionPhase.paused;
        message = '已返回课程，可继续查看本地目录。';
      }
    });
  }

  Future<void> webBack() async {
    automaticEntry = false;
    automaticPath = false;
    rememberedAttempted = true;
    final tab = tabs[active];
    final ticket = generation;
    final canGoBack =
        tab.purpose != ClassroomTabPurpose.playback &&
        await tab.controller?.canGoBack() == true;
    if (!currentDocument(tab, ticket)) return;
    if (canGoBack) {
      if (busy) setState(() => busy = false);
      await tab.controller?.goBack();
    } else {
      await closeWeb();
    }
  }

  Widget browser() => ClassroomWebViewShell(
    tabs: tabs,
    active: active,
    entry: entry,
    loading: loading,
    busy: busy,
    message: message,
    courseCenterOnly: _liveCourseCenter,
    webBack: webBack,
    retryLabel: bulk ? '重试这门课' : '继续导入',
    retryCurrent: retryCurrent,
    closeWeb: closeWeb,
    connect: (mode) => connect(mode, true),
    onWebViewCreated: onWebViewCreated,
    shouldOverrideUrlLoading: shouldOverrideUrlLoading,
    onLoadStart: onLoadStart,
    onPageCommitVisible: onPageCommitVisible,
    onLoadStop: onLoadStop,
    onUpdateVisitedHistory: onUpdateVisitedHistory,
    onTitleChanged: onTitleChanged,
    onCreateWindow: onCreateWindow,
    onCloseWindow: onCloseWindow,
    onTrustFailure: onTrustFailure,
    onDownloadBlocked: onDownloadBlocked,
    onReceivedError: onReceivedError,
    onGateError: onGateError,
  );

  void _liveChanged() {
    if (_canUseLive) setState(() {});
  }

  void _cancelLive() {
    _liveEntryRevision++;
    _liveController?.cancel();
  }

  void _selectSection(int next) {
    if (section == next) return;
    setState(() => section = next);
    if (next == 0) {
      _cancelLive();
      return;
    }
    if (synthetic) return;
    final controller = _liveController ??= ClassroomLiveController(
      course: localCourse,
      date: widget.date,
      reader: widget.liveReader,
      now: widget.liveNow,
      channel: _liveChannel,
    )..addListener(_liveChanged);
    if (controller.phase == ClassroomLivePhase.idle) {
      unawaited(_refreshLive());
    }
  }

  Future<void> _refreshLive({bool signInOnAuthentication = false}) async {
    if (!_canUseLive) return;
    await _liveController?.refresh(
      signIn: signInOnAuthentication ? _signInForLive : null,
    );
  }

  Future<bool> _signInForLive() async {
    if (!_canUseLive || campusLoginOpen) return false;
    final revision = _liveEntryRevision;
    final available = await courseController.login(
      () =>
          widget.liveSignIn?.call(context) ??
          openCampusLogin(
            context,
            target: CampusLoginTarget.classroom,
            reason: '登录后查看本节课堂直播',
            classroomLive: true,
            recoverSavedCredentials: false,
          ),
    );
    if (!available ||
        !mounted ||
        !_canUseLive ||
        revision != _liveEntryRevision) {
      return false;
    }
    final slot = _liveController?.currentSlot;
    final interval = slot == null ? '' : ' · ${slot.begin}–${slot.end}';
    showAppNotice(
      context,
      '已返回直播 · ${localCourse.name}$interval',
      success: true,
    );
    return true;
  }

  Future<void> _signInFromLivePanel() async {
    if (await _signInForLive()) await _refreshLive();
  }

  Future<void> _watchLive() async {
    final liveController = _liveController;
    if (!_canUseLive ||
        liveController == null ||
        liveController.phase != ClassroomLivePhase.ready) {
      return;
    }
    final initialOrigin = playbackButtonRect(
      liveWatchButtonKey,
      Navigator.of(context),
    );
    final revision = _liveEntryRevision;
    final channel = liveController.channel;
    final prepared = await liveController.watch(signIn: _signInForLive);
    if (prepared == null) return;
    if (!mounted || !_canUseLive || revision != _liveEntryRevision) {
      await channel
          .invokeMethod<void>('dispose', {'session': prepared.session})
          .catchError((Object _) {});
      return;
    }
    final navigator = Navigator.of(context);
    final colors = Theme.of(context).colorScheme;
    final title = localCourse.name;
    final origin =
        playbackButtonRect(liveWatchButtonKey, navigator) ?? initialOrigin;
    final playerController = ClassroomPlayerController(
      prepared,
      channel: channel,
    );
    await navigator.push(
      ClassroomPlayerRoute(
        origin: origin,
        color: colors.primary,
        iconColor: colors.onPrimary,
        reducedMotion: MediaQuery.disableAnimationsOf(context),
        builder: (_) =>
            ClassroomPlayerPage(title: title, controller: playerController),
      ),
    );
  }

  Future<void> _openLiveCourseCenter() async {
    if (!_canUseLive) return;
    _cancelLive();
    final open = widget.onOpenLiveCourseCenter;
    if (open != null) {
      open();
      return;
    }
    await _connect(ClassroomAccess.direct, true, liveCourseCenter: true);
  }

  Widget native() => bulk
      ? importNative()
      : ClassroomNativeView(
          localCourse: localCourse,
          catalog: catalog,
          transitionTag: widget.transitionTag,
          date: widget.date,
          onDetails: () => widget.onDetails(context),
          scroll: scroll,
          section: section,
          onSection: _selectSection,
          livePanel: ClassroomLivePanel(
            phase: _liveController?.phase ?? ClassroomLivePhase.idle,
            synthetic: synthetic,
            slot: _liveController?.currentSlot,
            watchButtonKey: liveWatchButtonKey,
            onRefresh: () => _refreshLive(signInOnAuthentication: true),
            onWatch: _watchLive,
            onSignIn: _signInFromLivePanel,
            onOpenCourseCenter: _openLiveCourseCenter,
            onCancel: _cancelLive,
          ),
          synthetic: synthetic,
          busy: busy,
          loading: loading,
          recordings: recordings,
          connectionStatus: connectionStatus,
          message: message,
          openSchoolPage: openSchoolPage,
          archive: archive,
          refreshRecordings: refreshRecordings,
          retryCurrent: retryCurrent,
          changeCourse: changeCourse,
          collecting: collecting,
          sourceIndex: collection.sourceIndex,
          matchCount: collection.matches?.length ?? 0,
          timelinePage: timelinePage,
          lessonPage: lessonPage,
          onTimelinePage: (i) => setState(() => timelinePage = i),
          onLessonPage: (i) => setState(() => lessonPage = i),
          playNative: playNative,
          changePage: changePage,
          showSemesterSelector: () {
            setState(() {
              active = catalogTab;
              manualWeb = showWeb = true;
            });
            scheduleRead(tabs[catalogTab], restart: true);
          },
          connect: connect,
        );

  Future<void> retryFailedImports() async {
    final failed = importProgress.failures;
    if (failed.isEmpty) return;
    setState(() {
      queue.retry(failed);
    });
    await retryCurrent();
  }

  Future<void> skipFailedImport() async {
    if (tabs.isEmpty) return;
    connection.advance();
    await nextImport(tabs[active]);
  }

  Widget importNative() => ClassroomBulkImportView(
    message: message,
    localCourse: localCourse,
    importProgress: importProgress,
    importFinished: importFinished,
    importIndex: importIndex,
    completedTasksKey: completedTasksKey,
    pageCount: importPages.length,
    busy: busy,
    loading: loading,
    connectionStatus: connectionStatus,
    openSchoolPage: openSchoolPage,
    openCourse: (course) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClassroomCoursePage(
          course: course,
          library: library,
          progressStore: progressStore,
          onDetails: (context) => showCourseInformation(context, course),
        ),
      ),
    ),
    retryFailedImports: retryFailedImports,
    retryCurrent: retryCurrent,
    skipFailedImport: tabs.isEmpty ? null : skipFailedImport,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !browserVisible,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) {
        unawaited(webBack());
        return;
      }
      // The route stays mounted during the reverse transition. Reject late
      // document and player results now, retaining the tabs for normal disposal.
      _popped = true;
      connection.advance();
      courseController.cancelPlayback();
      _cancelLive();
      reportImportResult();
    },
    child: Stack(
      children: [
        if (tabs.isNotEmpty)
          Positioned.fill(
            key: const ValueKey('school-browser-layer'),
            child: Offstage(offstage: !browserVisible, child: browser()),
          ),
        Positioned.fill(
          key: const ValueKey('recording-native-position'),
          child: Offstage(
            offstage: browserVisible,
            child: TickerMode(
              enabled: !browserVisible,
              child: ExcludeFocus(
                excluding: browserVisible,
                child: KeyedSubtree(
                  key: const ValueKey('recording-native-layer'),
                  child: native(),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
