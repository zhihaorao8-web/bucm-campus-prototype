import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/recording_badge_provider.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/schedule_repository.dart';
import 'support/memory_appearance.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';
import 'package:campus_schedule/ui/schedule/week_grid.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/shell/school_clock.dart';
import 'package:campus_schedule/main.dart';
import 'schedule_test.dart' show sample;

void main() {
  const debounce = Duration(milliseconds: 150);
  final course = sample();
  final key = ClassroomLibrary.key(course);
  final available = {key: RecordingAvailability.available};

  ProviderContainer listenToBadges(_TestLibrary library) {
    final container = ProviderContainer.test(
      overrides: [
        classroomLibraryProvider.overrideWithValue(library),
        repositoryProvider.overrideWithValue(_TestScheduleRepository(course)),
      ],
    );
    final subscription = container.listen(
      recordingBadgeKeysProvider,
      (_, _) {},
    );
    addTearDown(library.changes.dispose);
    addTearDown(subscription.close);
    return container;
  }

  testWidgets('loads badges and reacts to library and schedule changes', (
    tester,
  ) async {
    final library = _TestLibrary();
    library.read = () async => {
      ...available,
      'empty': RecordingAvailability.empty,
      'unpublished': RecordingAvailability.unpublished,
    };
    final container = listenToBadges(library);
    expect(container.read(recordingBadgeKeysProvider), isEmpty);
    await tester.pump();
    await tester.pump(debounce);
    expect(library.requests, [
      [course],
    ]);
    expect(container.read(recordingBadgeKeysProvider), {key});

    library.read = () async => {};
    library.notifyChange();
    await tester.pump(debounce);
    expect(library.requests, hasLength(2));
    expect(container.read(recordingBadgeKeysProvider), isEmpty);

    await container.read(scheduleProvider.notifier).clear();
    await tester.pump(debounce);
    expect(library.requests, hasLength(3));
    expect(library.requests.last, isEmpty);
  });

  testWidgets('coalesces change notifications and explicit refreshes', (
    tester,
  ) async {
    final library = _TestLibrary()..read = () async => available;
    final container = listenToBadges(library);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    library.notifyChange();
    await tester.pump(const Duration(milliseconds: 100));
    container.read(recordingBadgeKeysProvider.notifier).refresh();
    await tester.pump(const Duration(milliseconds: 149));
    expect(library.requests, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(library.requests, hasLength(1));
    expect(container.read(recordingBadgeKeysProvider), {key});
  });

  testWidgets(
    'revision change clears immediately and discards in-flight keys',
    (tester) async {
      final library = _TestLibrary()..read = () async => available;
      final container = listenToBadges(library);
      await tester.pump();
      await tester.pump(debounce);
      expect(container.read(recordingBadgeKeysProvider), {key});

      final stale = Completer<Map<String, RecordingAvailability>>();
      library.read = () => stale.future;
      library.notifyChange();
      await tester.pump(debounce);
      expect(library.requests, hasLength(2));
      final cleared = library.clear();
      expect(library.revision, 1);
      expect(container.read(recordingBadgeKeysProvider), isEmpty);
      await cleared;
      stale.complete(available);
      library.read = () async => {};
      await tester.pump();
      expect(container.read(recordingBadgeKeysProvider), isEmpty);
      expect(library.requests, hasLength(2));
      await tester.pump(debounce);
      expect(library.requests, hasLength(3));
      expect(container.read(recordingBadgeKeysProvider), isEmpty);
    },
  );

  testWidgets('availability errors fall back to empty badges', (tester) async {
    final library = _TestLibrary()..read = () async => available;
    final container = listenToBadges(library);
    await tester.pump();
    await tester.pump(debounce);
    expect(container.read(recordingBadgeKeysProvider), {key});
    library.read = () async => throw const FormatException();
    library.notifyChange();
    await tester.pump(debounce);
    expect(container.read(recordingBadgeKeysProvider), isEmpty);
  });

  testWidgets(
    'disposal detaches listener and cancels pending and in-flight work',
    (tester) async {
      final inFlight = Completer<Map<String, RecordingAvailability>>();
      final library = _TestLibrary()..read = () => inFlight.future;
      final container = listenToBadges(library);
      await tester.pump();
      await tester.pump(debounce);
      expect(library.requests, hasLength(1));
      library.notifyChange();
      expect(library.changes.hasActiveListeners, isTrue);
      container.dispose();
      expect(library.changes.hasActiveListeners, isFalse);
      inFlight.complete(available);
      library.notifyChange();
      await tester.pump(debounce);
      expect(library.requests, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  Finder recordingIcon() => find.byWidgetPredicate(
    (widget) => widget is AppIcon && widget.icon == AppIcons.mediaLibrary,
  );

  testWidgets('clock and badge updates stay below the main navigation pager', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final library = _TestLibrary()..read = () async => {};
    addTearDown(library.changes.dispose);
    var now = DateTime(2026, 9, 7, 9);
    var reads = 0;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          classroomLibraryProvider.overrideWithValue(library),
          repositoryProvider.overrideWithValue(_TestScheduleRepository(course)),
          ambientMotionEnabledProvider.overrideWithValue(false),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
          schoolTimeSourceProvider.overrideWithValue(() {
            reads++;
            return now;
          }),
        ],
        child: const CampusApp(),
      ),
    );
    await tester.pumpAndSettle();
    final pager = find.byKey(const ValueKey('main-navigation-pager'));
    final today = find.byKey(const PageStorageKey('today-page'));
    final initialPager = tester.widget(pager);
    final initialToday = tester.widget(today);

    library.read = () async => {'unrelated': RecordingAvailability.available};
    library.notifyChange();
    await tester.pump(debounce);
    await tester.pump();
    expect(recordingIcon(), findsNothing);
    final row = tester.widget(find.byType(CourseRow).first);
    library.read = () async => available;
    library.notifyChange();
    await tester.pump(debounce);
    await tester.pump();
    expect(recordingIcon(), findsOneWidget);
    expect(tester.widget(find.byType(CourseRow).first), same(row));
    expect(tester.widget(today), same(initialToday));
    expect(tester.widget(pager), same(initialPager));

    now = DateTime(2026, 9, 8, 9);
    await tester.pump(const Duration(seconds: 30));
    expect(find.textContaining('9月8日，星期'), findsOneWidget);
    expect(tester.widget(pager), same(initialPager));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final pausedReads = reads;
    now = DateTime(2026, 9, 9, 9);
    await tester.pump(const Duration(minutes: 1));
    expect(reads, pausedReads);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.textContaining('9月9日，星期'), findsOneWidget);
    expect(tester.widget(pager), same(initialPager));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'local playback badge is explicit in rows and does not force icons into tight grid cells',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 9, 7), course = sample();
      final event = occurrencesOn([course], date).first;
      Widget surface(Widget child) => ProviderScope(
        overrides: [
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(),
          ),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.dark),
          builder: (context, child) => MiuixThemeBridge(
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
          ),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
      await tester.pumpWidget(
        surface(CourseRow(event: event, hasRecordings: true)),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('本地目录中有可播放录播'), findsOneWidget);
      expect(find.text(course.name), findsOneWidget);
      await tester.pumpWidget(surface(CourseRow(event: event)));
      await tester.pumpAndSettle();
      expect(recordingIcon(), findsNothing);
      await tester.pumpWidget(
        surface(
          SizedBox(
            height: 600,
            child: WeekGrid(
              courses: [course],
              monday: date,
              today: date,
              hasRecordings: (_) => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(recordingIcon(), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              (widget.properties.label?.contains('本地目录中有可播放录播') ?? false),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        surface(
          SizedBox(
            height: 1500,
            child: WeekGrid(
              courses: [course],
              monday: date,
              today: date,
              hasRecordings: (_) => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(recordingIcon(), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

class _TestLibrary extends ClassroomLibrary {
  final _changes = _LibraryChanges();

  @override
  _LibraryChanges get changes => _changes;

  final requests = <List<Course>>[];
  late Future<Map<String, RecordingAvailability>> Function() read;
  int _revision = 0;

  @override
  int get revision => _revision;

  void notifyChange() => changes.value++;

  @override
  Future<void> clear() async {
    _revision++;
    notifyChange();
  }

  @override
  Future<Map<String, RecordingAvailability>> availability(
    List<Course> courses,
  ) {
    requests.add(courses);
    return read();
  }
}

class _LibraryChanges extends ValueNotifier<int> {
  _LibraryChanges() : super(0);

  bool get hasActiveListeners => hasListeners;
}

class _TestScheduleRepository implements ScheduleRepository {
  _TestScheduleRepository(Course course)
    : data = ScheduleData(courses: [course]);

  ScheduleData data;

  @override
  Future<ScheduleData> load() async => data;

  @override
  Future<void> save(ScheduleData value) async => data = value;
}
