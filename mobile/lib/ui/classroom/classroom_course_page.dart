import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/classroom_bulk_import_queue.dart';
import '../../application/classroom_connection_coordinator.dart';
import '../../application/classroom_connection_status.dart';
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
import '../schedule/course_information_sheet.dart';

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
  late final connection = ClassroomConnectionCoordinator(probe: widget.probe);
  int get generation => connection.generation;
  final scripts = ClassroomPageScripts();
  int playbackGeneration = 0;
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
  bool foreground = true;
  final cache = ClassroomSessionCache.shared;
  late int cacheRevision;
  late final ClassroomLibrary library =
      widget.library ?? ref.read(classroomLibraryProvider);
  late final ClassroomPlaybackProgressStore progressStore =
      widget.progressStore ?? ref.read(classroomProgressStoreProvider);
  late final ClassroomImportCoordinator importCoordinator;
  int get libraryRevision => importCoordinator.revision;
  ClassroomArchive? archive;
  ClassroomRecording? queuedPlayback;
  bool playbackLoginAttempted = false, campusLoginOpen = false;
  bool directoryLoginAttempted = false;
  bool _liveCourseCenter = false;
  ClassroomLiveController? _liveController;
  MethodChannel get _liveChannel =>
      widget.livePlaybackChannel ?? classroomPlaybackChannel;
  final GlobalKey liveWatchButtonKey = GlobalKey();
  int _liveEntryRevision = 0;
  int playbackSession = 0;
  GlobalKey? playbackButton;
  bool playbackReducedMotion = false;
  String? queuedCourseId;
  bool autoCollecting = false;
  late final collection = importCoordinator.collection;
  List<ClassroomCourse>? get importMatches => collection.matches;
  int get sourceIndex => collection.sourceIndex;
  bool get collecting => bulk || autoCollecting;
  int queuedPage = 1;
  int? livePage;
  String? liveCourse;
  bool needsCatalog = false, authVisible = false;
  late final queue = ClassroomBulkImportQueue(importProgress.items.length);
  int get importIndex => queue.index;
  bool get importFinished => queue.finished;
  bool importingPage = false;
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
    foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    scroll.addListener(() {
      if (scroll.hasClients) lastOffset = scroll.offset;
    });
    importCoordinator = ClassroomImportCoordinator(library: library);
    if (!bulk) {
      _stopSessionListener = schoolSessionEpoch.listen(schoolSessionCleared);
    }
    if (bulk) {
      importProgress.update(0, ImportTaskStatus.running);
      final workspace = cache.takeWorkspace();
      cache.clear();
      cacheRevision = cache.revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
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
      livePage = recent.documentPage ?? recent.records.page;
      liveCourse = recent.records.course.id;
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(loadArchive());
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
    setState(() {
      entry = workspace.entry;
      active = recordTab = catalogTab = 0;
      selected = null;
      needsCatalog = true;
      busy = true;
      loading = false;
      connectionPhase = ClassroomConnectionPhase.reading;
      showWeb = true;
      tabs.add(
        ClassroomSchoolTab(
          purpose: ClassroomTabPurpose.browse,
          retained: workspace.view,
        ),
      );
      message = '正在读取学校课程目录…';
    });
  }

  Future<void> nextImport(ClassroomSchoolTab tab) async {
    if (!mounted || !tabs.contains(tab)) return;
    collection.reset();
    if (!bulk) {
      setState(() {
        autoCollecting = false;
        recordings = archive!.pages.first;
        selected = recordings!.course;
        busy = showWeb = manualWeb = false;
        connectionPhase = ClassroomConnectionPhase.updated;
        message = null;
      });
      return;
    }
    if (!queue.advance()) {
      setState(() {
        busy = false;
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
    if (!mounted || importingPage || importFinished) return;
    importingPage = true;
    try {
      final nextPage = collection.addPage(page, DateTime.now());
      if (nextPage != null) {
        await changePage(nextPage);
        return;
      }
      if (!collection.complete) {
        await navigateOfficial(tab, {
          'action': 'catalogRoute',
        }, ClassroomTabPurpose.browse);
      } else {
        await finishNameImport(tab);
      }
    } catch (_) {
      if (mounted) {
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
    } finally {
      importingPage = false;
    }
  }

  Future<void> finishNameImport(ClassroomSchoolTab tab) async {
    final saved = await importCoordinator.commit(
      localCourse,
      active: () => mounted,
    );
    if (!mounted || saved == null) return;
    if (!bulk) archive = saved;
    if (bulk) importProgress.update(importIndex, ImportTaskStatus.completed);
    await nextImport(tab);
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
    collection.prepare(matches);
    if (!collection.complete && AppFeatures.directCatalog) {
      final ticket = generation;
      bool activeRead() =>
          mounted &&
          foreground &&
          connectionPhase != ClassroomConnectionPhase.authentication &&
          ticket == generation &&
          tabs.contains(tab) &&
          libraryRevision == library.revision;
      try {
        final outcome = await importCoordinator.readDirect(
          semester: localCourse.semester,
          courses: matches,
          call: (command) => scripts.directory(tab.controller!, command),
          active: activeRead,
        );
        if (!activeRead()) return;
        if (outcome == DirectoryCollectionResult.ready) {
          assert(() {
            debugPrint('CampusDirectoryTransport=direct');
            return true;
          }());
          // Commit only after the entire name group was verified. The official
          // page stays at the catalog; playback must restore its own source.
          livePage = null;
          liveCourse = null;
          await finishNameImport(tab);
          return;
        }
        assert(() {
          debugPrint('CampusDirectoryTransport=fallback');
          return true;
        }());
      } on ClassroomApiFailure catch (error) {
        if (!activeRead()) return;
        if (error.state == 'authentication') {
          requireAuthentication(tab);
          return;
        }
        setState(() {
          busy = false;
          fetchedAt = null;
          connectionPhase = error.state == 'forbidden'
              ? ClassroomConnectionPhase.forbidden
              : ClassroomConnectionPhase.failed;
          message = '学校录播目录未能完整读取，原目录保留。请重新连接后重试。';
          if (bulk) {
            importProgress.update(
              importIndex,
              ImportTaskStatus.failed,
              message,
            );
          }
        });
        return;
      }
    }
    if (collection.complete) {
      await finishNameImport(tab);
    } else {
      await choose(tab, importMatches![sourceIndex]);
    }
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

    queuedPlayback = null;
    queuedCourseId = null;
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
      tab.loadTimer?.cancel();
    }
    connection.dispose();
    playbackGeneration++;
    unawaited(
      classroomPlaybackChannel
          .invokeMethod<void>('cancel')
          .catchError((Object _) {}),
    );
    connection.cancelPoll();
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
        documentPage: livePage,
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
      setState(() => manualWeb = authVisible = showWeb = true);
    }
  }

  Future<void> connect([
    ClassroomAccess mode = ClassroomAccess.automatic,
    bool revealWeb = false,
  ]) => _connect(mode, revealWeb);

  Future<void> _connect(
    ClassroomAccess mode,
    bool revealWeb, {
    bool liveCourseCenter = false,
  }) async {
    _liveCourseCenter = liveCourseCenter;
    directoryLoginAttempted = false;
    fetchedAt = null;
    readProgress.reset();
    livePage = null;
    liveCourse = null;
    freshReadPending = true;
    needsCatalog = false;
    restored = false;
    authVisible = false;
    automaticEntry = !liveCourseCenter;
    automaticPath = mode == ClassroomAccess.automatic;
    playbackGeneration++;
    unawaited(
      classroomPlaybackChannel
          .invokeMethod<void>('cancel')
          .catchError((Object _) {}),
    );
    final ticket = connection.advance();
    connection.cancelPoll();
    setState(() {
      // A new selection must not display or keep callbacks from the old login.
      showWeb = loading = manualWeb = false;
      if (tabs.isNotEmpty) tabs.clearTabs(cache);
      active = 0;
      busy = true;
      connectionPhase = ClassroomConnectionPhase.connecting;
      message = '正在检查学校服务访问路径…';
    });
    final decision = await connection.select(mode, ticket: ticket);
    if (!mounted || decision == null || ticket != generation) return;
    setState(() {
      tabs.clearTabs(cache);
      catalog = null;
      recordings = queuedPlayback == null
          ? null
          : archive?.sourcePage(queuedCourseId ?? '', queuedPlayback!.id);
      selected = null;
      rememberedAttempted = false;
      active = recordTab = catalogTab = 0;
      busy = false;
      automaticPath =
          mode == ClassroomAccess.automatic &&
          decision.mode == ClassroomAccess.direct;
      entry = switch ((mode, decision.mode)) {
        _ when liveCourseCenter => SchoolEndpoints.classroomCourses,
        (ClassroomAccess.automatic, ClassroomAccess.direct) => classroomProbe,
        (ClassroomAccess.direct, _)
            when playbackLoginAttempted && queuedPlayback != null =>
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
        tabs.add(ClassroomSchoolTab(purpose: ClassroomTabPurpose.browse));
      }
    });
  }

  Future<bool> fallbackToVpn() async {
    if (!automaticPath ||
        (recordings != null && queuedPlayback == null) ||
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
    final hasPendingPlayback = queuedPlayback != null;
    if (hasPendingPlayback && !stayOnService) {
      unawaited(recoverQueuedPlayback());
      return;
    }
    if (connectionPhase != ClassroomConnectionPhase.authentication) {
      // Login completing quickly must not reactivate a pre-login read.
      connection.advance();
      TestDiagnostics.shared.record(TestEvent.authenticationNeeded);
    }
    authVisible = true;
    fetchedAt = null;
    freshReadPending = false;
    restored = false;
    setState(() {
      // Authentication is evidence that the selected route is reachable.
      // Keep that route while the user signs in; it is not a VPN fallback.
      automaticPath = false;
      recordings = null;
      catalog = null;
      selected = null;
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
        directoryLoginAttempted ||
        campusLoginOpen ||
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
      final address = (await web.getUrl())?.toString();
      if (address == null ||
          !current() ||
          directoryLoginAttempted ||
          campusLoginOpen ||
          CampusNativeLogin.serviceFor(address, CampusLoginTarget.classroom) ==
              null) {
        return;
      }
      directoryLoginAttempted = true;
      hasSaved = await CampusNativeLogin.hasSavedForRecovery();
      if ((await web.getUrl())?.toString() != address ||
          !current() ||
          campusLoginOpen) {
        return;
      }
    } on Exception {
      return;
    }

    if (!mounted) return;
    campusLoginOpen = true;
    connection.cancelPoll();
    bool available;
    try {
      available = await openCampusLogin(
        context,
        target: CampusLoginTarget.classroom,
        reason: hasSaved ? '重新认证后继续获取录播' : '登录后继续获取录播',
        recoverSavedCredentials: hasSaved,
      );
    } on Exception {
      available = false;
    } finally {
      campusLoginOpen = false;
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
      scheduleRead(tab);
    }
  }

  void stopPlaybackRecovery(ClassroomConnectionPhase phase, String detail) {
    playbackGeneration++;
    connection.advance();
    connection.cancelPoll();
    setState(() {
      queuedPlayback = null;
      queuedCourseId = null;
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
    stopPlaybackRecovery(ClassroomConnectionPhase.paused, '学校会话已清除，请重新连接录播。');
  }

  Future<void> recoverQueuedPlayback() async {
    final record = queuedPlayback;
    if (record == null || campusLoginOpen || section != 0) return;
    if (playbackLoginAttempted) {
      stopPlaybackRecovery(
        ClassroomConnectionPhase.authentication,
        '学校会话仍不可用，请重新选择回放后再试。',
      );
      return;
    }
    final route = Uri.tryParse(entry ?? '')?.host == SchoolEndpoints.vpnHost
        ? ClassroomAccess.vpn
        : ClassroomAccess.direct;
    playbackLoginAttempted = campusLoginOpen = true;
    connection.advance();
    connection.cancelPoll();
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
    final available = await openCampusLogin(
      context,
      target: route == ClassroomAccess.vpn
          ? CampusLoginTarget.vpn
          : CampusLoginTarget.classroom,
      reason: '重新认证后继续观看当前回放',
      recoverSavedCredentials: !bulk && route == ClassroomAccess.direct,
    );
    campusLoginOpen = false;
    if (!mounted ||
        !identical(queuedPlayback, record) ||
        !schoolSessionEpoch.isCurrent(playbackSession)) {
      return;
    }
    if (!available) {
      stopPlaybackRecovery(
        ClassroomConnectionPhase.paused,
        '已取消登录，可以继续查看本地回放目录。',
      );
      return;
    }
    await connect(route);
  }

  Future<Map<String, dynamic>> advanceEntry(ClassroomSchoolTab tab) async {
    if (!automaticEntry || tab.navigationStopped || tab.advancing) {
      return {'state': 'waiting'};
    }
    if (tab.entryHops >= ClassroomLimits.entryHops) {
      tab.navigationStopped = true;
      return {'state': 'blocked'};
    }
    tab.advancing = true;
    try {
      final data = await scripts.entry(tab.controller!);
      final state = data['state'] as String;
      if (state == 'opening') {
        tab.entryHops++;
      } else {
        tab.advancing = false;
      }
      if (state == 'blocked') tab.navigationStopped = true;
      return Map<String, dynamic>.from(data);
    } catch (_) {
      tab.advancing = false;
      return {'state': 'waiting'};
    }
  }

  Future<Map<String, dynamic>> script(
    ClassroomSchoolTab tab,
    Map<String, dynamic> command,
  ) => scripts.command(tab.controller!, command);

  void scheduleRead(ClassroomSchoolTab tab, {bool restart = false}) {
    connection.cancelPoll();
    if (restart) {
      attempts = 0;
      readProgress.reset();
    }
    if (!mounted ||
        !foreground ||
        campusLoginOpen ||
        _liveCourseCenter ||
        tab.loadTimedOut ||
        tab.purpose == ClassroomTabPurpose.playback) {
      return;
    }
    connection.schedulePoll(readProgress.stage, () => inspect(tab));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      _liveEntryRevision++;
      connection.advance();
      connection.cancelPoll();
      for (final tab in tabs) {
        tab.loadTimer?.cancel();
        tab.loadTimer = null;
      }
    } else if (tabs.isNotEmpty && automaticEntry) {
      final tab = tabs[active];
      if (loading) {
        armPageLoadTimeout(tab);
      }
      scheduleRead(tabs[active], restart: true);
    }
  }

  bool allowRead(ClassroomReadStage stage) {
    if (readProgress.advance(stage)) {
      attempts = readProgress.attempts;
      return true;
    }
    setState(() {
      authVisible = true;
      showWeb = true;
      busy = false;
      connectionPhase = ClassroomConnectionPhase.failed;
      message = readProgress.timeoutMessage;
      if (bulk) {
        importProgress.update(importIndex, ImportTaskStatus.failed, message);
      }
    });
    return false;
  }

  Future<void> retryCurrent() async {
    if (bulk) importProgress.update(importIndex, ImportTaskStatus.running);
    collection.reset();
    if (tabs.isEmpty) {
      await connect();
      return;
    }
    final tab = tabs[active];
    if (tab.loadTimedOut) {
      automaticEntry = true;
      tab.loadTimedOut = false;
      tab.navigationStopped = false;
      readProgress.reset();
      setState(() {
        busy = true;
        connectionPhase = ClassroomConnectionPhase.connecting;
        message = '正在重新加载学校页面…';
      });
      try {
        await tab.controller?.reload();
      } catch (_) {
        if (mounted) {
          setState(() {
            busy = false;
            connectionPhase = ClassroomConnectionPhase.failed;
            message = '页面重新加载未完成，请重新连接学校入口。';
          });
        }
      }
      return;
    }
    automaticEntry = true;
    tab.navigationStopped = tab.advancing = false;
    tab.entryHops = 0;
    final ticket = connection.advance();
    connection.cancelPoll();
    readProgress.reset();
    setState(() {
      authVisible = showWeb = true;
      busy = true;
      connectionPhase = ClassroomConnectionPhase.reading;
      message = '正在识别当前学校页面并继续导入…';
    });
    try {
      final data = await script(tab, {'action': 'snapshot'});
      if (!mounted || ticket != generation || !tabs.contains(tab)) return;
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
        scheduleRead(tab, restart: true);
      }
    } catch (_) {
      if (mounted && ticket == generation) {
        setState(() {
          busy = false;
          connectionPhase = ClassroomConnectionPhase.failed;
          message = '当前学校页面未能读取，请重新加载页面后点击继续导入。';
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
    queuedPlayback = null;
    await refreshRecordings();
  }

  Future<void> changePage(int page) async {
    if (!mounted || (tabs.isEmpty && archive == null)) return;
    if (!bulk && archive != null && queuedPlayback == null) {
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
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final value = await script(tab, {'action': 'page', 'page': page});
      if (value['state'] != 'opening') throw const FormatException();
      active = recordTab;
      scheduleRead(tab, restart: true);
    } catch (_) {
      if (mounted) {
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
    bool resumeRequest = false,
  }) async {
    if (busy || !record.published) return;
    if (!resumeRequest) {
      playbackLoginAttempted = false;
      playbackSession = schoolSessionEpoch.capture();
    } else if (!schoolSessionEpoch.isCurrent(playbackSession)) {
      return;
    }
    if (button != null) {
      playbackButton = button;
      playbackReducedMotion =
          MediaQuery.disableAnimationsOf(context) ||
          FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    }
    final targetCourse =
        sourceCourseId ?? recordings?.course.id ?? selected?.id;
    if (targetCourse == null) return;
    final sourcePage = archive?.sourcePage(targetCourse, record.id);
    final targetPage = sourcePage?.page ?? recordings?.page ?? 1;
    if (archive != null &&
        tabs.isNotEmpty &&
        (livePage != targetPage || liveCourse != targetCourse)) {
      queuedPlayback = record;
      queuedCourseId = targetCourse;
      queuedPage = targetPage;
      if (liveCourse == targetCourse) {
        selected = sourcePage?.course ?? recordings?.course;
        await changePage(queuedPage);
      } else {
        selected = null;
        rememberedAttempted = false;
        await navigateOfficial(tabs[recordTab], {
          'action': 'catalogRoute',
        }, ClassroomTabPurpose.browse);
      }
      return;
    }
    if (tabs.isEmpty) {
      queuedPlayback = record;
      queuedCourseId = targetCourse;
      queuedPage = targetPage;
      if (queuedPage < 1) {
        queuedPlayback = null;
        return;
      }
      await startWorkspace(cache.takeWorkspace());
      return;
    }
    final tab = tabs[recordTab];
    final view = tab.controller?.getViewId();
    if (view is! int && view is! String) return;
    selected = sourcePage?.course ?? recordings?.course ?? selected;
    final operation = ++playbackGeneration;
    connection.cancelPoll();
    final preparation = ClassroomPlaybackPreparation(
      command: (command) => script(tab, {
        ...command,
        'courseId': targetCourse,
        'semester': localCourse.semester,
        'page': targetPage,
      }),
      active: () =>
          mounted &&
          operation == playbackGeneration &&
          schoolSessionEpoch.isCurrent(playbackSession),
    );
    var handedToPlayer = false;
    var requiresLogin = false;
    tab.purpose = ClassroomTabPurpose.playback;
    setState(() {
      busy = true;
      connectionPhase = ClassroomConnectionPhase.media;
      message = '正在准备课堂视频…';
    });
    try {
      final prepared = await preparation.prepare(view, record.id);
      if (prepared == null || !mounted || operation != playbackGeneration) {
        return;
      }
      await script(tab, {'action': 'returnRecords'});
      livePage = null;
      tab.purpose = ClassroomTabPurpose.records;
      if (!mounted || operation != playbackGeneration) return;
      setState(() {
        showWeb = false;
        manualWeb = false;
        connectionPhase = ClassroomConnectionPhase.idle;
        message = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || operation != playbackGeneration || !foreground) return;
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
            identity: ClassroomPlaybackIdentity(
              semester: localCourse.semester,
              courseId: targetCourse,
              recordId: record.id,
            ),
            progressStore: progressStore,
          ),
        ),
      );
      if (controller.state.error != null || controller.failure != null) {
        fetchedAt = null;
      }
    } catch (error) {
      TestDiagnostics.shared.mediaFailure(
        error is PlatformException ? error.code : null,
      );
      fetchedAt = null;
      freshReadPending = false;
      if (mounted && operation == playbackGeneration) {
        requiresLogin =
            error == ClassroomPlaybackAccessFailure.authentication ||
            await playbackOnLoginPage(tab, error);
        if (mounted && operation == playbackGeneration && !requiresLogin) {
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
      }
    } finally {
      await preparation.release();
      if (!requiresLogin &&
          mounted &&
          operation == playbackGeneration &&
          tabs.contains(tab)) {
        if (tab.purpose == ClassroomTabPurpose.playback) {
          try {
            await script(tab, {'action': 'returnRecords'});
          } catch (_) {
            /* Visible reconnection remains available. */
          }
          tab.purpose = ClassroomTabPurpose.records;
        }
        if (mounted && operation == playbackGeneration) {
          setState(() => busy = false);
          if (handedToPlayer && fetchedAt != null) {
            scheduleRead(tab, restart: true);
          }
        }
      }
    }
    if (requiresLogin && mounted && operation == playbackGeneration) {
      queuedPlayback = record;
      queuedCourseId = targetCourse;
      queuedPage = targetPage;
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
      }).timeout(ClassroomLimits.readyTimeout);
      return snapshot['state'] == 'authentication';
    } catch (_) {
      return false;
    }
  }

  Future<void> closeWeb() async {
    queuedPlayback = null;
    queuedCourseId = null;
    playbackButton = null;
    connection.advance();
    automaticEntry = false;
    automaticPath = false;
    connection.cancelPoll();
    if (tabs.isNotEmpty &&
        tabs[active].purpose == ClassroomTabPurpose.playback) {
      final tab = tabs[active];
      try {
        final result = await script(tab, {'action': 'returnRecords'});
        if (result['state'] != 'opening') throw const FormatException();
        tab.purpose = ClassroomTabPurpose.records;
        scheduleRead(tab, restart: true);
      } catch (_) {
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
    if (tabs[active].purpose != ClassroomTabPurpose.playback &&
        await tabs[active].controller?.canGoBack() == true) {
      await tabs[active].controller?.goBack();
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
    retryCurrent: retryCurrent,
    closeWeb: closeWeb,
    connect: connect,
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
    campusLoginOpen = true;
    final revision = _liveEntryRevision;
    try {
      final available =
          await (widget.liveSignIn?.call(context) ??
              openCampusLogin(
                context,
                target: CampusLoginTarget.classroom,
                reason: '登录后查看本节课堂直播',
                recoverSavedCredentials: false,
              ));
      return available && _canUseLive && revision == _liveEntryRevision;
    } finally {
      campusLoginOpen = false;
    }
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
          sourceIndex: sourceIndex,
          matchCount: importMatches?.length ?? 0,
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
    connection.cancelPoll();
    await nextImport(tabs[active]);
  }

  Widget importNative() => ClassroomBulkImportView(
    message: message,
    localCourse: localCourse,
    importProgress: importProgress,
    importFinished: importFinished,
    importIndex: importIndex,
    completedSourceCount: completedArchives.length,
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
    skipFailedImport: skipFailedImport,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !browserVisible,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) reportImportResult();
      if (!didPop) unawaited(webBack());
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
