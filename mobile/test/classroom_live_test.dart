import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/classroom_live_controller.dart';
import 'package:campus_schedule/config/classroom_limits.dart';
import 'package:campus_schedule/config/playback_policy.dart';
import 'package:campus_schedule/domain/classroom_live.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/classroom_live_reader.dart';
import 'package:campus_schedule/platform/classroom_player.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';

import 'classroom_player_test.dart' show snapshot;
import 'support/campus_login_webview.dart';

final day = DateTime(2026, 9, 7);
final during = DateTime(2026, 9, 7, 10, 30);
const row = <String, dynamic>{
  'timetableId': 'lesson-test',
  'courseCode': 'code-test',
  'schoolCourseId': 'course-test',
  'roomId': 'room-test',
  'term': '202620271',
  'name': '合成示例（甲）',
  'room': '教室甲',
  'teacher': '教师甲',
  'begin': '10:00',
  'end': '10:40',
  'flag': '1',
};

Course course({String dataSource = 'test'}) => Course(
  id: 'local-test',
  name: '合成示例(甲)',
  teacher: '教师甲',
  place: '教室甲',
  day: DateTime.monday,
  weeks: '1',
  periods: [1, 2],
  segments: const [
    TeachingSegment('10:00', '10:40'),
    TeachingSegment('10:50', '11:30'),
  ],
  semester: '2026-2027-1',
  termStart: day,
  dataSource: dataSource,
);

class FakeLiveReader extends ClassroomLiveReader {
  int lists = 0;
  int preparations = 0;
  int cancellations = 0;
  bool needsAuth = false;
  ClassroomLiveSlot? prepared;
  Future<Map<String, dynamic>>? pendingList;

  @override
  Future<Map<String, dynamic>> list(String date) async {
    lists++;
    if (pendingList case final pending?) return pending;
    return {
      'state': 'slots',
      'slots': [row],
    };
  }

  @override
  void cancel() {
    cancellations++;
    super.cancel();
  }

  @override
  Future<Map<String, dynamic>> prepare(
    String date,
    ClassroomLiveSlot slot,
  ) async {
    preparations++;
    prepared = slot;
    return {
      'state': needsAuth ? 'authentication' : 'ready',
      'sources': [],
      'watermark': {},
    };
  }
}

class _HeadlessProbe extends InAppWebViewPlatform {
  final preparationAtConstruction = <bool>[];
  final views = <_LiveView>[];

  @override
  PlatformHeadlessInAppWebView createPlatformHeadlessInAppWebView(
    PlatformHeadlessInAppWebViewCreationParams params,
  ) {
    preparationAtConstruction.add(isWebViewDebuggingDisabled);
    final view = _LiveView(params);
    views.add(view);
    return view;
  }
}

class _LiveView extends PlatformHeadlessInAppWebView {
  _LiveView(super.params) : super.implementation();
  int disposals = 0;
  final web = CampusLoginTestController()
    ..executeAsync = (body, _) => jsonEncode(
      body.contains('"action":"list"')
          ? {
              'state': 'slots',
              'slots': [row],
            }
          : {'state': 'ready'},
    );

  @override
  Future<void> run() async {
    web.address = params.initialUrlRequest?.url;
    params.onLoadStop?.call(
      params.controllerFromPlatform!(web),
      params.initialUrlRequest?.url,
    );
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('only the exact classroom expiry signal requests manual login', () {
    const signal = 'http://qhz.bucm.edu.cn/cc/#/login';
    expect(classroomLiveLoginRedirect(signal), isTrue);
    for (final address in [
      null,
      '$signal?next=other',
      '$signal/extra',
      signal.replaceFirst('qhz.', 'user@qhz.'),
      signal.replaceFirst('edu.cn', 'edu.cn.other.invalid'),
      signal.replaceFirst('/cc/', '/other/'),
      signal.replaceFirst('/cc/', '/cc/?redirect=other'),
      signal.replaceFirst('edu.cn', 'edu.cn:8080'),
    ]) {
      expect(classroomLiveLoginRedirect(address), isFalse);
    }
  });

  test('matches a unique current row and separates consecutive lessons', () {
    final first = ClassroomLiveSlot.fromJson(row);
    final second = ClassroomLiveSlot.fromJson({
      ...row,
      'timetableId': 'later-test',
      'begin': '10:50',
      'end': '11:30',
    });
    expect(matchClassroomLive(course(), day, during, [first, second]), (
      ClassroomLivePhase.ready,
      first,
    ));
    expect(
      matchClassroomLive(course(), day, during, [first, first]).$1,
      ClassroomLivePhase.ambiguous,
    );
    expect(
      matchClassroomLive(course(), day, DateTime(2026, 9, 7, 10, 45), [
        first,
        second,
      ]).$1,
      ClassroomLivePhase.upcoming,
    );
    expect(
      matchClassroomLive(course(), day, during, [
        ClassroomLiveSlot.fromJson({...row, 'term': '202520261'}),
      ]).$1,
      ClassroomLivePhase.noMatch,
    );
    expect(
      matchClassroomLive(course(), day, during, [
        ClassroomLiveSlot.fromJson({...row, 'flag': '2'}),
      ]).$1,
      ClassroomLivePhase.ended,
    );
  });

  test('uses the same slot after one visible authentication', () async {
    const channel = MethodChannel('classroom.live.test');
    final reader = FakeLiveReader()..needsAuth = true;
    final controller = ClassroomLiveController(
      course: course(),
      date: day,
      now: () => during,
      reader: reader,
      channel: channel,
    );
    addTearDown(controller.dispose);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'prepareLive');
      return {
        'session': 'synthetic-session',
        'main': 'teacher',
        'available': ['teacher'],
        'textures': [],
        'position': -750,
        'duration': 0,
        'speed': 1.0,
        'watermark': '',
        'live': true,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await controller.refresh();
    var signIns = 0;
    final state = await controller.watch(
      signIn: () async {
        signIns++;
        reader.needsAuth = false;
        return true;
      },
    );
    expect(state?.live, isTrue);
    expect(state?.position, 0);
    expect(state?.duration, 0);
    expect(reader.prepared?.identity['timetableId'], row['timetableId']);
    expect(reader.preparations, 2);
    expect(signIns, 1);
  });

  test('synthetic schedule does not query the school', () async {
    final reader = FakeLiveReader();
    final controller = ClassroomLiveController(
      course: course(dataSource: 'synthetic'),
      now: () => during,
      reader: reader,
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.phase, ClassroomLivePhase.noMatch);
    expect(reader.lists, 0);
  });

  test('only clearly unrelated invalid rows may be ignored', () async {
    final reader = FakeLiveReader();
    final controller = ClassroomLiveController(
      course: course(),
      now: () => during,
      reader: reader,
    );
    addTearDown(controller.dispose);
    for (final name in ['其他课程', ' 合成示例（甲） ']) {
      reader.pendingList = Future.value({
        'state': 'slots',
        'slots': [row],
        'invalidNames': [name],
      });
      await controller.refresh();
      expect(
        controller.phase,
        name == '其他课程'
            ? ClassroomLivePhase.ready
            : ClassroomLivePhase.scheduleFailure,
      );
    }
    expect(controller.currentSlot, isNull);
    expect(await controller.watch(), isNull);
    expect(reader.preparations, 0);
  });

  test(
    'classifies failed stages without inventing a login or denial',
    () async {
      final reader = FakeLiveReader();
      final controller = ClassroomLiveController(
        course: course(),
        now: () => during,
        reader: reader,
      );
      addTearDown(controller.dispose);
      for (final item in {
        'center': ClassroomLivePhase.centerFailure,
        'untrusted': ClassroomLivePhase.centerFailure,
        'unsupported': ClassroomLivePhase.centerFailure,
        'permission': ClassroomLivePhase.permissionFailure,
        'schedule': ClassroomLivePhase.scheduleFailure,
        'changed': ClassroomLivePhase.changed,
        'media': ClassroomLivePhase.mediaFailure,
        'missing': ClassroomLivePhase.mediaFailure,
        'watermark': ClassroomLivePhase.watermarkFailure,
        'forbidden': ClassroomLivePhase.forbidden,
        'error': ClassroomLivePhase.unavailable,
      }.entries) {
        reader.pendingList = Future.value({'state': item.key});
        await controller.refresh(signIn: () async => fail('Unexpected login'));
        expect(controller.phase, item.value);
        expect(controller.currentSlot, isNull);
      }
    },
  );

  test('refresh drops the previous slot before waiting for a result', () async {
    final reader = FakeLiveReader();
    final controller = ClassroomLiveController(
      course: course(),
      now: () => during,
      reader: reader,
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.phase, ClassroomLivePhase.ready);
    expect(controller.currentSlot?.begin, row['begin']);
    expect(controller.currentSlot?.end, row['end']);
    expect(controller.currentSlot?.teacher, row['teacher']);
    expect(controller.currentSlot?.room, row['room']);

    controller.cancel();
    expect(controller.phase, ClassroomLivePhase.idle);
    expect(controller.currentSlot, isNull);
    await controller.refresh();
    expect(controller.currentSlot, isNotNull);

    final result = Completer<Map<String, dynamic>>();
    reader.pendingList = result.future;
    final refresh = controller.refresh();
    expect(controller.phase, ClassroomLivePhase.loading);
    expect(controller.currentSlot, isNull);
    result.complete({'state': 'slots', 'slots': []});
    await refresh;
    expect(controller.phase, ClassroomLivePhase.noMatch);
    expect(controller.currentSlot, isNull);
  });

  test('watch clears the slot on authentication and native failure', () async {
    const channel = MethodChannel('classroom.live.failed');
    final reader = FakeLiveReader()..needsAuth = true;
    final controller = ClassroomLiveController(
      course: course(),
      now: () => during,
      reader: reader,
      channel: channel,
    );
    addTearDown(controller.dispose);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'SYNTHETIC_FAILURE'),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await controller.refresh();
    expect(await controller.watch(), isNull);
    expect(controller.phase, ClassroomLivePhase.authentication);
    expect(controller.currentSlot, isNull);

    reader.needsAuth = false;
    await controller.refresh();
    expect(await controller.watch(), isNull);
    expect(controller.phase, ClassroomLivePhase.mediaFailure);
    expect(controller.currentSlot, isNull);
  });

  test('a school session change cancels and ignores a late list', () async {
    final reader = FakeLiveReader();
    final result = Completer<Map<String, dynamic>>();
    final controller = ClassroomLiveController(
      course: course(),
      now: () => during,
      reader: reader,
    );
    reader.pendingList = result.future;
    final refresh = controller.refresh();
    expect(controller.phase, ClassroomLivePhase.loading);
    final cancellations = reader.cancellations;

    invalidateSchoolSession();
    expect(reader.cancellations, cancellations + 1);
    expect(controller.phase, ClassroomLivePhase.idle);
    result.complete({
      'state': 'slots',
      'slots': [row],
    });
    await refresh;
    expect(controller.phase, ClassroomLivePhase.idle);
    expect(controller.currentSlot, isNull);

    controller.dispose();
    final afterDispose = reader.cancellations;
    invalidateSchoolSession();
    expect(reader.cancellations, afterDispose);
  });

  group('restricted live reader', () {
    late _HeadlessProbe platform;
    late Completer<void> requested;
    late Completer<void> prepared;
    late ClassroomLiveReader reader;

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      debugResetWebViewDebuggingGuard();
      final previous = InAppWebViewPlatform.instance;
      platform = _HeadlessProbe();
      InAppWebViewPlatform.instance = platform;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        debugResetWebViewDebuggingGuard();
        if (previous != null) InAppWebViewPlatform.instance = previous;
      });
      requested = Completer<void>();
      prepared = Completer<void>();
      debugWebViewPrepareHandler = () {
        requested.complete();
        return prepared.future;
      };
      reader = ClassroomLiveReader();
      addTearDown(reader.cancel);
    });

    test('waits for preparation before constructing the WebView', () async {
      final read = reader.list('2026-09-07');
      await requested.future;
      expect(platform.preparationAtConstruction, isEmpty);
      prepared.complete();
      await read;
      expect(platform.preparationAtConstruction, [true]);
    });

    test('fails closed if preparation throws', () async {
      final read = reader.list('2026-09-07');
      await requested.future;
      prepared.completeError(StateError('Synthetic preparation failure'));
      expect(await read, {'state': 'center'});
      expect(isWebViewDebuggingDisabled, isFalse);
      expect(platform.preparationAtConstruction, isEmpty);
    });

    test('does not construct a WebView after cancellation', () async {
      final read = reader.list('2026-09-07');
      await requested.future;
      reader.cancel();
      prepared.complete();
      expect(await read, {'state': 'error'});
      expect(platform.preparationAtConstruction, isEmpty);
    });

    test(
      'one document serves list then fresh prepare and is released',
      () async {
        prepared.complete();
        final slot = ClassroomLiveSlot.fromJson(row);
        expect((await reader.list('2026-09-07'))['state'], 'slots');
        final view = platform.views.single;
        expect(view.disposals, 0);
        expect((await reader.prepare('2026-09-07', slot))['state'], 'ready');
        expect(platform.views, hasLength(1));
        expect(view.web.scripts, hasLength(2));
        expect(view.web.scripts.last, contains('"action":"prepare"'));
        expect(view.disposals, 1);
        await reader.prepare('2026-09-07', slot);
        expect(platform.views, hasLength(2));
        expect(platform.views.last.disposals, 1);
      },
    );

    test(
      'a changed date, logout and navigation discard idle documents',
      () async {
        prepared.complete();
        await reader.list('2026-09-07');
        await reader.prepare('2026-09-08', ClassroomLiveSlot.fromJson(row));
        expect(platform.views, hasLength(2));
        expect(platform.views.first.disposals, 1);
        final controller = ClassroomLiveController(
          course: course(),
          now: () => during,
          reader: reader,
        );
        addTearDown(controller.dispose);
        await controller.refresh();
        final held = platform.views.last;
        expect(controller.phase, ClassroomLivePhase.ready);
        invalidateSchoolSession();
        expect(held.disposals, 1);
        await controller.refresh();
        final moved = platform.views.last;
        moved.params.onLoadStart?.call(
          moved.params.controllerFromPlatform!(moved.web),
          WebUri('https://other.invalid/'),
        );
        expect(moved.disposals, 1);
        await reader.prepare('2026-09-07', ClassroomLiveSlot.fromJson(row));
        expect(moved.web.scripts, hasLength(1));
        expect(platform.views.last, isNot(same(moved)));
      },
    );

    test('a reused document cannot hand off a slot after its end', () async {
      prepared.complete();
      var now = during;
      final controller = ClassroomLiveController(
        course: course(),
        now: () => now,
        reader: reader,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      final view = platform.views.single;
      view.web.executeAsync = (_, _) {
        now = during.add(const Duration(minutes: 10));
        return '{"state":"ready"}';
      };
      expect(await controller.watch(), isNull);
      expect(controller.phase, ClassroomLivePhase.changed);
      expect(controller.currentSlot, isNull);
      expect(view.disposals, 1);
    });

    test('a hash change cannot receive the selected slot', () async {
      prepared.complete();
      await reader.list('2026-09-07');
      final view = platform.views.single;
      view.web.address = WebUri(
        'https://qhz.bucm.edu.cn/coursePlatform/#/other',
      );
      final data = await reader.prepare(
        '2026-09-07',
        ClassroomLiveSlot.fromJson(row),
      );
      expect(data, {'state': 'center'});
      expect(view.web.scripts, hasLength(1));
      expect(view.disposals, 1);
    });

    test(
      'a late login redirect cancels the navigation and wins over permission failure',
      () async {
        prepared.complete();
        await reader.list('2026-09-07');
        final view = platform.views.single;
        final started = Completer<void>();
        view.web.executeAsync = (_, _) {
          started.complete();
          return '{"state":"permission"}';
        };
        final read = reader.prepare(
          '2026-09-07',
          ClassroomLiveSlot.fromJson(row),
        );
        await started.future;
        await Future<void>.delayed(Duration.zero);
        final decision = await view.params.shouldOverrideUrlLoading!(
          view.params.controllerFromPlatform!(view.web),
          NavigationAction(
            request: URLRequest(
              url: WebUri('http://qhz.bucm.edu.cn/cc/#/login'),
            ),
            isForMainFrame: true,
          ),
        );
        expect(decision, NavigationActionPolicy.CANCEL);
        expect(await read, {'state': 'authentication'});
        expect(view.disposals, 1);
        expect(view.web.loads, isEmpty);
      },
    );

    test('cancel wins over a late prepare on a reused document', () async {
      prepared.complete();
      await reader.list('2026-09-07');
      final view = platform.views.single;
      final started = Completer<void>();
      final pending = Completer<String>();
      view.web.executeAsync = (_, _) {
        started.complete();
        return pending.future;
      };
      final read = reader.prepare(
        '2026-09-07',
        ClassroomLiveSlot.fromJson(row),
      );
      await started.future;
      reader.cancel();
      expect(await read, {'state': 'error'});
      pending.complete('{"state":"ready"}');
      await reader.list('2026-09-07');
      expect(view.disposals, 1);
      expect(platform.views.last.disposals, 0);
    });

    test('idle expiry releases the view before a cold prepare', () async {
      prepared.complete();
      final expired = Completer<void>();
      final result = await runZoned(
        () => reader.list('2026-09-07'),
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (duration != ClassroomLimits.liveCenterIdle) {
              return parent.createTimer(zone, duration, callback);
            }
            return parent.createTimer(zone, Duration.zero, () {
              callback();
              expired.complete();
            });
          },
        ),
      );
      expect(result['state'], 'slots');
      final view = platform.views.single;
      await expired.future.timeout(const Duration(seconds: 2));
      expect(view.disposals, 1);
      await reader.prepare('2026-09-07', ClassroomLiveSlot.fromJson(row));
      expect(platform.views, hasLength(2));
      expect(platform.views.last.disposals, 1);
    });
  });

  test('only recordings expose and validate a seekable timeline', () {
    final recording = snapshot();
    final state = ClassroomPlayerState(recording);
    expect(state.live, isFalse);
    expect(state.position, recording['position']);
    expect(state.duration, recording['duration']);
    for (final field in ['position', 'duration']) {
      expect(
        () => ClassroomPlayerState({...recording, field: -1}),
        throwsFormatException,
      );
    }
    final live = {...recording, 'live': true};
    for (final position in [-2000, 0, 3000, -1]) {
      final sample = ClassroomPlayerState({...live, 'position': position});
      expect(sample.live, isTrue);
      expect(sample.position, 0);
      expect(sample.duration, 0);
    }
    expect(
      () => ClassroomPlayerState({...live, 'position': -1, 'main': 'invalid'}),
      throwsFormatException,
    );
  });

  test(
    'moving live window preserves errors, recovery and session identity',
    () async {
      const channel = MethodChannel('classroom.live.window');
      final initial = {...snapshot(), 'live': true};
      var response = {...initial, 'position': -800, 'recovering': true};
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'dispose') return null;
        return response;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final controller = ClassroomPlayerController(
        ClassroomPlayerState(initial),
        channel: channel,
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.failure, isNull);
      expect(controller.state.recovering, isTrue);
      response = {...initial, 'position': -1, 'error': 'NETWORK'};
      await controller.refresh();
      expect(controller.failure, isNull);
      expect(controller.state.error, 'NETWORK');
      for (final invalid in [
        {...initial, 'live': false},
        {...initial, 'session': 'other-session'},
      ]) {
        response = invalid;
        await controller.refresh();
        expect(controller.failure, isNotNull);
        expect(controller.state.live, isTrue);
        expect(controller.state.error, 'NETWORK');
      }
      response = {...initial, 'position': -200, 'ended': true};
      await controller.refresh();
      expect(controller.failure, isNull);
      expect(controller.state.ended, isTrue);
    },
  );

  group('native live updates', () {
    const channel = MethodChannel('classroom.live.updates');
    Map<String, Object?> update(int revision) => {
      ...snapshot(),
      'live': true,
      'liveUpdates': true,
      'liveRevision': revision,
    };
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('only a live session may advertise positive revisions', () {
      for (final bad in [
        update(0),
        update(-1),
        update(1)..remove('liveRevision'),
        {...update(1), 'live': false},
      ]) {
        expect(() => ClassroomPlayerState(bad), throwsFormatException);
      }
    });

    testWidgets('watch and commands cannot roll back a newer snapshot', (
      tester,
    ) async {
      final watches = <Completer<Map<String, Object?>>>[];
      final pause = Completer<Map<String, Object?>>();
      final edge = Completer<Map<String, Object?>>();
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'watchLive':
            final pending = Completer<Map<String, Object?>>();
            watches.add(pending);
            return pending.future;
          case 'play':
            return {...update(3), 'playing': true};
          case 'pause':
            return pause.future;
          case 'liveEdge':
            return edge.future;
        }
        return null;
      });
      final player = ClassroomPlayerController(
        ClassroomPlayerState(update(1)),
        channel: channel,
      );
      addTearDown(player.dispose);
      var notices = 0;
      player.addListener(() => notices++);
      player.start();
      player.start();
      await tester.pump(const Duration(minutes: 1));
      expect(calls, ['watchLive']);
      expect(notices, 0);
      await player.command('play');
      watches.single.complete({...update(2), 'recovering': true});
      await tester.pump();
      expect(player.state.playing, isTrue);
      expect(player.state.liveRevision, 3);
      expect(notices, 1);
      expect(watches, hasLength(2));
      final action = player.command('pause');
      watches.last.complete({...update(5), 'buffering': true});
      await tester.pump();
      pause.complete(update(4));
      await action;
      expect(player.state.buffering, isTrue);
      expect(notices, 2);
      final jump = player.command('liveEdge');
      watches.last.complete({...update(6), 'ended': true});
      await tester.pump();
      edge.completeError(PlatformException(code: 'PLAYBACK'));
      await jump;
      await tester.pump(const Duration(minutes: 1));
      expect(player.failure, isNull);
      expect(player.state.ended, isTrue);
      expect(watches, hasLength(3));
      expect(notices, 3);
    });

    testWidgets('invalid waits stop once without polling or a retry loop', (
      tester,
    ) async {
      for (final response in [
        update(1),
        {...update(2), 'session': 'another'},
        {...update(2), 'liveUpdates': false},
        null,
      ]) {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method == 'watchLive' ? response : null;
        });
        final player = ClassroomPlayerController(
          ClassroomPlayerState(update(1)),
          channel: channel,
        );
        player.start();
        await tester.pump();
        player.start();
        await tester.pump(const Duration(seconds: 10));
        expect(player.failure, isNotNull);
        expect(player.state.liveRevision, 1);
        player.dispose();
        expect(calls, ['watchLive', 'dispose']);
      }
    });

    testWidgets('native pause may arrive before Flutter background', (
      tester,
    ) async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'watchLive') {
          throw PlatformException(code: 'BACKGROUND');
        }
        return null;
      });
      final player = ClassroomPlayerController(
        ClassroomPlayerState(update(1)),
        channel: channel,
      );
      var notices = 0;
      player.addListener(() => notices++);
      player.start();
      await tester.pump();
      expect(player.failure, '已退到后台，直播已停止，请返回课堂重新进入。');
      player.stopLiveForBackground();
      player.dispose();
      expect(notices, 1);
      expect(calls, ['watchLive', 'dispose']);
    });

    testWidgets('recordings still poll and deliver position progress', (
      tester,
    ) async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'dispose') return null;
        return {...snapshot(), 'position': 30000 + 400 * calls.length};
      });
      final player = ClassroomPlayerController(
        ClassroomPlayerState(snapshot()),
        channel: channel,
      );
      player.start();
      for (var count = 1; count <= 2; count++) {
        await tester.pump(PlaybackPolicy.statePoll);
        await tester.pump();
        expect(calls, hasLength(count));
        expect(player.failure, isNull);
        expect(player.state.position, 30000 + 400 * count);
      }
      player.dispose();
      await tester.pump(PlaybackPolicy.statePoll);
      expect(calls, ['state', 'state', 'dispose']);
    });
  });

  testWidgets('background stops live polling and releases the session once', (
    tester,
  ) async {
    const channel = MethodChannel('classroom.live.background');
    final initial = snapshot()..addAll({'live': true, 'playing': true});
    final controller = ClassroomPlayerController(
      ClassroomPlayerState(initial),
      channel: channel,
    );
    final calls = <MethodCall>[];
    final poll = Completer<Map<String, Object?>>();
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return call.method == 'state' ? poll.future : Future.value();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var notifications = 0;
    controller.addListener(() => notifications++);
    controller.start();
    await tester.pump(PlaybackPolicy.statePoll);
    expect(calls.single.method, 'state');
    expect(calls.single.arguments, {'session': initial['session']});
    expect(controller.failure, isNull);
    expect(notifications, 0);

    controller.stopLiveForBackground();
    controller.stopLiveForBackground();
    const stopped = '已退到后台，直播已停止，请返回课堂重新进入。';
    expect(controller.failure, stopped);
    expect(notifications, 1);
    poll.complete({...initial, 'position': -100, 'ended': true});
    await tester.pump();
    expect(controller.state.ended, isFalse);
    expect(controller.failure, stopped);
    expect(notifications, 1);

    await tester.pump(PlaybackPolicy.statePoll * 3);
    controller.start();
    await tester.pump(PlaybackPolicy.statePoll);
    await controller.command('liveEdge');
    controller.dispose();
    await tester.pump();
    expect(calls.map((call) => call.method), ['state', 'dispose']);
    expect(calls.last.arguments, {'session': initial['session']});
  });
}
