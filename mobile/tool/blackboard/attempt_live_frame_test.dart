import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attempt_live_frame.dart';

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

      final status = ValueNotifier<String>('等待进入说明页');
      addTearDown(status.dispose);

      var initCount = 0;
      var buildCount = 0;
      var disposeCount = 0;
      var inspectCount = 0;
      var exitCount = 0;
      State<_LifecycleProbeChild>? initialState;
      State<_LifecycleProbeChild>? latestState;
      const childKey = ValueKey('attempt-live-webview-slot');

      await tester.pumpWidget(
        MaterialApp(
          home: AttemptLiveFrame(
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

      expect(find.text('只到已有测验说明页，不点开始或继续'), findsOneWidget);
      expect(find.text('等待进入说明页'), findsOneWidget);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(inspectCount, 0);
      expect(exitCount, 0);

      final childRect = tester.getRect(find.byKey(childKey));
      final reminderRect = tester.getRect(find.text('只到已有测验说明页，不点开始或继续'));
      expect(childRect.width, 412);
      expect(childRect.height, greaterThanOrEqualTo(700));
      expect(childRect.bottom, 800);
      expect(childRect.top, greaterThan(reminderRect.bottom));

      status.value = '已到达说明页，待核验';
      await tester.pump();
      expect(find.text('等待进入说明页'), findsNothing);
      expect(find.text('已到达说明页，待核验'), findsOneWidget);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(identical(initialState, latestState), isTrue);

      status.value =
          '匿名状态：说明页规则摘要待核验 · 仅输出匿名计数 0123456789abcdef0123456789abcdef';
      await tester.pump();
      expect(
        find.text('匿名状态：说明页规则摘要待核验 · 仅输出匿名计数 0123456789abcdef0123456789abcdef'),
        findsOneWidget,
      );
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);

      status.value = '';
      await tester.pump();
      expect(find.text('只到已有测验说明页，不点开始或继续'), findsOneWidget);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);

      expect(inspectCount, 0);
      expect(exitCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inspect button disables when onInspect is null and toggles without recreating child',
    (tester) async {
      final status = ValueNotifier<String>('未满足核验条件');
      final inspectEnabled = ValueNotifier<bool>(false);
      addTearDown(status.dispose);
      addTearDown(inspectEnabled.dispose);

      var initCount = 0;
      var buildCount = 0;
      var disposeCount = 0;
      var inspectCount = 0;
      var exitCount = 0;
      State<_LifecycleProbeChild>? initialState;
      State<_LifecycleProbeChild>? latestState;
      const childKey = ValueKey('toggle-inspect-child');

      final child = _LifecycleProbeChild(
        key: childKey,
        onInit: (state) {
          initCount++;
          initialState ??= state;
          latestState = state;
        },
        onBuild: () => buildCount++,
        onDispose: () => disposeCount++,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: inspectEnabled,
            builder: (_, enabled, stableChild) => AttemptLiveFrame(
              status: status,
              onInspect: enabled ? () => inspectCount++ : null,
              onExit: () => exitCount++,
              child: stableChild!,
            ),
            child: child,
          ),
        ),
      );

      final inspectFinder = find.widgetWithText(FilledButton, '核验并销毁');
      final exitFinder = find.widgetWithText(OutlinedButton, '退出');
      expect(inspectFinder, findsOneWidget);
      expect(exitFinder, findsOneWidget);

      expect(tester.widget<FilledButton>(inspectFinder).onPressed, isNull);
      final disabledSemantics = tester
          .getSemantics(inspectFinder)
          .getSemanticsData();
      expect(disabledSemantics.label, '核验并销毁');
      expect(disabledSemantics.flagsCollection.isButton, isTrue);
      expect(disabledSemantics.flagsCollection.isEnabled, Tristate.isFalse);
      expect(disabledSemantics.hasAction(SemanticsAction.tap), isFalse);

      final exitSemantics = tester.getSemantics(exitFinder).getSemanticsData();
      expect(exitSemantics.label, '退出');
      expect(exitSemantics.flagsCollection.isButton, isTrue);
      expect(exitSemantics.flagsCollection.isEnabled, Tristate.isTrue);
      expect(exitSemantics.hasAction(SemanticsAction.tap), isTrue);

      final inspectRect = tester.getRect(inspectFinder);
      final exitRect = tester.getRect(exitFinder);
      expect(inspectRect.height, greaterThanOrEqualTo(48));
      expect(inspectRect.width, greaterThanOrEqualTo(48));
      expect(exitRect.height, greaterThanOrEqualTo(48));
      expect(exitRect.width, greaterThanOrEqualTo(48));

      await tester.tap(inspectFinder);
      await tester.pump();
      expect(inspectCount, 0);
      expect(exitCount, 0);

      await tester.tap(exitFinder);
      await tester.pump();
      expect(inspectCount, 0);
      expect(exitCount, 1);

      inspectEnabled.value = true;
      await tester.pump();
      expect(tester.widget<FilledButton>(inspectFinder).onPressed, isNotNull);
      final enabledSemantics = tester
          .getSemantics(inspectFinder)
          .getSemanticsData();
      expect(enabledSemantics.flagsCollection.isEnabled, Tristate.isTrue);
      expect(enabledSemantics.hasAction(SemanticsAction.tap), isTrue);

      await tester.tap(inspectFinder);
      await tester.pump();
      expect(inspectCount, 1);
      expect(exitCount, 1);

      inspectEnabled.value = false;
      await tester.pump();
      expect(tester.widget<FilledButton>(inspectFinder).onPressed, isNull);
      await tester.tap(inspectFinder);
      await tester.pump();
      expect(inspectCount, 1);
      expect(exitCount, 1);

      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(identical(initialState, latestState), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keyboard focus skips disabled inspect button and activates exit',
    (tester) async {
      final status = ValueNotifier<String>('未到达说明页');
      addTearDown(status.dispose);

      var exitCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AttemptLiveFrame(
            status: status,
            onInspect: null,
            onExit: () => exitCount++,
            child: const SizedBox.expand(),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(exitCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keyboard focus traverses and activates inspect and exit buttons',
    (tester) async {
      final status = ValueNotifier<String>('可核验');
      addTearDown(status.dispose);

      var inspectCount = 0;
      var exitCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AttemptLiveFrame(
            status: status,
            onInspect: () => inspectCount++,
            onExit: () => exitCount++,
            child: const SizedBox.expand(),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(inspectCount, 1);
      expect(exitCount, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(inspectCount, 1);
      expect(exitCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'narrow 320dp viewport at 2.0x text scale stays readable with keyboard inset (dark=$dark)',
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
          '匿名状态：已定位说明页 · 待核验规则摘要 0123456789',
        );
        addTearDown(status.dispose);

        var initCount = 0;
        var buildCount = 0;
        var disposeCount = 0;
        var inspectCount = 0;
        var exitCount = 0;
        const childKey = ValueKey('narrow-attempt-live-child');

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
            home: AttemptLiveFrame(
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

        final reminderFinder = find.text('只到已有测验说明页，不点开始或继续');
        final statusFinder = find.text('匿名状态：已定位说明页 · 待核验规则摘要 0123456789');
        final inspectFinder = find.widgetWithText(FilledButton, '核验并销毁');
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

        status.value = '匿名状态：已更新';
        await tester.pump();
        expect(find.text('匿名状态：已更新'), findsOneWidget);
        expect(initCount, 1);
        expect(buildCount, 1);
        expect(disposeCount, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'tall soft keyboard open and close at 320dp 2.0x avoids overflow and preserves child state',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 16);
      tester.view.viewInsets = const FakeViewPadding();
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetViewInsets);

      final status = ValueNotifier<String>('匿名状态：请完成登录并进入已有测验说明页');
      addTearDown(status.dispose);

      var initCount = 0;
      var buildCount = 0;
      var disposeCount = 0;
      State<_LifecycleProbeChild>? initialState;
      State<_LifecycleProbeChild>? latestState;
      const childKey = ValueKey('keyboard-resize-child');

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, content) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: content!,
          ),
          home: AttemptLiveFrame(
            status: status,
            onInspect: null,
            onExit: () {},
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

      expect(tester.takeException(), isNull);
      final openChildRect = tester.getRect(find.byKey(childKey));
      expect(openChildRect.bottom, 624);
      expect(openChildRect.height, greaterThan(300));

      tester.view.padding = const FakeViewPadding(top: 24);
      tester.view.viewInsets = const FakeViewPadding(bottom: 420);
      await tester.pump();
      expect(tester.takeException(), isNull);

      final keyboardChildRect = tester.getRect(find.byKey(childKey));
      expect(keyboardChildRect.width, 320);
      expect(keyboardChildRect.bottom, lessThanOrEqualTo(220));
      expect(keyboardChildRect.height, greaterThan(60));
      expect(keyboardChildRect.height, lessThan(openChildRect.height));
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(identical(initialState, latestState), isTrue);

      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pump();
      expect(tester.takeException(), isNull);

      final restoredChildRect = tester.getRect(find.byKey(childKey));
      expect(restoredChildRect.bottom, 624);
      expect(restoredChildRect.height, openChildRect.height);
      expect(initCount, 1);
      expect(buildCount, 1);
      expect(disposeCount, 0);
      expect(identical(initialState, latestState), isTrue);
    },
  );
}
