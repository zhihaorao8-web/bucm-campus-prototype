import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'probe_frame.dart';

class _LifecycleProbeChild extends StatefulWidget {
  const _LifecycleProbeChild({
    super.key,
    required this.onInit,
    required this.onBuild,
    required this.onDispose,
  });

  final ValueChanged<State<_LifecycleProbeChild>> onInit;
  final VoidCallback onBuild;
  final VoidCallback onDispose;

  @override
  State<_LifecycleProbeChild> createState() => _LifecycleProbeChildState();
}

class _LifecycleProbeChildState extends State<_LifecycleProbeChild> {
  @override
  void initState() {
    super.initState();
    widget.onInit(this);
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    widget.onBuild();
    return const SizedBox.expand(child: ColoredBox(color: Colors.transparent));
  }
}

void main() {
  testWidgets(
    'status updates refresh anonymous text without rebuilding child and keep expanded space',
    (tester) async {
      tester.view.physicalSize = const Size(412, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final status = ValueNotifier<String>('等待页面');
      addTearDown(status.dispose);

      var initCount = 0;
      var buildCount = 0;
      var disposeCount = 0;
      var inspectCount = 0;
      var exitCount = 0;
      State<_LifecycleProbeChild>? initialState;
      State<_LifecycleProbeChild>? latestState;
      const childKey = ValueKey('probe-webview-slot');

      await tester.pumpWidget(
        MaterialApp(
          home: ProbeFrame(
            status: status,
            onInspect: () => inspectCount++,
            onExit: () => exitCount++,
            child: _LifecycleProbeChild(
              key: childKey,
              onInit: (state) {
                initCount++;
                initialState ??= state;
                latestState = state;
              },
              onBuild: () => buildCount++,
              onDispose: () => disposeCount++,
            ),
          ),
        ),
      );

      expect(find.text('仅复查，勿开始测验'), findsOneWidget);
      expect(find.text('等待页面'), findsOneWidget);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(inspectCount, 0);
      expect(exitCount, 0);

      final childRect = tester.getRect(find.byKey(childKey));
      final reminderRect = tester.getRect(find.text('仅复查，勿开始测验'));
      expect(childRect.width, 412);
      expect(childRect.height, greaterThanOrEqualTo(700));
      expect(childRect.bottom, 800);
      expect(childRect.top, greaterThan(reminderRect.bottom));

      status.value = '页面摘要：2 个只读节点';
      await tester.pump();
      expect(find.text('等待页面'), findsNothing);
      expect(find.text('页面摘要：2 个只读节点'), findsOneWidget);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(identical(initialState, latestState), isTrue);

      status.value =
          '匿名状态：已读取只读结构摘要 · 仅统计匿名节点计数 0123456789abcdef0123456789abcdef';
      await tester.pump();
      expect(
        find.text(
          '匿名状态：已读取只读结构摘要 · 仅统计匿名节点计数 0123456789abcdef0123456789abcdef',
        ),
        findsOneWidget,
      );
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);

      status.value = '';
      await tester.pump();
      expect(find.text('仅复查，勿开始测验'), findsOneWidget);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);

      expect(inspectCount, 0);
      expect(exitCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inspect and exit buttons invoke callbacks independently without rebuilding child',
    (tester) async {
      final status = ValueNotifier<String>('就绪');
      addTearDown(status.dispose);

      var initCount = 0;
      var buildCount = 0;
      var disposeCount = 0;
      var inspectCount = 0;
      var exitCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: ProbeFrame(
            status: status,
            onInspect: () => inspectCount++,
            onExit: () => exitCount++,
            child: _LifecycleProbeChild(
              onInit: (_) => initCount++,
              onBuild: () => buildCount++,
              onDispose: () => disposeCount++,
            ),
          ),
        ),
      );

      final inspectFinder = find.widgetWithText(FilledButton, '读取本页');
      final exitFinder = find.widgetWithText(OutlinedButton, '退出');
      expect(inspectFinder, findsOneWidget);
      expect(exitFinder, findsOneWidget);

      final inspectSemantics = tester
          .getSemantics(inspectFinder)
          .getSemanticsData();
      expect(inspectSemantics.label, '读取本页');
      expect(inspectSemantics.flagsCollection.isButton, isTrue);
      expect(inspectSemantics.hasAction(SemanticsAction.tap), isTrue);

      final exitSemantics = tester.getSemantics(exitFinder).getSemanticsData();
      expect(exitSemantics.label, '退出');
      expect(exitSemantics.flagsCollection.isButton, isTrue);
      expect(exitSemantics.hasAction(SemanticsAction.tap), isTrue);

      final inspectRect = tester.getRect(inspectFinder);
      final exitRect = tester.getRect(exitFinder);
      expect(inspectRect.height, greaterThanOrEqualTo(48));
      expect(inspectRect.width, greaterThanOrEqualTo(48));
      expect(exitRect.height, greaterThanOrEqualTo(48));
      expect(exitRect.width, greaterThanOrEqualTo(48));

      await tester.tap(inspectFinder);
      await tester.pump();
      expect(inspectCount, 1);
      expect(exitCount, 0);

      await tester.tap(inspectFinder);
      await tester.pump();
      expect(inspectCount, 2);
      expect(exitCount, 0);

      await tester.tap(exitFinder);
      await tester.pump();
      expect(inspectCount, 2);
      expect(exitCount, 1);

      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'narrow 320dp viewport at 2.0x text scale stays readable and preserves child (dark=$dark)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.view.padding = const FakeViewPadding(top: 24);
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 16);
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetViewInsets);

        final status = ValueNotifier<String>(
          '匿名状态：页面就绪 · 仅读取只读结构摘要 0123456789',
        );
        addTearDown(status.dispose);

        var initCount = 0;
        var buildCount = 0;
        var disposeCount = 0;
        var inspectCount = 0;
        var exitCount = 0;
        const childKey = ValueKey('narrow-probe-child');

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.teal,
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
            ),
            builder: (context, content) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
                highContrast: dark,
              ),
              child: content!,
            ),
            home: ProbeFrame(
              status: status,
              onInspect: () => inspectCount++,
              onExit: () => exitCount++,
              child: _LifecycleProbeChild(
                key: childKey,
                onInit: (_) => initCount++,
                onBuild: () => buildCount++,
                onDispose: () => disposeCount++,
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);

        final reminderFinder = find.text('仅复查，勿开始测验');
        final statusFinder = find.text('匿名状态：页面就绪 · 仅读取只读结构摘要 0123456789');
        final inspectFinder = find.widgetWithText(FilledButton, '读取本页');
        final exitFinder = find.widgetWithText(OutlinedButton, '退出');
        final childFinder = find.byKey(childKey);

        expect(reminderFinder, findsOneWidget);
        expect(statusFinder, findsOneWidget);
        expect(inspectFinder, findsOneWidget);
        expect(exitFinder, findsOneWidget);
        expect(childFinder, findsOneWidget);

        final reminderRect = tester.getRect(reminderFinder);
        final statusRect = tester.getRect(statusFinder);
        final inspectRect = tester.getRect(inspectFinder);
        final exitRect = tester.getRect(exitFinder);
        final childRect = tester.getRect(childFinder);

        expect(reminderRect.top, greaterThanOrEqualTo(24));
        expect(reminderRect.left, greaterThanOrEqualTo(0));
        expect(reminderRect.right, lessThanOrEqualTo(320));

        expect(statusRect.left, greaterThanOrEqualTo(0));
        expect(statusRect.right, lessThanOrEqualTo(320));

        expect(inspectRect.left, greaterThanOrEqualTo(0));
        expect(inspectRect.right, lessThanOrEqualTo(320));
        expect(inspectRect.height, greaterThanOrEqualTo(48));

        expect(exitRect.left, greaterThanOrEqualTo(0));
        expect(exitRect.right, lessThanOrEqualTo(320));
        expect(exitRect.height, greaterThanOrEqualTo(48));

        expect(childRect.width, 320);
        expect(childRect.height, greaterThan(100));
        expect(childRect.top, greaterThanOrEqualTo(inspectRect.bottom));
        expect(childRect.top, greaterThanOrEqualTo(exitRect.bottom));
        expect(childRect.bottom, lessThanOrEqualTo(460));

        await tester.tap(inspectFinder);
        await tester.tap(exitFinder);
        await tester.pump();
        expect(inspectCount, 1);
        expect(exitCount, 1);

        status.value = '匿名状态：已刷新';
        await tester.pump();
        expect(find.text('匿名状态：已刷新'), findsOneWidget);
        expect(initCount, 1);
        expect(buildCount, 1);
        expect(disposeCount, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
