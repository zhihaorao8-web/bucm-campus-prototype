import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/ui/common/macintosh_hello_glyphs.g.dart';
import 'package:campus_schedule/ui/common/macintosh_hello_title.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/memory_schedule_repository.dart';
import 'ui_test.dart' show app;
import 'week_grid_test.dart' show weeklyPreviewData;

void main() {
  testWidgets(
    'B1 only falls back when its measured glyphs exceed usable width at 320dp and 2x',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final behavior = miuixScrollBehavior(snapOnRelease: false);
      addTearDown(behavior.state.dispose);
      for (final side in [0.0, 16.0]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: MediaQuery(
                data: MediaQueryData(
                  size: const Size(320, 720),
                  textScaler: const TextScaler.linear(2),
                  padding: EdgeInsets.symmetric(horizontal: side),
                  disableAnimations: true,
                ),
                child: MiuixThemeBridge(
                  child: Scaffold(
                    body: Align(
                      alignment: Alignment.topCenter,
                      child: AppAdaptiveTopBar(
                        title: '图书馆',
                        artistic: true,
                        scrollBehavior: behavior,
                        blurred: false,
                        color: Colors.white,
                        blurTintAlpha: 1,
                        actions: [
                          IconButton(
                            onPressed: () {},
                            icon: const Icon(Icons.push_pin),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final glyph = find.byKey(const ValueKey('hello-title-图书馆'));
        expect(glyph, side == 0 ? findsOneWidget : findsNothing);
        final title = side == 0 ? glyph : find.text('图书馆');
        expect(tester.getRect(title).right, lessThanOrEqualTo(320 - side));
        expect(
          tester
              .getRect(title)
              .overlaps(tester.getRect(find.byType(IconButton))),
          isFalse,
        );
        expect(find.bySemanticsLabel('图书馆'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'Today and Schedule inline B1 titles when they fit, Library retains its expanded title',
    (tester) async {
      expect(
        macintoshHelloB1Glyphs.keys,
        containsAll(['今', '日', '课', '表', '图', '书', '馆']),
      );

      for (final (dark, scale, viewport) in [
        (false, 1.0, const Size(390, 844)),
        (true, 1.5, const Size(390, 844)),
        (false, 2.0, const Size(320, 720)),
      ]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final pinned in [
          PinnedDockFeature.none,
          PinnedDockFeature.library,
        ]) {
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey('$dark-$scale-${viewport.width}-$pinned'),
              child: app(
                MemoryRepository(weeklyPreviewData(DateTime.now())),
                dark: dark,
                scale: scale,
                pinnedDockFeature: pinned,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const ValueKey('hello-title-今日')), findsOneWidget);
          expect(
            scale == 1 ? find.text('今日') : find.bySemanticsLabel('今日'),
            findsWidgets,
          );
          if (scale == 1) {
            final title = tester.getRect(
              find.byKey(const ValueKey('hello-title-今日')),
            );
            final action = tester.getRect(
              find.byKey(const ValueKey('today-settings-button')),
            );
            expect(title.center.dy, closeTo(action.center.dy, 2));
            expect(title.right, lessThan(action.left));
          }
          final todayHeaderHeight = tester
              .getSize(find.byKey(const ValueKey('topbar-0')))
              .height;

          await tester.tap(find.byKey(const ValueKey('tab-1')));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('hello-title-课表')), findsOneWidget);
          expect(
            scale == 1 ? find.text('课表') : find.bySemanticsLabel('课表'),
            findsWidgets,
          );
          final scheduleHeaderHeight = tester
              .getSize(find.byKey(const ValueKey('topbar-1')))
              .height;
          expect(scheduleHeaderHeight, closeTo(todayHeaderHeight, 0.5));
          final scheduleTitle = tester.getRect(
            find.byKey(const ValueKey('hello-title-课表')),
          );
          final term = tester.getRect(
            find.byKey(const ValueKey('schedule-select-term')),
          );
          final search = tester.getRect(
            find.byKey(const ValueKey('course-search-button')),
          );
          if (scale == 1) {
            expect(scheduleTitle.center.dy, closeTo(search.center.dy, 2));
            expect(term.center.dy, closeTo(search.center.dy, 2));
            expect(scheduleTitle.right, lessThanOrEqualTo(term.left));
            expect(term.right, lessThanOrEqualTo(search.left));
          } else {
            expect(term.top, greaterThanOrEqualTo(scheduleTitle.bottom));
          }

          if (pinned == PinnedDockFeature.library) {
            await tester.tap(find.byKey(const ValueKey('tab-2')));
            await tester.pumpAndSettle();
            expect(
              find.byKey(const ValueKey('hello-title-图书馆')),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('topbar-2')),
                matching: scale == 1
                    ? find.text('图书馆')
                    : find.bySemanticsLabel('图书馆'),
              ),
              findsWidgets,
            );
            final libraryHeaderHeight = tester
                .getSize(find.byKey(const ValueKey('topbar-2')))
                .height;
            expect(
              libraryHeaderHeight,
              scale == 1
                  ? greaterThan(scheduleHeaderHeight)
                  : closeTo(scheduleHeaderHeight, 0.5),
            );
          } else {
            expect(find.byKey(const ValueKey('tab-3')), findsNothing);
          }

          await tester.tap(find.byKey(const ValueKey('dock-tab-more')));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('hello-title-更多')), findsNothing);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('topbar-3')),
              matching: find.text('更多'),
            ),
            findsWidgets,
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'MacintoshHelloTitle animates strokes progressively for 今日 and 图书馆 and settles cleanly',
    (tester) async {
      Future<int> countInkPixels(GlobalKey boundaryKey) async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData();
        image.dispose();
        final data = bytes!.buffer.asUint8List();
        var ink = 0;
        for (var i = 0; i < data.length; i += 4) {
          if (data[i + 3] > 20) ink++;
        }
        return ink;
      }

      for (final word in ['今日', '图书馆']) {
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [ambientMotionEnabledProvider.overrideWithValue(true)],
            child: MaterialApp(
              home: Scaffold(
                backgroundColor: Colors.white,
                body: RepaintBoundary(
                  key: boundaryKey,
                  child: Center(
                    child: MacintoshHelloTitle(
                      key: ValueKey('anim-$word'),
                      text: word,
                      color: Colors.black,
                      glyphSize: 80,
                      active: true,
                      duration: const Duration(milliseconds: 1200),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Advance progressively through the write-on timeline.
        await tester.pump(const Duration(milliseconds: 180));
        final earlyInk =
            await tester.runAsync(() => countInkPixels(boundaryKey)) ?? 0;

        await tester.pump(const Duration(milliseconds: 450));
        final midInk =
            await tester.runAsync(() => countInkPixels(boundaryKey)) ?? 0;

        await tester.pump(const Duration(milliseconds: 800));
        final doneInk =
            await tester.runAsync(() => countInkPixels(boundaryKey)) ?? 0;

        expect(earlyInk, greaterThan(20));
        expect(midInk, greaterThan(earlyInk));
        expect(doneInk, greaterThan(midInk));
      }

      // Reduce-motion immediately snaps to completed ink without waiting.
      for (final word in ['课表', '图书馆']) {
        final reducedKey = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [ambientMotionEnabledProvider.overrideWithValue(true)],
            child: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: MaterialApp(
                home: Scaffold(
                  backgroundColor: Colors.white,
                  body: RepaintBoundary(
                    key: reducedKey,
                    child: Center(
                      child: MacintoshHelloTitle(
                        key: ValueKey('reduced-$word'),
                        text: word,
                        color: Colors.black,
                        glyphSize: 80,
                        active: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final reducedInk =
            await tester.runAsync(() => countInkPixels(reducedKey)) ?? 0;
        expect(reducedInk, greaterThan(400));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pinned teaching query tabs render clean system-font headers without MacintoshHelloTitle',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final (pinned, title) in [
        (PinnedDockFeature.exam, '考试安排查询'),
        (PinnedDockFeature.grade, '课程成绩查询'),
        (PinnedDockFeature.fitness, '体测成绩查询'),
      ]) {
        await tester.pumpWidget(
          KeyedSubtree(
            key: ValueKey('header-$pinned'),
            child: app(
              MemoryRepository(weeklyPreviewData(DateTime.now())),
              pinnedDockFeature: pinned,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-2')));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('hello-title-$title')), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('topbar-2')),
            matching: find.text(title),
          ),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
}
