import '../../design/app_tokens.dart';
import '../common/visual_policy.dart';
import '../common/navigation_motion.dart';
import '../common/app_controls.dart';
import '../common/app_icons.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_miuix/miuix.dart';
import '../../application/schedule_controller.dart';
import '../../application/recording_badge_provider.dart';
import '../../application/appearance_controller.dart';
import '../../data/demo_schedule.dart';
import '../../data/classroom_library.dart';
import '../../domain/schedule.dart';
import '../../platform/library_seat_reader.dart';
import '../../platform/campus_login_navigation.dart';
import '../auth/campus_login_page.dart';
import '../schedule/course_widgets.dart';
import '../schedule/import_page.dart';
import 'more_tab_page.dart';
import 'schedule_tab_page.dart';
import 'shell_common.dart';
import 'today_tab_page.dart';
import '../library/library_seat_query_page.dart';
import 'glass_navigation.dart';
import '../settings/app_settings_page.dart';
import 'dock_customization_page.dart';
import '../classroom/classroom_import_page.dart';
import '../common/quiet_backdrop.dart';
import '../common/macintosh_hello_title.dart';
import '../schedule/schedule_search_page.dart';
import '../teaching/teaching_exam_page.dart';
import '../teaching/teaching_fitness_page.dart';
import '../teaching/teaching_grade_page.dart';
import '../teaching/teaching_query_view.dart';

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
  Set<String> get recordingKeys => ref.read(recordingBadgeKeysProvider);
  bool hasRecordings(Course course) =>
      !demo && recordingKeys.contains(ClassroomLibrary.key(course));

  @override
  void initState() {
    super.initState();
    _destinations = _destinationsFor(
      ref.read(currentAppearanceProvider).pinnedDockFeature,
    );
    WidgetsBinding.instance.addObserver(this);
    // Keep badge refresh active while a pushed route covers the shell.
    ref.listenManual(recordingBadgeKeysProvider, (_, _) {
      if (mounted) setState(() {});
    });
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
      ref.read(recordingBadgeKeysProvider.notifier).refresh();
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

  Future<void> openMoreCampusLogin() => runAction(() async {
    final opened = await openCampusLogin(
      context,
      target: CampusLoginTarget.teaching,
      reason: '登录后返回更多',
    );
    if (mounted && opened) {
      message('校园账号登录成功，教务系统已可访问', success: true);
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
    onOpenDockCustomization: openDockCustomization,
    onOpenLibraryPage: openLibraryPage,
    onOpenTeachingExam: openTeachingExam,
    onOpenTeachingGrade: openTeachingGrade,
    onOpenTeachingFitness: openTeachingFitness,
    onCampusLogin: openMoreCampusLogin,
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
                      padding: shellPagePadding(insets),
                      children: [
                        EmptySchedule(onImport: openImport, onDemo: startDemo),
                      ],
                    )
                  : destination == AppDestination.today
                  ? TodayTabPage(
                      data: data,
                      courses: courses,
                      semester: semester!,
                      insets: insets,
                      scrollController: _pageControllers[AppDestination.today]!,
                      now: now,
                      demo: demo,
                      onSelectTerm: selectTerm,
                      hasRecordings: hasRecordings,
                    )
                  : ScheduleTabPage(
                      data: data,
                      courses: courses,
                      semester: semester!,
                      insets: insets,
                      weeklyController: _pageControllers[AppDestination.schedule]!,
                      dayController: dayController,
                      now: now,
                      demo: demo,
                      week: week,
                      day: day,
                      daily: daily,
                      onSelectTerm: selectTerm,
                      onSetDaily: (value) => setState(() => daily = value),
                      onSelectWeek: (value) => setState(() => week = value),
                      onSelectCurrentWeek: (currentWeek) => setState(() {
                        week = currentWeek;
                        day = now.weekday;
                      }),
                      onSelectDay: (value) => setState(() => day = value),
                      onOpenDay: (value) => setState(() {
                        day = value;
                        daily = true;
                      }),
                      hasRecordings: hasRecordings,
                    );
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
}
