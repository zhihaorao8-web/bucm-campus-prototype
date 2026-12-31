import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/config/playback_policy.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/platform/classroom_player.dart';
import 'package:campus_schedule/ui/classroom/classroom_player_page.dart';
import 'package:campus_schedule/ui/classroom/classroom_seek_surface.dart';
import 'package:campus_schedule/ui/common/app_info_disclosure.dart';

import 'support/memory_appearance.dart';

Map<String, Object?> liveSnapshot({
  bool playing = false,
  bool wanted = false,
  bool buffering = false,
  bool ended = false,
  bool recovering = false,
  String? error,
  String main = 'ppt',
  String? small = 'teacher',
  List<String> available = const ['ppt', 'teacher', 'student'],
  String watermark = '合成水印',
  bool? liveUpdates,
  int? liveRevision,
}) {
  final revision = liveRevision ?? (liveUpdates == true ? 1 : null);
  return {
    'session': 'synthetic-live-session',
    'main': main,
    'small': small,
    'available': available,
    'textures': [
      {'kind': main, 'texture': 1, 'ratio': 16 / 9},
      if (small != null) {'kind': small, 'texture': 2, 'ratio': 16 / 9},
    ],
    'playing': playing,
    'wanted': wanted,
    'buffering': buffering,
    'live': true,
    'ended': ended,
    'recovering': recovering,
    'position': 0,
    'duration': 0,
    'speed': 1.0,
    'watermark': watermark,
    'error': error,
    'liveUpdates': ?liveUpdates,
    'liveRevision': ?revision,
  };
}

ClassroomPlaybackProgress savedProgress(
  int position, {
  int duration = 600000,
}) => ClassroomPlaybackProgress(
  position: position,
  duration: duration,
  updatedAt: DateTime.utc(2030, 9, 1),
);

class MemoryProgressStore extends ClassroomPlaybackProgressStore {
  MemoryProgressStore();
  final values = <String, ClassroomPlaybackProgress>{};
  int epoch = 0;
  int reads = 0;
  int saves = 0;

  @override
  int get revision => epoch;

  @override
  Future<ClassroomPlaybackProgress?> lookup(
    ClassroomPlaybackIdentity identity,
  ) async {
    reads++;
    return values[identity.key];
  }

  @override
  Future<void> save(
    ClassroomPlaybackIdentity identity,
    ClassroomPlaybackProgress progress, {
    required int revision,
  }) async {
    saves++;
    if (revision != epoch) return;
    values[identity.key] = progress;
  }

  @override
  Future<void> clear() async {
    epoch++;
    values.clear();
    notifyListeners();
  }
}

Finder semanticsWithLabel(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
);

Finder _textButtonWithLabel(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((widget) => widget is TextButton),
);

Finder _iconButtonWithTooltip(String tooltip) => find.byWidgetPredicate(
  (widget) => widget is IconButton && widget.tooltip == tooltip,
);

LiveHarness _dualStreamLiveHarness({bool? liveUpdates}) => LiveHarness(
  liveSnapshot(
    playing: true,
    wanted: true,
    main: 'ppt',
    small: 'teacher',
    available: const ['ppt', 'teacher'],
    liveUpdates: liveUpdates,
  ),
);

Map<String, Object?> _singleTeacherLiveSnapshot({
  bool? liveUpdates,
  int? liveRevision,
  bool playing = true,
  bool wanted = true,
  bool ended = false,
  String? error,
}) => {
  ...liveSnapshot(
    playing: playing,
    wanted: wanted,
    ended: ended,
    error: error,
    main: 'teacher',
    small: null,
    available: const ['teacher'],
    liveUpdates: liveUpdates,
    liveRevision: liveRevision,
  ),
  'textures': const [
    {'kind': 'teacher', 'texture': 2, 'ratio': 16 / 9},
  ],
};

Future<void> _degradeDualStreamByPoll(
  WidgetTester tester,
  LiveHarness h,
) async {
  h.data
    ..clear()
    ..addAll(_singleTeacherLiveSnapshot());

  final pollsBefore = h.calls.where((call) => call.method == 'state').length;
  await tester.pump(PlaybackPolicy.statePoll);
  await tester.pump();
  await tester.pump();
  expect(
    h.calls.where((call) => call.method == 'state').length,
    greaterThan(pollsBefore),
  );
}

class LiveHarness {
  LiveHarness([Map<String, Object?>? data]) : data = data ?? liveSnapshot();
  final Map<String, Object?> data;
  final List<MethodCall> calls = <MethodCall>[];
  final List<MethodCall> systemCalls = <MethodCall>[];
  final List<Completer<Map<String, Object?>?>> watchLiveWaiters =
      <Completer<Map<String, Object?>?>>[];
  late ClassroomPlayerController player;
  Brightness brightness = Brightness.light;
  double textScale = 1.0;
  bool highContrast = false;
  bool disableAnimations = false;
  ClassroomPlaybackIdentity? identity;
  ClassroomPlaybackProgressStore? progressStore;
  static const channel = MethodChannel('synthetic-live-player');

  void setup() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final args = Map<String, Object?>.from(call.arguments as Map);
      switch (call.method) {
        case 'watchLive':
          final waiter = Completer<Map<String, Object?>?>();
          watchLiveWaiters.add(waiter);
          return waiter.future;
        case 'layout':
          data['main'] = args['main'];
          data['small'] = args['small'];
          data['textures'] = [
            {'kind': args['main'], 'texture': 1, 'ratio': 16 / 9},
            if (args['small'] != null)
              {'kind': args['small'], 'texture': 2, 'ratio': 16 / 9},
          ];
        case 'play':
          data['playing'] = true;
          data['wanted'] = true;
        case 'pause':
          data['playing'] = false;
          data['wanted'] = false;
        case 'dispose':
          return null;
      }
      return data;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    player = ClassroomPlayerController(
      ClassroomPlayerState(data),
      channel: channel,
    );
  }

  void setupSystemChannels() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      systemCalls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget wrap(Widget home) => MaterialApp(
    theme: ThemeData(brightness: brightness),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        highContrast: highContrast,
        disableAnimations: disableAnimations,
      ),
      child: child!,
    ),
    home: home,
  );

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(400, 800),
  }) async {
    setup();
    setupSystemChannels();
    setSize(tester, size);
    await tester.pumpWidget(
      appearanceScope(
        wrap(
          ClassroomPlayerPage(
            title: '合成直播课堂',
            controller: player,
            identity: identity,
            progressStore: progressStore,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> refresh(WidgetTester tester) async {
    await player.refresh();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pushWatchLive(
    WidgetTester tester,
    Map<String, Object?> next,
  ) async {
    final waiter = watchLiveWaiters.last;
    expect(waiter.isCompleted, isFalse);
    data
      ..clear()
      ..addAll(next)
      ..['liveRevision'] = watchLiveWaiters.length + 1;
    waiter.complete(Map<String, Object?>.from(data));
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('连接中 shows connecting status and labelled spinner', (
    tester,
  ) async {
    final h = LiveHarness(
      liveSnapshot(wanted: true, playing: false, buffering: true),
    );
    await h.open(tester);
    expect(find.text('连接中'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .semanticsLabel,
      '正在连接课堂直播',
    );
    await h.close(tester);
  });

  testWidgets('正在直播 shows live status without notice or spinner', (
    tester,
  ) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    await h.open(tester);
    expect(find.text('正在直播'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const ValueKey('classroom-live-notice')), findsNothing);
    await h.close(tester);
  });

  testWidgets('重连中 shows recovery notice and labelled spinner', (tester) async {
    final h = LiveHarness(
      liveSnapshot(playing: false, wanted: true, recovering: true),
    );
    await h.open(tester);
    expect(find.text('重连中'), findsOneWidget);
    expect(find.text('直播连接中断，正在尝试恢复…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .semanticsLabel,
      '直播断线重连中',
    );
    await h.close(tester);
  });

  testWidgets('已结束 shows end notice', (tester) async {
    final h = LiveHarness(
      liveSnapshot(wanted: false, playing: false, ended: true),
    );
    await h.open(tester);
    expect(find.text('已结束'), findsOneWidget);
    expect(find.text('本节课堂直播已结束，请返回课程页。'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await h.close(tester);
  });

  testWidgets('已暂停 shows paused status without notice', (tester) async {
    final h = LiveHarness(liveSnapshot(wanted: false, playing: false));
    await h.open(tester);
    expect(find.text('已暂停'), findsOneWidget);
    expect(find.byKey(const ValueKey('classroom-live-notice')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await h.close(tester);
  });

  testWidgets('暂不可播 shows exact Chinese strings for every error code', (
    tester,
  ) async {
    const errors = <String, String>{
      'AUTHENTICATION': '学校会话已失效，请返回并重新登录。',
      'FORBIDDEN': '学校暂未允许观看该直播。',
      'PLAYLIST': '直播清单暂未更新，请返回课堂重试。',
      'NETWORK': '直播网络连接异常，请返回课堂重试。',
      'CERTIFICATE': '学校媒体的安全连接未通过校验。',
      'UNTRUSTED': '媒体地址超出已验证的学校范围，请返回重试。',
      'UNKNOWN_FALLBACK': '课堂直播未能播放，请检查网络后返回重试。',
    };
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    await h.open(tester);
    for (final entry in errors.entries) {
      h.data['error'] = entry.key;
      await h.refresh(tester);
      expect(find.text('暂不可播'), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
    await h.close(tester);
  });

  testWidgets('live mode excludes every VOD control and never seeks', (
    tester,
  ) async {
    final h = LiveHarness(
      liveSnapshot(playing: true, wanted: true, small: null),
    );
    await h.open(tester);
    expect(find.byType(Slider), findsNothing);
    expect(find.text('播放速度'), findsNothing);
    expect(find.text('1.0×'), findsNothing);
    expect(find.byTooltip('后退10秒'), findsNothing);
    expect(find.byTooltip('前进10秒'), findsNothing);
    expect(find.byType(ClassroomSeekSurface), findsNothing);

    // Main picture exposes PPT主画面 with no swipe-to-seek hint.
    final main = tester.widget<Semantics>(semanticsWithLabel('PPT主画面'));
    expect(main.properties.hint, isNull);

    // The boundary stays visible while gestures and details live under help.
    expect(find.text('退后台停止 · 未上报'), findsOneWidget);
    final help = find.byType(AppInfoDisclosure);
    await tester.ensureVisible(help);
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('播放帮助'), findsOneWidget);
    expect(find.textContaining('退到后台将停止直播'), findsOneWidget);
    expect(find.textContaining('左右滑动主画面调整进度'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放帮助'), findsNothing);
    await tester.ensureVisible(semanticsWithLabel('PPT主画面'));

    // A horizontal drag over the live picture sends zero seek commands.
    await tester.drag(semanticsWithLabel('PPT主画面'), const Offset(120, 0));
    await tester.pump();
    expect(h.calls.where((call) => call.method == 'seek'), isEmpty);
    await h.close(tester);
  });

  testWidgets('live mode ignores pre-populated saved progress', (tester) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    final store = MemoryProgressStore();
    final id = ClassroomPlaybackIdentity(
      semester: '2030-2031-1',
      courseId: 'live-course',
      recordId: 'live-record',
    );
    store.values[id.key] = savedProgress(120000);
    h.identity = id;
    h.progressStore = store;
    await h.open(tester);

    expect(find.text('继续观看？'), findsNothing);
    expect(store.reads, 0);
    expect(store.saves, 0);
    expect(h.calls.where((call) => call.method == 'seek'), isEmpty);

    await h.close(tester);
    expect(store.reads, 0);
    expect(store.saves, 0);
    expect(h.calls.where((call) => call.method == 'seek'), isEmpty);
  });

  testWidgets('liveEdge button is tappable, tool-tipped and large enough', (
    tester,
  ) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    await h.open(tester);
    final edge = find.byKey(const ValueKey('classroom-live-edge'));
    expect(edge, findsOneWidget);
    expect(find.byTooltip('回到实时进度'), findsOneWidget);
    final size = tester.getSize(edge);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.tap(edge);
    await tester.pump();
    expect(h.calls.any((call) => call.method == 'liveEdge'), isTrue);
    await h.close(tester);
  });

  testWidgets('ended, recovering and error states disable live-edge and play', (
    tester,
  ) async {
    final configs = <Map<String, Object?>>[
      {'ended': true, 'wanted': false, 'playing': false},
      {'recovering': true, 'wanted': true, 'playing': false},
      {'error': 'NETWORK', 'wanted': true, 'playing': false},
    ];
    for (final config in configs) {
      final h = LiveHarness(liveSnapshot()..addAll(config));
      await h.open(tester);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey('classroom-live-edge')),
            )
            .onPressed,
        isNull,
      );
      final playPause = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton &&
            (widget.tooltip == '播放' || widget.tooltip == '暂停'),
      );
      expect(playPause, findsOneWidget);
      expect(tester.widget<IconButton>(playPause).onPressed, isNull);
      await h.close(tester);
    }
  });

  testWidgets('three-stream switching, small window, watermark, swap, close', (
    tester,
  ) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    await h.open(tester);

    expect(find.text('合成水印'), findsOneWidget);
    expect(semanticsWithLabel('教师小窗，点击交换主画面'), findsOneWidget);

    // Main ppt -> student.
    await tester.tap(find.byTooltip('选择主画面'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('学生').last);
    await tester.pumpAndSettle();
    expect(h.player.state.main, 'student');
    expect(h.player.state.small, 'teacher');

    // Small teacher -> ppt.
    await tester.tap(find.byTooltip('选择小窗画面'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PPT').last);
    await tester.pumpAndSettle();
    expect(h.player.state.main, 'student');
    expect(h.player.state.small, 'ppt');

    // Swap main/small -> ppt / student.
    await tester.tap(find.byTooltip('交换主画面与小窗'));
    await tester.pumpAndSettle();
    expect(h.player.state.main, 'ppt');
    expect(h.player.state.small, 'student');

    // Close and restore the small window.
    await tester.tap(find.byTooltip('关闭小窗'));
    await tester.pumpAndSettle();
    expect(h.player.state.small, isNull);
    expect(find.text('显示小窗'), findsOneWidget);
    await tester.tap(find.text('显示小窗'));
    await tester.pumpAndSettle();
    expect(h.player.state.main, 'ppt');
    expect(h.player.state.small, 'student');

    await h.close(tester);
  });

  testWidgets('fullscreen drawer switches views and swaps and closes small', (
    tester,
  ) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    await h.open(tester);

    expect(find.text('全屏'), findsOneWidget);
    expect(find.byTooltip('全屏'), findsOneWidget);
    await tester.tap(find.text('全屏'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('fullscreen-controls-panel')),
      findsOneWidget,
    );
    expect(find.text('合成水印'), findsOneWidget);

    await tester.tap(find.byTooltip('切换画面'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('classroom-view-drawer')), findsOneWidget);
    for (final kind in ['ppt', 'teacher', 'student']) {
      expect(find.byKey(ValueKey('main-view-$kind')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('small-view-off')), findsOneWidget);
    expect(find.byKey(const ValueKey('small-view-teacher')), findsOneWidget);
    expect(find.byKey(const ValueKey('small-view-student')), findsOneWidget);

    // Main ppt -> teacher swaps the existing small to ppt.
    await tester.tap(find.byKey(const ValueKey('main-view-teacher')));
    await tester.pump();
    expect(h.player.state.main, 'teacher');
    expect(h.player.state.small, 'ppt');

    await tester.tap(find.byKey(const ValueKey('small-view-student')));
    await tester.pump();
    expect(h.player.state.main, 'teacher');
    expect(h.player.state.small, 'student');

    await tester.tap(find.text('交换主画面与小窗'));
    await tester.pump();
    expect(h.player.state.main, 'student');
    expect(h.player.state.small, 'teacher');

    await tester.tap(find.byKey(const ValueKey('small-view-off')));
    await tester.pump();
    expect(h.player.state.small, isNull);

    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('退出全屏'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('light fullscreen overlay renders live-edge white', (
    tester,
  ) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    h.brightness = Brightness.light;
    await h.open(tester);

    final edge = find.byKey(const ValueKey('classroom-live-edge'));
    // Portrait keeps the theme default (no forced white foreground).
    expect(tester.widget<TextButton>(edge).style!.foregroundColor, isNull);

    await tester.tap(find.text('全屏'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(edge)
          .style!
          .foregroundColor!
          .resolve(<WidgetState>{}),
      Colors.white,
    );

    h.data['error'] = 'NETWORK';
    await h.refresh(tester);
    expect(
      tester.widget<TextButton>(edge).style!.foregroundColor!.resolve(
        <WidgetState>{WidgetState.disabled},
      ),
      Colors.white38,
    );
    await h.close(tester);
  });

  testWidgets(
    'system back exits fullscreen before popping and disposing once',
    (tester) async {
      final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
      h.setup();
      h.setupSystemChannels();
      h.setSize(tester, const Size(400, 800));
      await tester.pumpWidget(
        h.wrap(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ClassroomPlayerPage(
                      title: '合成直播课堂',
                      controller: h.player,
                    ),
                  ),
                ),
                child: const Text('打开合成直播'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开合成直播'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全屏'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('fullscreen-controls-panel')),
        findsOneWidget,
      );

      // First back exits fullscreen without popping the route.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('全屏'), findsOneWidget);
      expect(find.byType(ClassroomPlayerPage), findsOneWidget);
      expect(h.calls.where((call) => call.method == 'dispose'), isEmpty);

      // Second back pops the route and disposes the session exactly once.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('打开合成直播'), findsOneWidget);
      expect(h.calls.where((call) => call.method == 'dispose').length, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('background stops polling, disposes once and never pauses', (
    tester,
  ) async {
    final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
    await h.open(tester);

    // Polling is running.
    await tester.pump(PlaybackPolicy.statePoll);
    await tester.pump();
    final stateCalls = h.calls.where((call) => call.method == 'state').length;
    expect(stateCalls, greaterThan(0));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(h.calls.where((call) => call.method == 'pause'), isEmpty);
    expect(h.calls.where((call) => call.method == 'dispose').length, 1);

    // Polling stays stopped while in the background.
    await tester.pump(PlaybackPolicy.statePoll * 3);
    await tester.pump();
    expect(h.calls.where((call) => call.method == 'state').length, stateCalls);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('已退到后台，直播已停止，请返回课堂重新进入。'), findsOneWidget);

    // Disposing the page must not send a second dispose (idempotent).
    await h.close(tester);
    expect(h.calls.where((call) => call.method == 'dispose').length, 1);
  });

  testWidgets('polled negative live position keeps 正在直播, controls and errors', (
    tester,
  ) async {
    final h = LiveHarness(
      liveSnapshot(wanted: true, playing: false, buffering: true),
    );
    await h.open(tester);
    expect(find.text('连接中'), findsOneWidget);

    h.data['playing'] = true;
    h.data['wanted'] = true;
    h.data['buffering'] = false;
    h.data['position'] = -1500;
    h.data['duration'] = 12000;

    final pollsBefore = h.calls.where((call) => call.method == 'state').length;
    await tester.pump(PlaybackPolicy.statePoll);
    await tester.pump();
    await tester.pump();

    expect(
      h.calls.where((call) => call.method == 'state').length,
      greaterThan(pollsBefore),
    );
    expect(h.player.failure, isNull);
    expect(h.player.state.live, isTrue);
    expect(h.player.state.position, 0);
    expect(h.player.state.duration, 0);
    expect(find.text('正在直播'), findsOneWidget);
    expect(find.text('暂不可播'), findsNothing);
    expect(find.text('直播连接已中断，请返回课堂重试。'), findsNothing);
    expect(find.byKey(const ValueKey('classroom-live-notice')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final edge = find.byKey(const ValueKey('classroom-live-edge'));
    expect(tester.widget<TextButton>(edge).onPressed, isNotNull);
    await tester.tap(edge);
    await tester.pump();
    await tester.pump();
    expect(h.calls.where((call) => call.method == 'liveEdge').length, 1);
    expect(h.player.failure, isNull);
    expect(find.text('正在直播'), findsOneWidget);
    expect(find.byKey(const ValueKey('classroom-live-notice')), findsNothing);

    final pause = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == '暂停',
    );
    final play = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == '播放',
    );
    expect(pause, findsOneWidget);
    expect(tester.widget<IconButton>(pause).onPressed, isNotNull);
    await tester.tap(pause);
    await tester.pump();
    await tester.pump();
    expect(h.calls.where((call) => call.method == 'pause').length, 1);
    expect(h.player.failure, isNull);
    expect(find.text('已暂停'), findsOneWidget);
    expect(find.text('暂不可播'), findsNothing);
    expect(find.byKey(const ValueKey('classroom-live-notice')), findsNothing);
    expect(play, findsOneWidget);
    expect(tester.widget<IconButton>(play).onPressed, isNotNull);

    h.data['position'] = -2000;
    h.data['duration'] = -1;
    h.data['error'] = 'NETWORK';
    final pollsBeforeError = h.calls
        .where((call) => call.method == 'state')
        .length;
    await tester.pump(PlaybackPolicy.statePoll);
    await tester.pump();
    await tester.pump();
    expect(
      h.calls.where((call) => call.method == 'state').length,
      greaterThan(pollsBeforeError),
    );
    expect(h.player.failure, isNull);
    expect(find.text('暂不可播'), findsOneWidget);
    expect(find.text('直播网络连接异常，请返回课堂重试。'), findsOneWidget);
    expect(find.text('直播连接已中断，请返回课堂重试。'), findsNothing);
    expect(tester.widget<TextButton>(edge).onPressed, isNull);
    expect(tester.widget<IconButton>(play).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await h.close(tester);
  });

  testWidgets(
    'polled dual-stream degradation keeps 正在直播, drops failed view and keeps live controls',
    (tester) async {
      final h = _dualStreamLiveHarness();
      await h.open(tester);
      expect(find.text('正在直播'), findsOneWidget);
      expect(semanticsWithLabel('PPT主画面'), findsOneWidget);
      expect(semanticsWithLabel('教师小窗，点击交换主画面'), findsOneWidget);
      expect(find.text('主画面 · PPT'), findsOneWidget);
      expect(find.text('小窗 · 教师'), findsOneWidget);
      final help = find.byType(AppInfoDisclosure);
      expect(tester.widget<AppInfoDisclosure>(help).label, '播放帮助');
      expect(
        tester.widget<AppInfoDisclosure>(help).content,
        contains('单指拖动、双指缩放小窗'),
      );
      expect(find.textContaining('单指拖动、双指缩放小窗'), findsNothing);

      await _degradeDualStreamByPoll(tester, h);

      expect(h.player.failure, isNull);
      expect(h.player.state.session, 'synthetic-live-session');
      expect(h.player.state.live, isTrue);
      expect(h.player.state.main, 'teacher');
      expect(h.player.state.small, isNull);
      expect(h.player.state.available, ['teacher']);
      expect(h.player.state.textures, hasLength(1));
      expect(h.player.state.textures.single['kind'], 'teacher');
      expect(h.player.state.textures.single['texture'], 2);
      expect(h.player.state.playing, isTrue);
      expect(h.player.state.error, isNull);

      expect(find.text('正在直播'), findsOneWidget);
      expect(find.text('暂不可播'), findsNothing);
      expect(find.text('已结束'), findsNothing);
      expect(find.byKey(const ValueKey('classroom-live-notice')), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('合成水印'), findsOneWidget);

      // Main viewport switched to teacher, small window and small hint gone.
      expect(semanticsWithLabel('教师主画面'), findsOneWidget);
      expect(semanticsWithLabel('PPT主画面'), findsNothing);
      expect(semanticsWithLabel('教师小窗，点击交换主画面'), findsNothing);
      expect(find.byType(Texture), findsOneWidget);
      expect(tester.widget<Texture>(find.byType(Texture)).textureId, 2);
      expect(find.text('主画面 · 教师'), findsOneWidget);
      expect(find.text('主画面 · PPT'), findsNothing);
      expect(find.text('小窗 · 已关闭'), findsOneWidget);
      expect(find.textContaining('单指拖动、双指缩放小窗'), findsNothing);
      expect(
        tester.widget<AppInfoDisclosure>(help).content,
        isNot(contains('小窗')),
      );
      expect(find.text('退后台停止 · 未上报'), findsOneWidget);

      // No VOD controls appear after degradation.
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(ClassroomSeekSurface), findsNothing);
      expect(find.text('播放速度'), findsNothing);
      expect(find.text('1.0×'), findsNothing);
      expect(find.byTooltip('后退10秒'), findsNothing);
      expect(find.byTooltip('前进10秒'), findsNothing);
      expect(
        tester.widget<Semantics>(semanticsWithLabel('教师主画面')).properties.hint,
        isNull,
      );
      expect(h.calls.where((call) => call.method == 'seek'), isEmpty);

      // Portrait main menu omits PPT; reselecting active main sends no layout.
      await tester.tap(find.byTooltip('选择主画面'));
      await tester.pumpAndSettle();
      expect(find.text('PPT'), findsNothing);
      expect(find.text('教师'), findsOneWidget);
      await tester.tap(find.text('教师'));
      await tester.pumpAndSettle();
      expect(h.calls.where((call) => call.method == 'layout'), isEmpty);

      // Single-stream live disables small-window menu, restore and swap.
      final smallMenu = find.byWidgetPredicate(
        (widget) =>
            widget is PopupMenuButton<String> && widget.tooltip == '选择小窗画面',
      );
      expect(smallMenu, findsOneWidget);
      expect(
        tester.widget<PopupMenuButton<String>>(smallMenu).enabled,
        isFalse,
      );
      await tester.tap(smallMenu);
      await tester.pumpAndSettle();
      expect(find.text('教师'), findsNothing);
      expect(
        tester.widget<TextButton>(_textButtonWithLabel('显示小窗')).onPressed,
        isNull,
      );
      expect(
        tester.widget<IconButton>(_iconButtonWithTooltip('交换主画面与小窗')).onPressed,
        isNull,
      );

      // Live controls remain active: liveEdge, pause/play, fullscreen drawer.
      final edge = find.byKey(const ValueKey('classroom-live-edge'));
      expect(tester.widget<TextButton>(edge).onPressed, isNotNull);
      await tester.tap(edge);
      await tester.pump();
      await tester.pump();
      expect(h.calls.where((call) => call.method == 'liveEdge').length, 1);

      final pause = _iconButtonWithTooltip('暂停');
      final play = _iconButtonWithTooltip('播放');
      expect(tester.widget<IconButton>(pause).onPressed, isNotNull);
      await tester.tap(pause);
      await tester.pump();
      await tester.pump();
      expect(h.calls.where((call) => call.method == 'pause').length, 1);
      expect(find.text('已暂停'), findsOneWidget);
      expect(tester.widget<IconButton>(play).onPressed, isNotNull);
      await tester.tap(play);
      await tester.pump();
      await tester.pump();
      expect(h.calls.where((call) => call.method == 'play').length, 1);
      expect(find.text('正在直播'), findsOneWidget);

      await tester.tap(find.text('全屏'));
      await tester.pumpAndSettle();
      expect(find.text('正在直播'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      await tester.tap(find.byTooltip('切换画面'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('main-view-teacher')), findsOneWidget);
      expect(find.byKey(const ValueKey('main-view-ppt')), findsNothing);
      expect(find.byKey(const ValueKey('small-view-off')), findsOneWidget);
      expect(find.byKey(const ValueKey('small-view-ppt')), findsNothing);
      expect(find.byKey(const ValueKey('small-view-teacher')), findsNothing);
      expect(
        tester.widget<TextButton>(_textButtonWithLabel('交换主画面与小窗')).onPressed,
        isNull,
      );
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('退出全屏'), findsOneWidget);
      await h.close(tester);
    },
  );

  for (final tooltip in ['选择主画面', '选择小窗画面']) {
    testWidgets(
      'open $tooltip menu ignores expired stream after degradation poll',
      (tester) async {
        final h = _dualStreamLiveHarness();
        await h.open(tester);
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
        expect(find.text('PPT'), findsOneWidget);

        await _degradeDualStreamByPoll(tester, h);
        await tester.tap(find.text('PPT'));
        await tester.pumpAndSettle();

        expect(h.calls.where((call) => call.method == 'layout'), isEmpty);
        expect(h.player.failure, isNull);
        expect(h.player.state.main, 'teacher');
        expect(h.player.state.small, isNull);
        expect(find.text('正在直播'), findsOneWidget);
        expect(semanticsWithLabel('教师主画面'), findsOneWidget);
        await h.close(tester);
      },
    );
  }

  testWidgets('open fullscreen view drawer drops failed stream on poll', (
    tester,
  ) async {
    final h = _dualStreamLiveHarness();
    await h.open(tester);
    await tester.tap(find.text('全屏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换画面'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('main-view-ppt')), findsOneWidget);
    expect(find.byKey(const ValueKey('small-view-teacher')), findsOneWidget);

    await _degradeDualStreamByPoll(tester, h);

    expect(find.byKey(const ValueKey('classroom-view-drawer')), findsOneWidget);
    expect(find.byKey(const ValueKey('main-view-ppt')), findsNothing);
    expect(find.byKey(const ValueKey('small-view-teacher')), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('main-view-teacher')))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('small-view-off')))
          .selected,
      isTrue,
    );
    expect(
      tester.widget<TextButton>(_textButtonWithLabel('交换主画面与小窗')).onPressed,
      isNull,
    );

    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('正在直播'), findsOneWidget);
    expect(semanticsWithLabel('教师主画面'), findsOneWidget);
    expect(semanticsWithLabel('教师小窗，点击交换主画面'), findsNothing);
    await h.close(tester);
  });

  for (final terminal in ['ended', 'error']) {
    testWidgets(
      'watchLive pushes degradation without state polling and stops on $terminal',
      (tester) async {
        final h = _dualStreamLiveHarness(liveUpdates: true);
        await h.open(tester);

        final initialWatch = h.calls
            .where((call) => call.method == 'watchLive')
            .single;
        expect(initialWatch.arguments, {'session': 'synthetic-live-session'});
        expect(h.calls.where((call) => call.method == 'state'), isEmpty);
        expect(find.text('正在直播'), findsOneWidget);
        expect(semanticsWithLabel('PPT主画面'), findsOneWidget);

        // Steady wait triggers neither periodic state nor duplicate watchLive.
        await tester.pump(PlaybackPolicy.statePoll * 5);
        await tester.pump();
        expect(h.calls.where((call) => call.method == 'state'), isEmpty);
        expect(
          h.calls.where((call) => call.method == 'watchLive'),
          hasLength(1),
        );

        // Commands respond independently while watchLive is waiting.
        final edge = find.byKey(const ValueKey('classroom-live-edge'));
        await tester.tap(edge);
        await tester.pump();
        await tester.pump();
        expect(
          h.calls.where((call) => call.method == 'liveEdge'),
          hasLength(1),
        );
        expect(
          h.calls.where((call) => call.method == 'watchLive'),
          hasLength(1),
        );

        // Passive push degrades dual-stream to teacher without manual refresh.
        await h.pushWatchLive(
          tester,
          _singleTeacherLiveSnapshot(liveUpdates: true),
        );
        expect(h.calls.where((call) => call.method == 'state'), isEmpty);
        expect(
          h.calls.where((call) => call.method == 'watchLive'),
          hasLength(2),
        );
        expect(find.text('正在直播'), findsOneWidget);
        expect(semanticsWithLabel('教师主画面'), findsOneWidget);
        expect(semanticsWithLabel('PPT主画面'), findsNothing);
        expect(semanticsWithLabel('教师小窗，点击交换主画面'), findsNothing);
        expect(tester.widget<Texture>(find.byType(Texture)).textureId, 2);
        expect(find.byType(Slider), findsNothing);
        expect(tester.widget<TextButton>(edge).onPressed, isNotNull);

        // Terminal update updates UI, disables controls, and stops waiting.
        await h.pushWatchLive(
          tester,
          _singleTeacherLiveSnapshot(
            liveUpdates: true,
            playing: false,
            wanted: terminal == 'error',
            ended: terminal == 'ended',
            error: terminal == 'error' ? 'NETWORK' : null,
          ),
        );
        await tester.pump(PlaybackPolicy.statePoll * 3);
        await tester.pump();
        expect(
          h.calls.where((call) => call.method == 'watchLive'),
          hasLength(2),
        );
        expect(h.calls.where((call) => call.method == 'state'), isEmpty);
        expect(find.text(terminal == 'ended' ? '已结束' : '暂不可播'), findsOneWidget);
        expect(
          find.text(
            terminal == 'ended' ? '本节课堂直播已结束，请返回课程页。' : '直播网络连接异常，请返回课堂重试。',
          ),
          findsOneWidget,
        );
        expect(tester.widget<TextButton>(edge).onPressed, isNull);
        final playPause = find.byWidgetPredicate(
          (widget) =>
              widget is IconButton &&
              (widget.tooltip == '播放' || widget.tooltip == '暂停'),
        );
        expect(tester.widget<IconButton>(playPause).onPressed, isNull);

        await h.close(tester);
        expect(h.calls.where((call) => call.method == 'dispose'), hasLength(1));
      },
    );
  }

  testWidgets(
    'watchLive late update after background release cannot overwrite notice',
    (tester) async {
      addTearDown(() {
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
      });
      final h = LiveHarness(
        liveSnapshot(playing: true, wanted: true, liveUpdates: true),
      );
      await h.open(tester);
      expect(h.calls.where((call) => call.method == 'watchLive'), hasLength(1));
      final pendingWatch = h.watchLiveWaiters.single;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(h.calls.where((call) => call.method == 'pause'), isEmpty);
      expect(h.calls.where((call) => call.method == 'dispose'), hasLength(1));

      // A late watchLive response must not overwrite the background notice.
      pendingWatch.complete(
        _singleTeacherLiveSnapshot(liveUpdates: true, liveRevision: 2),
      );
      await tester.pump();
      await tester.pump(PlaybackPolicy.statePoll * 3);
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('暂不可播'), findsOneWidget);
      expect(find.text('已退到后台，直播已停止，请返回课堂重新进入。'), findsOneWidget);
      expect(find.text('正在直播'), findsNothing);
      expect(h.calls.where((call) => call.method == 'watchLive'), hasLength(1));
      expect(h.calls.where((call) => call.method == 'state'), isEmpty);

      await h.close(tester);
      expect(h.calls.where((call) => call.method == 'dispose'), hasLength(1));
    },
  );

  for (final brightness in Brightness.values) {
    for (final (size, orientation) in [
      (const Size(320, 740), 'portrait'),
      (const Size(640, 320), 'landscape'),
    ]) {
      testWidgets('responsive $orientation $brightness stays stable', (
        tester,
      ) async {
        final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
        h.brightness = brightness;
        h.textScale = 2.0;
        h.highContrast = true;
        h.disableAnimations = true;
        await h.open(tester, size: size);
        expect(tester.takeException(), isNull);

        // The 16:9 viewport can push the live controls below the fold in a
        // short landscape window, so reveal them before asserting.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('classroom-live-edge')),
          120,
        );
        await tester.pump();
        expect(find.text('正在直播'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('classroom-live-edge')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const ValueKey('classroom-live-edge')),
        );
        await tester.tap(find.byKey(const ValueKey('classroom-live-edge')));
        await tester.pump();
        expect(h.calls.any((call) => call.method == 'liveEdge'), isTrue);

        await tester.ensureVisible(find.text('全屏'));
        await tester.tap(find.text('全屏'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('fullscreen-controls-panel')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Material>(
                find.byKey(const ValueKey('fullscreen-transparent-controls')),
              )
              .type,
          MaterialType.transparency,
        );
        expect(tester.takeException(), isNull);
        await h.close(tester);
      });
    }
  }

  testWidgets(
    'non-fullscreen landscape clamps video height so live controls stay on screen',
    (tester) async {
      final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
      await h.open(tester, size: const Size(914, 411));
      final viewportRect = tester.getRect(
        find.byKey(const ValueKey('classroom-player-viewport')),
      );
      final liveEdgeRect = tester.getRect(
        find.byKey(const ValueKey('classroom-live-edge')),
      );
      expect(viewportRect.height, lessThan(260));
      expect(liveEdgeRect.bottom, lessThanOrEqualTo(411));
      expect(tester.takeException(), isNull);
      await h.close(tester);
    },
  );

  testWidgets(
    'live-edge button renders outlined capsule when active and gradient scrim in fullscreen',
    (tester) async {
      final h = LiveHarness(liveSnapshot(playing: true, wanted: true));
      await h.open(tester);
      final edgeFinder = find.byKey(const ValueKey('classroom-live-edge'));
      final portraitEdge = tester.widget<TextButton>(edgeFinder);
      expect(portraitEdge.style?.side?.resolve(<WidgetState>{}), isNotNull);
      expect(
        portraitEdge.style?.shape?.resolve(<WidgetState>{}),
        isA<RoundedRectangleBorder>(),
      );

      await tester.tap(find.text('全屏'));
      await tester.pumpAndSettle();
      final scrim = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('fullscreen-live-scrim')),
      );
      expect(scrim.decoration, isA<BoxDecoration>());
      expect(
        (scrim.decoration as BoxDecoration).gradient,
        isA<LinearGradient>(),
      );
      expect(
        tester
            .widget<Material>(
              find.byKey(const ValueKey('fullscreen-transparent-controls')),
            )
            .type,
        MaterialType.transparency,
      );
      final overlayEdge = tester.widget<TextButton>(edgeFinder);
      expect(overlayEdge.style?.side?.resolve(<WidgetState>{}), isNotNull);

      h.data['error'] = 'NETWORK';
      await h.refresh(tester);
      final disabledEdge = tester.widget<TextButton>(edgeFinder);
      expect(disabledEdge.style?.side, isNull);
      await h.close(tester);
    },
  );

  testWidgets(
    'live error state uses theme error color in portrait and overlay',
    (tester) async {
      final dark = LiveHarness(liveSnapshot(error: 'NETWORK'));
      dark.brightness = Brightness.dark;
      await dark.open(tester);
      final darkStatus = tester.widget<Text>(find.text('暂不可播'));
      final darkNotice = tester.widget<Text>(
        find.byKey(const ValueKey('classroom-live-notice')),
      );
      final darkError = Theme.of(
        tester.element(find.text('暂不可播')),
      ).colorScheme.error;
      expect(darkStatus.style?.color, darkError);
      expect(darkNotice.style?.color, darkError);
      await dark.close(tester);

      final light = LiveHarness(liveSnapshot(error: 'NETWORK'));
      light.brightness = Brightness.light;
      await light.open(tester);
      final lightError = Theme.of(
        tester.element(find.text('暂不可播')),
      ).colorScheme.error;
      expect(tester.widget<Text>(find.text('暂不可播')).style?.color, lightError);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('classroom-live-notice')))
            .style
            ?.color,
        lightError,
      );

      await tester.tap(find.text('全屏'));
      await tester.pumpAndSettle();
      final overlayTheme = Theme.of(tester.element(find.text('暂不可播')));
      final overlayError = overlayTheme.colorScheme.error;
      expect(overlayTheme.brightness, Brightness.dark);
      expect(overlayError, isNot(equals(lightError)));
      expect(tester.widget<Text>(find.text('暂不可播')).style?.color, overlayError);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('classroom-live-notice')))
            .style
            ?.color,
        overlayError,
      );
      await light.close(tester);
    },
  );
}
