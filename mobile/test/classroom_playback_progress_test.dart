import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/config/playback_policy.dart';
import 'package:campus_schedule/config/storage_policy.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/data/classroom_playback_progress.dart';
import 'package:campus_schedule/application/classroom_playback_progress_session.dart';
import 'package:campus_schedule/platform/classroom_player.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:campus_schedule/application/classroom_stores.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/ui/classroom/classroom_player_page.dart';
import 'package:campus_schedule/ui/classroom/classroom_player_route.dart';
import 'package:campus_schedule/ui/classroom/classroom_seek_surface.dart';
import 'package:campus_schedule/ui/classroom/classroom_course_page.dart';
import 'package:campus_schedule/platform/classroom_access.dart';
import 'package:campus_schedule/platform/classroom_session_cache.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'classroom_recovery_page_test.dart' as fake;
import 'classroom_name_merge_test.dart' as sources;
import 'support/memory_classroom_library.dart';
import 'support/memory_appearance.dart';
import 'classroom_player_test.dart' show snapshot;

ClassroomPlaybackIdentity identity({
  String semester = '2030-2031-1',
  String course = 'source-a',
}) => ClassroomPlaybackIdentity(
  semester: semester,
  courseId: course,
  recordId: 'same-record',
);
ClassroomPlaybackProgress progress(int position, {int duration = 600000}) =>
    ClassroomPlaybackProgress(
      position: position,
      duration: duration,
      updatedAt: DateTime.utc(2030, 9, 1),
    );

class MemoryProgress extends ClassroomPlaybackProgressStore {
  final values = <String, ClassroomPlaybackProgress>{};
  int epoch = 0, writes = 0, reads = 0, saveCalls = 0;
  bool failRead = false, failSave = false;
  Completer<ClassroomPlaybackProgress?>? readGate;
  Completer<void>? writeGate;
  @override
  int get revision => epoch;
  @override
  Future<ClassroomPlaybackProgress?> lookup(
    ClassroomPlaybackIdentity identity,
  ) async {
    reads++;
    if (failRead) throw const FormatException('synthetic damaged file');
    return readGate?.future ?? values[identity.key];
  }

  @override
  Future<void> save(
    ClassroomPlaybackIdentity identity,
    ClassroomPlaybackProgress progress, {
    required int revision,
  }) async {
    saveCalls++;
    if (failSave) throw FileSystemException('synthetic storage failure');
    if (writeGate != null) await writeGate!.future;
    if (revision != epoch) return;
    writes++;
    values[identity.key] = progress;
  }

  @override
  Future<void> clear() async {
    epoch++;
    values.clear();
    notifyListeners();
  }
}

class ProgressHarness {
  final store = MemoryProgress();
  final id = identity();
  final data = snapshot()
    ..addAll({'position': 0, 'playing': false, 'wanted': false});
  final commands = <String>[];
  static const channel = MethodChannel('synthetic-local-progress');
  late ClassroomPlayerController player;
  ClassroomPlaybackProgressSession? session;
  Completer<void>? seekGate;
  bool foreground = true;

  void setup() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      commands.add(call.method);
      final args = Map<String, Object?>.from(call.arguments as Map);
      if (call.method == 'seek') {
        if (seekGate != null) await seekGate!.future;
        data['position'] = args['position'];
      }
      if (call.method == 'pause') {
        data.addAll({'playing': false, 'wanted': false});
      }
      if (call.method == 'play') data.addAll({'playing': true, 'wanted': true});
      return call.method == 'dispose' ? null : data;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    player = ClassroomPlayerController(
      ClassroomPlayerState(data),
      channel: channel,
    );
  }

  Future<void> start(WidgetTester tester) async {
    setup();
    session = ClassroomPlaybackProgressSession(
      player: player,
      identity: id,
      store: store,
      canPlay: () => foreground,
    )..start();
    await tester.pump();
  }

  Future<void> refresh(WidgetTester tester) async {
    await player.refresh();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    session?.dispose();
    player.dispose();
    await tester.pump();
  }
}

void main() {
  setUpAll(() async {
    await rootBundle.loadString('assets/classroom.js');
    await rootBundle.loadString('assets/classroom-entry.js');
  });
  test(
    'resume boundaries reject short, completed, unknown or changed duration',
    () {
      expect(progress(9999).resumePosition(600000), isNull);
      expect(progress(10000).resumePosition(600000), 10000);
      expect(progress(570000).resumePosition(600000), 570000);
      expect(progress(570001).resumePosition(600000), isNull);
      expect(progress(600000).resumePosition(600000), isNull);
      expect(progress(120000).resumePosition(0), isNull);
      expect(progress(120000).resumePosition(590000), isNull);
      expect(progress(120000).resumePosition(601000), 120000);
      expect(() => progress(-1), throwsFormatException);
      expect(() => progress(600001), throwsFormatException);
      expect(() => progress(0, duration: 0), throwsFormatException);
    },
  );

  test(
    'persistent store isolates semester and source; corrupt/save-failed files are retained; clear blocks stale writes',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'synthetic-local-progress-',
      );
      final store = ClassroomPlaybackProgressStore(directory: dir);
      final file = File('${dir.path}/classroom-progress-v1.json');
      try {
        final ids = [
          identity(),
          identity(course: 'source-b'),
          identity(semester: '2031-2032-1'),
        ];
        for (var i = 0; i < ids.length; i++) {
          await store.save(
            ids[i],
            progress((i + 1) * 12000),
            revision: store.revision,
          );
        }
        final reopened = ClassroomPlaybackProgressStore(directory: dir);
        for (var i = 0; i < ids.length; i++) {
          expect((await reopened.lookup(ids[i]))!.position, (i + 1) * 12000);
        }
        final json = jsonDecode(await file.readAsString()) as Map;
        final record = (json['records'] as Map).values.first as Map;
        expect(record.keys.toSet(), {'position', 'duration', 'updatedAt'});
        final before = await file.readAsString();
        await Directory('${file.path}.pending').create();
        await expectLater(
          store.save(ids[0], progress(50000), revision: store.revision),
          throwsA(isA<FileSystemException>()),
        );
        expect(await file.readAsString(), before);
        await Directory('${file.path}.pending').delete();
        await file.writeAsString('{damaged-synthetic-progress');
        await expectLater(store.lookup(ids[0]), throwsFormatException);
        await expectLater(
          store.save(ids[0], progress(50000), revision: store.revision),
          throwsFormatException,
        );
        expect(await file.readAsString(), '{damaged-synthetic-progress');
        await store.clear();
        final epoch = store.revision;
        final late = store.save(ids[0], progress(60000), revision: epoch);
        final clear = store.clear();
        await Future.wait([late, clear]);
        await store.save(ids[0], progress(60000), revision: epoch);
        expect(await file.exists(), isFalse);
        expect(await store.lookup(ids[0]), isNull);
      } finally {
        store.dispose();
        await dir.delete(recursive: true);
      }
    },
  );

  testWidgets('paused timers skip writes and save seek and exit changes', (
    tester,
  ) async {
    final h = ProgressHarness();
    h.store.values[h.id.key] = progress(120000);
    await h.start(tester);
    expect(h.session!.choicePosition, 120000);
    expect(h.session!.blocked, isTrue);
    expect(h.store.saveCalls, 0);
    await h.session!.choose(resume: true);
    expect(h.data['position'], 120000);
    expect(h.data['playing'], isTrue);
    expect(h.store.saveCalls, 1);
    h.data['position'] = 125000;
    await h.refresh(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(h.store.values[h.id.key]!.position, 125000);
    expect(h.store.saveCalls, 2);

    await h.player.command('pause');
    await tester.pump(const Duration(minutes: 1));
    expect(h.store.saveCalls, 2);
    await h.player.command('seek', {'position': 128000});
    await tester.pump(const Duration(seconds: 5));
    expect(h.store.values[h.id.key]!.position, 128000);
    expect(h.store.saveCalls, 3);

    await h.player.command('seek', {'position': 130000});
    await h.close(tester);
    expect(h.store.values[h.id.key]!.position, 130000);
    expect(h.store.saveCalls, 4);
    expect(h.commands, isNot(contains('report')));
  });

  testWidgets('deduplication uses the clamped position and the duration', (
    tester,
  ) async {
    final h = ProgressHarness();
    h.data.addAll({'position': 601000, 'duration': 600000});
    await h.start(tester);
    await h.player.command('play');
    await h.session!.save();
    expect(h.store.values[h.id.key]!.position, 600000);
    expect(h.store.saveCalls, 1);

    h.data['position'] = 600000;
    await h.refresh(tester);
    await h.session!.save();
    expect(h.store.saveCalls, 1);

    h.data['duration'] = 601000;
    await h.refresh(tester);
    await h.session!.save();
    expect(h.store.values[h.id.key]!.position, 600000);
    expect(h.store.values[h.id.key]!.duration, 601000);
    expect(h.store.saveCalls, 2);
    await h.close(tester);
    expect(h.store.saveCalls, 2);
  });

  testWidgets(
    'unknown duration waits; from-start seeks zero; background decision does not play',
    (tester) async {
      final h = ProgressHarness();
      h.data['duration'] = 0;
      h.store.values[h.id.key] = progress(120000);
      await h.start(tester);
      expect(h.session!.blocked, isTrue);
      expect(h.session!.choicePosition, isNull);
      h.data['duration'] = 600000;
      await h.refresh(tester);
      expect(h.session!.choicePosition, 120000);
      h.foreground = false;
      await h.session!.choose(resume: false);
      expect(h.data['position'], 0);
      expect(h.commands, isNot(contains('play')));
      expect(h.store.values[h.id.key]!.position, 0);
      await h.close(tester);
    },
  );

  testWidgets(
    'read and save failures do not block manual playback or destroy old progress',
    (tester) async {
      final h = ProgressHarness();
      h.store.failRead = true;
      await h.start(tester);
      expect(h.session!.ready, isTrue);
      expect(h.session!.warning, contains('未能读取'));
      await h.player.command('play');
      await tester.pump(const Duration(seconds: 10));
      expect(h.store.saveCalls, 0);
      await h.close(tester);
      expect(h.store.saveCalls, 0);
      final write = ProgressHarness();
      write.data['position'] = 30000;
      await write.start(tester);
      await write.player.command('play');
      await write.session!.save();
      expect(write.store.values[write.id.key]!.position, 30000);

      write.store.failSave = true;
      await write.player.command('seek', {'position': 40000});
      await write.session!.save();
      expect(write.session!.warning, contains('未能保存'));
      expect(write.player.state.playing, isTrue);
      expect(write.store.saveCalls, 2);
      write.store.failSave = false;
      await tester.pump(const Duration(seconds: 10));
      await write.close(tester);
      expect(write.store.saveCalls, 2);
      expect(write.store.values[write.id.key]!.position, 30000);
    },
  );

  testWidgets(
    'unknown duration times out to manual start without a late resume prompt',
    (tester) async {
      final h = ProgressHarness();
      h.data['duration'] = 0;
      h.store.values[h.id.key] = progress(120000);
      await h.start(tester);
      await tester.pump(const Duration(seconds: 10));
      expect(h.session!.blocked, isFalse);
      expect(h.session!.warning, contains('从头播放'));
      expect(h.store.values[h.id.key]!.position, 120000);
      h.data['duration'] = 600000;
      await h.refresh(tester);
      expect(h.session!.choicePosition, isNull);
      expect(h.commands, isNot(contains('seek')));
      await h.close(tester);
    },
  );

  testWidgets(
    'clear while reading or seeking blocks late old-account data and playback',
    (tester) async {
      final h = ProgressHarness();
      h.store.readGate = Completer();
      await h.start(tester);
      await h.store.clear();
      h.store.readGate!.complete(progress(120000));
      await tester.pump();
      expect(h.session!.invalidated, isTrue);
      expect(h.session!.choicePosition, isNull);
      await h.close(tester);
      final seek = ProgressHarness();
      seek.store.values[seek.id.key] = progress(120000);
      await seek.start(tester);
      seek.seekGate = Completer();
      final choosing = seek.session!.choose(resume: true);
      await tester.pump();
      await seek.store.clear();
      seek.seekGate!.complete();
      await choosing;
      expect(seek.session!.invalidated, isTrue);
      expect(seek.commands, isNot(contains('play')));
      expect(seek.store.values, isEmpty);
      await seek.close(tester);
    },
  );

  testWidgets('final progress is queued after an in-flight save', (
    tester,
  ) async {
    final h = ProgressHarness();
    h.data['position'] = 40000;
    await h.start(tester);
    await h.player.command('play');
    await h.session!.save();
    expect(h.store.values[h.id.key]!.position, 40000);

    h.store.writeGate = Completer();
    await h.player.command('seek', {'position': 30000});
    final writing = h.session!.save();
    await h.player.command('seek', {'position': 40000});
    await h.session!.save();
    await h.close(tester);
    expect(h.store.saveCalls, 2);
    h.store.writeGate!.complete();
    await writing;
    await tester.pump();
    expect(h.store.saveCalls, 3);
    expect(h.store.writes, 3);
    expect(h.store.values[h.id.key]!.position, 40000);
  });

  testWidgets('clear blocks an in-flight save and its queued change', (
    tester,
  ) async {
    final h = ProgressHarness();
    await h.start(tester);
    await h.player.command('play');
    await h.player.command('seek', {'position': 30000});
    await h.session!.save();
    expect(h.store.writes, 1);

    h.store.writeGate = Completer();
    await h.player.command('seek', {'position': 40000});
    final writing = h.session!.save();
    await h.player.command('seek', {'position': 50000});
    await h.session!.save();
    await h.store.clear();
    expect(h.session!.invalidated, isTrue);
    h.store.writeGate!.complete();
    await writing;
    await h.close(tester);
    expect(h.store.saveCalls, 2);
    expect(h.store.writes, 1);
    expect(h.store.values, isEmpty);
  });

  for (final choice in ['继续观看', '从头播放', '返回列表', '清除会话']) {
    testWidgets('resume dialog handles $choice before playback', (
      tester,
    ) async {
      final h = ProgressHarness();
      h.store.values[h.id.key] = progress(120000);
      h.setup();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      const capture = bool.fromEnvironment('CAPTURE_PREVIEW');
      if (capture) {
        await tester.runAsync(() async {
          final bytes = await File('C:/Windows/Fonts/msyh.ttc').readAsBytes();
          await (FontLoader(
            'PreviewChinese',
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
          final icons = await File(
            '../build/toolchain/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
          ).readAsBytes();
          await (FontLoader(
            'MaterialIcons',
          )..addFont(Future.value(ByteData.sublistView(icons)))).load();
        });
      }
      final boundary = GlobalKey();
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              brightness: choice == '从头播放' ? Brightness.dark : Brightness.light,
              fontFamily: capture ? 'PreviewChinese' : null,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  child: const Text('打开合成回放'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ClassroomPlayerPage(
                        title: '合成课堂',
                        controller: h.player,
                        identity: h.id,
                        progressStore: h.store,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开合成回放'));
      await tester.pumpAndSettle();
      expect(find.text('继续观看？'), findsOneWidget);
      expect(find.textContaining('02:00'), findsWidgets);
      expect(h.commands, isNot(contains('play')));
      if (capture && ['继续观看', '从头播放'].contains(choice)) {
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File(
            '../dist/flutter-preview/resume-${choice == '从头播放' ? 'dark' : 'light'}.png',
          );
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      if (choice == '清除会话') {
        await h.store.clear();
        await tester.pump();
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, '继续观看'))
              .onPressed,
          isNull,
        );
        await tester.tap(find.text('返回列表'));
      } else {
        await tester.tap(find.text(choice));
      }
      await tester.pumpAndSettle();
      if (choice == '返回列表' || choice == '清除会话') {
        expect(find.text('打开合成回放'), findsOneWidget);
        if (choice == '清除会话') {
          expect(h.store.values, isEmpty);
        } else {
          expect(h.store.values[h.id.key]!.position, 120000);
        }
        expect(h.commands, isNot(contains('play')));
      } else {
        expect(h.data['position'], choice == '继续观看' ? 120000 : 0);
        expect(h.commands, contains('play'));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'position polls isolate playback widgets and keep both seek inputs current',
    (tester) async {
      final h = ProgressHarness();
      h.data.addAll({'position': 30000, 'small': null});
      h.setup();
      addTearDown(h.store.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      tester.view.physicalSize = const Size(640, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: ClassroomPlayerPage(
            title: '合成课堂',
            controller: h.player,
            identity: h.id,
            progressStore: h.store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(h.store.reads, 1);

      Future<void> poll() async {
        await tester.pump(PlaybackPolicy.statePoll);
        await tester.pump();
      }

      final page = find.byType(Scaffold);
      final slider = find.byType(Slider);
      final texture = find.byWidgetPredicate(
        (widget) => widget is Texture && widget.textureId == 1,
      );
      final surface = find.byWidgetPredicate(
        (widget) => widget is ClassroomSeekSurface,
      );
      final forward = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == '前进10秒',
      );
      final initialPage = tester.widget(page);
      final initialTexture = tester.widget(texture);
      final initialSurface = tester.widget(surface);
      final initialForward = tester.widget(forward);
      final initialLabel = find.text('00:30 / 10:00');
      final initialTime = tester.widget(initialLabel);

      h.data['position'] = 30400;
      await poll();
      expect(tester.widget<Slider>(slider).value, 30400);
      expect(tester.widget(initialLabel), same(initialTime));
      h.data['position'] = 31500;
      await poll();
      expect(tester.widget<Slider>(slider).value, 31500);
      expect(find.text('00:31 / 10:00'), findsOneWidget);
      expect(tester.widget(page), same(initialPage));
      expect(tester.widget(texture), same(initialTexture));
      expect(tester.widget(surface), same(initialSurface));
      expect(tester.widget(forward), same(initialForward));
      await tester.tap(forward);
      await tester.pump();
      expect(h.data['position'], 41500);

      Future<int> swipeTarget() async {
        final seeks = h.commands.where((command) => command == 'seek');
        final count = seeks.length;
        await tester.drag(surface, const Offset(72, 0));
        await tester.pump();
        expect(seeks, hasLength(count + 1));
        return h.data['position']! as int;
      }

      final firstTarget = await swipeTarget();
      expect(firstTarget, greaterThan(41500));
      final beforePoll = tester.widget(surface);
      h.data['position'] = 91500;
      await poll();
      expect(tester.widget(surface), same(beforePoll));
      final secondTarget = await swipeTarget();
      expect(secondTarget - firstTarget, 50000);

      await tester.tap(find.text('横屏'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('切换画面'));
      await tester.pumpAndSettle();
      final teacherChip = find.byKey(const ValueKey('main-view-teacher'));
      final fullscreenPage = tester.widget(page);
      final fullscreenTexture = tester.widget(texture);
      final drawerChip = tester.widget<ChoiceChip>(teacherChip);
      expect(drawerChip.selected, isFalse);
      h.data['position'] = 125400;
      await poll();
      expect(tester.widget<Slider>(slider).value, 125400);
      expect(find.text('02:05 / 10:00'), findsOneWidget);
      expect(tester.widget(page), same(fullscreenPage));
      expect(tester.widget(texture), same(fullscreenTexture));
      expect(tester.widget(teacherChip), same(drawerChip));

      h.data['main'] = 'teacher';
      await poll();
      expect(tester.widget<ChoiceChip>(teacherChip).selected, isTrue);
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small landscape keeps progress warning and media error controls reachable',
    (tester) async {
      final h = ProgressHarness();
      h.data['error'] = 'FORBIDDEN';
      h.store.failRead = true;
      h.setup();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: ClassroomPlayerPage(
            title: '合成课堂',
            controller: h.player,
            identity: h.id,
            progressStore: h.store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('全屏'), 160);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('全屏'));
      await tester.pumpAndSettle();
      expect(find.textContaining('本机进度未能读取'), findsOneWidget);
      expect(find.textContaining('学校暂未允许观看'), findsOneWidget);
      expect(
        tester.getRect(find.byTooltip('退出全屏')).bottom,
        lessThanOrEqualTo(320),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'local logout failure allows retry and rejects stale progress',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final dir = await Directory.systemTemp.createTemp(
        'synthetic-logout-retry-',
      );
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      var unavailable = false;
      var nativeAttempts = 0;
      messenger.setMockMethodCallHandler(paths, (_) async {
        if (unavailable) throw PlatformException(code: 'IO');
        return dir.path;
      });
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
        _,
      ) async {
        nativeAttempts++;
        return null;
      });
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
        await dir.delete(recursive: true);
      });
      final session = ProviderContainer.test().read(
        schoolSessionControllerProvider,
      );
      final store = ClassroomPlaybackProgressStore.shared;
      final old = store.revision;
      final libraryRevision = ClassroomLibrary.shared.revision;
      final schedule = File('${dir.path}/${StoragePolicy.scheduleFile}');
      final catalog = File('${dir.path}/${StoragePolicy.libraryFile}');
      final file = File('${dir.path}/${StoragePolicy.progressFile}');
      await schedule.writeAsString('synthetic offline schedule');
      await catalog.writeAsString('synthetic library');
      await store.save(identity(), progress(20000), revision: old);
      expect(await file.exists(), isTrue);

      unavailable = true;
      final clearing = session.clearSession();
      expect(store.revision, old + 1);
      expect(ClassroomLibrary.shared.revision, libraryRevision + 1);
      await expectLater(
        clearing,
        throwsA(
          isA<SessionClearFailure>()
              .having((e) => e.native, 'native', NativeSessionClear.completed)
              .having((e) => e.libraryCleared, 'library', isFalse)
              .having((e) => e.progressCleared, 'progress', isFalse),
        ),
      );
      expect(nativeAttempts, 1);
      unavailable = false;
      await session.clearSession();
      expect(nativeAttempts, 2);
      await store.save(identity(), progress(30000), revision: old);
      expect(await file.exists(), isFalse);
      expect(await catalog.exists(), isFalse);
      expect(await schedule.readAsString(), 'synthetic offline schedule');
    },
  );

  testWidgets('school session clear synchronously invalidates progress epoch', (
    tester,
  ) async {
    const channel = MethodChannel('cn.bucm.campus/school');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp(
        'synthetic-progress-logout-',
      );
      messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
      try {
        final epoch = ClassroomPlaybackProgressStore.shared.revision;
        final cleared = ProviderContainer.test()
            .read(schoolSessionControllerProvider)
            .clearSession();
        expect(ClassroomPlaybackProgressStore.shared.revision, epoch + 1);
        await cleared;
        expect(
          await File('${dir.path}/classroom-progress-v1.json').exists(),
          isFalse,
        );
      } finally {
        messenger.setMockMethodCallHandler(paths, null);
        await dir.delete(recursive: true);
      }
    });
  });

  for (final outcome in ['ready', 'failure', 'background', 'closed']) {
    testWidgets('native preparation preserves entry boundary: $outcome', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final cache = ClassroomSessionCache.shared;
      cache.clear();
      cache.putWorkspace(
        ClassroomSession(
          view: InAppWebViewKeepAlive(),
          records: sources.single('a').pages.single,
          entry: vpnEntry,
          fetchedAt: DateTime.now(),
        ),
        revision: cache.revision,
      );
      final school = sources.NameImportController()..failSecond = false;
      InAppWebViewPlatform.instance = fake.RecoveryPlatform(school);
      final gate = Completer<Map<String, Object?>>();
      final calls = <String>[];
      const channel = MethodChannel('cn.bucm.campus/playback');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'prepare') return gate.future;
        return ['begin', 'cancel', 'dispose'].contains(call.method)
            ? null
            : (snapshot()..['position'] = 0);
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            home: ClassroomCoursePage(
              course: sources.local,
              library: MemoryClassroomLibrary(sources.single('a')),
              progressStore: MemoryProgress(),
              onDetails: (_) {},
              probe: (_) async => const AccessProbe(ProbeState.available),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('来源a的回放'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('来源a的回放'));
      for (var i = 0; i < 12 && !calls.contains('prepare'); i++) {
        await tester.pump(const Duration(seconds: 2));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(calls.where((c) => c == 'prepare').length, 1);
      expect(find.byType(ClassroomPlayerPage), findsNothing);
      expect(find.byType(PlaybackButtonExpansion), findsNothing);
      await tester.tap(find.text('来源a的回放'), warnIfMissed: false);
      if (outcome == 'background') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      } else if (outcome == 'closed') {
        await tester.pumpWidget(const SizedBox());
      }
      if (outcome == 'closed') {
        expect(calls.where((c) => c == 'cancel'), hasLength(1));
      }
      if (outcome == 'failure') {
        gate.completeError(PlatformException(code: 'MEDIA'));
      } else {
        gate.complete(snapshot()..['position'] = 0);
      }
      await tester.pump();
      await tester.pump();
      await tester.pump();
      if (outcome == 'ready') {
        expect(find.byType(PlaybackButtonExpansion), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.byType(ClassroomPlayerPage), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('来源a的回放'), findsOneWidget);
      } else {
        expect(find.byType(ClassroomPlayerPage), findsNothing);
        expect(find.byType(PlaybackButtonExpansion), findsNothing);
        if (outcome == 'failure') {
          expect(find.text('学校媒体暂时无法初始化，请返回后重试。'), findsOneWidget);
        }
      }
      expect(calls.where((c) => c == 'prepare').length, 1);
      if (outcome != 'failure') {
        expect(calls.where((c) => c == 'dispose').length, 1);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(calls.where((c) => c == 'cancel'), hasLength(1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      cache.clear();
      expect(tester.takeException(), isNull);
    });
  }

  for (final cancel in [false, true]) {
    testWidgets('resume waits for entry; cancelled=$cancel', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final navigator = GlobalKey<NavigatorState>();
      final store = MemoryProgress();
      final id = identity();
      store.values[id.key] = progress(60000);
      const channel = MethodChannel('synthetic-entry');
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        return call.method == 'dispose' ? null : (snapshot()..['position'] = 0);
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: Text('合成录播列表')),
        ),
      );
      navigator.currentState!.push(
        ClassroomPlayerRoute(
          origin: const Rect.fromLTWH(300, 400, 48, 48),
          color: Colors.blue,
          iconColor: Colors.white,
          reducedMotion: false,
          builder: (_) => ClassroomPlayerPage(
            title: '合成播放',
            controller: ClassroomPlayerController(
              ClassroomPlayerState(snapshot()..['position'] = 0),
              channel: channel,
            ),
            identity: id,
            progressStore: store,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('继续观看？'), findsNothing);
      expect(find.byType(PlaybackButtonExpansion), findsOneWidget);
      expect(calls.where((c) => c == 'play'), isEmpty);
      if (cancel) {
        navigator.currentState!.pop();
        await tester.pumpAndSettle();
        expect(find.text('继续观看？'), findsNothing);
        expect(find.text('合成录播列表'), findsOneWidget);
      } else {
        await tester.pumpAndSettle();
        expect(find.text('继续观看？'), findsOneWidget);
        expect(store.reads, 1);
        await tester.tap(find.text('返回列表'));
        await tester.pumpAndSettle();
      }
      expect(calls.where((c) => c == 'dispose').length, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'course playback checks native preparation before loading the exact source progress',
    (tester) async {
      rootBundle.clear();
      ClassroomSessionCache.shared.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final school = sources.NameImportController()..failSecond = false;
      InAppWebViewPlatform.instance = fake.RecoveryPlatform(school);
      final store = MemoryProgress();
      ClassroomPlaybackIdentity key(String id) => ClassroomPlaybackIdentity(
        semester: sources.local.semester,
        courseId: id,
        recordId: 'shared-record-id',
      );
      store.values[key('a').key] = progress(60000);
      store.values[key('b').key] = progress(120000);
      final data = snapshot()..['position'] = 0;
      var prepared = false;
      const channel = MethodChannel('cn.bucm.campus/playback');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'prepare') {
          expect(store.reads, 0);
          prepared = true;
        }
        if (call.method == 'seek') {
          data['position'] = (call.arguments as Map)['position'];
        }
        if (call.method == 'play') {
          data.addAll({'playing': true, 'wanted': true});
        }
        return ['begin', 'cancel', 'dispose'].contains(call.method)
            ? null
            : data;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            classroomLibraryProvider.overrideWithValue(
              MemoryClassroomLibrary(sources.merged()),
            ),
            classroomProgressStoreProvider.overrideWithValue(store),
          ],
          child: appearanceScope(
            MaterialApp(
              home: ClassroomCoursePage(
                course: sources.local,
                onDetails: (_) {},
                probe: (_) async => const AccessProbe(ProbeState.available),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('来源b的回放'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('来源b的回放'));
      for (var i = 0; i < 30 && find.text('继续观看？').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 2));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(prepared, isTrue);
      expect(
        tester
            .widget<ClassroomPlayerPage>(find.byType(ClassroomPlayerPage))
            .identity!
            .key,
        key('b').key,
      );
      expect(find.textContaining('02:00'), findsWidgets);
      await tester.tap(find.text('继续观看'));
      await tester.pumpAndSettle();
      expect(data['position'], 120000);
      expect(store.values[key('a').key]!.position, 60000);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      ClassroomSessionCache.shared.clear();
      expect(tester.takeException(), isNull);
    },
  );
}
