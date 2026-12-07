import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';

Widget _wrapLoading(
  Widget child, {
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  bool highContrast = false,
  bool disableAnimations = false,
}) => MaterialApp(
  theme: appTheme(brightness),
  themeAnimationDuration: Duration.zero,
  builder: (context, content) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      highContrast: highContrast,
      disableAnimations: disableAnimations,
    ),
    child: content!,
  ),
  home: Scaffold(body: SafeArea(child: child)),
);

void main() {
  testWidgets(
    'loading ring schedules its own paints and pauses in background',
    (tester) async {
      const loading = SchoolPageLoadingView(title: '正在连接学校页面');
      Widget surface({bool visible = true, bool reduced = false}) =>
          _wrapLoading(
            TickerMode(enabled: visible, child: loading),
            disableAnimations: reduced,
          );

      await tester.pumpWidget(surface());
      final ring = find
          .descendant(
            of: find.byType(SchoolPageLoadingView),
            matching: find.byType(CustomPaint),
          )
          .first;
      final paintWidget = tester.widget<CustomPaint>(ring);
      final paintBoundary = tester.renderObject<RenderRepaintBoundary>(
        find.ancestor(of: ring, matching: find.byType(RepaintBoundary)).first,
      );
      PictureLayer picture() =>
          paintBoundary.debugLayer!.firstChild! as PictureLayer;
      Future<List<int>> pixels() async => (await tester.runAsync(() async {
        final image = await paintBoundary.toImage();
        try {
          return (await image.toByteData())!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }))!;

      // Each simulated vsync produces a frame only if the timer requested it.
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final beforePixels = await pixels();
      var lastPicture = picture();
      var paints = 0;
      for (var frame = 0; frame < 120; frame++) {
        await tester.pump(const Duration(microseconds: 8333));
        final nextPicture = picture();
        if (!identical(lastPicture, nextPicture)) paints++;
        lastPicture = nextPicture;
        expect(tester.binding.transientCallbackCount, 0);
      }
      expect(paints, inInclusiveRange(29, 31));
      final beforePause = await pixels();
      expect(listEquals(beforePixels, beforePause), isFalse);
      expect(tester.widget<CustomPaint>(ring), same(paintWidget));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      lastPicture = picture();
      await tester.pump(const Duration(milliseconds: 500));
      expect(picture(), same(lastPicture));
      expect(tester.binding.hasScheduledFrame, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(await pixels(), orderedEquals(beforePause));
      await tester.pump(const Duration(milliseconds: 34));
      expect(picture(), isNot(same(lastPicture)));
      expect(listEquals(beforePause, await pixels()), isFalse);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(surface(visible: false));
      lastPicture = picture();
      await tester.pump(const Duration(milliseconds: 200));
      expect(picture(), same(lastPicture));
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(surface(reduced: true));
      await tester.pumpAndSettle();
      lastPicture = picture();
      await tester.pump(const Duration(milliseconds: 200));
      expect(picture(), same(lastPicture));
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'SchoolPageLoadingView animates when enabled and settles under reduced motion',
    (tester) async {
      await tester.pumpWidget(
        _wrapLoading(
          const SchoolPageLoadingView(
            title: '正在连接学校统一身份认证',
            subtitle: '页面就绪后将自动进入登录界面。',
            badge: '教务系统',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.text('正在连接学校统一身份认证'), findsOneWidget);
      expect(find.text('教务系统'), findsOneWidget);

      await tester.pumpWidget(
        _wrapLoading(
          const SchoolPageLoadingView(
            title: '正在连接学校统一身份认证',
            subtitle: '页面就绪后将自动进入登录界面。',
          ),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('正在连接学校统一身份认证'), findsOneWidget);

      await tester.pumpWidget(
        _wrapLoading(
          const SchoolPageLoadingView(title: '学校页面已就绪', animate: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('学校页面已就绪'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'SchoolPageLoadingView keeps 48dp open button at 320dp 2.0x with keyboard dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = const FakeViewPadding(bottom: 244);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);

        var openTaps = 0;
        await tester.pumpWidget(
          _wrapLoading(
            SchoolPageLoadingView(
              title: '正在连接学校页面',
              subtitle: '如需手动查看也可打开学校页面。',
              openSchoolButtonKey: const ValueKey('test-open-school-btn'),
              onOpenSchoolPage: () => openTaps++,
              animate: false,
            ),
            brightness: dark ? Brightness.dark : Brightness.light,
            textScale: 2.0,
            highContrast: dark,
            disableAnimations: true,
          ),
        );
        await tester.pumpAndSettle();

        final button = find.byKey(const ValueKey('test-open-school-btn'));
        expect(button, findsOneWidget);
        expect(find.text('打开学校页面'), findsOneWidget);
        final rect = tester.getRect(button);
        expect(rect.height, greaterThanOrEqualTo(AppLayout.minTap));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
        await tester.tap(button);
        expect(openTaps, 1);

        await tester.pumpWidget(
          _wrapLoading(
            const SchoolPageLoadingView(title: '无直开按钮', animate: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('打开学校页面'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('SchoolPageLoadingView compact embeds cleanly inside QuietCard', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      appearanceScope(
        _wrapLoading(
          SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: QuietCard(
              child: SchoolPageLoadingView(
                compact: true,
                animate: false,
                icon: AppIcons.mediaLibrary,
                title: '正在读取录播目录',
                subtitle: '正在连接学校课程平台，如需也可打开学校页面。',
                openSchoolButtonKey: const ValueKey('compact-open-school'),
                onOpenSchoolPage: () => opened++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('正在读取录播目录'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('compact-open-school')));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
}
