import '../design/app_tokens.dart';
import 'visual_policy.dart';
import 'navigation_motion.dart';
import 'app_controls.dart';
import 'app_icon_controls.dart';
import 'app_icons.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_miuix/miuix.dart';
import '../application/schedule_controller.dart';
import '../application/appearance_controller.dart';
import '../data/demo_schedule.dart';
import '../data/classroom_library.dart';
import '../domain/schedule.dart';
import '../platform/library_seat_reader.dart';
import '../platform/campus_login_navigation.dart';
import 'campus_login_page.dart';
import 'course_widgets.dart';
import 'course_surface.dart';
import 'import_page.dart';
import 'library_seat_query_page.dart';
import 'week_grid.dart';
import 'weekday_tabs.dart';
import 'glass_navigation.dart';
import 'app_settings_page.dart';
import 'dock_customization_page.dart';
import 'classroom_import_page.dart';
import 'quiet_backdrop.dart';
import 'macintosh_hello_title.dart';
import 'today_focus.dart';
import 'today_quote_banner.dart';
import 'week_navigation.dart';
import 'schedule_sync_card.dart';
import 'schedule_search_page.dart';
import 'teaching_exam_page.dart';
import 'teaching_fitness_page.dart';
import 'teaching_grade_page.dart';
import 'teaching_query_view.dart';
import 'app_theme.dart';

enum AppDestination {
  today(id: 'today', title: '今日', backdropTab: 0, artisticTitle: true),
  schedule(id: 'schedule', title: '课表', backdropTab: 1, artisticTitle: true),
  library(id: 'library', title: '图书馆', backdropTab: 2, artisticTitle: true),
  exam(id: 'exam', title: '考试安排查询', backdropTab: 2, artisticTitle: false),
  grade(id: 'grade', title: '课程成绩查询', backdropTab: 2, artisticTitle: false),
  fitness(id: 'fitness', title: '体测成绩查询', backdropTab: 2, artisticTitle: false),
  more(id: 'more', title: '更多', backdropTab: 3, artisticTitle: false);

  const AppDestination({
    required this.id,
    required this.title,
    required this.backdropTab,
    required this.artisticTitle,
  });

  final String id;
  final String title;
  final int backdropTab;
  final bool artisticTitle;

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
  final extra = switch (pinned) {
    PinnedDockFeature.none => null,
    PinnedDockFeature.library => AppDestination.library,
    PinnedDockFeature.exam => AppDestination.exam,
    PinnedDockFeature.grade => AppDestination.grade,
    PinnedDockFeature.fitness => AppDestination.fitness,
  };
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
  List<AppDestination> _destinations = _destinationsFor(PinnedDockFeature.none);
  AppDestination _currentDestination = AppDestination.today;
  AppDestination? _targetDestination;
  int _targetDestinationToken = 0;
  int _remapToken = 0;
  bool _remapping = false;
  bool _scrubbing = false;
  bool _animatingToTarget = false;
  bool _openingSettings = false, _openingDockManager = false;
  int week = 0, day = schoolNow().weekday;
  bool daily = false, demo = false, busy = false;
  double tabDrag = 0, _dockBottomInset = 0;
  final _backdropScrubbing = ValueNotifier<bool>(false);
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
  ScrollController scrollFor(AppDestination destination) =>
      destination == AppDestination.schedule && daily
      ? dayController
      : _pageControllers[destination]!;
  int get _currentIndex => _destinations
      .indexOf(_currentDestination)
      .clamp(0, _destinations.length - 1);
  String? selectedSemester;
  DateTime now = schoolNow();
  late final Timer ticker;
  final classroomLibrary = ClassroomLibrary.shared;
  Set<String> recordingKeys = {};
  Timer? badgeTimer;
  int badgeTicket = 0, badgeRevision = 0;
  bool hasRecordings(Course course) =>
      !demo && recordingKeys.contains(ClassroomLibrary.key(course));
  void refreshRecordingBadges() {
    badgeTimer?.cancel();
    final ticket = ++badgeTicket;
    if (badgeRevision != classroomLibrary.revision) {
      badgeRevision = classroomLibrary.revision;
      if (mounted) setState(() => recordingKeys = {});
    }
    badgeTimer = Timer(const Duration(milliseconds: 150), () async {
      if (!mounted || ticket != badgeTicket) return;
      final saved = ref.read(scheduleProvider);
      if (!saved.hasValue) return;
      try {
        final availability = await classroomLibrary.availability(
          saved.requireValue.courses,
        );
        if (mounted && ticket == badgeTicket) {
          setState(
            () => recordingKeys = availability.entries
                .where(
                  (entry) => entry.value == RecordingAvailability.available,
                )
                .map((entry) => entry.key)
                .toSet(),
          );
        }
      } catch (_) {
        if (mounted && ticket == badgeTicket) {
          setState(() => recordingKeys = {});
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _destinations = _destinationsFor(
      ref.read(currentAppearanceProvider).pinnedDockFeature,
    );
    WidgetsBinding.instance.addObserver(this);
    classroomLibrary.changes.addListener(refreshRecordingBadges);
    ref.listenManual(scheduleProvider, (_, next) {
      if (next.hasValue) refreshRecordingBadges();
    }, fireImmediately: true);
    ref.listenManual(currentAppearanceProvider, (_, next) {
      _syncDestinations(next.pinnedDockFeature, inBuild: false);
    });
    ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => now = schoolNow());
    });
  }

  @override
  void dispose() {
    ticker.cancel();
    _backdropScrubbing.dispose();
    navigation.dispose();
    dayController.dispose();
    _libraryTabController.dispose();
    for (final controller in _teachingTabControllers.values) {
      controller.dispose();
    }
    badgeTicket++;
    badgeTimer?.cancel();
    classroomLibrary.changes.removeListener(refreshRecordingBadges);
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

  void _syncDestinations(PinnedDockFeature pinned, {required bool inBuild}) {
    final nextDestinations = _destinationsFor(pinned);
    final same =
        nextDestinations.length == _destinations.length &&
        [
          for (var i = 0; i < nextDestinations.length; i++)
            nextDestinations[i] == _destinations[i],
        ].every((match) => match);
    if (same) return;

    final removedDestinations = [
      for (final destination in _destinations)
        if (!nextDestinations.contains(destination)) destination,
    ];
    final desired = _targetDestination ?? _currentDestination;
    final nextCurrent = nextDestinations.contains(desired)
        ? desired
        : AppDestination.more;

    _destinations = nextDestinations;
    _currentDestination = nextCurrent;
    _targetDestination = null;
    _animatingToTarget = false;
    _scrubbing = false;
    _remapping = true;
    ++_targetDestinationToken;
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

    if (!inBuild && mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshRecordingBadges();
      setState(() => now = schoolNow());
    }
  }

  void message(String text, {bool success = false}) => showAppNotice(
    context,
    text,
    success: success,
    bottomInset: (_dockBottomInset - MediaQuery.paddingOf(context).bottom)
        .clamp(0.0, 200.0),
  );
  void selectTerm(String? value) => setState(() {
    selectedSemester = value;
    week = 0;
  });
  void _exitDemo() => setState(() {
    demo = false;
    week = 0;
    selectedSemester = null;
  });
  void startDemo() => setState(() {
    demo = true;
    selectedSemester = null;
    week = 0;
  });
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
    final semester = data.semesters.contains(selectedSemester)
        ? selectedSemester
        : data.semesters.firstOrNull;
    await openClassroomImport(
      context,
      data.courses.where((c) => c.semester == semester).toList(),
    );
  }

  void openScheduleSearch() {
    final demoData = demo ? demoSchedule(now) : null;
    final data = demoData ?? ref.read(scheduleProvider).value;
    if (data == null) return;
    final semester = data.semesters.contains(selectedSemester)
        ? selectedSemester
        : data.semesters.firstOrNull;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScheduleSearchPage(
          semester: semester,
          demoData: demoData,
          hasRecordings: hasRecordings,
          onImport: openImport,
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

  Future<void> openDockCustomization() async {
    if (_openingDockManager) return;
    _openingDockManager = true;
    try {
      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
      final saved = await Navigator.of(context).push<PinnedDockFeature?>(
        MaterialPageRoute<PinnedDockFeature?>(
          builder: (_) => const DockCustomizationPage(),
        ),
      );
      if (!mounted || saved == null) return;
      if (_destinations.contains(AppDestination.more) &&
          _currentDestination != AppDestination.more) {
        selectDestination(AppDestination.more);
      }
      final pinnedItem = GlassNavigation.pinnedItemFor(saved);
      message(
        pinnedItem != null
            ? '已将「${pinnedItem.label}」固定到底栏（4 席）'
            : '已移除底栏常用入口，恢复 3 席',
        success: true,
      );
    } finally {
      _openingDockManager = false;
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

  Future<bool> confirm(String title, String detail) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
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
  Widget build(BuildContext context) {
    final stored = ref.watch(scheduleProvider);
    final appearance = ref.watch(currentAppearanceProvider);
    _syncDestinations(appearance.pinnedDockFeature, inBuild: true);
    final currentIndex = _currentIndex;
    return Scaffold(
      body: QuietBackdrop(
        tab: (_targetDestination ?? _currentDestination).backdropTab,
        pageTabs: [
          for (final destination in _destinations) destination.backdropTab,
        ],
        positionListenable: navigation,
        positionResolver: () => _resolvedNavigationPosition(currentIndex),
        scrubActiveListenable: _backdropScrubbing,
        child: MiuixScaffold(
          containerColor: Colors.transparent,
          content: (dockInsets) {
            _dockBottomInset = dockInsets.bottom;
            return GestureDetector(
              onHorizontalDragStart:
                  appearance.swipePages &&
                      MediaQuery.disableAnimationsOf(context)
                  ? (_) => tabDrag = 0
                  : null,
              onHorizontalDragUpdate:
                  appearance.swipePages &&
                      MediaQuery.disableAnimationsOf(context)
                  ? (event) => tabDrag += event.delta.dx
                  : null,
              onHorizontalDragEnd:
                  appearance.swipePages &&
                      MediaQuery.disableAnimationsOf(context)
                  ? (event) {
                      final velocity = event.primaryVelocity ?? 0;
                      if (tabDrag.abs() > 64 || velocity.abs() > 450) {
                        final direction = tabDrag.abs() > 16
                            ? tabDrag
                            : velocity;
                        final nextIndex =
                            (currentIndex + (direction < 0 ? 1 : -1)).clamp(
                              0,
                              _destinations.length - 1,
                            );
                        selectDestination(_destinations[nextIndex]);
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
                          page < _destinations.length) {
                        final dest = _destinations[page];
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
                        value >= _destinations.length) {
                      return;
                    }
                    final dest = _destinations[value];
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
                    for (var index = 0; index < _destinations.length; index++)
                      RetainedNavigationPage(
                        key: ValueKey(
                          'navigation-page-${_destinations[index].id}',
                        ),
                        controller: navigation,
                        index: index,
                        selected: currentIndex,
                        positionOverride: _remapping
                            ? currentIndex.toDouble()
                            : null,
                        child: MiuixScaffold(
                          key: ValueKey(
                            'main-page-scaffold-${_destinations[index].id}',
                          ),
                          containerColor: Colors.transparent,
                          contentWindowInsets: EdgeInsets.fromLTRB(
                            dockInsets.left,
                            MediaQuery.paddingOf(context).top,
                            dockInsets.right,
                            dockInsets.bottom,
                          ),
                          topBar: navigationHeader(
                            _destinations[index],
                            stored,
                            appearance,
                          ),
                          content: (insets) => navigationPage(
                            _destinations[index],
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
              items: [
                for (final destination in _destinations) destination.navItem,
              ],
              selected: currentIndex,
              position: _resolvedNavigationPosition(currentIndex),
              onSelect: (index) => selectDestination(_destinations[index]),
            ),
          ),
        ),
      ),
    );
  }

  Widget navigationHeader(
    AppDestination destination,
    AsyncValue<ScheduleData> stored,
    AppearanceSettings appearance,
  ) => ListenableBuilder(
    listenable: scrollFor(destination),
    builder: (context, _) => BackdropTransitionBuilder(
      builder: (context, suspended) {
        final opaque = AppVisualPolicy.of(context, appearance).opaque;
        final scroll = scrollFor(destination);
        final tint = AppHeader.tint(
          scroll.hasClients ? scroll.positions.last.pixels : 0,
        );
        final surface = Theme.of(context).colorScheme.surface;
        final behavior = _scrollBehaviors[destination]!;
        final topBar = MiuixTopAppBar(
          key: ValueKey('topbar-${destination.backdropTab}'),
          title: destination.title,
          largeTitleColor: destination.artisticTitle
              ? Colors.transparent
              : null,
          color: !opaque && suspended
              ? surface.withValues(alpha: tint)
              : surface,
          scrollBehavior: behavior,
          blurred: !opaque && !suspended,
          blurRadius: AppHeader.blur,
          blurTintAlpha: tint,
          actions: [
            if (stored.hasValue && destination == AppDestination.schedule)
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
            if (demo)
              TextButton(onPressed: _exitDemo, child: const Text('退出示例')),
            if (!demo &&
                stored.hasValue &&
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
            if (!demo &&
                stored.hasValue &&
                destination == AppDestination.schedule)
              Tooltip(
                message: '统一导入录播',
                child: MiuixIconButton(
                  key: const ValueKey('classroom-import-button'),
                  minWidth: AppLayout.minTap,
                  minHeight: AppLayout.minTap,
                  onPressed: importClassroom,
                  child: const AppIcon(AppIcons.mediaLibrary),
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
                highContrast: AppVisualPolicy.of(
                  context,
                  appearance,
                ).highContrast,
                visible: _canRunTeachingDestination(destination),
                enabled: _isDestinationActive(destination),
              ),
            if (destination == AppDestination.today ||
                destination == AppDestination.more)
              Tooltip(
                message: '应用设置',
                child: MiuixIconButton(
                  key: ValueKey('${destination.id}-settings-button'),
                  minWidth: AppLayout.minTap,
                  minHeight: AppLayout.minTap,
                  onPressed: openAppSettings,
                  child: const AppIcon(AppIcons.sliders),
                ),
              ),
            const SizedBox(width: 8),
          ],
        );
        if (!destination.artisticTitle) return topBar;
        final miuixTheme = MiuixTheme.of(context);
        return Stack(
          fit: StackFit.passthrough,
          children: [
            MiuixTheme(
              data: miuixTheme.copyWith(
                textStyles: miuixTheme.textStyles.copy(
                  title1: miuixTheme.textStyles.title1.copyWith(
                    fontSize: AppType.artisticHeader,
                    height: 1.16,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              child: topBar,
            ),
            Positioned.fill(
              child: MacintoshHelloHeaderOverlay(
                text: destination.title,
                scrollBehavior: behavior,
                active: _currentDestination == destination,
              ),
            ),
          ],
        );
      },
    ),
  );

  EdgeInsets pagePadding(
    EdgeInsets insets, {
    double horizontal = AppLayout.pageInset,
  }) => EdgeInsets.fromLTRB(
    horizontal + insets.left,
    insets.top + AppSpace.md,
    horizontal + insets.right,
    insets.bottom + AppSpace.xxl,
  );

  Widget demoNotice() => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.lg),
    child: Text(
      '合成示例，仅用于体验界面，不是本人课表',
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget termSelector(ScheduleData data, String semester) =>
      DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: semester,
          isExpanded: true,
          icon: const AppIcon(AppIcons.chevronDown),
          items: data.semesters
              .map(
                (s) => DropdownMenuItem(
                  value: s,
                  child: Text(
                    '$s 学期',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              )
              .toList(),
          onChanged: selectTerm,
        ),
      );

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
                : Padding(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          '本地课表暂时无法读取，原文件已保留。重新导入成功后将替换无法读取的课表；也可在更多操作中恢复备份。',
                        ),
                        const SizedBox(height: 16),
                        MiuixButton(
                          colors: MiuixButtonDefaults.buttonColorsPrimary(
                            context,
                          ),
                          onPressed: openImport,
                          child: const Text('重新导入'),
                        ),
                        PopupMenuButton<String>(
                          tooltip: '更多恢复操作',
                          onSelected: (action) async {
                            if (action == 'retry') {
                              ref.invalidate(scheduleProvider);
                              return;
                            }
                            if (!await confirm(
                              '恢复备份',
                              '将使用上一份有效备份替换当前课表，原文件仍保留。',
                            )) {
                              return;
                            }
                            try {
                              await ref
                                  .read(scheduleProvider.notifier)
                                  .restoreBackup();
                              if (mounted) message('已恢复备份课表');
                            } catch (_) {
                              if (mounted) {
                                message('没有可恢复的备份，或恢复未成功。原文件已保留，请重新导入。');
                              }
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'backup', child: Text('恢复备份')),
                            PopupMenuItem(value: 'retry', child: Text('重新读取')),
                          ],
                          child: const Padding(
                            padding: EdgeInsets.all(AppSpace.lg),
                            child: Text('更多操作'),
                          ),
                        ),
                      ],
                    ),
                  ),
            data: (saved) {
              final data = demo ? demoSchedule(now) : saved;
              final semester = data.semesters.contains(selectedSemester)
                  ? selectedSemester
                  : data.semesters.firstOrNull;
              final courses = data.courses
                  .where((c) => c.semester == semester)
                  .toList();
              return destination == AppDestination.more
                  ? morePage(data, insets, appearance)
                  : courses.isEmpty
                  ? ListView(
                      key: PageStorageKey(
                        'empty-page-${destination.backdropTab}',
                      ),
                      controller: _pageControllers[destination],
                      padding: pagePadding(insets),
                      children: [
                        EmptySchedule(onImport: openImport, onDemo: startDemo),
                      ],
                    )
                  : destination == AppDestination.today
                  ? home(data, courses, semester!, insets)
                  : timetable(data, courses, semester!, insets);
            },
          ),
        },
      ),
    ),
  );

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

  Widget home(
    ScheduleData data,
    List<Course> courses,
    String semester,
    EdgeInsets insets,
  ) {
    final today = occurrencesOn(courses, now);
    final next = nextOccurrences(courses, now).firstOrNull;
    final current = today.where((e) => e.activeAt(now)).length;
    final teachingWeek = courses.first.weekAt(now);
    final maxWeek = courses
        .map((c) => c.maxWeek)
        .reduce((a, b) => a > b ? a : b);
    final colors = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('today-page'),
      controller: _pageControllers[AppDestination.today],
      padding: pagePadding(insets),
      children: [
        if (demo) demoNotice(),
        const TodayQuoteBanner(),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${shortDate(now)}，星期${weekdays[now.weekday - 1]}',
              style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                color: colors.onSurfaceVariant,
                fontFeatures: tabularTime,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.control,
                vertical: AppSpace.xs,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.inset),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                teachingWeek >= 1 && teachingWeek <= maxWeek
                    ? '第 $teachingWeek 教学周'
                    : '非教学周',
                style: TextStyle(
                  fontSize: AppType.caption,
                  color: colors.onSurfaceVariant,
                  fontFeatures: tabularTime,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        termSelector(data, semester),
        const SizedBox(height: 16),
        if (next != null)
          FocusCourseCard(event: next, now: now, overlaps: current)
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: Text(
              '这个学期没有后续课程了',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        const SizedBox(height: 32),
        Row(
          children: [
            Expanded(
              child: Text(
                '今天的安排',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Text('${today.map((e) => e.course.id).toSet().length} 门课'),
          ],
        ),
        const SizedBox(height: 16),
        if (today.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.xl),
            child: Text('今天没有排课，留一点时间给自己。'),
          ),
        TodayCourseTimeline(
          events: today,
          now: now,
          hasRecordings: hasRecordings,
        ),
        const SizedBox(height: 16),
        Text(
          data.isDemo
              ? '所有课程均为合成示例'
              : '已保存到本机 · 本学期${data.lastImportFor(semester) == null ? '更新时间未知' : '更新于 ${schoolTimestamp(data.lastImportFor(semester)!)}'}',
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget timetable(
    ScheduleData data,
    List<Course> courses,
    String semester,
    EdgeInsets insets,
  ) {
    final first = courses.first;
    final maximum = courses
        .map((c) => c.maxWeek)
        .reduce((a, b) => a > b ? a : b);
    final currentWeek = first.weekAt(now);
    final selectedWeek = (week == 0 || week > maximum ? currentWeek : week)
        .clamp(1, maximum);
    final monday = calendarAdd(first.termStart, (selectedWeek - 1) * 7);
    final selectedDate = calendarAdd(monday, day - 1);
    final events = occurrencesOn(courses, selectedDate);
    final header = <Widget>[
      if (demo) demoNotice(),
      Row(
        children: [
          Expanded(child: termSelector(data, semester)),
          const SizedBox(width: 8),
          ScheduleModeSwitch(
            daily: daily,
            onChanged: (value) => setState(() => daily = value),
          ),
        ],
      ),
      WeekNavigation(
        week: selectedWeek,
        range:
            '${monday.month}/${monday.day} – ${calendarAdd(monday, 6).month}/${calendarAdd(monday, 6).day}',
        isCurrent: selectedWeek == currentWeek,
        onPrevious: selectedWeek > 1
            ? () => setState(() => week = selectedWeek - 1)
            : null,
        onNext: selectedWeek < maximum
            ? () => setState(() => week = selectedWeek + 1)
            : null,
        onCurrent: () => setState(() {
          week = currentWeek.clamp(1, maximum);
          day = now.weekday;
        }),
      ),
      if (currentWeek < 1 || currentWeek > maximum)
        const Padding(
          padding: EdgeInsets.only(top: AppSpace.sm),
          child: Text('当前日期不在已导入的教学周范围内'),
        ),
    ];
    final dailyView = ListView(
      key: const PageStorageKey('timetable-day-page'),
      controller: dayController,
      padding: pagePadding(insets),
      children: [
        ...header,
        const SizedBox(height: 16),
        WeekdayTabs(
          day: day,
          onSelected: (value) => setState(() => day = value),
        ),
        const SizedBox(height: 24),
        ScheduleContentTransition(
          order:
              selectedDate.millisecondsSinceEpoch ~/
              Duration.millisecondsPerDay,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: Text('这一天没有排课')),
                ),
              ...scheduleDayCourseRows(
                events,
                now: now,
                hasRecordings: hasRecordings,
              ),
            ],
          ),
        ),
      ],
    );

    final padding = pagePadding(insets, horizontal: 8);
    final weeklyView = CustomScrollView(
      key: const PageStorageKey('timetable-page'),
      controller: _pageControllers[AppDestination.schedule],
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            padding.left + AppSpace.sm,
            padding.top,
            padding.right + AppSpace.sm,
            AppSpace.xs,
          ),
          sliver: SliverList.list(children: header),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) {
            // Fit the whole teaching day above the glass dock on normal phones.
            // Large text/short viewports may scroll vertically, never horizontally.
            final available =
                constraints.viewportMainAxisExtent -
                constraints.precedingScrollExtent -
                padding.bottom;
            final height = available < WeekGrid.minimumHeight(context)
                ? WeekGrid.minimumHeight(context)
                : available;
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(
                padding.left,
                0,
                padding.right,
                padding.bottom,
              ),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: height,
                  child: ScheduleContentTransition(
                    order:
                        monday.millisecondsSinceEpoch ~/
                        Duration.millisecondsPerDay,
                    child: WeekGrid(
                      courses: courses,
                      hasRecordings: hasRecordings,
                      monday: monday,
                      today: now,
                      onSelectDay: (value) => setState(() {
                        day = value;
                        daily = true;
                      }),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
    return ScheduleModeTransition(
      daily: daily,
      weekly: weeklyView,
      dailyView: dailyView,
    );
  }

  Widget morePage(
    ScheduleData data,
    EdgeInsets insets,
    AppearanceSettings appearance,
  ) {
    final colors = Theme.of(context).colorScheme;
    final semester = data.semesters.contains(selectedSemester)
        ? selectedSemester
        : data.semesters.firstOrNull;
    final pinned = appearance.pinnedDockFeature;
    final pinnedItem = GlassNavigation.pinnedItemFor(pinned);
    final accountEnabled = !busy && !demo;
    return FocusTraversalGroup(
      child: CustomScrollView(
        key: const PageStorageKey('more-page'),
        controller: _pageControllers[AppDestination.more],
        slivers: [
          // The externally painted bar must count as viewport obstruction.
          PinnedHeaderSliver(child: SizedBox(height: insets.top)),
          SliverPadding(
            padding: pagePadding(insets.copyWith(top: 0)),
            sliver: SliverList.list(
              children: [
                sectionLabel('底栏定制'),
                QuietCard(
                  key: const ValueKey('more-dock-customization-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: AppArrowPreference(
                    key: const ValueKey('more-dock-customization'),
                    title: '底栏常用入口',
                    summary: pinnedItem != null
                        ? '当前 4 席 · 已固定「${pinnedItem.label}」，点击更换或移除'
                        : '当前 3 席 · 可选 1 项固定到「课表」与「更多」之间',
                    startAction: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: AppIcon(
                        AppIcons.dock,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                    onClick: openDockCustomization,
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                sectionLabel('校园服务与教务查询'),
                QuietCard(
                  key: const ValueKey('teaching-exam-entry-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      AppArrowPreference(
                        key: const ValueKey('more-library-seat'),
                        title: '图书馆座位预约',
                        summary: demo
                            ? '退出示例后可预约图书馆座位'
                            : pinned == PinnedDockFeature.library
                            ? '已固定到底栏「图书馆」，仍可在此打开独立页'
                            : '选座与我的预约 · 需校园网直连',
                        startAction: const AppIcon(AppIcons.book),
                        enabled: accountEnabled,
                        onClick: openLibraryPage,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('settings-teaching-exam'),
                        title: '考试安排查询',
                        summary: demo
                            ? '退出示例后可查询本人考试安排'
                            : pinned == PinnedDockFeature.exam
                            ? '已固定到底栏「考试」，仍可在此打开独立页'
                            : '查看本科教务系统考试安排',
                        startAction: const AppIcon(AppIcons.calendarWeek),
                        enabled: accountEnabled,
                        onClick: openTeachingExam,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('settings-teaching-grade'),
                        title: '课程成绩查询',
                        summary: demo
                            ? '退出示例后可查询本人课程成绩'
                            : pinned == PinnedDockFeature.grade
                            ? '已固定到底栏「成绩」，仍可在此打开独立页'
                            : '查看本科教务系统课程成绩',
                        startAction: const AppIcon(AppIcons.book),
                        enabled: accountEnabled,
                        onClick: openTeachingGrade,
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: AppSpace.comfortable,
                        endIndent: AppSpace.comfortable,
                        color: colors.outlineVariant,
                      ),
                      AppArrowPreference(
                        key: const ValueKey('settings-teaching-fitness'),
                        title: '体测成绩查询',
                        summary: demo
                            ? '退出示例后可查询本人体测成绩'
                            : pinned == PinnedDockFeature.fitness
                            ? '已固定到底栏「体测」，仍可在此打开独立页'
                            : '查看本科教务系统体测成绩',
                        startAction: const AppIcon(AppIcons.clock),
                        enabled: accountEnabled,
                        onClick: openTeachingFitness,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                sectionLabel('账号与课表维护'),
                QuietCard(
                  key: const ValueKey('more-campus-account-card'),
                  cornerRadius: AppRadius.card,
                  insideMargin: EdgeInsets.zero,
                  child: AppArrowPreference(
                    key: const ValueKey('more-campus-login'),
                    title: '登录校园账号',
                    summary: demo
                        ? '退出示例后可通过学校官方页面登录'
                        : '北京中医药大学统一身份认证 · 官方页面登录',
                    enabled: accountEnabled,
                    startAction: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: AppIcon(
                        AppIcons.globe,
                        size: 20,
                        color: accountEnabled
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    onClick: () => runAction(() async {
                      final opened = await openCampusLogin(
                        context,
                        target: CampusLoginTarget.teaching,
                        reason: '登录后返回更多',
                      );
                      if (mounted && opened) {
                        message('校园账号登录成功，教务系统已可访问', success: true);
                      }
                    }),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                ScheduleSyncCard(
                  semester: semester,
                  updated: semester == null
                      ? null
                      : data.lastImportFor(semester),
                  demo: demo,
                  onImport: busy ? null : openImport,
                  footer: AppArrowPreference(
                    key: const ValueKey('settings-import-recordings'),
                    title: '导入本学期录播',
                    summary: demo
                        ? '退出示例后可导入本学期录播'
                        : data.courses.isEmpty
                        ? '请先导入本学期课表'
                        : '汇总当前学期课程的轻新课堂录播',
                    startAction: const AppIcon(AppIcons.mediaLibrary),
                    enabled: !busy && !demo && data.courses.isNotEmpty,
                    onClick: importClassroom,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(left: AppSpace.sm, bottom: AppSpace.md),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
