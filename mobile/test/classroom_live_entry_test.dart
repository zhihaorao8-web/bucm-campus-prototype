import 'dart:async';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/domain/classroom_live.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/ui/auth/campus_login_page.dart';
import 'package:campus_schedule/ui/classroom/classroom_course_page.dart';
import 'package:campus_schedule/ui/classroom/classroom_live_panel.dart';
import 'package:campus_schedule/ui/classroom/classroom_player_page.dart';
import 'package:campus_schedule/ui/classroom/classroom_player_route.dart';
import 'package:campus_schedule/ui/classroom/classroom_webview_shell.dart';
import 'package:campus_schedule/ui/common/app_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';

import 'classroom_live_player_test.dart' show liveSnapshot, MemoryProgressStore;
import 'classroom_live_test.dart' show course, day, during, row, FakeLiveReader;
import 'support/memory_appearance.dart';

const _playback = MethodChannel('synthetic-live-entry');
const _session = 'synthetic-live-session';
const _authentication = {'state': 'authentication'};

class _EmptyLibrary extends ClassroomLibrary {
  @override
  Future<ClassroomArchive?> lookup(Course course) async => null;
}

class _Reader extends FakeLiveReader {
  final listedDates = <String>[];
  final preparedDates = <String>[];
  Future<Map<String, dynamic>>? pendingPreparation;

  @override
  Future<Map<String, dynamic>> list(String date) {
    listedDates.add(date);
    return super.list(date);
  }

  @override
  Future<Map<String, dynamic>> prepare(String date, ClassroomLiveSlot slot) {
    preparedDates.add(date);
    final result = super.prepare(date, slot);
    return pendingPreparation ?? result;
  }
}

class _CourseCenterPlatform extends InAppWebViewPlatform {
  final initialUrls = <String>[];

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    initialUrls.add(params.initialUrlRequest!.url.toString());
    return _CourseCenterSurface(params);
  }
}

class _CourseCenterSurface extends PlatformInAppWebViewWidget {
  _CourseCenterSurface(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const Text('合成课程中心');

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnsupportedError('Synthetic surface has no WebView controller');

  @override
  void dispose() {}
}

List<MethodCall> _mockPlayback({Future<Map<String, Object?>>? preparation}) {
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_playback, (call) async {
    calls.add(call);
    return switch (call.method) {
      'prepareLive' => preparation ?? liveSnapshot(playing: true, wanted: true),
      'state' => liveSnapshot(playing: true, wanted: true),
      'dispose' => null,
      _ => throw StateError('Unexpected playback method: ${call.method}'),
    };
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_playback, null));
  return calls;
}

Future<void> _openCourse(
  WidgetTester tester,
  _Reader reader, {
  bool synthetic = false,
  Future<bool> Function(BuildContext)? signIn,
  MemoryProgressStore? progressStore,
}) async {
  await tester.pumpWidget(
    appearanceScope(
      MaterialApp(
        home: ClassroomCoursePage(
          course: course(dataSource: synthetic ? 'synthetic' : 'test'),
          date: day,
          onDetails: (_) {},
          library: _EmptyLibrary(),
          progressStore: progressStore,
          liveReader: reader,
          liveNow: () => during,
          livePlaybackChannel: _playback,
          liveSignIn: signIn,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.tap(target);
}

void _expectDisposedOnce(List<MethodCall> calls) {
  final disposals = calls.where((call) => call.method == 'dispose');
  expect(disposals, hasLength(1));
  expect(disposals.single.arguments, {'session': _session});
}

void main() {
  testWidgets('opening the recordings tab performs no live reads', (
    tester,
  ) async {
    final reader = _Reader();
    await _openCourse(tester, reader);
    expect(find.text('尚未导入录播目录'), findsOneWidget);
    expect(reader.lists, 0);
    expect(reader.preparations, 0);
    expect(reader.cancellations, 0);
  });

  testWidgets('matched slot opens the live player and disposes on return', (
    tester,
  ) async {
    final pending = Completer<Map<String, dynamic>>();
    final reader = _Reader()..pendingPreparation = pending.future;
    final progress = MemoryProgressStore();
    final calls = _mockPlayback();
    await _openCourse(tester, reader, progressStore: progress);
    await _tap(tester, '直播');
    await tester.pumpAndSettle();
    expect(reader.listedDates, ['2026-09-07']);
    final livePanel = find.byType(ClassroomLivePanel);
    for (final field in ['10:00–10:40', '教师甲 · 教室甲']) {
      expect(
        find.descendant(of: livePanel, matching: find.text(field)),
        findsOneWidget,
      );
    }
    await _tap(tester, '进入直播');
    // A second tap before the preparing frame must not open a second player.
    await _tap(tester, '进入直播');
    pending.complete({'state': 'ready', 'sources': [], 'watermark': {}});
    await tester.pumpAndSettle();

    expect(reader.preparedDates, ['2026-09-07']);
    expect(reader.prepared!.timetableId, row['timetableId']);
    expect(calls.where((call) => call.method == 'prepareLive'), hasLength(1));
    final player = tester.widget<ClassroomPlayerPage>(
      find.byType(ClassroomPlayerPage),
    );
    final route =
        ModalRoute.of(tester.element(find.byType(ClassroomPlayerPage)))!
            as ClassroomPlayerRoute;
    expect(route.origin, isNotNull);
    expect(player.identity, isNull);
    expect(player.progressStore, isNull);
    expect(find.text('正在直播'), findsOneWidget);
    expect(find.text('回到实时'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    expect(calls.where((call) => call.method == 'dispose'), isEmpty);

    Navigator.of(tester.element(find.byType(ClassroomPlayerPage))).pop();
    await tester.pumpAndSettle();
    _expectDisposedOnce(calls);
    expect(progress.reads, 0);
    expect(progress.saves, 0);
    expect(find.text('进入直播'), findsOneWidget);
  });

  for (final accepted in [true, false]) {
    testWidgets('manual authentication retries once if accepted=$accepted', (
      tester,
    ) async {
      final reader = _Reader()..pendingList = Future.value(_authentication);
      final login = Completer<bool>();
      var signIns = 0;
      await _openCourse(
        tester,
        reader,
        signIn: (_) {
          signIns++;
          return login.future;
        },
      );
      await _tap(tester, '直播');
      await tester.pumpAndSettle();
      expect(find.text('需要登录校园账号'), findsOneWidget);
      expect(reader.lists, 1);
      expect(signIns, 0);

      await _tap(tester, '登录校园账号');
      await _tap(tester, '登录校园账号');
      expect(signIns, 1);
      expect(reader.lists, 1);
      login.complete(accepted);
      await tester.pumpAndSettle();
      // The persistent auth response makes an unintended second retry visible.
      expect(find.text('需要登录校园账号'), findsOneWidget);
      expect(reader.lists, accepted ? 2 : 1);
      expect(signIns, 1);
    });
  }

  testWidgets('watch rechecks the same slot once after manual sign-in', (
    tester,
  ) async {
    final reader = _Reader()..needsAuth = true;
    final calls = _mockPlayback();
    var signIns = 0;
    await _openCourse(
      tester,
      reader,
      signIn: (_) async {
        signIns++;
        reader.needsAuth = false;
        return true;
      },
    );
    await _tap(tester, '直播');
    await tester.pumpAndSettle();
    await _tap(tester, '进入直播');
    await tester.pumpAndSettle();
    expect(signIns, 1);
    expect(reader.lists, 1);
    expect(reader.preparedDates, ['2026-09-07', '2026-09-07']);
    expect(reader.prepared!.timetableId, row['timetableId']);
    expect(calls.where((call) => call.method == 'prepareLive'), hasLength(1));
    expect(find.byType(ClassroomPlayerPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    _expectDisposedOnce(calls);
  });

  testWidgets('default live login opens the classroom route in manual mode', (
    tester,
  ) async {
    final reader = _Reader()..pendingList = Future.value(_authentication);
    await _openCourse(tester, reader);
    await _tap(tester, '直播');
    await tester.pumpAndSettle();
    await _tap(tester, '登录校园账号');
    await tester.pumpAndSettle();
    final login = tester.widget<CampusLoginPage>(find.byType(CampusLoginPage));
    expect(login.target, CampusLoginTarget.classroom);
    expect(login.reason, '登录后查看本节课堂直播');
    expect(login.classroomLive, isTrue);
    expect(login.recoverSavedCredentials, isFalse);
    Navigator.of(tester.element(find.byType(CampusLoginPage))).pop();
    await tester.pumpAndSettle();
    expect(find.text('需要登录校园账号'), findsOneWidget);
    expect(reader.lists, 1);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets('returning to recordings cancels a pending live list', (
    tester,
  ) async {
    final pending = Completer<Map<String, dynamic>>();
    final reader = _Reader()..pendingList = pending.future;
    await _openCourse(tester, reader);
    await _tap(tester, '直播');
    await tester.pump();
    expect(find.byType(AppSkeletonScope), findsOneWidget);
    expect(find.bySemanticsLabel('正在查询今日直播'), findsOneWidget);
    expect(find.text('进入直播'), findsNothing);
    final before = reader.cancellations;
    await _tap(tester, '录播');
    await tester.pumpAndSettle();
    expect(reader.cancellations, before + 1);
    expect(find.byType(AppSkeletonScope), findsNothing);

    pending.complete(_authentication);
    await tester.pumpAndSettle();
    expect(find.text('需要登录校园账号'), findsNothing);
    expect(find.text('尚未导入录播目录'), findsOneWidget);
    reader.pendingList = null;
    await _tap(tester, '直播');
    await tester.pumpAndSettle();
    expect(reader.lists, 2);
    expect(find.text('进入直播'), findsOneWidget);
  });

  testWidgets('returning to recordings cancels a pending live preparation', (
    tester,
  ) async {
    final pending = Completer<Map<String, dynamic>>();
    final reader = _Reader()..pendingPreparation = pending.future;
    final calls = _mockPlayback();
    await _openCourse(tester, reader);
    await _tap(tester, '直播');
    await tester.pumpAndSettle();
    await _tap(tester, '进入直播');
    await tester.pump();
    expect(find.text('正在核对直播权限并准备画面'), findsOneWidget);
    final before = reader.cancellations;
    await _tap(tester, '录播');
    await tester.pumpAndSettle();
    expect(reader.cancellations, before + 1);

    pending.complete({'state': 'ready', 'sources': [], 'watermark': {}});
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.byType(ClassroomPlayerPage), findsNothing);
  });

  testWidgets('sample course never starts any live requests', (tester) async {
    final reader = _Reader();
    await _openCourse(tester, reader, synthetic: true);
    await _tap(tester, '直播');
    await tester.pumpAndSettle();
    expect(find.text('示例课程不连接学校直播'), findsOneWidget);
    expect(find.text('打开官方课程中心'), findsNothing);
    expect(reader.lists, 0);
    expect(reader.preparations, 0);
  });

  for (final unmount in [false, true]) {
    testWidgets(
      'late native playback is disposed exactly once, unmount=$unmount',
      (tester) async {
        final pending = Completer<Map<String, Object?>>();
        final reader = _Reader();
        final calls = _mockPlayback(preparation: pending.future);
        await _openCourse(tester, reader);
        await _tap(tester, '直播');
        await tester.pumpAndSettle();
        await _tap(tester, '进入直播');
        await tester.pump();
        expect(calls.single.method, 'prepareLive');
        if (unmount) {
          await tester.pumpWidget(const SizedBox());
        } else {
          await _tap(tester, '录播');
          await tester.pumpAndSettle();
        }

        pending.complete(liveSnapshot(playing: true, wanted: true));
        await tester.pumpAndSettle();
        _expectDisposedOnce(calls);
        expect(find.byType(ClassroomPlayerPage), findsNothing);
      },
    );
  }

  testWidgets('official course center cancels the live read and uses HTTPS', (
    tester,
  ) async {
    final platform = _CourseCenterPlatform();
    final previousPlatform = InAppWebViewPlatform.instance;
    InAppWebViewPlatform.instance = platform;
    if (previousPlatform != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previousPlatform);
    }
    final pending = Completer<Map<String, dynamic>>();
    final reader = _Reader()..pendingList = pending.future;
    var signIns = 0;
    await _openCourse(
      tester,
      reader,
      signIn: (_) async {
        signIns++;
        return false;
      },
    );
    await _tap(tester, '直播');
    await tester.pump();
    final before = reader.cancellations;
    await _tap(tester, '打开官方课程中心');
    await tester.pump();
    await tester.pump();
    expect(reader.cancellations, greaterThan(before));
    expect(platform.initialUrls, [SchoolEndpoints.classroomCourses]);
    final browser = tester.widget<ClassroomWebViewShell>(
      find.byType(ClassroomWebViewShell),
    );
    expect(browser.courseCenterOnly, isTrue);
    expect(find.text('合成课程中心'), findsOneWidget);
    expect(find.byTooltip('学校访问方式'), findsNothing);
    expect(find.byTooltip('继续导入'), findsNothing);

    pending.complete(_authentication);
    await tester.pump();
    expect(signIns, 0);
    await tester.tap(find.byTooltip('返回课程'));
    await tester.pumpAndSettle();
    expect(find.text('查询直播'), findsOneWidget);
    expect(
      find.byType(ClassroomWebViewShell, skipOffstage: false),
      findsNothing,
    );
    expect(reader.lists, 1);
    await _tap(tester, '打开官方课程中心');
    await tester.pump();
    await tester.pump();
    final reopened = tester.widget<ClassroomWebViewShell>(
      find.byType(ClassroomWebViewShell),
    );
    final decision = await reopened.shouldOverrideUrlLoading(
      reopened.tabs[reopened.active],
      NavigationAction(
        request: URLRequest(url: WebUri('http://qhz.bucm.edu.cn/cc/#/login')),
        isForMainFrame: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(decision, NavigationActionPolicy.CANCEL);
    expect(find.text('需要登录校园账号'), findsOneWidget);
    expect(signIns, 0);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets(
    'backgrounding a ready live card resumes in idle without auto-query until tapped',
    (tester) async {
      addTearDown(() {
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
      });
      final reader = _Reader();
      var signIns = 0;
      await _openCourse(
        tester,
        reader,
        signIn: (_) async {
          signIns++;
          return true;
        },
      );
      await _tap(tester, '直播');
      await tester.pumpAndSettle();
      expect(reader.lists, 1);
      expect(find.text('进入直播'), findsOneWidget);

      final before = reader.cancellations;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(reader.cancellations, before + 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('查询直播'), findsOneWidget);
      expect(find.text('进入直播'), findsNothing);
      expect(reader.lists, 1);
      expect(reader.preparations, 0);
      expect(signIns, 0);

      await _tap(tester, '查询直播');
      await tester.pumpAndSettle();
      expect(reader.lists, 2);
      expect(reader.preparations, 0);
      expect(signIns, 0);
      expect(find.text('进入直播'), findsOneWidget);
    },
  );
}
