import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/classroom_session_cache.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/platform/test_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/classroom_stores.dart';
import 'package:campus_schedule/application/recording_badge_provider.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/schedule_repository.dart';
import 'support/memory_appearance.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/schedule/course_widgets.dart';
import 'package:campus_schedule/ui/schedule/week_grid.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/shell/school_clock.dart';
import 'package:campus_schedule/main.dart';
import 'support/sample_course.dart';

enum _BadgeMode { playable, unpublished, empty }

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

  testWidgets(
    'logout shares one operation through listener reentry, failure and retry',
    (tester) async {
      final library = _TestLibrary()..read = () async => available;
      final progress = _TestProgress();
      final container = ProviderContainer.test(
        overrides: [
          classroomLibraryProvider.overrideWithValue(library),
          classroomProgressStoreProvider.overrideWithValue(progress),
          repositoryProvider.overrideWithValue(_TestScheduleRepository(course)),
        ],
      );
      final badges = container.listen(recordingBadgeKeysProvider, (_, _) {});
      addTearDown(badges.close);
      await tester.pump();
      await tester.pump(debounce);
      expect(badges.read(), {key});

      final channel = CampusNativeLogin.schoolChannel;
      final messenger = tester.binding.defaultBinaryMessenger;
      var attempts = 0;
      final gate = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'clearSession');
        if (++attempts == 1) {
          await gate.future;
          throw PlatformException(code: 'WEBVIEW_CLEAR');
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final controller = container.read(schoolSessionControllerProvider);
      final session = schoolSessionEpoch.capture();
      final credentials = CampusNativeLogin.revision;
      final cache = ClassroomSessionCache.shared.revision;
      final sharedLibrary = ClassroomLibrary.shared.revision;
      final sharedProgress = ClassroomPlaybackProgressStore.shared.revision;
      var diagnosticsCleared = 0;
      void onClear() => diagnosticsCleared++;
      TestDiagnostics.shared.addListener(onClear);
      addTearDown(() => TestDiagnostics.shared.removeListener(onClear));
      Future<void>? reentered;
      final stop = schoolSessionEpoch.listen(() {
        reentered = controller.clearSession();
      });
      addTearDown(stop);

      final clearing = controller.clearSession();
      expect(reentered, same(clearing));
      expect(controller.clearSession(), same(clearing));
      expect(schoolSessionEpoch.capture(), session + 1);
      expect(CampusNativeLogin.revision, credentials + 1);
      expect(ClassroomSessionCache.shared.revision, cache + 1);
      expect(diagnosticsCleared, 1);
      expect(library.revision, 1);
      expect(progress.revision, 1);
      expect(badges.read(), isEmpty);
      library.read = () async => {};
      final failed = expectLater(
        clearing,
        throwsA(
          isA<SessionClearFailure>()
              .having((e) => e.libraryCleared, 'directory', isTrue)
              .having((e) => e.progressCleared, 'progress', isFalse)
              .having(
                (e) => e.native,
                'native',
                NativeSessionClear.webViewFailed,
              ),
        ),
      );
      await tester.pump();
      expect(attempts, 1);
      expect(controller.clearSession(), same(clearing));
      gate.complete();
      await failed;
      final retry = controller.clearSession();
      expect(retry, isNot(same(clearing)));
      expect(reentered, same(retry));
      await retry;
      await tester.pump(debounce);
      expect(attempts, 2);
      expect(library.revision, 2);
      expect(progress.revision, 2);
      expect(schoolSessionEpoch.capture(), session + 2);
      expect(badges.read(), isEmpty);
      expect(ClassroomLibrary.shared.revision, sharedLibrary);
      expect(ClassroomPlaybackProgressStore.shared.revision, sharedProgress);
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
    expect(
      find.descendant(of: today, matching: find.text('9月8日')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: today, matching: find.text('星期二')),
      findsOneWidget,
    );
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
    expect(
      find.descendant(of: today, matching: find.text('9月9日')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: today, matching: find.text('星期三')),
      findsOneWidget,
    );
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

  Course badgeCourse(int index, {String? name}) => Course.fromJson(
    sample(
      id: 'badge-$index',
      name: name ?? '角标课程${index.toString().padLeft(2, '0')}',
      teacher: '示例教师${index % 5}',
      place: '示例楼${index % 7}',
    ).toJson()..['dataSource'] = 'school',
  );

  _BadgeMode badgeMode(int index) {
    if (index == 0) return _BadgeMode.empty;
    if (index % 6 == 0) return _BadgeMode.unpublished;
    return _BadgeMode.playable;
  }

  Map<String, Object?> badgePageJson(
    Course course, {
    required int page,
    required int total,
    required List<Map<String, Object?>> records,
  }) => {
    'course': {
      'id': 'school-${course.id}',
      'name': course.name,
      'teacher': course.teacher,
      'code': 'B${course.id}',
      'group': '角标班',
      'semester': course.semester,
    },
    'page': page,
    'pageSize': 10,
    'total': total,
    'records': records,
  };

  Map<String, Object?> badgeRecord(
    String id, {
    required bool published,
    required int ordinal,
  }) => {
    'id': id,
    'label': '录播 $id',
    'date': isoDate(DateTime(2026, 9, 1).add(Duration(days: ordinal))),
    'place': '示例教室',
    'published': published,
  };

  ClassroomArchive badgeArchive(Course course, _BadgeMode mode) {
    if (mode == _BadgeMode.empty) {
      return ClassroomArchive([
        RecordingPage.fromJson(
          badgePageJson(course, page: 1, total: 0, records: const []),
        ),
      ], DateTime.utc(2031, 1, 1));
    }
    final published = mode == _BadgeMode.playable;
    return ClassroomArchive([
      for (var page = 1; page <= 10; page++)
        RecordingPage.fromJson(
          badgePageJson(
            course,
            page: page,
            total: 100,
            records: [
              for (var record = 1; record <= 10; record++)
                badgeRecord(
                  '${course.id}-$page-$record',
                  published: published,
                  ordinal: (page - 1) * 10 + record,
                ),
            ],
          ),
        ),
    ], DateTime.utc(2031, 1, 1));
  }

  test('真实 ClassroomLibrary 驱动批量保存角标准确且零重复读盘', () async {
    final directory = await Directory.systemTemp.createTemp(
      'synthetic-badge-bulk-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final library = ClassroomLibrary(directory: directory);
    final courses = [for (var i = 0; i < 12; i++) badgeCourse(i)];
    final container = ProviderContainer(
      overrides: [
        classroomLibraryProvider.overrideWithValue(library),
        repositoryProvider.overrideWithValue(
          _TestScheduleRepository.withData(ScheduleData(courses: courses)),
        ),
      ],
    );
    addTearDown(library.changes.dispose);
    addTearDown(container.dispose);
    final subscription = container.listen(
      recordingBadgeKeysProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);

    Future<void> waitForBadges(Set<String> expected) async {
      final matched = Completer<void>();
      final updates = container.listen(recordingBadgeKeysProvider, (_, keys) {
        if (!matched.isCompleted &&
            keys.length == expected.length &&
            keys.containsAll(expected)) {
          matched.complete();
        }
      }, fireImmediately: true);
      try {
        await matched.future.timeout(const Duration(seconds: 10));
      } finally {
        updates.close();
      }
    }

    await container.read(scheduleProvider.future);
    expect(container.read(recordingBadgeKeysProvider), isEmpty);
    final reads = library.debugDiskReadCount;
    final playableKeys = <String>{};

    // Wait for each batch's distinct badge set before saving the next batch.
    for (var batch = 0; batch < 3; batch++) {
      for (var i = batch * 4; i < (batch + 1) * 4; i++) {
        final mode = badgeMode(i);
        if (mode == _BadgeMode.playable) {
          playableKeys.add(ClassroomLibrary.key(courses[i]));
        }
        await library.save(
          courses[i],
          badgeArchive(courses[i], mode),
          revision: library.revision,
        );
      }
      await waitForBadges(playableKeys);
      expect(container.read(recordingBadgeKeysProvider), playableKeys);
      expect(library.debugDiskReadCount, reads);
    }

    for (final i in [0, 6]) {
      playableKeys.add(ClassroomLibrary.key(courses[i]));
      await library.save(
        courses[i],
        badgeArchive(courses[i], _BadgeMode.playable),
        revision: library.revision,
      );
      await waitForBadges(playableKeys);
      expect(container.read(recordingBadgeKeysProvider), playableKeys);
      expect(library.debugDiskReadCount, reads);
    }

    await library.clear();
    expect(container.read(recordingBadgeKeysProvider), isEmpty);
  });
}

class _TestProgress extends ClassroomPlaybackProgressStore {
  int _revision = 0;
  @override
  int get revision => _revision;

  @override
  Future<void> clear() {
    if (++_revision == 1) throw StateError('synthetic storage failure');
    return Future.value();
  }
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

  _TestScheduleRepository.withData(this.data);

  ScheduleData data;

  @override
  Future<ScheduleData> load() async => data;

  @override
  Future<void> save(ScheduleData value) async => data = value;
}
