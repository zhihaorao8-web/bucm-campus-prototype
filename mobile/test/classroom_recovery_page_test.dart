import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:campus_schedule/config/classroom_limits.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/classroom_access.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/ui/classroom/classroom_course_page.dart';
import 'support/sample_course.dart';
import 'support/memory_classroom_library.dart';
import 'package:campus_schedule/platform/classroom_session_cache.dart';
import 'support/memory_appearance.dart';

class RecoveryController extends PlatformInAppWebViewController {
  RecoveryController()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 'synthetic'),
      );
  String state = 'authentication';
  String snapshotState = 'navigate';
  Map<String, dynamic>? snapshotData;
  Map<String, dynamic>? entryData;
  Map<String, dynamic>? Function(String action)? commandHandler;
  Map<String, dynamic>? Function(int call)? entryHandler;
  Completer<dynamic>? snapshotPending;
  Completer<dynamic>? entryPending;
  Completer<WebUri?>? getUrlPending;
  WebUri? url;
  bool autoCreate = true;
  bool autoFireLoad = true;
  bool resetCreatedOnNewKeepAlive = false;
  bool canGoBackValue = false;
  bool created = false;
  InAppWebViewKeepAlive? _lastKeepAlive;
  int keepAliveChanges = 0;
  int reloads = 0;
  int getUrlCalls = 0;
  int entryCalls = 0;
  bool failReload = false;
  Completer<void>? reloadPending;
  PlatformInAppWebViewWidgetCreationParams? viewParams;
  int reads = 0;
  final commands = <String>[];
  @override
  Future<void> reload() async {
    reloads++;
    if (failReload) throw StateError('synthetic reload failure');
    if (reloadPending != null) return reloadPending!.future;
  }

  @override
  Future<bool> canGoBack() async => canGoBackValue;

  @override
  Future<void> goBack() async {}

  @override
  Future<WebUri?> getUrl() async {
    getUrlCalls++;
    if (getUrlPending != null) return getUrlPending!.future;
    return url ?? viewParams?.initialUrlRequest?.url;
  }

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
    ContentWorld? contentWorld,
  }) async {
    final isCancel = functionBody.contains('"action":"cancel"');
    return CallAsyncJavaScriptResult(
      value: jsonEncode({'state': isCancel ? 'cancelled' : 'unsupported'}),
    );
  }

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    reads++;
    if (source.contains('var command =')) {
      final text = RegExp(r'var command = (.*);').firstMatch(source)!.group(1)!;
      final action = (jsonDecode(text) as Map)['action'] as String;
      commands.add(action);
      if (snapshotPending != null) return snapshotPending!.future;
      final handled = commandHandler?.call(action);
      if (handled != null) return jsonEncode(handled);
      return jsonEncode(snapshotData ?? {'state': snapshotState});
    }
    entryCalls++;
    if (entryPending != null) return entryPending!.future;
    final handled = entryHandler?.call(entryCalls);
    if (handled != null) return jsonEncode(handled);
    if (entryData != null) return jsonEncode(entryData);
    return jsonEncode({
      'state': state,
      'stage': 'portal',
      'reason': state == 'waiting' ? 'no-entry' : 'route',
    });
  }

  @override
  Future<void> disposeKeepAlive(InAppWebViewKeepAlive keepAlive) async {}
}

class RecoveryPlatform extends InAppWebViewPlatform {
  RecoveryPlatform(this.controller);
  final RecoveryController controller;
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => RecoveryView(params, controller);
  @override
  PlatformInAppWebViewController createPlatformInAppWebViewControllerStatic() =>
      controller;
}

class RecoveryView extends PlatformInAppWebViewWidget {
  RecoveryView(super.params, this.controller) : super.implementation();
  final RecoveryController controller;
  @override
  Widget build(BuildContext context) {
    controller.viewParams = params;
    if (controller.resetCreatedOnNewKeepAlive &&
        params.keepAlive != null &&
        params.keepAlive != controller._lastKeepAlive) {
      controller._lastKeepAlive = params.keepAlive;
      controller.keepAliveChanges++;
      controller.created = false;
    }
    if (!controller.created && controller.autoCreate) {
      controller.created = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final web = params.controllerFromPlatform!(controller);
        params.onWebViewCreated?.call(web);
        if (controller.autoFireLoad) {
          params.onLoadStop?.call(web, WebUri(vpnEntry));
        }
      });
    }
    return const Text('合成学校页面');
  }

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;
  @override
  void dispose() {}
}

void main() {
  setUpAll(() async {
    // Shared bundle futures must finish outside individual FakeAsync scopes.
    await rootBundle.loadString('assets/classroom.js');
    await rootBundle.loadString('assets/classroom-entry.js');
  });
  Future<RecoveryController> open(
    WidgetTester tester, {
    ProbeState? failure,
    bool direct = false,
    ProbeEndpoint? probe,
    bool bulk = true,
    bool withBackRoute = false,
    double textScale = 1,
    bool autoCreate = true,
    bool autoFireLoad = true,
    ClassroomLibrary? library,
    void Function(RecoveryController)? configure,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    ClassroomSessionCache.shared.clear();
    final controller = RecoveryController()
      ..autoCreate = autoCreate
      ..autoFireLoad = autoFireLoad;
    configure?.call(controller);
    InAppWebViewPlatform.instance = RecoveryPlatform(controller);
    final course = Course.fromJson(
      sample().toJson()..['dataSource'] = 'school',
    );
    final page = ClassroomCoursePage(
      course: course,
      importCourses: bulk ? [course] : null,
      library: library ?? MemoryClassroomLibrary(),
      onDetails: (_) {},
      probe:
          probe ??
          (url) async => AccessProbe(
            failure ??
                (direct || url == vpnEntry
                    ? ProbeState.available
                    : ProbeState.unavailable),
          ),
    );
    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: withBackRoute ? const Scaffold() : page,
          initialRoute: withBackRoute ? '/course' : null,
          routes: {if (withBackRoute) '/course': (_) => page},
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    return controller;
  }

  Future<void> finishAssetRead(WidgetTester tester) async {
    // Asset-bundle script loading uses the real platform channel, while the
    // reader timers deliberately use the test clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }

  Future<void> tick(WidgetTester tester, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.pump(const Duration(seconds: 2));
      await finishAssetRead(tester);
    }
  }

  for (final event in ['history', 'title', 'stop', 'commit']) {
    testWidgets('duplicate $event cannot starve or reset single-course reads', (
      tester,
    ) async {
      final controller = await open(tester, direct: true, bulk: false);
      final params = controller.viewParams!;
      final web = params.controllerFromPlatform!(controller);
      final url = WebUri('https://qhz.bucm.edu.cn/coursePlatform/');
      controller.snapshotState = 'loading';
      params.onLoadStart!(web, url);
      params.onLoadStop!(web, url);
      for (var i = 0; i < 64; i++) {
        switch (event) {
          case 'history':
            params.onUpdateVisitedHistory!(web, url, false);
          case 'title':
            params.onTitleChanged!(web, 'synthetic');
          case 'stop':
            params.onLoadStop!(web, url);
          case 'commit':
            params.onPageCommitVisible!(web, url);
        }
        await tester.pump(const Duration(milliseconds: 500));
        if (controller.reads == 0) await finishAssetRead(tester);
      }
      expect(controller.reads, ClassroomLimits.stageAttempts + 1);
      expect(find.textContaining('课程数据读取超时'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('classroom-loading-open-school')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  for (final entry in [false, true]) {
    testWidgets(
      'single course bounds a hung ${entry ? "entry" : "snapshot"} after load stop',
      (tester) async {
        final controller = await open(tester, direct: true, bulk: false);
        final params = controller.viewParams!;
        final web = params.controllerFromPlatform!(controller);
        final url = WebUri(classroomProbe);
        final pending = Completer<dynamic>();
        if (entry) {
          controller.entryPending = pending;
        } else {
          controller.snapshotPending = pending;
        }
        params.onLoadStart!(web, url);
        params.onLoadStop!(web, url);
        for (var i = 0; i < 8; i++) {
          params.onTitleChanged!(web, 'synthetic');
          await tick(tester);
        }
        expect(controller.reads, entry ? 2 : 1);
        expect(find.textContaining('读取超时'), findsOneWidget);
        pending.complete(jsonEncode({'state': 'authentication'}));
        controller.entryPending = controller.snapshotPending = null;
        params.onUpdateVisitedHistory!(web, url, false);
        await tick(tester, 2);
        expect(controller.reads, entry ? 2 : 1);
        expect(find.textContaining('读取超时'), findsOneWidget);
        controller.snapshotState = 'authentication';
        params.onLoadStart!(web, url);
        params.onLoadStop!(web, url);
        await tick(tester, 2);
        expect(controller.reads, greaterThan(entry ? 2 : 1));
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets(
    'current classroom keeps manual access choices on small large-text screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await open(tester, failure: ProbeState.unavailable, textScale: 1.5);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('重试这门课'), 180);
      expect(find.text('重试这门课'), findsOneWidget);
      final openButton = find.text('打开学校页面');
      await tester.scrollUntilVisible(openButton.hitTestable(), 120);
      await tester.pumpAndSettle();
      await tester.tap(openButton);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byTooltip('学校访问方式'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('自动选择（重新检测）'), findsOneWidget);
      expect(find.text('数字北中医（直接访问）'), findsOneWidget);
      expect(find.text('校外访问（学校 WebVPN）'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('background during initial probe leaves a retryable page', (
    tester,
  ) async {
    final probe = Completer<AccessProbe>();
    final web = await open(tester, bulk: false, probe: (_) => probe.future);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    probe.complete(const AccessProbe(ProbeState.available));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(web.created, isFalse);
    expect(find.text('连接已中断，请重试连接。'), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'finishing a probe after leaving current classroom does not update disposed route',
    (tester) async {
      final pending = Completer<AccessProbe>();
      await open(tester, probe: (_) => pending.future);
      await tester.pumpWidget(const SizedBox());
      pending.complete(const AccessProbe(ProbeState.unavailable));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  for (final failure in [ProbeState.unavailable, ProbeState.certificateError]) {
    testWidgets('manual official page opens after route probe $failure', (
      tester,
    ) async {
      final controller = await open(tester, failure: failure);
      expect(controller.created, isFalse);
      final button = find.text('打开学校页面');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
      expect(controller.created, isTrue);
      expect(
        controller.viewParams!.initialUrlRequest!.url.toString(),
        vpnEntry,
      );
      expect(
        find.byKey(const ValueKey('recording-native-layer')),
        findsNothing,
      );
      expect(find.text('合成学校页面'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  for (final snapshot in [false, true]) {
    testWidgets('direct authentication stays direct snapshot=$snapshot', (
      tester,
    ) async {
      final controller = await open(tester, direct: true);
      if (snapshot) controller.snapshotState = 'authentication';
      await tick(tester, 3);
      expect(
        controller.viewParams!.initialUrlRequest!.url.toString(),
        classroomProbe,
      );
      expect(
        find.byKey(const ValueKey('recording-native-layer')),
        findsOneWidget,
      );
      expect(find.text('合成学校页面'), findsNothing);
      expect(find.textContaining('请在学校官方页面完成认证'), findsOneWidget);
      expect(find.textContaining('已选择学校 WebVPN'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  for (final exiting in [false, true]) {
    testWidgets('WebVPN service authentication during exit=$exiting', (
      tester,
    ) async {
      final entry = Completer<dynamic>();
      final controller = await open(
        tester,
        bulk: false,
        withBackRoute: true,
        configure: (web) => web.entryPending = entry,
      );
      // The snapshot and the subsequent entry probe load separate assets.
      // Wait for the pending call without advancing past its timeout.
      for (var i = 0; i < 20 && controller.entryCalls == 0; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        await finishAssetRead(tester);
      }
      expect(controller.entryCalls, 1);
      expect(find.text('合成学校页面'), findsNothing);
      expect(find.text('合成学校页面', skipOffstage: false), findsOneWidget);
      if (exiting) {
        await tester.binding.handlePopRoute();
        await tester.pump();
      }
      entry.complete(jsonEncode({'state': 'serviceAuthentication'}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(ClassroomCoursePage), findsOneWidget);
      expect(find.text('合成学校页面'), exiting ? findsNothing : findsOneWidget);
      if (exiting) {
        await tester.pump(const Duration(milliseconds: 650));
        expect(find.byType(ClassroomCoursePage), findsNothing);
      } else {
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(ClassroomCoursePage), findsOneWidget);
        expect(find.text('合成学校页面'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets('switching access detaches old login while probe is pending', (
    tester,
  ) async {
    var probes = 0;
    final pending = Completer<AccessProbe>();
    await open(
      tester,
      probe: (_) {
        if (++probes == 1) {
          return Future.value(const AccessProbe(ProbeState.available));
        }
        return pending.future;
      },
    );
    await tick(tester, 2);
    expect(find.text('合成学校页面'), findsNothing);
    await tester.tap(find.text('打开学校页面'));
    await tester.pump();
    expect(find.text('合成学校页面'), findsOneWidget);
    await tester.tap(find.byTooltip('学校访问方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动选择（重新检测）'));
    await tester.pump();
    expect(find.byKey(const ValueKey('school-browser-layer')), findsNothing);
    expect(find.textContaining('正在检查学校服务访问路径'), findsOneWidget);
    pending.complete(const AccessProbe(ProbeState.available));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  for (final event in ['history', 'commit', 'deadline']) {
    testWidgets('readable SPA without load-stop recovers through $event', (
      tester,
    ) async {
      final controller = await open(tester, direct: true);
      final params = controller.viewParams!;
      final web = params.controllerFromPlatform!(controller);
      const page = 'https://qhz.bucm.edu.cn/coursePlatform/';
      controller.snapshotData = {'state': 'catalog', 'courses': <Object>[]};
      params.onLoadStart!(web, WebUri(page));
      if (event == 'history') {
        params.onUpdateVisitedHistory!(web, WebUri(page), false);
      } else if (event == 'commit') {
        params.onPageCommitVisible?.call(web, WebUri(page));
      }
      await tick(tester, event == 'deadline' ? 19 : 6);
      expect(find.textContaining('学校页面加载超时'), findsNothing);
      expect(find.textContaining('当前页面没有该学期的课程'), findsOneWidget);
      await tick(tester, 19);
      expect(find.textContaining('学校页面加载超时'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('visible authentication cancels the document load deadline', (
    tester,
  ) async {
    final controller = await open(tester, direct: true);
    final params = controller.viewParams!;
    final web = params.controllerFromPlatform!(controller);
    controller.snapshotState = 'authentication';
    params.onLoadStart!(web, WebUri(classroomProbe));
    params.onUpdateVisitedHistory!(web, WebUri(classroomProbe), false);
    await tick(tester, 22);
    expect(find.textContaining('学校页面加载超时'), findsNothing);
    expect(find.textContaining('请在学校官方页面完成认证'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'late load-deadline probe cannot replace a newer authentication page',
    (tester) async {
      final controller = await open(tester, direct: true);
      final params = controller.viewParams!;
      final web = params.controllerFromPlatform!(controller);
      final pending = Completer<dynamic>();
      controller.snapshotPending = pending;
      params.onLoadStart!(
        web,
        WebUri('https://qhz.bucm.edu.cn/coursePlatform/'),
      );
      await tick(tester, 15);
      controller.snapshotPending = null;
      controller.snapshotState = 'authentication';
      params.onLoadStart!(web, WebUri(classroomProbe));
      params.onUpdateVisitedHistory!(web, WebUri(classroomProbe), false);
      pending.complete(jsonEncode({'state': 'catalog', 'courses': <Object>[]}));
      await tick(tester, 20);
      expect(find.textContaining('当前页面没有该学期的课程'), findsNothing);
      expect(find.textContaining('学校页面加载超时'), findsNothing);
      expect(find.textContaining('请在学校官方页面完成认证'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'unresponsive deadline probe stays bounded and ignores a late readable result',
    (tester) async {
      final controller = await open(tester, direct: true);
      final params = controller.viewParams!;
      final web = params.controllerFromPlatform!(controller);
      final pending = Completer<dynamic>();
      controller.snapshotPending = pending;
      params.onLoadStart!(
        web,
        WebUri('https://qhz.bucm.edu.cn/coursePlatform/'),
      );
      await tick(tester, 18);
      expect(find.textContaining('学校页面加载超时'), findsOneWidget);
      pending.complete(jsonEncode({'state': 'catalog', 'courses': <Object>[]}));
      controller.snapshotPending = null;
      await tester.pump();
      expect(find.textContaining('学校页面加载超时'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('认证等待→门户超时→重试这门课→后台暂停恢复→未知路径提示', (tester) async {
    final controller = await open(tester);
    await tick(tester, 32);
    expect(find.textContaining('请在学校官方页面完成认证'), findsOneWidget);
    expect(controller.reads, greaterThan(40));
    expect(find.text('重试这门课'), findsNothing);
    expect(find.text('跳过，继续下一门'), findsNothing);
    expect(find.text('打开学校页面'), findsOneWidget);
    controller.state = 'waiting'; // Login completed without a top-frame event.
    await tick(tester, 23);
    expect(find.textContaining('尚未从 WebVPN 进入教学平台'), findsOneWidget);
    await tester.ensureVisible(find.text('重试这门课'));
    await tester.tap(find.text('重试这门课'));
    await tester.pump();
    await tick(tester);
    expect(controller.commands, everyElement('snapshot'));
    expect(find.textContaining('正在等待 WebVPN 门户入口'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final reads = controller.reads;
    await tick(tester, 30);
    expect(controller.reads, reads);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    controller.state = 'untrusted';
    await tick(tester, 2);
    expect(find.textContaining('当前页面不属于已支持的学校入口路径'), findsOneWidget);
    expect(controller.commands, everyElement('snapshot'));
    controller.snapshotState = 'loading'; // Trusted SPA not initialized yet.
    await tester.ensureVisible(find.text('重试这门课'));
    await tester.tap(find.text('重试这门课'));
    await tester.pump();
    await tick(tester, 23);
    expect(find.textContaining('课程数据读取超时'), findsOneWidget);
    expect(controller.commands, everyElement('snapshot'));
    for (final failureInSnapshot in [false, true]) {
      controller.state = 'serviceUnavailable';
      controller.snapshotState = failureInSnapshot
          ? 'serviceUnavailable'
          : 'navigate';
      final failureParams = controller.viewParams!;
      final failureWeb = failureParams.controllerFromPlatform!(controller);
      failureParams.onLoadStart!(failureWeb, WebUri(vpnEntry));
      failureParams.onLoadStop!(failureWeb, WebUri(vpnEntry));
      await tick(tester, 2);
      expect(find.textContaining('学校服务暂时无法连接'), findsOneWidget);
      expect(find.textContaining('请在学校官方页面完成认证'), findsNothing);
      final stoppedReads = controller.reads;
      failureParams.onTitleChanged!(failureWeb, 'WebVPN');
      await tick(tester, 25);
      expect(controller.reads, stoppedReads);
    }
    controller.state = 'waiting';
    controller.snapshotState = 'loading';
    var params = controller.viewParams!;
    var web = params.controllerFromPlatform!(controller);
    params.onLoadStart!(web, WebUri(vpnEntry));
    await tick(tester, 16);
    expect(find.textContaining('学校页面加载超时'), findsOneWidget);
    const cc =
        'https://webvpn.bucm.edu.cn/https/77726476706e69737468656265737421e1ff5bd225256b5d300d8db9d6562d/cc/';
    params = controller.viewParams!;
    web = params.controllerFromPlatform!(controller);
    for (var i = 0; i < 6; i++) {
      params.onLoadStart!(web, WebUri(cc));
    }
    await tester.pump();
    final views = tester.widgetList<InAppWebView>(
      find.byType(InAppWebView, skipOffstage: false),
    );
    expect(
      views.single.platform.params.initialUrlRequest!.url.toString(),
      contains('/coursePlatform/#/courseCenter/index?firstMenuId=11'),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final bulk in [true, false]) {
    testWidgets(
      'missing initial load callback falls back once and unlocks retry bulk=$bulk',
      (tester) async {
        final controller = await open(
          tester,
          direct: true,
          bulk: bulk,
          autoCreate: false,
          autoFireLoad: false,
        );
        expect(find.text('正在连接学校'), findsOneWidget);
        expect(
          controller.viewParams!.initialUrlRequest!.url.toString(),
          classroomProbe,
        );

        await tester.pump(
          ClassroomLimits.documentTimeout + const Duration(seconds: 1),
        );
        await tester.pump();
        expect(
          controller.viewParams!.initialUrlRequest!.url.toString(),
          SchoolEndpoints.classroomCourses,
        );
        expect(find.textContaining('专用课程入口'), findsOneWidget);

        await tester.pump(
          ClassroomLimits.documentTimeout + const Duration(seconds: 1),
        );
        await tester.pump();
        expect(
          controller.viewParams!.initialUrlRequest!.url.toString(),
          SchoolEndpoints.classroomCourses,
        );
        expect(find.textContaining('学校页面加载超时'), findsOneWidget);

        final openButton = find.text('打开学校页面');
        await tester.ensureVisible(openButton);
        await tester.tap(openButton);
        await tester.pump();
        expect(find.text('学校官方页面'), findsOneWidget);
        final refreshButton = tester.widget<IconButton>(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton &&
                widget.tooltip == (bulk ? '重试这门课' : '继续导入'),
          ),
        );
        expect(refreshButton.onPressed, isNotNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final hangEntry in [false, true]) {
    testWidgets(
      'hung script after load-stop times out and ignores late reply hangEntry=$hangEntry',
      (tester) async {
        final stuck = Completer<dynamic>();
        final controller = await open(
          tester,
          direct: false,
          configure: (c) {
            c.snapshotState = 'navigate';
            if (hangEntry) {
              c.entryPending = stuck;
            } else {
              c.snapshotPending = stuck;
            }
          },
        );
        await tick(tester, 10);
        expect(find.textContaining('读取学校页面响应超时'), findsOneWidget);

        final openButton = find.text('打开学校页面');
        await tester.ensureVisible(openButton);
        await tester.tap(openButton);
        await tester.pump();
        final refreshButton = tester.widget<IconButton>(
          find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == '重试这门课',
          ),
        );
        expect(refreshButton.onPressed, isNotNull);

        controller.snapshotPending = null;
        controller.entryPending = null;
        stuck.complete(
          jsonEncode(
            hangEntry
                ? {'state': 'opening', 'stage': 'portal'}
                : {'state': 'catalog', 'courses': <Object>[]},
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('读取学校页面响应超时'), findsOneWidget);
        expect(find.textContaining('当前页面没有该学期的课程'), findsNothing);

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'title and history event storm does not starve polling or reset stage budget',
    (tester) async {
      final controller = await open(
        tester,
        direct: false,
        configure: (c) => c.state = 'waiting',
      );
      final params = controller.viewParams!;
      final web = params.controllerFromPlatform!(controller);
      for (var i = 0; i < 70; i++) {
        params.onTitleChanged?.call(web, '智慧教学平台 $i');
        params.onUpdateVisitedHistory?.call(web, WebUri(vpnEntry), false);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(controller.reads, greaterThan(0));
      expect(find.textContaining('尚未从 WebVPN 进入教学平台'), findsOneWidget);
      expect(find.text('重试这门课'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'repeated redirect cycles recover dedicated route once then time out',
    (tester) async {
      final controller = await open(tester, direct: true, autoFireLoad: false);
      var params = controller.viewParams!;
      var web = params.controllerFromPlatform!(controller);
      for (var i = 0; i < 6; i++) {
        params.onLoadStart!(web, WebUri(classroomProbe));
        await tester.pump(const Duration(milliseconds: 200));
        if (i < 5) {
          params.onLoadStop!(web, WebUri(classroomProbe));
          await tester.pump(const Duration(milliseconds: 200));
          params.onLoadStart!(
            web,
            WebUri('https://cas.bucm.edu.cn/cas/login?service=synthetic'),
          );
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await tester.pump();
      expect(
        controller.viewParams!.initialUrlRequest!.url.toString(),
        SchoolEndpoints.classroomCourses,
      );

      params = controller.viewParams!;
      web = params.controllerFromPlatform!(controller);
      for (var i = 0; i < 10; i++) {
        params.onLoadStart!(web, WebUri(SchoolEndpoints.classroomCourses));
        await tester.pump(const Duration(milliseconds: 200));
        if (i < 9) {
          params.onLoadStop!(web, WebUri(SchoolEndpoints.classroomCourses));
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await tester.pump();
      expect(find.textContaining('学校页面加载超时'), findsOneWidget);
      expect(find.text('重试这门课'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'silent reload after timeout and resume after background both converge',
    (tester) async {
      final controller = await open(
        tester,
        direct: false,
        autoFireLoad: false,
        configure: (c) => c.snapshotState = 'loading',
      );
      await tick(tester, 17);
      expect(find.textContaining('学校页面加载超时'), findsOneWidget);

      final retryButton = find.text('重试这门课');
      await tester.ensureVisible(retryButton);
      await tester.tap(retryButton);
      await tester.pump();
      expect(controller.reloads, 1);
      expect(find.textContaining('正在重新加载学校页面'), findsOneWidget);

      await tick(tester, 17);
      expect(find.textContaining('学校页面加载超时'), findsOneWidget);
      expect(find.text('重试这门课'), findsOneWidget);

      await tester.ensureVisible(find.text('重试这门课'));
      await tester.tap(find.text('重试这门课'));
      await tester.pump();
      expect(controller.reloads, 2);
      expect(find.textContaining('正在重新加载学校页面'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tick(tester, 17);
      expect(find.textContaining('学校页面加载超时'), findsNothing);
      expect(find.textContaining('课程数据读取超时'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tick(tester, 17);
      expect(find.textContaining('课程数据读取超时'), findsOneWidget);
      expect(find.text('重试这门课'), findsOneWidget);
      await tick(tester, 18);
      expect(find.textContaining('学校页面加载超时'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('WebView gate failure clears busy state and allows retry', (
    tester,
  ) async {
    debugResetWebViewDebuggingGuard();
    debugWebViewPrepareHandler = () async =>
        throw PlatformException(code: 'WEBVIEW_PREPARE');
    addTearDown(() async {
      debugResetWebViewDebuggingGuard();
      debugWebViewPrepareHandler = () async {};
      await ensureWebViewDebuggingDisabled();
    });

    final controller = await open(tester, direct: true, autoFireLoad: false);
    await tester.pump();
    expect(controller.created, isFalse);
    expect(find.textContaining('学校网页组件未能初始化'), findsOneWidget);
    expect(find.text('重试这门课'), findsOneWidget);

    debugWebViewPrepareHandler = () async {};
    await tester.ensureVisible(find.text('重试这门课'));
    await tester.tap(find.text('重试这门课'));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(controller.created, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'manual direct access menu opens classroomProbe and keeps school page visible',
    (tester) async {
      final controller = await open(
        tester,
        failure: ProbeState.unavailable,
        autoFireLoad: false,
      );
      final openButton = find.text('打开学校页面');
      await tester.ensureVisible(openButton);
      await tester.tap(openButton);
      await tester.pump();
      await tester.pump();
      expect(
        controller.viewParams!.initialUrlRequest!.url.toString(),
        vpnEntry,
      );

      await tester.tap(find.byTooltip('学校访问方式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('数字北中医（直接访问）'));
      await tester.pump();
      await tester.pump();
      expect(
        controller.viewParams!.initialUrlRequest!.url.toString(),
        classroomProbe,
      );
      expect(find.text('学校官方页面'), findsOneWidget);
      expect(find.textContaining('当前页面不属于已支持的学校入口路径'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'direct platform no-entry recovers once to fixed classroomCourses and imports catalog',
    (tester) async {
      final course = Course.fromJson(
        sample().toJson()..['dataSource'] = 'school',
      );
      final library = _SavingRecoveryLibrary();
      var phase = 'cc';
      final controller = await open(
        tester,
        direct: true,
        library: library,
        configure: (c) {
          c.resetCreatedOnNewKeepAlive = true;
          c.url = WebUri(
            'https://qhz.bucm.edu.cn/cc/?ticket=NEVER_EXPORT#frag',
          );
          c.entryData = const {
            'state': 'waiting',
            'stage': 'platform',
            'reason': 'no-entry',
            'directNoEntry': true,
          };
          c.commandHandler = (action) {
            final current = c.viewParams?.initialUrlRequest?.url.toString();
            if (current != SchoolEndpoints.classroomCourses) return null;
            if (action == 'choose') {
              phase = 'records';
              return {'state': 'opening'};
            }
            if (action == 'catalogRoute') {
              phase = 'catalog';
              return {'state': 'opening'};
            }
            if (phase == 'records') {
              return {
                'state': 'records',
                'course': {
                  'id': 'syn-course-1',
                  'name': course.name,
                  'semester': course.semester,
                  'teacher': '合成教师',
                  'code': 'S001',
                  'group': '合成班',
                },
                'page': 1,
                'pageSize': 10,
                'total': 1,
                'records': [
                  {
                    'id': 'syn-rec-1',
                    'label': '合成回放1',
                    'date': '2026-10-01',
                    'place': '合成教室',
                    'published': true,
                  },
                ],
              };
            }
            phase = 'catalog';
            return {
              'state': 'catalog',
              'courses': [
                {
                  'id': 'syn-course-1',
                  'name': course.name,
                  'semester': course.semester,
                  'teacher': '合成教师',
                  'code': 'S001',
                  'group': '合成班',
                },
              ],
            };
          };
        },
      );

      await tick(tester, 11);
      final recoveredUrl = controller.viewParams!.initialUrlRequest!.url
          .toString();
      expect(recoveredUrl, SchoolEndpoints.classroomCourses);
      expect(recoveredUrl, isNot(contains('NEVER_EXPORT')));
      expect(controller.keepAliveChanges, 2);

      await tick(tester, 6);
      expect(find.text('导入完成'), findsOneWidget);
      expect(find.textContaining('尚未进入课程平台'), findsNothing);
      expect(library.saves, 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      ClassroomSessionCache.shared.clear();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'direct platform no-entry recovers at most once and allows manual retry on second exhaustion',
    (tester) async {
      final controller = await open(
        tester,
        direct: true,
        configure: (c) {
          c.resetCreatedOnNewKeepAlive = true;
          c.url = WebUri('https://qhz.bucm.edu.cn/cc');
          c.entryData = const {
            'state': 'waiting',
            'stage': 'platform',
            'reason': 'no-entry',
            'directNoEntry': true,
          };
        },
      );

      await tick(tester, 11);
      expect(
        controller.viewParams!.initialUrlRequest!.url.toString(),
        SchoolEndpoints.classroomCourses,
      );
      expect(controller.keepAliveChanges, 2);

      // Even if the recovered tab again reports direct no-entry on /cc, do not
      // trigger a second automatic recovery.
      await tick(tester, 11);
      expect(controller.keepAliveChanges, 2);
      expect(find.textContaining('尚未进入课程平台'), findsOneWidget);
      expect(find.text('重试这门课'), findsOneWidget);

      await tester.ensureVisible(find.text('打开学校页面'));
      await tester.tap(find.text('打开学校页面'));
      await tester.pump();
      final refreshButton = tester.widget<IconButton>(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == '重试这门课',
        ),
      );
      expect(refreshButton.onPressed, isNotNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      ClassroomSessionCache.shared.clear();
      expect(tester.takeException(), isNull);
    },
  );

  for (final scenario in [
    'modal',
    'missing-flag',
    'false-flag',
    'vpn-url',
    'untrusted-url',
    'portal-url',
    'opening-advancing',
    'script-error',
  ]) {
    testWidgets(
      'direct platform no-entry recovery rejects counterexample: $scenario',
      (tester) async {
        final controller = await open(
          tester,
          direct: true,
          configure: (c) {
            c.resetCreatedOnNewKeepAlive = true;
            c.url = switch (scenario) {
              'vpn-url' => WebUri(
                'https://webvpn.bucm.edu.cn${SchoolEndpoints.classroomVpnPrefix}cc/',
              ),
              'untrusted-url' => WebUri(
                'https://qhz.bucm.edu.cn.evil.test/cc/',
              ),
              'portal-url' => WebUri(SchoolEndpoints.portal),
              _ => WebUri(classroomProbe),
            };
            if (scenario == 'opening-advancing') {
              c.entryHandler = (call) => call == 1
                  ? {
                      'state': 'opening',
                      'stage': 'platform',
                      'directNoEntry': true,
                    }
                  : {
                      'state': 'waiting',
                      'stage': 'platform',
                      'reason': 'no-entry',
                      'directNoEntry': true,
                    };
            } else if (scenario == 'script-error') {
              c.entryHandler = (call) {
                if (call == 1) {
                  return {
                    'state': 'waiting',
                    'stage': 'platform',
                    'reason': 'no-entry',
                    'directNoEntry': false,
                  };
                }
                throw StateError('synthetic entry error');
              };
            } else {
              c.entryData = switch (scenario) {
                'modal' => const {
                  'state': 'waiting',
                  'stage': 'platform',
                  'reason': 'modal',
                  'directNoEntry': true,
                },
                'missing-flag' => const {
                  'state': 'waiting',
                  'stage': 'platform',
                  'reason': 'no-entry',
                },
                'false-flag' => const {
                  'state': 'waiting',
                  'stage': 'platform',
                  'reason': 'no-entry',
                  'directNoEntry': false,
                },
                _ => const {
                  'state': 'waiting',
                  'stage': 'platform',
                  'reason': 'no-entry',
                  'directNoEntry': true,
                },
              };
            }
          },
        );

        await tick(tester, 11);
        expect(controller.keepAliveChanges, 1);
        expect(
          controller.viewParams!.initialUrlRequest!.url.toString(),
          classroomProbe,
        );
        if (scenario == 'opening-advancing') {
          expect(controller.entryCalls, 1);
        }
        expect(find.textContaining('尚未进入课程平台'), findsOneWidget);
        expect(find.text('重试这门课'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        ClassroomSessionCache.shared.clear();
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final interrupt in ['navigation', 'background']) {
    testWidgets(
      'stale getUrl during platform no-entry recovery is ignored on $interrupt',
      (tester) async {
        final pendingUrl = Completer<WebUri?>();
        final controller = await open(
          tester,
          direct: true,
          configure: (c) {
            c.resetCreatedOnNewKeepAlive = true;
            c.getUrlPending = pendingUrl;
            c.entryData = const {
              'state': 'waiting',
              'stage': 'platform',
              'reason': 'no-entry',
              'directNoEntry': true,
            };
          },
        );

        for (var i = 0; i < 15 && controller.getUrlCalls == 0; i++) {
          await tick(tester, 1);
        }
        expect(controller.getUrlCalls, 1);
        expect(controller.keepAliveChanges, 1);

        if (interrupt == 'navigation') {
          final params = controller.viewParams!;
          final web = params.controllerFromPlatform!(controller);
          controller.snapshotState = 'authentication';
          params.onLoadStart!(web, WebUri('https://cas.bucm.edu.cn/cas/login'));
          params.onLoadStop!(web, WebUri('https://cas.bucm.edu.cn/cas/login'));
          pendingUrl.complete(WebUri(classroomProbe));
          await tick(tester, 2);
          expect(controller.keepAliveChanges, 1);
          expect(find.textContaining('请在学校官方页面完成认证'), findsOneWidget);
          expect(find.textContaining('尚未进入课程平台'), findsNothing);
        } else {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
          pendingUrl.complete(WebUri(classroomProbe));
          await tester.pump();
          await tester.pump();
          expect(controller.keepAliveChanges, 1);
          expect(
            controller.viewParams!.initialUrlRequest!.url.toString(),
            classroomProbe,
          );
          expect(find.textContaining('尚未进入课程平台'), findsNothing);
        }

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        ClassroomSessionCache.shared.clear();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('manual webBack disables automatic direct no-entry recovery', (
    tester,
  ) async {
    final controller = await open(
      tester,
      direct: true,
      configure: (c) {
        c.resetCreatedOnNewKeepAlive = true;
        c.canGoBackValue = true;
        c.url = WebUri(classroomProbe);
        c.entryData = const {
          'state': 'waiting',
          'stage': 'platform',
          'reason': 'no-entry',
          'directNoEntry': true,
        };
      },
    );

    await tester.tap(
      find.byKey(const ValueKey('classroom-import-loading-open-school')),
    );
    await tester.pump();
    await tester.tap(find.byType(IconButton).first);
    await tester.pump();

    final params = controller.viewParams!;
    final web = params.controllerFromPlatform!(controller);
    params.onTitleChanged?.call(web, '手动返回后页面');
    await tick(tester, 12);
    expect(controller.keepAliveChanges, 1);
    expect(
      controller.viewParams!.initialUrlRequest!.url.toString(),
      classroomProbe,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    ClassroomSessionCache.shared.clear();
    expect(tester.takeException(), isNull);
  });
}

class _SavingRecoveryLibrary extends MemoryClassroomLibrary {
  int saves = 0;

  @override
  Future<void> save(
    Course course,
    ClassroomArchive archive, {
    required int revision,
  }) async {
    saves++;
  }
}
