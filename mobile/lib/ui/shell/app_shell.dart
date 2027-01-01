import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../application/app_update_controller.dart';
import '../../application/campus_login_recovery.dart';
import '../../application/school_session_controller.dart';
import '../../application/schedule_controller.dart';
import '../../application/recording_badge_provider.dart';
import '../../application/appearance_controller.dart';
import '../../data/demo_schedule.dart';
import '../../design/app_tokens.dart';
import '../../domain/schedule.dart';
import '../../platform/library_seat_reader.dart';
import '../../platform/campus_login_navigation.dart';
import '../../platform/session_epoch_guard.dart';
import '../auth/campus_login_page.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import '../common/school_logout.dart';
import '../common/app_update_sheet.dart';
import '../common/navigation_motion.dart';
import '../common/visual_policy.dart';
import '../schedule/course_widgets.dart';
import '../schedule/import_page.dart';
import 'course_routes.dart';
import 'more_tab_page.dart';
import 'schedule_tab_page.dart';
import 'shell_common.dart';
import 'school_clock.dart';
import 'today_tab_page.dart';
import '../library/library_seat_query_page.dart';
import 'glass_navigation.dart';
import '../settings/app_settings_page.dart';
import 'dock_pin_button.dart';
import '../classroom/classroom_import_page.dart';
import '../common/quiet_backdrop.dart';
import '../common/app_adaptive_top_bar.dart';
import '../schedule/schedule_search_page.dart';
import '../teaching/teaching_exam_page.dart';
import '../teaching/teaching_fitness_page.dart';
import '../teaching/teaching_grade_page.dart';
import '../teaching/teaching_query_view.dart';

final _demoScheduleProvider = Provider.autoDispose<ScheduleData>(
  (ref) => demoSchedule(ref.watch(schoolClockProvider.select(dateOnly))),
);

typedef _HeaderActionsKey = ({
  bool hasValue,
  bool demo,
  bool highContrast,
  bool canRunTeaching,
  bool isActive,
  bool hasUpdateBadge,
});

enum AppDestination {
  today(id: 'today', title: '今日', backdropTab: 0, artisticTitle: true),
  schedule(id: 'schedule', title: '课表', backdropTab: 1, artisticTitle: true),
  library(
    id: 'library',
    title: '图书馆',
    backdropTab: 2,
    artisticTitle: true,
    pin: PinnedDockFeature.library,
  ),
  exam(
    id: 'exam',
    title: '考试安排查询',
    backdropTab: 2,
    artisticTitle: false,
    pin: PinnedDockFeature.exam,
  ),
  grade(
    id: 'grade',
    title: '课程成绩查询',
    backdropTab: 2,
    artisticTitle: false,
    pin: PinnedDockFeature.grade,
  ),
  fitness(
    id: 'fitness',
    title: '体测成绩查询',
    backdropTab: 2,
    artisticTitle: false,
    pin: PinnedDockFeature.fitness,
  ),
  more(id: 'more', title: '更多', backdropTab: 3, artisticTitle: false);

  const AppDestination({
    required this.id,
    required this.title,
    required this.backdropTab,
    required this.artisticTitle,
    this.pin,
  });

  final String id;
  final String title;
  final int backdropTab;
  final bool artisticTitle;
  final PinnedDockFeature? pin;

  bool get isTeachingQuery => this == exam || this == grade || this == fitness;

  GlassNavigationItem get navItem => switch (this) {
    today => GlassNavigation.defaultItems[0],
    schedule => GlassNavigation.defaultItems[1],
    library => GlassNavigation.libraryItem,
    exam => GlassNavigation.examItem,
    grade => GlassNavigation.gradeItem,
    fitness => GlassNavigation.fitnessItem,
    more => GlassNavigation.defaultItems[2],
  };
}

List<AppDestination> _destinationsFor(PinnedDockFeature pinned) {
  final extra = AppDestination.values
      .where((destination) => destination.pin == pinned)
      .firstOrNull;
  return [
    AppDestination.today,
    AppDestination.schedule,
    ?extra,
    AppDestination.more,
  ];
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    this.libraryReader,
    this.teachingExamSessionFactory,
    this.teachingGradeSessionFactory,
    this.teachingFitnessSessionFactory,
    this.teachingLoginOpener,
    this.teachingExamOfficialPageBuilder,
    this.teachingGradeOfficialPageBuilder,
    this.teachingFitnessOfficialPageBuilder,
  });

  final LibrarySeatReader? libraryReader;
  final TeachingExamSessionFactory? teachingExamSessionFactory;
  final TeachingGradeSessionFactory? teachingGradeSessionFactory;
  final TeachingFitnessSessionFactory? teachingFitnessSessionFactory;
  final TeachingQueryLoginOpener? teachingLoginOpener;
  final TeachingExamOfficialPageBuilder? teachingExamOfficialPageBuilder;
  final TeachingGradeOfficialPageBuilder? teachingGradeOfficialPageBuilder;
  final TeachingFitnessOfficialPageBuilder? teachingFitnessOfficialPageBuilder;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  late List<AppDestination> _destinations;
  AppDestination _currentDestination = AppDestination.today;
  AppDestination? _targetDestination;
  int _targetDestinationToken = 0;
  int _remapToken = 0;
  bool _remapping = false;
  bool _scrubbing = false;
  bool _animatingToTarget = false;
  bool _openingSettings = false;
  bool _updateSheetOpen = false;
  int _autoUpdateToken = 0;
  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;
  bool daily = false, demo = false, busy = false;
  bool _signedIn = false;
  late final StreamSubscription<void> _loginSubscription;
  late final VoidCallback _stopSessionListener;
  double? _tabDrag;
  double _dockBottomInset = 0;
  final _backdropScrubbing = ValueNotifier<bool>(false);
  final _scheduleDate = ValueNotifier((week: 0, day: schoolNow().weekday));
  final navigation = PageController();
  final dayController = ScrollController();
  final _libraryTabController = LibrarySeatTabController();
  final Map<AppDestination, TeachingQueryTabController>
  _teachingTabControllers = {
    AppDestination.exam: TeachingQueryTabController(),
    AppDestination.grade: TeachingQueryTabController(),
    AppDestination.fitness: TeachingQueryTabController(),
  };
  final Map<AppDestination, MiuixExitUntilCollapsedScrollBehavior>
  _scrollBehaviors = {
    for (final destination in AppDestination.values)
      destination: miuixScrollBehavior(snapOnRelease: false),
  };
  final Map<AppDestination, ScrollController> _pageControllers = {
    for (final destination in AppDestination.values)
      destination: ScrollController(),
  };
  final Map<AppDestination, _HeaderActionsKey> _headerActionsKey = {};
  final Map<AppDestination, List<Widget>> _headerActions = {};
  ScrollController scrollFor(AppDestination destination) =>
      destination == AppDestination.schedule && daily
      ? dayController
      : _pageControllers[destination]!;
  int get _currentIndex => _destinations
      .indexOf(_currentDestination)
      .clamp(0, _destinations.length - 1);
  String? selectedSemester;
  ({
    ScheduleData data,
    String? selection,
    String? semester,
    List<Course> courses,
  })?
  _semesterCourses;

  ({String? semester, List<Course> courses}) _coursesFor(ScheduleData data) {
    var cached = _semesterCourses;
    if (cached == null ||
        !identical(cached.data, data) ||
        cached.selection != selectedSemester) {
      final semesters = data.semesters;
      final semester = semesters.contains(selectedSemester)
          ? selectedSemester
          : semesters.firstOrNull;
      cached = (
        data: data,
        selection: selectedSemester,
        semester: semester,
        courses: List.unmodifiable(
          data.courses.where((c) => c.semester == semester),
        ),
      );
      _semesterCourses = cached;
    }
    return (semester: cached.semester, courses: cached.courses);
  }

  @override
  void initState() {
    super.initState();
    _lifecycleState =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
    _destinations = _destinationsFor(
      ref.read(currentAppearanceProvider).pinnedDockFeature,
    );
    WidgetsBinding.instance.addObserver(this);
    _loginSubscription = CampusLoginCoordinator.confirmed.listen((_) {
      if (mounted && !_signedIn) setState(() => _signedIn = true);
    });
    _stopSessionListener = schoolSessionEpoch.listen(() {
      if (mounted && _signedIn) setState(() => _signedIn = false);
    });
    // Keep badge refresh active while a pushed route covers the shell.
    ref.listenManual(recordingBadgeKeysProvider, (_, _) {});
    ref.listenManual(
      currentAppearanceProvider.select((value) => value.pinnedDockFeature),
      (_, next) => _syncDestinations(next),
    );
    ref.listenManual(
      appUpdateProvider.select(
        (value) => (
          phase: value.download.phase,
          version: value.manifest?.versionName,
          code: value.manifest?.versionCode,
          status: value.status,
        ),
      ),
      (previous, next) {
        if (previous != null &&
            previous.phase != DownloadPhase.ready &&
            next.phase == DownloadPhase.ready &&
            next.status == UpdateStatus.available &&
            next.version != null) {
          _maybeShowDownloadReadyNotice(next.version!);
        }
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_runAutomaticUpdateCheck());
    });
  }

  @override
  void dispose() {
    _stopSessionListener();
    _loginSubscription.cancel();
    _autoUpdateToken++;
    _backdropScrubbing.dispose();
    _scheduleDate.dispose();
    navigation.dispose();
    dayController.dispose();
    _libraryTabController.dispose();
    for (final controller in _teachingTabControllers.values) {
      controller.dispose();
    }
    for (final behavior in _scrollBehaviors.values) {
      behavior.state.dispose();
    }
    for (final controller in _pageControllers.values) {
      controller.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _isDestinationActive(AppDestination destination) =>
      !_remapping &&
      !_scrubbing &&
      !_animatingToTarget &&
      _targetDestination == null &&
      _currentDestination == destination;

  bool _canRunTeachingDestination(AppDestination destination) =>
      defaultTargetPlatform == TargetPlatform.android ||
      switch (destination) {
        AppDestination.exam => widget.teachingExamSessionFactory != null,
        AppDestination.grade => widget.teachingGradeSessionFactory != null,
        AppDestination.fitness => widget.teachingFitnessSessionFactory != null,
        _ => false,
      };

  double _resolvedNavigationPosition(int currentIndex) => _remapping
      ? currentIndex.toDouble()
      : navigationPosition(navigation, currentIndex);

  void _syncDestinations(PinnedDockFeature pinned) {
    final nextDestinations = _destinationsFor(pinned);
    if (!mounted || listEquals(_destinations, nextDestinations)) return;

    final removedDestinations = [
      for (final destination in _destinations)
        if (!nextDestinations.contains(destination)) destination,
    ];
    final desired = _targetDestination ?? _currentDestination;
    final nextCurrent = nextDestinations.contains(desired)
        ? desired
        : AppDestination.more;

    setState(() {
      _destinations = nextDestinations;
      _currentDestination = nextCurrent;
      _targetDestination = null;
      _animatingToTarget = false;
      _scrubbing = false;
      _tabDrag = null;
      _remapping = true;
      ++_targetDestinationToken;
    });
    final remapToken = ++_remapToken;
    if (_backdropScrubbing.value) {
      _backdropScrubbing.value = false;
    }

    if (removedDestinations.isNotEmpty) {
      final oldBehaviors = <MiuixExitUntilCollapsedScrollBehavior>[];
      for (final removed in removedDestinations) {
        oldBehaviors.add(_scrollBehaviors[removed]!);
        _scrollBehaviors[removed] = miuixScrollBehavior(snapOnRelease: false);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final oldBehavior in oldBehaviors) {
          oldBehavior.state.dispose();
        }
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _remapToken != remapToken) return;
      if (navigation.hasClients && navigation.position.hasViewportDimension) {
        navigation.jumpToPage(_currentIndex);
      }
      setState(() => _remapping = false);
    });
  }

  double get _noticeBottomInset =>
      (_dockBottomInset - MediaQuery.paddingOf(context).bottom).clamp(
        0.0,
        200.0,
      );

  bool _isShellForegroundIdleSafe() {
    if (!mounted || _updateSheetOpen || isAppUpdateSheetOpen(context)) {
      return false;
    }
    if (_lifecycleState != AppLifecycleState.resumed) return false;
    final bindingState = WidgetsBinding.instance.lifecycleState;
    if (bindingState != null && bindingState != AppLifecycleState.resumed) {
      return false;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    const allowedDestinations = {
      AppDestination.today,
      AppDestination.schedule,
      AppDestination.more,
    };
    if (!allowedDestinations.contains(_currentDestination)) return false;
    if (_targetDestination != null ||
        busy ||
        _scrubbing ||
        _tabDrag != null ||
        _backdropScrubbing.value ||
        _remapping ||
        _animatingToTarget ||
        _openingSettings ||
        demo) {
      return false;
    }
    final stored = ref.read(scheduleProvider);
    if (stored.isLoading || stored.hasError || !stored.hasValue) return false;
    return true;
  }

  void _maybeShowDownloadReadyNotice(String versionName) {
    if (!_isShellForegroundIdleSafe()) return;
    message('小杏er $versionName 安装包已校验，可在项目信息中确认安装', success: true);
  }

  bool _canPresentAutomaticUpdate() {
    if (!_isShellForegroundIdleSafe()) return false;
    final update = ref.read(appUpdateProvider);
    return update.hasBadge &&
        update.autoEnabled &&
        !update.download.active &&
        update.manifest != null;
  }

  Future<void> _runAutomaticUpdateCheck() async {
    if (!mounted || demo || _lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final bindingState = WidgetsBinding.instance.lifecycleState;
    if (bindingState != null && bindingState != AppLifecycleState.resumed) {
      return;
    }
    final token = ++_autoUpdateToken;
    bool shouldShow;
    try {
      shouldShow = await ref
          .read(appUpdateProvider.notifier)
          .check(automatic: true);
    } catch (_) {
      return;
    }
    if (!mounted || !shouldShow || token != _autoUpdateToken) return;
    if (!_canPresentAutomaticUpdate()) return;
    _updateSheetOpen = true;
    try {
      await showAppUpdateSheet(context, noticeBottomInset: _noticeBottomInset);
    } finally {
      _updateSheetOpen = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasResumed = _lifecycleState == AppLifecycleState.resumed;
    _lifecycleState = state;
    if (state == AppLifecycleState.resumed) {
      ref.read(recordingBadgeKeysProvider.notifier).refresh();
      unawaited(_runAutomaticUpdateCheck());
    } else if (wasResumed) {
      _autoUpdateToken++;
      ref.read(appUpdateProvider.notifier).background();
    }
  }

  void message(String text, {bool success = false}) => showAppNotice(
    context,
    text,
    success: success,
    bottomInset: _noticeBottomInset,
  );
  void selectTerm(String? value) => setState(() {
    selectedSemester = value;
    _selectScheduleWeek(0);
  });
  void _exitDemo() => setState(() {
    demo = false;
    _selectScheduleWeek(0);
    selectedSemester = null;
  });
  void startDemo() {
    _autoUpdateToken++;
    ref.read(appUpdateProvider.notifier).background();
    setState(() {
      demo = true;
      selectedSemester = null;
      _selectScheduleWeek(0);
    });
  }

  void _selectScheduleWeek(int week) {
    _scheduleDate.value = (week: week, day: _scheduleDate.value.day);
  }

  void _selectScheduleDay(int day) {
    _scheduleDate.value = (week: _scheduleDate.value.week, day: day);
  }

  Future<void> openImport() async {
    if (demo) {
      message('请先退出合成示例，再导入本人课表');
      return;
    }
    final imported = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            ImportPage(recoverUnreadable: ref.read(scheduleProvider).hasError),
      ),
    );
    if (mounted && imported != null) {
      selectTerm(imported);
      final summary = ref
          .read(scheduleProvider)
          .requireValue
          .summaryFor(imported);
      message('课表已保存，可以离线查看。${summary.split('\n').last}');
    }
  }

  Future<void> importClassroom() async {
    if (demo || busy) return;
    final data = ref.read(scheduleProvider).value;
    if (data == null) return;
    await openClassroomImport(context, _coursesFor(data).courses);
  }

  void openScheduleSearch() {
    final demoData = demo
        ? demoSchedule(ref.read(schoolTimeSourceProvider)())
        : null;
    final data = demoData ?? ref.read(scheduleProvider).value;
    if (data == null) return;
    final semester = _coursesFor(data).semester;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => withCourseNavigation(
          ScheduleSearchPage(
            semester: semester,
            demoData: demoData,
            onImport: openImport,
          ),
        ),
      ),
    );
  }

  Future<void> openAppSettings() async {
    if (_openingSettings) return;
    _openingSettings = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => AppSettingsPage(
            demo: demo,
            onScheduleCleared: () => selectTerm(null),
          ),
        ),
      );
    } finally {
      _openingSettings = false;
    }
  }

  Future<void> openLibraryPage() async {
    if (demo || busy) return;
    await runAction(
      () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => LibrarySeatQueryPage(
            embedded: false,
            demo: demo,
            onExitDemo: _exitDemo,
            reader: widget.libraryReader,
          ),
        ),
      ),
    );
  }

  Future<void> openTeachingExam() async {
    if (demo || busy) return;
    await runAction(
      () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => TeachingExamPage(
            demo: demo,
            onExitDemo: _exitDemo,
            sessionFactory: widget.teachingExamSessionFactory,
            loginOpener: widget.teachingLoginOpener,
            officialPageBuilder: widget.teachingExamOfficialPageBuilder,
          ),
        ),
      ),
    );
  }

  Future<void> openTeachingGrade() async {
    if (demo || busy) return;
    await runAction(
      () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => TeachingGradePage(
            demo: demo,
            onExitDemo: _exitDemo,
            sessionFactory: widget.teachingGradeSessionFactory,
            loginOpener: widget.teachingLoginOpener,
            officialPageBuilder: widget.teachingGradeOfficialPageBuilder,
          ),
        ),
      ),
    );
  }

  Future<void> openTeachingFitness() async {
    if (demo || busy) return;
    await runAction(
      () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => TeachingFitnessPage(
            demo: demo,
            onExitDemo: _exitDemo,
            sessionFactory: widget.teachingFitnessSessionFactory,
            loginOpener: widget.teachingLoginOpener,
            officialPageBuilder: widget.teachingFitnessOfficialPageBuilder,
          ),
        ),
      ),
    );
  }

  Future<void> openMoreCampusLogin() => runAction(() async {
    if (demo || _signedIn) return;
    final opened = await openCampusLogin(
      context,
      target: CampusLoginTarget.teaching,
      reason: '登录后返回更多',
    );
    if (mounted) {
      message(opened ? '校园账号登录成功' : '未完成登录，可重新尝试。', success: opened);
    }
  });

  Future<void> _logoutCampus() => runAction(() async {
    if (demo || !_signedIn || !await confirmSchoolLogout(context)) return;
    if (!mounted || !_signedIn) return;
    final issue = await clearSchoolSessionVerified(
      ref.read(schoolSessionControllerProvider),
    );
    if (!mounted) return;
    if (issue == null) {
      message('已清除本机学校会话', success: true);
    } else {
      message('$issue，请在设置的「隐私与数据」中重试退出');
    }
  });

  Future<void> runAction(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) message('操作未完成，原有数据保留，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      withCourseNavigation(_buildShell(context));

  Widget _buildShell(BuildContext context) {
    final stored = ref.watch(scheduleProvider);
    final appearance = ref.watch(currentAppearanceProvider);
    final hasUpdateBadge = ref.watch(
      appUpdateProvider.select((value) => value.hasBadge),
    );
    final destinations = _destinations;
    final manualSwipe =
        appearance.swipePages && MediaQuery.disableAnimationsOf(context);
    final currentIndex = _currentIndex;
    final navItems = [
      for (final destination in destinations) destination.navItem,
    ];
    return Scaffold(
      body: QuietBackdrop(
        tab: (_targetDestination ?? _currentDestination).backdropTab,
        pageTabs: [
          for (final destination in destinations) destination.backdropTab,
        ],
        positionListenable: navigation,
        positionResolver: () => _resolvedNavigationPosition(currentIndex),
        scrubActiveListenable: _backdropScrubbing,
        child: MiuixScaffold(
          containerColor: Colors.transparent,
          content: (dockInsets) {
            _dockBottomInset = dockInsets.bottom;
            return GestureDetector(
              onHorizontalDragStart: manualSwipe ? (_) => _tabDrag = 0 : null,
              onHorizontalDragCancel: manualSwipe
                  ? () => _tabDrag = null
                  : null,
              onHorizontalDragUpdate: manualSwipe
                  ? (event) {
                      final drag = _tabDrag;
                      if (drag != null) _tabDrag = drag + event.delta.dx;
                    }
                  : null,
              onHorizontalDragEnd: manualSwipe
                  ? (event) {
                      final tabDrag = _tabDrag;
                      _tabDrag = null;
                      if (tabDrag == null) return;
                      final velocity = event.primaryVelocity ?? 0;
                      if (tabDrag.abs() > 64 || velocity.abs() > 450) {
                        final direction = tabDrag.abs() > 16
                            ? tabDrag
                            : velocity;
                        final nextIndex =
                            (currentIndex + (direction < 0 ? 1 : -1)).clamp(
                              0,
                              destinations.length - 1,
                            );
                        selectDestination(destinations[nextIndex]);
                      }
                    }
                  : null,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.depth != 0 || _remapping) return false;
                  if (notification is ScrollStartNotification &&
                      notification.dragDetails != null) {
                    _targetDestinationToken++;
                    if (!_backdropScrubbing.value) {
                      _backdropScrubbing.value = true;
                    }
                    if (!_scrubbing ||
                        _targetDestination != null ||
                        _animatingToTarget) {
                      setState(() {
                        _scrubbing = true;
                        _targetDestination = null;
                        _animatingToTarget = false;
                      });
                    }
                  } else if (notification is ScrollUpdateNotification ||
                      notification is ScrollEndNotification) {
                    final ended = notification is ScrollEndNotification;
                    if (ended && _backdropScrubbing.value) {
                      _backdropScrubbing.value = false;
                    }
                    if (navigation.hasClients &&
                        navigation.position.hasContentDimensions) {
                      final page = navigation.page?.round();
                      if (page != null &&
                          page >= 0 &&
                          page < destinations.length) {
                        final dest = destinations[page];
                        final settled =
                            ended || (navigation.page! - page).abs() < 0.001;
                        final target = _targetDestination;
                        if (target != null) {
                          if (dest == target && settled) {
                            setState(() {
                              _currentDestination = dest;
                              _targetDestination = null;
                              _animatingToTarget = false;
                              _scrubbing = false;
                            });
                          }
                        } else {
                          final clearScrub = ended && _scrubbing;
                          if (dest != _currentDestination ||
                              clearScrub ||
                              (ended && _animatingToTarget)) {
                            setState(() {
                              _currentDestination = dest;
                              if (clearScrub) _scrubbing = false;
                              if (ended) _animatingToTarget = false;
                            });
                          }
                        }
                      }
                    }
                  }
                  return false;
                },
                child: PageView(
                  key: const ValueKey('main-navigation-pager'),
                  controller: navigation,
                  allowImplicitScrolling: true,
                  scrollCacheExtent: const ScrollCacheExtent.viewport(3),
                  physics:
                      appearance.swipePages &&
                          !MediaQuery.disableAnimationsOf(context)
                      ? const PageScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  onPageChanged: (value) {
                    if (_remapping ||
                        value < 0 ||
                        value >= destinations.length) {
                      return;
                    }
                    final dest = destinations[value];
                    if (_targetDestination != null) {
                      return;
                    }
                    if (dest != _currentDestination) {
                      setState(() {
                        _currentDestination = dest;
                      });
                    }
                  },
                  children: [
                    for (var index = 0; index < destinations.length; index++)
                      RetainedNavigationPage(
                        key: ValueKey(
                          'navigation-page-${destinations[index].id}',
                        ),
                        controller: navigation,
                        index: index,
                        selected: currentIndex,
                        positionOverride: _remapping
                            ? currentIndex.toDouble()
                            : null,
                        child: MiuixScaffold(
                          key: ValueKey(
                            'main-page-scaffold-${destinations[index].id}',
                          ),
                          containerColor: Colors.transparent,
                          contentWindowInsets: EdgeInsets.fromLTRB(
                            dockInsets.left,
                            MediaQuery.paddingOf(context).top,
                            dockInsets.right,
                            dockInsets.bottom,
                          ),
                          topBar: navigationHeader(
                            destinations[index],
                            stored,
                            appearance,
                            hasUpdateBadge,
                          ),
                          content: (insets) => navigationPage(
                            destinations[index],
                            insets,
                            stored,
                            appearance,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
          bottomBar: AnimatedBuilder(
            animation: navigation,
            builder: (context, _) => GlassNavigation(
              items: navItems,
              selected: currentIndex,
              position: _resolvedNavigationPosition(currentIndex),
              onSelect: (index) => selectDestination(destinations[index]),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _headerActionsFor(
    AppDestination destination,
    AsyncValue<ScheduleData> stored,
    AppearanceSettings appearance,
    bool hasUpdateBadge,
  ) {
    final hasValue = stored.hasValue;
    final highContrast = AppVisualPolicy.of(context, appearance).highContrast;
    final canRunTeaching = _canRunTeachingDestination(destination);
    final isActive = _isDestinationActive(destination);
    final showSettingsBadge =
        hasUpdateBadge &&
        (destination == AppDestination.today ||
            destination == AppDestination.more);
    final key = (
      hasValue: hasValue,
      demo: demo,
      highContrast: highContrast,
      canRunTeaching: canRunTeaching,
      isActive: isActive,
      hasUpdateBadge: showSettingsBadge,
    );
    final cachedKey = _headerActionsKey[destination];
    if (cachedKey == key) {
      return _headerActions[destination]!;
    }
    final actions = <Widget>[
      if (hasValue && destination == AppDestination.schedule)
        Tooltip(
          message: '学期内找课',
          child: MiuixIconButton(
            key: const ValueKey('course-search-button'),
            minWidth: AppLayout.minTap,
            minHeight: AppLayout.minTap,
            onPressed: openScheduleSearch,
            child: const AppIcon(AppIcons.search),
          ),
        ),
      if (demo) TextButton(onPressed: _exitDemo, child: const Text('退出示例')),
      if (!demo &&
          hasValue &&
          (destination == AppDestination.today ||
              destination == AppDestination.schedule))
        Tooltip(
          message: '导入或刷新课表',
          child: MiuixIconButton(
            minWidth: AppLayout.minTap,
            minHeight: AppLayout.minTap,
            onPressed: openImport,
            child: const AppIcon(AppIcons.sync),
          ),
        ),
      if (!demo && destination == AppDestination.library) ...[
        Tooltip(
          message: '刷新座位或预约',
          child: MiuixIconButton(
            key: const ValueKey('library-refresh-button'),
            minWidth: AppLayout.minTap,
            minHeight: AppLayout.minTap,
            onPressed: _libraryTabController.refresh,
            child: const AppIcon(AppIcons.refresh),
          ),
        ),
        Tooltip(
          message: '打开学校预约网页',
          child: MiuixIconButton(
            key: const ValueKey('library-official-button'),
            minWidth: AppLayout.minTap,
            minHeight: AppLayout.minTap,
            onPressed: _libraryTabController.openOfficial,
            child: const AppIcon(AppIcons.globe),
          ),
        ),
      ],
      if (!demo && destination.isTeachingQuery)
        TeachingQueryRouteMenuAction(
          controller: _teachingTabControllers[destination]!,
          buttonKey: ValueKey('teaching-${destination.id}-route-menu'),
          visible: canRunTeaching,
          enabled: isActive,
        ),
      if (destination == AppDestination.today ||
          destination == AppDestination.more)
        Tooltip(
          message: showSettingsBadge ? '应用设置，有可用更新' : '应用设置',
          excludeFromSemantics: true,
          child: Semantics(
            container: true,
            excludeSemantics: true,
            button: true,
            enabled: true,
            label: showSettingsBadge ? '应用设置，有可用更新' : '应用设置',
            onTap: openAppSettings,
            child: MiuixIconButton(
              key: ValueKey('${destination.id}-settings-button'),
              minWidth: AppLayout.minTap,
              minHeight: AppLayout.minTap,
              onPressed: openAppSettings,
              child: AppUpdateBadgeIcon(
                icon: AppIcons.sliders,
                hasBadge: showSettingsBadge,
                badgeKey: ValueKey('${destination.id}-settings-update-badge'),
              ),
            ),
          ),
        ),
      if (destination.pin case final feature?) DockPinButton(feature),
      const SizedBox(width: 8),
    ];
    _headerActionsKey[destination] = key;
    _headerActions[destination] = actions;
    return actions;
  }

  // Reserve the B1 wordmark and both 48dp actions. At larger text sizes
  // the adaptive title gets its own line and the term stays in the page.
  bool get _inlineScheduleTerm =>
      !demo &&
      MediaQuery.sizeOf(context).width >= 360 &&
      MediaQuery.paddingOf(context).horizontal == 0 &&
      MediaQuery.textScalerOf(context).scale(AppType.label) == AppType.label;

  Widget navigationHeader(
    AppDestination destination,
    AsyncValue<ScheduleData> stored,
    AppearanceSettings appearance,
    bool hasUpdateBadge,
  ) {
    final actions = _headerActionsFor(
      destination,
      stored,
      appearance,
      hasUpdateBadge,
    );
    final schedule = destination == AppDestination.schedule;
    final data = schedule && _inlineScheduleTerm ? stored.value : null;
    final semester = data == null ? null : _coursesFor(data).semester;
    final headerActions = data != null && semester != null
        ? [
            SizedBox(
              // Reserve the two-character title, side insets and both actions.
              width: (MediaQuery.sizeOf(context).width - 244).clamp(
                116.0,
                168.0,
              ),
              child: ShellTermSelector(
                data: data,
                semester: semester,
                onChanged: selectTerm,
                compact: true,
              ),
            ),
            ...actions,
          ]
        : actions;
    return HeaderTintBuilder(
      scroll: scrollFor(destination),
      builder: (context, tint) => BackdropTransitionBuilder(
        builder: (context, suspended) {
          final opaque = AppVisualPolicy.of(context, appearance).opaque;
          final surface = Theme.of(context).colorScheme.surface;
          final behavior = _scrollBehaviors[destination]!;
          return AppAdaptiveTopBar(
            barKey: ValueKey('topbar-${destination.backdropTab}'),
            title: destination.title,
            artistic: destination.artisticTitle,
            inlineTitle: destination == AppDestination.more,
            inlineArtisticTitle:
                destination == AppDestination.today || schedule,
            active: _currentDestination == destination,
            routeAction:
                !demo &&
                destination.isTeachingQuery &&
                _canRunTeachingDestination(destination),
            color: !opaque && suspended
                ? surface.withValues(alpha: tint)
                : surface,
            scrollBehavior: behavior,
            blurred: !opaque && !suspended,
            blurTintAlpha: tint,
            actions: headerActions,
          );
        },
      ),
    );
  }

  Widget libraryTab(EdgeInsets insets) => LibrarySeatQueryPage(
    embedded: true,
    active: _isDestinationActive(AppDestination.library),
    demo: demo,
    onExitDemo: _exitDemo,
    reader: widget.libraryReader,
    scrollController: _pageControllers[AppDestination.library],
    contentInsets: insets,
    tabController: _libraryTabController,
  );

  Widget teachingExamTab(EdgeInsets insets) => TeachingExamPage(
    embedded: true,
    autoConnect: false,
    active: _isDestinationActive(AppDestination.exam),
    demo: demo,
    onExitDemo: _exitDemo,
    sessionFactory: widget.teachingExamSessionFactory,
    loginOpener: widget.teachingLoginOpener,
    officialPageBuilder: widget.teachingExamOfficialPageBuilder,
    scrollController: _pageControllers[AppDestination.exam],
    contentInsets: insets,
    tabController: _teachingTabControllers[AppDestination.exam],
  );

  Widget teachingGradeTab(EdgeInsets insets) => TeachingGradePage(
    embedded: true,
    autoConnect: false,
    active: _isDestinationActive(AppDestination.grade),
    demo: demo,
    onExitDemo: _exitDemo,
    sessionFactory: widget.teachingGradeSessionFactory,
    loginOpener: widget.teachingLoginOpener,
    officialPageBuilder: widget.teachingGradeOfficialPageBuilder,
    scrollController: _pageControllers[AppDestination.grade],
    contentInsets: insets,
    tabController: _teachingTabControllers[AppDestination.grade],
  );

  Widget teachingFitnessTab(EdgeInsets insets) => TeachingFitnessPage(
    embedded: true,
    autoConnect: false,
    active: _isDestinationActive(AppDestination.fitness),
    demo: demo,
    onExitDemo: _exitDemo,
    sessionFactory: widget.teachingFitnessSessionFactory,
    loginOpener: widget.teachingLoginOpener,
    officialPageBuilder: widget.teachingFitnessOfficialPageBuilder,
    scrollController: _pageControllers[AppDestination.fitness],
    contentInsets: insets,
    tabController: _teachingTabControllers[AppDestination.fitness],
  );

  Widget morePage(
    ScheduleData data,
    EdgeInsets insets,
    AppearanceSettings appearance,
  ) => MoreTabPage(
    data: data,
    insets: insets,
    appearance: appearance,
    scrollController: _pageControllers[AppDestination.more]!,
    selectedSemester: selectedSemester,
    busy: busy,
    demo: demo,
    onOpenLibraryPage: openLibraryPage,
    onOpenTeachingExam: openTeachingExam,
    onOpenTeachingGrade: openTeachingGrade,
    onOpenTeachingFitness: openTeachingFitness,
    onCampusLogin: openMoreCampusLogin,
    signedIn: !demo && _signedIn,
    onCampusLogout: _logoutCampus,
    onOpenImport: openImport,
    onImportClassroom: importClassroom,
  );

  Widget navigationPage(
    AppDestination destination,
    EdgeInsets insets,
    AsyncValue<ScheduleData> stored,
    AppearanceSettings appearance,
  ) => MiuixScrollBehaviorListener(
    key: ValueKey('scroll-page-${destination.id}'),
    behavior: _scrollBehaviors[destination]!,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: switch (destination) {
          AppDestination.library => libraryTab(insets),
          AppDestination.exam => teachingExamTab(insets),
          AppDestination.grade => teachingGradeTab(insets),
          AppDestination.fitness => teachingFitnessTab(insets),
          _ => stored.when(
            loading: () => const Center(
              child: CircularProgressIndicator(semanticsLabel: '正在读取本地课表'),
            ),
            error: (error, stack) => destination == AppDestination.more
                ? morePage(const ScheduleData(), insets, appearance)
                : ScheduleLoadErrorView(
                    onImport: openImport,
                    onRetry: () => ref.invalidate(scheduleProvider),
                    onRestoreBackup: () =>
                        ref.read(scheduleProvider.notifier).restoreBackup(),
                    onMessage: (text) {
                      if (mounted) message(text);
                    },
                  ),
            data: (saved) => demo
                ? Consumer(
                    builder: (context, ref, _) {
                      final data = ref.watch(_demoScheduleProvider);
                      return _schedulePage(
                        destination,
                        insets,
                        data,
                        appearance,
                      );
                    },
                  )
                : _schedulePage(destination, insets, saved, appearance),
          ),
        },
      ),
    ),
  );

  Widget _schedulePage(
    AppDestination destination,
    EdgeInsets insets,
    ScheduleData data,
    AppearanceSettings appearance,
  ) {
    if (destination == AppDestination.more) {
      return morePage(data, insets, appearance);
    }
    final (:semester, :courses) = _coursesFor(data);
    return courses.isEmpty
        ? ListView(
            key: PageStorageKey('empty-page-${destination.backdropTab}'),
            controller: _pageControllers[destination],
            padding: shellPagePadding(context, insets),
            children: [EmptySchedule(onImport: openImport, onDemo: startDemo)],
          )
        : destination == AppDestination.today
        ? TodayTabPage(
            data: data,
            courses: courses,
            semester: semester!,
            insets: insets,
            scrollController: _pageControllers[AppDestination.today]!,
            demo: demo,
            onSelectTerm: selectTerm,
          )
        : ValueListenableBuilder(
            valueListenable: _scheduleDate,
            builder: (context, date, child) => ScheduleTabPage(
              termInHeader: _inlineScheduleTerm,
              data: data,
              courses: courses,
              semester: semester!,
              insets: insets,
              weeklyController: _pageControllers[AppDestination.schedule]!,
              dayController: dayController,
              demo: demo,
              week: date.week,
              day: date.day,
              daily: daily,
              onSelectTerm: selectTerm,
              onSetDaily: (value) => setState(() => daily = value),
              onSelectWeek: _selectScheduleWeek,
              onSelectCurrentWeek: (week) {
                _scheduleDate.value = (
                  week: week,
                  day: ref.read(schoolClockProvider).weekday,
                );
              },
              onSelectDay: _selectScheduleDay,
              onOpenDay: (day) {
                _selectScheduleDay(day);
                setState(() => daily = true);
              },
            ),
          );
  }

  void selectDestination(AppDestination destination) {
    final index = _destinations.indexOf(destination);
    if (index < 0 || !navigation.hasClients) return;
    final atTargetPage =
        navigation.position.hasContentDimensions &&
        ((navigation.page ?? index.toDouble()) - index).abs() < 0.001;
    if (destination == _currentDestination &&
        _targetDestination == null &&
        !_animatingToTarget &&
        !_scrubbing &&
        !_remapping &&
        atTargetPage) {
      return;
    }
    if (_backdropScrubbing.value) {
      _backdropScrubbing.value = false;
    }
    ++_remapToken;
    final token = ++_targetDestinationToken;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() {
        _remapping = false;
        _scrubbing = false;
        _animatingToTarget = false;
        _targetDestination = null;
        _currentDestination = destination;
      });
      navigation.jumpToPage(index);
    } else {
      setState(() {
        _remapping = false;
        _scrubbing = false;
        _targetDestination = destination;
        _animatingToTarget = true;
      });
      unawaited(
        navigation
            .animateToPage(
              index,
              duration: navigationDuration,
              curve: navigationCurve,
            )
            .whenComplete(() {
              if (mounted &&
                  _targetDestinationToken == token &&
                  (_targetDestination == destination || _animatingToTarget)) {
                setState(() {
                  _currentDestination = destination;
                  _targetDestination = null;
                  _animatingToTarget = false;
                });
              }
            }),
      );
    }
  }
}
