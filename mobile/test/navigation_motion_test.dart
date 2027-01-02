import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/design/backdrop_styles.dart';
import 'package:campus_schedule/domain/library_seats.dart';
import 'package:campus_schedule/platform/app_platform.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'package:campus_schedule/ui/shell/app_shell.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart';
import 'support/memory_appearance.dart';
import 'ui_test.dart' show app;
import 'support/memory_schedule_repository.dart';
import 'week_grid_test.dart' show fortyTwoCourses, weeklyPreviewData;

class _DeferredAppearance extends MemoryAppearanceRepository {
  final loaded = Completer<AppearanceSettings>();

  @override
  Future<AppearanceSettings> load() => loaded.future;
}

void main() {
  group('pinned destination remap', () {
    final dock = find.byType(GlassNavigation);
    final pager = find.byKey(const ValueKey('main-navigation-pager'));
    late int areaCalls;

    Future<void> mountShell(
      WidgetTester tester,
      MemoryAppearanceRepository repository, {
      bool reduced = false,
    }) async {
      areaCalls = 0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          appearanceRepository: repository,
          libraryReader: _MotionLibraryReader(() => areaCalls++),
          reduceMotion: reduced,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('cold start preserves More when settings arrive late', (
      tester,
    ) async {
      final repository = _DeferredAppearance();
      await mountShell(tester, repository);
      expect(tester.widget<GlassNavigation>(dock).selected, 0);
      expect(tester.widget<GlassNavigation>(dock).items, hasLength(3));
      final controller = tester.widget<PageView>(pager).controller!;
      await tester.tap(find.byKey(const ValueKey('dock-tab-more')));
      await tester.pumpAndSettle();
      expect(controller.page, 2);
      repository.loaded.complete(
        const AppearanceSettings(pinnedDockFeature: PinnedDockFeature.library),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(pager).controller, same(controller));
      expect(controller.page, 3);
      expect(tester.widget<GlassNavigation>(dock).selected, 3);
      expect(find.byKey(const ValueKey('dock-tab-library')), findsOneWidget);
      expect(areaCalls, 0);
      expect(tester.takeException(), isNull);
    });

    for (final kind in ['dock', 'page', 'reduced page']) {
      testWidgets('replacing exam during a $kind drag cancels the gesture', (
        tester,
      ) async {
        await mountShell(
          tester,
          MemoryAppearanceRepository(
            const AppearanceSettings(
              swipePages: true,
              pinnedDockFeature: PinnedDockFeature.exam,
            ),
          ),
          reduced: kind == 'reduced page',
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        );
        final controller = tester.widget<PageView>(pager).controller!;
        final start = kind == 'dock'
            ? tester.getCenter(find.byKey(const ValueKey('tab-0')))
            : const Offset(320, 600);
        final delta = kind == 'dock'
            ? tester.getCenter(find.byKey(const ValueKey('tab-2'))) - start
            : const Offset(-130, 0);
        final gesture = await tester.startGesture(start);
        for (var i = 0; i < 8; i++) {
          await gesture.moveBy(delta / 8);
          await tester.pump(const Duration(milliseconds: 20));
        }
        if (kind == 'dock') {
          expect(
            find.byKey(const ValueKey('dock-lifted-lens')),
            findsOneWidget,
          );
        } else if (kind == 'page') {
          expect(controller.page, inExclusiveRange(0, .5));
        }
        await container
            .read(appearanceProvider.notifier)
            .change(
              (value) =>
                  value.copyWith(pinnedDockFeature: PinnedDockFeature.library),
            );
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('dock-lifted-lens')), findsNothing);
        expect(tester.widget<GlassNavigation>(dock).selected, 0);
        expect(controller.page, 0);
        expect(areaCalls, 0);
        await tester.tap(find.byKey(const ValueKey('dock-tab-library')));
        await tester.pumpAndSettle();
        expect(controller.page, 2);
        expect(areaCalls, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // A sparse day can fit entirely on screen. Give scroll tests a full day
  // and drive both the schedule and the school clock from the same instant.
  final scrollDay = DateTime(2026, 10, 28, 9);
  for (final (dark, scale) in [
    (false, 1.0),
    (true, 1.0),
    (false, 1.5),
    (true, 1.5),
  ]) {
    testWidgets(
      'switching a collapsed page never shifts its content vertically dark=$dark scale=$scale',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(
            MemoryRepository(fortyTwoCourses(scrollDay)),
            now: scrollDay,
            dark: dark,
            scale: scale,
            pinnedDockFeature: PinnedDockFeature.library,
          ),
        );
        await tester.pumpAndSettle();
        final today = find.byKey(const PageStorageKey('today-page'));
        await tester.drag(today, const Offset(0, -220));
        await tester.pumpAndSettle();
        final anchor = find.byKey(
          const ValueKey('today-focus'),
          skipOffstage: false,
        );
        final before = tester.getTopLeft(anchor).dy;
        final scroll = tester.widget<ListView>(today).controller!;
        final offset = scroll.offset;
        expect(offset, greaterThan(AppHeader.fadeDistance));
        final target = find.byKey(
          const ValueKey('topbar-1'),
          skipOffstage: false,
        );
        final targetY = tester.getTopLeft(target).dy;
        final targetHeight = tester.getSize(target).height;
        await tester.tap(find.byKey(const ValueKey('tab-1')));
        await tester.pump();
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 20));
          expect(scroll.offset, closeTo(offset, .01));
          expect(
            tester.getTopLeft(anchor).dy,
            closeTo(before, .5),
            reason:
                'Outgoing body must not relayout when another header expands (frame $frame)',
          );
          expect(tester.getTopLeft(target).dy, closeTo(targetY, .5));
          expect(tester.getSize(target).height, closeTo(targetHeight, .5));
        }
        await tester.pumpAndSettle();
        final moreTitle = find.descendant(
          of: find.byKey(
            const PageStorageKey('more-page'),
            skipOffstage: false,
          ),
          matching: find.text('登录校园账号', skipOffstage: false),
        );
        final moreY = tester.getTopLeft(moreTitle).dy;
        await tester.tap(find.byKey(const ValueKey('tab-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-3')));
        await tester.pump();
        for (var frame = 0; frame < 13; frame++) {
          await tester.pump(const Duration(milliseconds: 20));
          expect(
            tester.getTopLeft(moreTitle).dy,
            closeTo(moreY, .5),
            reason:
                'Cold non-adjacent destination must already have its final insets',
          );
        }
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tab-0')));
        await tester.pumpAndSettle();
        expect(scroll.offset, closeTo(offset, .01));
        expect(tester.getTopLeft(anchor).dy, closeTo(before, .5));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  Future<void> mount(
    WidgetTester tester, {
    bool reduced = false,
    PinnedDockFeature pinned = PinnedDockFeature.library,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      app(
        MemoryRepository(fortyTwoCourses(scrollDay)),
        now: scrollDay,
        reduceMotion: reduced,
        pinnedDockFeature: pinned,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'vertical scroll changes header tint and reuses the actions list',
    (tester) async {
      await mount(tester);
      final today = find.byKey(const PageStorageKey('today-page'));
      final topBar = find.byKey(const ValueKey('topbar-0'));
      final scroll = tester.widget<ListView>(today).controller!;
      expect(
        scroll.position.maxScrollExtent,
        greaterThan(AppHeader.fadeDistance),
      );
      final initial = tester.widget<MiuixTopAppBar>(topBar);
      var tint = initial.blurTintAlpha;

      for (final fraction in [.25, .5, .75]) {
        scroll.jumpTo(AppHeader.fadeDistance * fraction);
        await tester.pump();
        final updated = tester.widget<MiuixTopAppBar>(topBar);
        expect(updated.blurTintAlpha, greaterThan(tint));
        expect(identical(updated.actions, initial.actions), isTrue);
        tint = updated.blurTintAlpha;
      }
    },
  );

  testWidgets(
    'navigation moves content and dock together and retargets rapid taps',
    (tester) async {
      await mount(tester);
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final position = tester
          .widget<GlassNavigation>(find.byType(GlassNavigation))
          .position!;
      expect(position, greaterThan(0));
      expect(position, lessThan(1));
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump(const Duration(milliseconds: 25));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump(const Duration(milliseconds: 35));
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).selected,
        0,
      );
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).position,
        closeTo(0, .001),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'swipe follows finger, cancellation restores page and completed swipe selects destination',
    (tester) async {
      await mount(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change((p) => p.copyWith(swipePages: true));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(const Offset(320, 600));
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-80, 0));
      await tester.pump();
      final position = tester
          .widget<GlassNavigation>(find.byType(GlassNavigation))
          .position!;
      expect(position, greaterThan(.1));
      expect(position, lessThan(.5));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).position,
        closeTo(0, .001),
      );
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(-310, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).selected,
        1,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reduced motion changes tabs immediately and preserves swipe preference',
    (tester) async {
      await mount(tester, reduced: true);
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).position,
        3,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change((p) => p.copyWith(swipePages: true));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(180, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).selected,
        2,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dock liquid lens tracks paging clock, swipe position and reduced motion',
    (tester) async {
      await mount(tester);
      final dock = find.byType(GlassNavigation);
      final lens = find.descendant(
        of: dock,
        matching: find.byKey(const ValueKey('dock-lens')),
      );
      expect(lens, findsOneWidget);
      expect(
        find.descendant(of: dock, matching: find.byType(LiquidGlassSurface)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dock,
          matching: find.byKey(const ValueKey('dock-lens-fallback')),
        ),
        findsNothing,
      );
      expect(
        tester.getCenter(lens).dx,
        closeTo(tester.getCenter(find.byKey(const ValueKey('tab-0'))).dx, 1),
      );

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final pagingPosition = tester.widget<GlassNavigation>(dock).position!;
      expect(pagingPosition, greaterThan(0));
      expect(pagingPosition, lessThan(2));
      expect(
        tester.getCenter(lens).dx,
        greaterThan(tester.getCenter(find.byKey(const ValueKey('tab-0'))).dx),
      );
      expect(
        tester.getCenter(lens).dx,
        lessThan(tester.getCenter(find.byKey(const ValueKey('tab-2'))).dx),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(lens).dx,
        closeTo(tester.getCenter(find.byKey(const ValueKey('tab-2'))).dx, 1),
      );

      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change((p) => p.copyWith(swipePages: true));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(const Offset(320, 600));
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-80, 0));
      await tester.pump();
      final swipePosition = tester.widget<GlassNavigation>(dock).position!;
      expect(swipePosition, greaterThan(.1));
      expect(swipePosition, lessThan(.5));
      final dockWidget = tester.widget<GlassNavigation>(dock);
      final firstTab = find.byKey(const ValueKey('tab-0'));
      final tabWidget = tester.widget<Semantics>(firstTab);
      final shell = find.byKey(const ValueKey('dock-blur'));
      final shellWidget = tester.widget<BackdropFilter>(shell);
      final beforeStep = tester.getCenter(lens).dx;
      await gesture.moveBy(const Offset(-16, 0));
      await tester.pump();
      expect(tester.getCenter(lens).dx, greaterThan(beforeStep));
      expect(tester.widget<GlassNavigation>(dock), same(dockWidget));
      expect(tester.widget<Semantics>(firstTab), same(tabWidget));
      expect(tester.widget<BackdropFilter>(shell), same(shellWidget));
      expect(
        tester.getCenter(lens).dx,
        greaterThan(tester.getCenter(find.byKey(const ValueKey('tab-0'))).dx),
      );
      expect(
        tester.getCenter(lens).dx,
        lessThan(tester.getCenter(find.byKey(const ValueKey('tab-1'))).dx),
      );
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(lens).dx,
        closeTo(tester.getCenter(find.byKey(const ValueKey('tab-0'))).dx, 1),
      );
      await tester.pumpWidget(const SizedBox());

      await mount(tester, reduced: true);
      expect(lens, findsOneWidget);
      expect(
        find.descendant(of: dock, matching: find.byType(LiquidGlassSurface)),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(tester.widget<GlassNavigation>(dock).position, 3);
      expect(
        tester.getCenter(lens).dx,
        closeTo(tester.getCenter(find.byKey(const ValueKey('tab-3'))).dx, 1),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dock lens adapts to 320dp large text, 400dp cap and keyboard activation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          dark: true,
          scale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      final dock = find.byType(GlassNavigation);
      final lens = find.descendant(
        of: dock,
        matching: find.byKey(const ValueKey('dock-lens')),
      );
      expect(lens, findsOneWidget);
      expect(
        find.descendant(of: dock, matching: find.byType(LiquidGlassSurface)),
        findsOneWidget,
      );
      final dockRect = tester.getRect(find.byKey(const ValueKey('dock-blur')));
      final lensRect = tester.getRect(lens);
      expect(lensRect.left, greaterThanOrEqualTo(dockRect.left));
      expect(lensRect.right, lessThanOrEqualTo(dockRect.right));
      expect(lensRect.top, greaterThanOrEqualTo(dockRect.top));
      expect(lensRect.bottom, lessThanOrEqualTo(dockRect.bottom));
      for (var i = 0; i < GlassNavigation.labels.length; i++) {
        final tabSize = tester.getSize(find.byKey(ValueKey('tab-$i')));
        expect(tabSize.width, greaterThanOrEqualTo(48));
        expect(tabSize.height, greaterThanOrEqualTo(48));
        expect(find.text(GlassNavigation.labels[i]), findsWidgets);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          dark: true,
          scale: 2.0,
          pinnedDockFeature: PinnedDockFeature.library,
        ),
      );
      await tester.pumpAndSettle();
      final pinnedLabels = GlassNavigation.labelsFor(PinnedDockFeature.library);
      for (var i = 0; i < pinnedLabels.length; i++) {
        final tabSize = tester.getSize(find.byKey(ValueKey('tab-$i')));
        expect(tabSize.width, greaterThanOrEqualTo(48));
        expect(tabSize.height, greaterThanOrEqualTo(48));
        expect(find.text(pinnedLabels[i]), findsWidgets);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      tester.view.physicalSize = const Size(600, 844);
      tester.view.devicePixelRatio = 1;
      var selected = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentAppearanceProvider.overrideWithValue(
              const AppearanceSettings(),
            ),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: Scaffold(
              bottomNavigationBar: StatefulBuilder(
                builder: (context, setState) => GlassNavigation(
                  selected: selected,
                  onSelect: (value) => setState(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('dock-blur'))).width,
        lessThanOrEqualTo(400),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-1')))
            .properties
            .selected,
        isTrue,
      );
      expect(
        tester.getCenter(lens).dx,
        closeTo(tester.getCenter(find.byKey(const ValueKey('tab-1'))).dx, 1),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'AppShell backdrop tracks swipe gestures, cancels cleanly, and converges on rapid retargeting',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> mountShell({bool reduced = false}) async {
        final container = ProviderContainer(
          overrides: [
            ambientMotionEnabledProvider.overrideWithValue(false),
            repositoryProvider.overrideWithValue(
              MemoryRepository(weeklyPreviewData(DateTime.now())),
            ),
            appearanceRepositoryProvider.overrideWithValue(
              MemoryAppearanceRepository(
                const AppearanceSettings(
                  swipePages: true,
                  backdropTheme: BackdropTheme.grainGradient,
                  paperTexture: false,
                  pinnedDockFeature: PinnedDockFeature.library,
                ),
              ),
            ),
            appInfoProvider.overrideWith(
              (ref) async => const AppPlatformInfo(
                version: 'test',
                build: '7',
                sdk: 36,
                systemAccent: 0xff00897b,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduced),
                child: MiuixThemeBridge(child: child!),
              ),
              home: const AppShell(),
            ),
          ),
        );
        await tester.runAsync(
          () => container.read(
            backdropProgramProvider(BackdropTheme.grainGradient).future,
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<List<int>> sampleBackdrop() async =>
          (await tester.runAsync(() async {
            final boundaryFinder = find.descendant(
              of: find.byType(QuietBackdrop),
              matching: find.byType(RepaintBoundary),
            );
            final render =
                tester.renderObject(boundaryFinder.first)
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.20, .20),
              const Offset(.80, .35),
              const Offset(.22, .72),
              const Offset(.78, .82),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;

      int diff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      await mountShell();
      final atTab0 = await sampleBackdrop();

      // Partial horizontal swipe (<50%) tracks finger continuously and cancels cleanly.
      final gesture = await tester.startGesture(const Offset(320, 600));
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-95, 0));
      await tester.pump();
      final duringDrag = await sampleBackdrop();
      expect(
        diff(atTab0, duringDrag),
        greaterThan(8),
        reason: 'Partial swipe must move backdrop live before crossing 50%',
      );
      await gesture.cancel();
      await tester.pumpAndSettle();
      final afterCancel = await sampleBackdrop();
      expect(diff(atTab0, afterCancel), 0);
      expect(tester.binding.transientCallbackCount, 0);

      // Completed swipe settles on Tab 1.
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(-310, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).selected,
        1,
      );
      final atTab1 = await sampleBackdrop();
      expect(diff(atTab0, atTab1), greaterThan(16));
      expect(tester.binding.transientCallbackCount, 0);

      // Rapid taps interrupted by swipe then retargeted converge cleanly on Tab 2.
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final midTo3 = await sampleBackdrop();
      expect(diff(atTab1, midTo3), greaterThan(0));
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final midDrag = await tester.startGesture(const Offset(320, 600));
      await midDrag.moveBy(const Offset(-20, 0));
      await tester.pump();
      await midDrag.moveBy(const Offset(-70, 0));
      await tester.pump();
      await midDrag.cancel();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).selected,
        2,
      );
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      // Reduced motion updates backdrop immediately with zero running tickers.
      await mountShell(reduced: true);
      final reducedTab0 = await sampleBackdrop();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      final reducedTab3 = await sampleBackdrop();
      expect(diff(reducedTab0, reducedTab3), greaterThan(16));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'AppShell prevents stale animateToPage completion from reversing backdrop and keeps interrupted drag handoff continuous',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          ambientMotionEnabledProvider.overrideWithValue(false),
          repositoryProvider.overrideWithValue(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
          ),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(
              const AppearanceSettings(
                swipePages: true,
                backdropTheme: BackdropTheme.grainGradient,
                paperTexture: false,
                pinnedDockFeature: PinnedDockFeature.library,
              ),
            ),
          ),
          appInfoProvider.overrideWith(
            (ref) async => const AppPlatformInfo(
              version: 'test',
              build: '7',
              sdk: 36,
              systemAccent: 0xff00897b,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: const AppShell(),
          ),
        ),
      );
      await tester.runAsync(
        () => container.read(
          backdropProgramProvider(BackdropTheme.grainGradient).future,
        ),
      );
      await tester.pumpAndSettle();

      Future<List<int>> sampleBackdrop() async =>
          (await tester.runAsync(() async {
            final boundaryFinder = find.descendant(
              of: find.byType(QuietBackdrop),
              matching: find.byType(RepaintBoundary),
            );
            final render =
                tester.renderObject(boundaryFinder.first)
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final colors = <int>[];
            for (final point in [
              const Offset(.20, .20),
              const Offset(.80, .35),
              const Offset(.22, .72),
              const Offset(.78, .82),
            ]) {
              final offset =
                  ((point.dy * image.height).floor() * image.width +
                      (point.dx * image.width).floor()) *
                  4;
              colors.addAll(bytes!.buffer.asUint8List(offset, 3));
            }
            image.dispose();
            return colors;
          }))!;

      int diff(List<int> a, List<int> b) => [
        for (var i = 0; i < a.length; i++) (a[i] - b[i]).abs(),
      ].reduce((x, y) => x + y);

      int backdropTab() =>
          tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab;
      GlassNavigation dock() =>
          tester.widget<GlassNavigation>(find.byType(GlassNavigation));

      final atTab0 = await sampleBackdrop();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      final atTab3 = await sampleBackdrop();
      expect(diff(atTab0, atTab3), greaterThan(16));
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();

      // 1. Repeated tap to same destination must not let stale animateToPage
      //    clear _targetTab prematurely and reverse backdrop direction.
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(backdropTab(), 3);
      expect(dock().selected, lessThan(3));
      final mid1 = await sampleBackdrop();
      expect(diff(mid1, atTab0), greaterThan(0));

      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(backdropTab(), 3);
      await tester.pump(const Duration(milliseconds: 150));
      expect(backdropTab(), 3);
      final mid2 = await sampleBackdrop();
      expect(diff(mid2, atTab3), lessThan(diff(mid1, atTab3)));
      expect(diff(mid2, atTab3), lessThan(diff(atTab0, atTab3)));
      expect(diff(mid2, atTab0), greaterThan(diff(mid1, atTab0)));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expect(backdropTab(), 3);
      }
      await tester.pumpAndSettle();
      expect(dock().selected, 3);
      expect(dock().position, closeTo(3, .001));
      expect(diff(await sampleBackdrop(), atTab3), 0);
      expect(tester.binding.transientCallbackCount, 0);

      // 2a. Timed rapid bounce-back 0 -> 3 -> 1 -> 3 keeps target on 3.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 25));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(backdropTab(), 3);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expect(backdropTab(), 3);
      }
      await tester.pumpAndSettle();
      expect(dock().selected, 3);
      expect(dock().position, closeTo(3, .001));
      expect(diff(await sampleBackdrop(), atTab3), 0);
      expect(tester.binding.transientCallbackCount, 0);

      // 2b. Same-frame rapid bounce-back 0 -> 3 -> 1 -> 3 before microtasks flush.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(backdropTab(), 3);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expect(backdropTab(), 3);
      }
      await tester.pumpAndSettle();
      expect(dock().selected, 3);
      expect(dock().position, closeTo(3, .001));
      expect(diff(await sampleBackdrop(), atTab3), 0);
      expect(tester.binding.transientCallbackCount, 0);

      // 3. End-to-end AppShell mid-tap interrupted by brief drag back to Tab 0
      //    and released while handoff (<180ms) is still incomplete.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final drag = await tester.startGesture(const Offset(60, 600));
      await drag.moveBy(const Offset(25, 0));
      await tester.pump();
      await drag.moveBy(const Offset(950, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(dock().position, closeTo(0, .005));
      expect(dock().selected, 0);
      final beforeRelease = await sampleBackdrop();
      expect(diff(beforeRelease, atTab0), greaterThan(6));

      await drag.up();
      await tester.pump();
      final afterRelease = await sampleBackdrop();
      expect(
        diff(beforeRelease, afterRelease),
        lessThanOrEqualTo(4),
        reason:
            'Releasing brief handoff drag at page 0.0 must not snap abruptly to Tab 0',
      );
      expect(diff(afterRelease, atTab0), greaterThan(6));
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await tester.pumpAndSettle();
      expect(dock().selected, 0);
      expect(dock().position, closeTo(0, .001));
      expect(diff(await sampleBackdrop(), atTab0), 0);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'AppShell page-switch speed boost covers tap, swipe, cancel, rapid bounce, and zero drag stacking',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(
            MemoryRepository(weeklyPreviewData(DateTime.now())),
          ),
          appearanceRepositoryProvider.overrideWithValue(
            MemoryAppearanceRepository(
              const AppearanceSettings(
                swipePages: true,
                backdropTheme: BackdropTheme.grainGradient,
                paperTexture: false,
                pinnedDockFeature: PinnedDockFeature.library,
              ),
            ),
          ),
          appInfoProvider.overrideWith(
            (ref) async => const AppPlatformInfo(
              version: 'test',
              build: '7',
              sdk: 36,
              systemAccent: 0xff00897b,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MiuixThemeBridge(child: child!),
            home: AppShell(libraryReader: _MotionLibraryReader(() {})),
          ),
        ),
      );
      await tester.runAsync(
        () => container.read(
          backdropProgramProvider(BackdropTheme.grainGradient).future,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      ({double elapsedSeconds, double speedMultiplier, bool boostActive})
      motion() => QuietBackdrop.debugMotionSnapshot(
        tester.element(find.byType(QuietBackdrop)),
      )!;
      int backdropTab() =>
          tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab;
      GlassNavigation dock() =>
          tester.widget<GlassNavigation>(find.byType(GlassNavigation));

      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      // 1. Bottom-bar taps across all four tabs (0 -> 3 -> 2 -> 1 -> 0) boost cleanly and restore 1.0x.
      for (final target in [3, 2, 1, 0]) {
        final beforeSwitch = motion().elapsedSeconds;
        await tester.tap(find.byKey(ValueKey('tab-$target')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(motion().boostActive, isTrue);
        expect(
          motion().speedMultiplier,
          closeTo(AppMotion.ambientBoostMultiplier, .02),
        );
        expect(
          tester.binding.transientCallbackCount,
          greaterThan(0),
          reason: 'the boost hands off to the full-frame vsync ticker',
        );
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        final restored = motion();
        expect(dock().selected, target);
        expect(restored.boostActive, isFalse);
        expect(restored.speedMultiplier, closeTo(1.0, .01));
        expect(restored.elapsedSeconds, greaterThan(beforeSwitch));
        expect(
          tester.binding.transientCallbackCount,
          0,
          reason:
              'after the boost and transition finish, motion returns to the '
              'steady timer and the vsync ticker stops',
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          motion().elapsedSeconds - restored.elapsedSeconds,
          closeTo(.150, .01),
        );
        expect(tester.binding.transientCallbackCount, 0);
      }

      // 2. Horizontal swipe triggers at most once per drag, never stacks, and settles cleanly on cancel.
      final drag = await tester.startGesture(const Offset(340, 600));
      await drag.moveBy(const Offset(-25, 0));
      await tester.pump();
      var prevElapsed = motion().elapsedSeconds;
      var sawSwipeBoost = false;
      for (var i = 0; i < 4; i++) {
        await drag.moveBy(const Offset(-35, 0));
        await tester.pump(const Duration(milliseconds: 16));
        final snap = motion();
        expect(snap.elapsedSeconds, greaterThanOrEqualTo(prevElapsed));
        expect(
          snap.speedMultiplier,
          lessThanOrEqualTo(AppMotion.ambientBoostMultiplier + .01),
        );
        if (snap.boostActive) sawSwipeBoost = true;
        prevElapsed = snap.elapsedSeconds;
      }
      expect(sawSwipeBoost, isTrue);
      await drag.cancel();
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dock().selected, 0);
      expect(dock().position, closeTo(0, .001));
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      // 3. Fling swipe 0 -> 1, reading partial drag cancel, and single-shot swipe commit 1 -> 2.
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(-310, 0),
        900,
      );
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dock().selected, 1);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      final readingCancelDrag = await tester.startGesture(
        const Offset(340, 600),
      );
      await readingCancelDrag.moveBy(const Offset(-25, 0));
      await tester.pump();
      await readingCancelDrag.moveBy(const Offset(-70, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(motion().boostActive, isTrue);
      expect(
        motion().speedMultiplier,
        lessThanOrEqualTo(AppMotion.ambientBoostMultiplier + .01),
      );
      await readingCancelDrag.cancel();
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dock().selected, 1);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      final singleShotDrag = await tester.startGesture(const Offset(340, 600));
      await singleShotDrag.moveBy(const Offset(-25, 0));
      await tester.pump();
      await singleShotDrag.moveBy(const Offset(-240, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(motion().boostActive, isTrue);
      await tester.pump(const Duration(milliseconds: 450));
      expect(motion().boostActive, isFalse);
      await singleShotDrag.up();
      await tester.pump();
      expect(motion().boostActive, isFalse);
      for (var i = 0; i < 35; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(dock().selected, 2);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      // 4. Rapid bounce-back (0 -> 3 -> 1 -> 3) & repeated tap (0 -> 3 -> 3) stay capped & monotonic.
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 25));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(backdropTab(), 3);
      prevElapsed = motion().elapsedSeconds;
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        final snap = motion();
        expect(backdropTab(), 3);
        expect(snap.elapsedSeconds, greaterThanOrEqualTo(prevElapsed));
        expect(
          snap.speedMultiplier,
          lessThanOrEqualTo(AppMotion.ambientBoostMultiplier + .01),
        );
        prevElapsed = snap.elapsedSeconds;
      }
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      expect(dock().selected, 3);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      expect(backdropTab(), 3);
      expect(
        motion().speedMultiplier,
        lessThanOrEqualTo(AppMotion.ambientBoostMultiplier + .01),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(dock().selected, 3);
      expect(motion().boostActive, isFalse);
      expect(motion().speedMultiplier, closeTo(1.0, .01));

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '3-slot default navigation supports tap, swipe, lens tracking and reduced motion',
    (tester) async {
      await mount(tester, pinned: PinnedDockFeature.none);
      expect(find.byKey(const ValueKey('tab-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
            .properties
            .label,
        '更多',
      );

      final dock = find.byType(GlassNavigation);
      final lens = find.descendant(
        of: dock,
        matching: find.byKey(const ValueKey('dock-lens')),
      );
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dock).selected, 2);
      expect(
        tester.getCenter(lens).dx,
        closeTo(tester.getCenter(find.byKey(const ValueKey('tab-2'))).dx, 1),
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      await container
          .read(appearanceProvider.notifier)
          .change((p) => p.copyWith(swipePages: true));
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(310, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dock).selected, 1);

      await tester.pumpWidget(const SizedBox());
      await mount(tester, reduced: true, pinned: PinnedDockFeature.none);
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      expect(tester.widget<GlassNavigation>(dock).selected, 2);
      expect(tester.widget<GlassNavigation>(dock).position, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '3<->4 dock remapping preserves PageController, scroll offsets, lazy library, swipe direction and fallback',
    (tester) async {
      tester.view.physicalSize = const Size(390, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var areaCalls = 0;
      final reader = _MotionLibraryReader(() => areaCalls++);
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.none,
        ),
      );

      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          scale: 1.5,
          libraryReader: reader,
          appearanceRepository: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      final dockFinder = find.byType(GlassNavigation);
      final lensFinder = find.descendant(
        of: dockFinder,
        matching: find.byKey(const ValueKey('dock-lens')),
      );

      // Scroll Today, Schedule, and More to distinct offsets.
      await tester.drag(
        find.byKey(const PageStorageKey('today-page')),
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      final todayOffset = tester
          .widget<ListView>(find.byKey(const PageStorageKey('today-page')))
          .controller!
          .offset;
      expect(todayOffset, greaterThan(50));

      await tester.tap(find.byKey(const ValueKey('tab-1')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const PageStorageKey('timetable-page')),
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      final scheduleOffset = tester
          .widget<ScrollView>(
            find.byKey(const PageStorageKey('timetable-page')),
          )
          .controller!
          .offset;
      expect(scheduleOffset, greaterThan(50));

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const PageStorageKey('more-page')),
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      final moreOffset = tester
          .widget<CustomScrollView>(
            find.byKey(const PageStorageKey('more-page')),
          )
          .controller!
          .offset;
      expect(moreOffset, greaterThan(50));
      expect(areaCalls, 0);

      // Repeated 3 -> 4 -> 3 -> 4 remaps while on 更多 keep 更多 active and preserve offsets.
      for (final nextPinned in [
        PinnedDockFeature.library,
        PinnedDockFeature.none,
        PinnedDockFeature.library,
      ]) {
        await container
            .read(appearanceProvider.notifier)
            .change((v) => v.copyWith(pinnedDockFeature: nextPinned));
        await tester.pumpAndSettle();
        final expectedIndex = nextPinned == PinnedDockFeature.library ? 3 : 2;
        final dock = tester.widget<GlassNavigation>(dockFinder);
        expect(dock.selected, expectedIndex);
        expect(dock.position, closeTo(expectedIndex.toDouble(), .001));
        expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 3);
        expect(
          tester.getCenter(lensFinder).dx,
          closeTo(
            tester.getCenter(find.byKey(const ValueKey('dock-tab-more'))).dx,
            1,
          ),
        );
        expect(
          tester
              .widget<CustomScrollView>(
                find.byKey(const PageStorageKey('more-page')),
              )
              .controller!
              .offset,
          closeTo(moreOffset, .5),
        );
        expect(areaCalls, 0);
      }

      // Immediately tapping 图书馆 (tab-2) after 3 -> 4 must switch and lazily load once.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 2);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
            .properties
            .selected,
        isTrue,
      );
      expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 2);
      expect(areaCalls, 1);

      // Swipe right from 图书馆 -> 课表, then left -> 图书馆 -> 更多.
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(310, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 1);
      expect(
        tester
            .widget<ScrollView>(
              find.byKey(const PageStorageKey('timetable-page')),
            )
            .controller!
            .offset,
        closeTo(scheduleOffset, .5),
      );

      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(-310, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 2);
      expect(areaCalls, 1);

      // Unpinning while currently on 图书馆 safely falls back to 更多 (index 2).
      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.none));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 2);
      expect(
        tester
            .widget<Semantics>(find.byKey(const ValueKey('tab-2')))
            .properties
            .selected,
        isTrue,
      );
      expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 3);

      // Swiping right from 更多 in 3-slot mode returns to 课表, then 今日.
      await tester.fling(
        find.byKey(const ValueKey('main-navigation-pager')),
        const Offset(310, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 1);
      await tester.tap(find.byKey(const ValueKey('tab-0')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ListView>(find.byKey(const PageStorageKey('today-page')))
            .controller!
            .offset,
        closeTo(todayOffset, .5),
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reduced motion 3<->4 dock remapping updates dock and backdrop instantly without exceptions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var areaCalls = 0;
      final reader = _MotionLibraryReader(() => areaCalls++);
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.none,
        ),
      );

      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          reduceMotion: true,
          libraryReader: reader,
          appearanceRepository: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      final moreFinder = find.byKey(const PageStorageKey('more-page'));
      await tester.drag(moreFinder, const Offset(0, -180));
      await tester.pump();
      final moreOffset = tester
          .widget<CustomScrollView>(moreFinder)
          .controller!
          .offset;
      expect(moreOffset, greaterThan(40));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      final dockFinder = find.byType(GlassNavigation);
      for (final nextPinned in [
        PinnedDockFeature.library,
        PinnedDockFeature.none,
        PinnedDockFeature.library,
      ]) {
        await container
            .read(appearanceProvider.notifier)
            .change((v) => v.copyWith(pinnedDockFeature: nextPinned));
        await tester.pump();
        await tester.pump();
        final expectedIndex = nextPinned == PinnedDockFeature.library ? 3 : 2;
        final dock = tester.widget<GlassNavigation>(dockFinder);
        expect(dock.selected, expectedIndex);
        expect(dock.position, closeTo(expectedIndex.toDouble(), .001));
        expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 3);
        expect(
          tester.widget<CustomScrollView>(moreFinder).controller!.offset,
          closeTo(moreOffset, .5),
        );
      }
      expect(areaCalls, 0);

      // Switch to 图书馆 under reduced motion, then unpin back to 3-slot default.
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 2);
      expect(tester.widget<GlassNavigation>(dockFinder).position, 2);
      expect(areaCalls, 1);

      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.none));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('tab-3')), findsNothing);
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 2);
      expect(tester.widget<GlassNavigation>(dockFinder).position, 2);
      expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 3);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    '4<->4 same-length replacements preserve scroll, backdrop and inactive pass-through across exam, grade and fitness',
    (tester) async {
      tester.view.physicalSize = const Size(390, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      expect(GlassNavigation.labelsFor(PinnedDockFeature.none), [
        '今日',
        '课表',
        '更多',
      ]);
      expect(GlassNavigation.labelsFor(PinnedDockFeature.library), [
        '今日',
        '课表',
        '图书馆',
        '更多',
      ]);
      expect(GlassNavigation.labelsFor(PinnedDockFeature.exam), [
        '今日',
        '课表',
        '考试',
        '更多',
      ]);
      expect(GlassNavigation.labelsFor(PinnedDockFeature.grade), [
        '今日',
        '课表',
        '成绩',
        '更多',
      ]);
      expect(GlassNavigation.labelsFor(PinnedDockFeature.fitness), [
        '今日',
        '课表',
        '体测',
        '更多',
      ]);

      var areaCalls = 0;
      final reader = _MotionLibraryReader(() => areaCalls++);
      final appearanceRepo = MemoryAppearanceRepository(
        const AppearanceSettings(
          swipePages: true,
          pinnedDockFeature: PinnedDockFeature.library,
        ),
      );

      await tester.pumpWidget(
        app(
          MemoryRepository(weeklyPreviewData(DateTime.now())),
          libraryReader: reader,
          appearanceRepository: appearanceRepo,
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      final dockFinder = find.byType(GlassNavigation);

      // Pass-through 0 -> 3 and rapid interruption 0 -> 2 -> 3 -> 0 never triggers library loading.
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump(const Duration(milliseconds: 25));
      await tester.tap(find.byKey(const ValueKey('tab-3')));
      await tester.pumpAndSettle();
      expect(areaCalls, 0);

      final moreFinder = find.byKey(const PageStorageKey('more-page'));
      await tester.drag(moreFinder, const Offset(0, -150));
      await tester.pumpAndSettle();
      final moreOffset = tester
          .widget<CustomScrollView>(moreFinder)
          .controller!
          .offset;
      expect(moreOffset, greaterThan(40));

      for (final (feature, id) in [
        (PinnedDockFeature.exam, 'exam'),
        (PinnedDockFeature.grade, 'grade'),
        (PinnedDockFeature.fitness, 'fitness'),
        (PinnedDockFeature.library, 'library'),
      ]) {
        await container
            .read(appearanceProvider.notifier)
            .change((v) => v.copyWith(pinnedDockFeature: feature));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('dock-tab-$id')), findsOneWidget);
        expect(tester.widget<GlassNavigation>(dockFinder).selected, 3);
        expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 3);
        expect(
          tester.widget<CustomScrollView>(moreFinder).controller!.offset,
          closeTo(moreOffset, .5),
        );
      }
      expect(areaCalls, 0);

      // Replacing active slot-2 feature falls back cleanly to 更多 and keeps new slot-2 inactive.
      await container
          .read(appearanceProvider.notifier)
          .change((v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.exam));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 2);

      await container
          .read(appearanceProvider.notifier)
          .change(
            (v) => v.copyWith(pinnedDockFeature: PinnedDockFeature.library),
          );
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dockFinder).selected, 3);
      expect(tester.widget<QuietBackdrop>(find.byType(QuietBackdrop)).tab, 3);
      expect(areaCalls, 0);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'resting Glisse dock renders one liquid glass surface with dock optics dark=$dark',
      (tester) async {
        await _pumpStandaloneDock(tester, dark: dark);
        final dock = find.byType(GlassNavigation);
        final surfaceFinder = find.descendant(
          of: dock,
          matching: find.byType(LiquidGlassSurface),
        );
        expect(surfaceFinder, findsOneWidget);
        final surface = tester.widget<LiquidGlassSurface>(surfaceFinder);
        expect(surface.blurKey, const ValueKey('dock-blur'));
        expect(surface.blur, AppLiquidGlass.dockBlur);
        expect(surface.edgeDepth, AppLiquidGlass.dockEdgeDepth);
        expect(surface.refraction, AppLiquidGlass.dockRefraction);
        expect(surface.dispersion, AppLiquidGlass.dockDispersion);
        expect(surface.saturation, AppLiquidGlass.dockSaturation(dark));
        expect(surface.gain, AppLiquidGlass.dockGain(dark));
        expect(surface.tint, AppLiquidGlass.dockTint(dark));
        expect(surface.rimShine, AppLiquidGlass.dockRimShine(dark));
        expect(surface.rimStyle, LiquidGlassRimStyle.alongTopBottom);

        expect(find.byKey(const ValueKey('dock-lens')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('dock-lens')),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('dock-lifted-lens')), findsNothing);
        expect(
          find.byKey(const ValueKey('dock-lifted-lens-blur')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'press and hold lifts, grows and never nests the optical lens, then cancels vertically',
    (tester) async {
      final harness = await _pumpStandaloneDock(tester, dark: false);
      final dock = find.byType(GlassNavigation);
      final restingLens = find.byKey(const ValueKey('dock-lens'));
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));
      final liftedLensBlur = find.byKey(
        const ValueKey('dock-lifted-lens-blur'),
      );

      final restingRect = tester.getRect(restingLens);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tab-0'))),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(liftedLens, findsOneWidget);
      expect(liftedLensBlur, findsOneWidget);
      expect(
        find.descendant(of: dock, matching: find.byType(LiquidGlassSurface)),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: find.byType(BackdropFilter),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );

      final liftedSurface = tester.widget<LiquidGlassSurface>(
        find.descendant(
          of: liftedLens,
          matching: find.byType(LiquidGlassSurface),
        ),
      );
      expect(liftedSurface.blur, AppLiquidGlass.dockLensBlur);
      expect(liftedSurface.rimStyle, LiquidGlassRimStyle.liftedLens);
      expect(liftedSurface.zoom, greaterThan(1.0));
      expect(liftedSurface.dispersion, greaterThan(0.0));
      expect(liftedSurface.refraction, greaterThan(0.0));
      expect(liftedSurface.rimShine, greaterThan(0.0));

      final liftedRect = tester.getRect(liftedLens);
      expect(liftedRect.width, greaterThan(restingRect.width));
      expect(liftedRect.height, greaterThan(restingRect.height));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(liftedLens, findsNothing);
      expect(liftedLensBlur, findsNothing);
      expect(
        find.descendant(of: dock, matching: find.byType(LiquidGlassSurface)),
        findsOneWidget,
      );
      expect(tester.binding.transientCallbackCount, 0);

      final tab2Center = tester.getCenter(find.byKey(const ValueKey('tab-2')));
      final holdTab2 = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tab-2'))),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(liftedLens, findsOneWidget);
      expect(tester.getCenter(liftedLens).dx, closeTo(tab2Center.dx, 3));
      await holdTab2.up();
      await tester.pumpAndSettle();
      expect(harness.selected, 2);
      expect(tester.getCenter(restingLens).dx, closeTo(tab2Center.dx, 1));

      harness.selectCalls.clear();
      final cancelGesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tab-0'))),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(liftedLens, findsOneWidget);
      await cancelGesture.moveBy(const Offset(0, -100));
      await tester.pump();
      await cancelGesture.up();
      await tester.pumpAndSettle();
      expect(harness.selected, 2);
      expect(harness.selectCalls, isEmpty);
      expect(liftedLens, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'lifted glass omits touch overlays and supports tap and keyboard activation',
    (tester) async {
      final harness = await _pumpStandaloneDock(tester, dark: false);
      final dock = find.byType(GlassNavigation);
      final pressables = find.descendant(
        of: dock,
        matching: find.byType(MiuixPressable),
      );
      final today = find.byKey(const ValueKey('dock-tab-today'));
      final decoration = find.descendant(
        of: today,
        matching: find.byType(DecoratedBox),
      );
      expect(pressables, findsNothing);
      expect(
        tester.widget<DecoratedBox>(decoration).decoration,
        const BoxDecoration(),
      );

      final hold = await tester.startGesture(tester.getCenter(today));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey('dock-lifted-lens')), findsOneWidget);
      expect(pressables, findsNothing);
      expect(
        tester.widget<DecoratedBox>(decoration).decoration,
        const BoxDecoration(),
      );
      expect(harness.selectCalls, isEmpty);
      await hold.cancel();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('dock-tab-schedule')));
      await tester.pumpAndSettle();
      expect(harness.selectCalls, [1]);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focusDecoration =
          tester.widget<DecoratedBox>(decoration).decoration as BoxDecoration;
      expect(focusDecoration.borderRadius, isNotNull);
      expect(focusDecoration.border, isNotNull);
      expect(focusDecoration.color, isNull);
      final verticalExit = await tester.startGesture(tester.getCenter(today));
      await verticalExit.moveBy(const Offset(0, -100));
      await verticalExit.up();
      // Activate before another frame can clear any pending pointer state.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      await tester.pumpAndSettle();
      expect(harness.selectCalls, [1, 0, 1, 2]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'quick tap blooms the lifted liquid glass lens after pointer up and settles cleanly',
    (tester) async {
      final harness = await _pumpStandaloneDock(tester, dark: false);
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));
      final restingLens = find.byKey(const ValueKey('dock-lens'));
      final tab2Center = tester.getCenter(find.byKey(const ValueKey('tab-2')));

      await tester.tap(find.byKey(const ValueKey('dock-tab-more')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(liftedLens, findsOneWidget);
      final earlySurface = tester.widget<LiquidGlassSurface>(
        find.descendant(
          of: liftedLens,
          matching: find.byType(LiquidGlassSurface),
        ),
      );
      expect(earlySurface.zoom, greaterThan(1.0));
      expect(earlySurface.refraction, greaterThan(0.0));
      expect(earlySurface.rimShine, greaterThan(0.0));
      final power =
          earlySurface.refraction / AppLiquidGlass.liftedLensRefraction;
      expect(power % AppLiquidGlass.dockLensOpticalStep, 0);
      expect(
        earlySurface.zoom,
        1 + (AppLiquidGlass.liftedLensZoom - 1) * power,
      );
      final size = tester.getSize(liftedLens);
      expect(size.width % AppLiquidGlass.dockLensGeometryStep, 0);
      expect(size.height % AppLiquidGlass.dockLensGeometryStep, 0);

      // Lens remains visibly blooming past 180ms after a quick tap before melting down.
      await tester.pump(const Duration(milliseconds: 120));
      expect(liftedLens, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      expect(liftedLens, findsOneWidget);

      // The optical layer should be gone before the slowest spring tails.
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(liftedLens, findsNothing);
      final rest =
          tester.widget<DecoratedBox>(restingLens).decoration as BoxDecoration;
      expect(rest.color, AppLiquidGlass.dockRestingSelection(false));
      await tester.pumpAndSettle();
      expect(harness.selected, 2);
      expect(harness.selectCalls, [2]);
      expect(liftedLens, findsNothing);
      expect(tester.getCenter(restingLens).dx, closeTo(tab2Center.dx, 1));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dock liquid glass adapts bloom, droplet stretch and optics across 0/1/2/3-slot distances',
    (tester) async {
      final p0 = AppLiquidGlass.dockProfileForDistance(0);
      final p1 = AppLiquidGlass.dockProfileForDistance(1);
      final p2 = AppLiquidGlass.dockProfileForDistance(2);
      final p3 = AppLiquidGlass.dockProfileForDistance(3);
      expect(p0.liftTarget, lessThan(p1.liftTarget));
      expect(p0.bloomHold, lessThan(p1.bloomHold));
      expect(p1.bloomHold, lessThan(p2.bloomHold));
      expect(p2.bloomHold, lessThan(p3.bloomHold));
      expect(p1.velocityStretchMaxX, lessThan(p2.velocityStretchMaxX));
      expect(p2.velocityStretchMaxX, lessThan(p3.velocityStretchMaxX));
      expect(p1.opticalBoost, lessThan(p2.opticalBoost));
      expect(p2.opticalBoost, lessThan(p3.opticalBoost));
      expect(p1.pageDuration, lessThan(p2.pageDuration));
      expect(p2.pageDuration, lessThan(p3.pageDuration));

      final harness = await _pumpStandaloneDock(tester, dark: false);
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));

      // Tier 0: same-tab tap breathes softly in place.
      await tester.tap(find.byKey(const ValueKey('dock-tab-today')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(liftedLens, findsOneWidget);
      final sameTabWidth = tester.getRect(liftedLens).width;
      await tester.pumpAndSettle();
      expect(liftedLens, findsNothing);

      // Tier 1: adjacent switch (0 -> 1).
      await tester.tap(find.byKey(const ValueKey('dock-tab-schedule')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(liftedLens, findsOneWidget);
      final adjacentWidth = tester.getRect(liftedLens).width;
      final adjacentSurface = tester.widget<LiquidGlassSurface>(
        find.descendant(
          of: liftedLens,
          matching: find.byType(LiquidGlassSurface),
        ),
      );
      expect(adjacentWidth, greaterThan(sameTabWidth));
      await tester.pumpAndSettle();
      expect(harness.selected, 1);
      expect(liftedLens, findsNothing);

      // Reset to tab 0, then test Tier 2: 2-slot leap (0 -> 2).
      await tester.tap(find.byKey(const ValueKey('dock-tab-today')));
      await tester.pumpAndSettle();
      expect(harness.selected, 0);

      await tester.tap(find.byKey(const ValueKey('dock-tab-more')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(liftedLens, findsOneWidget);
      final leapWidth = tester.getRect(liftedLens).width;
      final leapSurface = tester.widget<LiquidGlassSurface>(
        find.descendant(
          of: liftedLens,
          matching: find.byType(LiquidGlassSurface),
        ),
      );
      expect(leapWidth, greaterThan(adjacentWidth));
      expect(leapSurface.refraction, greaterThan(adjacentSurface.refraction));
      expect(leapSurface.zoom, greaterThan(adjacentSurface.zoom));

      await tester.pumpAndSettle();
      expect(harness.selected, 2);
      expect(liftedLens, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'only the floating dock foreground scales and both glass matrices stay stable',
    (tester) async {
      for (final (floating, reduced) in const [
        (true, false),
        (true, true),
        (false, false),
      ]) {
        await _pumpStandaloneDock(
          tester,
          dark: false,
          settings: AppearanceSettings(floating: floating),
          disableAnimations: reduced,
        );
        final shellScale = find.byKey(const ValueKey('dock-shell-scale'));
        final shell = find.byKey(const ValueKey('dock-blur'));
        final shellRect = tester.getRect(shell);
        expect(
          find.descendant(
            of: shellScale,
            matching: find.byKey(const ValueKey('tab-0')),
          ),
          findsOneWidget,
        );
        expect(find.ancestor(of: shell, matching: shellScale), findsNothing);
        expect(
          tester.widget<Transform>(shellScale).transform.storage[0],
          closeTo(1.0, 1e-4),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('tab-0'))),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final pressedScale = tester
            .widget<Transform>(shellScale)
            .transform
            .storage[0];
        expect(tester.getRect(shell), shellRect);
        expect(
          find.descendant(
            of: shellScale,
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
        if (reduced || !floating) {
          expect(pressedScale, 1);
          // Non-floating MiuixPressable retains its own overlay animation.
          if (reduced) expect(tester.binding.transientCallbackCount, 0);
          for (var frame = 0; frame < 4; frame++) {
            await tester.pump(const Duration(milliseconds: 40));
            expect(
              tester.widget<Transform>(shellScale).transform.storage[0],
              1,
            );
            expect(
              find.byKey(const ValueKey('dock-lifted-lens')),
              findsNothing,
            );
          }
        } else {
          expect(
            find.byKey(const ValueKey('dock-lifted-lens')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: shellScale,
              matching: find.byKey(const ValueKey('dock-lens')),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: shellScale,
              matching: find.byType(LiquidGlassSurface),
            ),
            findsNothing,
          );
          // Clearly gentler than AppActionButton's 0.975 press scale.
          expect(pressedScale, lessThan(0.999));
          expect(pressedScale, greaterThan(0.985));
          // Once the lifted lens takes over during hold, the foreground relaxes
          // back to 1.0 so no non-identity TransformLayer lingers.
          await tester.pumpAndSettle();
          expect(
            tester.widget<Transform>(shellScale).transform.storage[0],
            closeTo(1.0, 1e-3),
          );
        }

        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          tester.widget<Transform>(shellScale).transform.storage[0],
          closeTo(1.0, 1e-3),
        );
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'horizontal drag previews 3 slots, preserves semantics and commits exactly once',
    (tester) async {
      final harness = await _pumpStandaloneDock(tester, dark: false);
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));
      final restingLens = find.byKey(const ValueKey('dock-lens'));

      final tab0Center = tester.getCenter(find.byKey(const ValueKey('tab-0')));
      final tab1Center = tester.getCenter(find.byKey(const ValueKey('tab-1')));
      final tab2Center = tester.getCenter(find.byKey(const ValueKey('tab-2')));
      final colors = Theme.of(
        tester.element(find.byType(GlassNavigation)),
      ).colorScheme;

      Text label(int index) => tester.widget<Text>(
        find.descendant(
          of: find.byKey(ValueKey('tab-$index')),
          matching: find.byType(Text),
        ),
      );

      void expectTabSelection(int visual, int committed) {
        for (var i = 0; i < 3; i++) {
          final tab = find.byKey(ValueKey('tab-$i'));
          final icon = tester.widget<AppIcon>(
            find.descendant(of: tab, matching: find.byType(AppIcon)),
          );
          final color = i == visual ? colors.primary : colors.onSurfaceVariant;
          expect(icon.color, color);
          expect(label(i).style!.color, color);
          expect(
            label(i).style!.fontWeight,
            i == visual ? FontWeight.w600 : FontWeight.w400,
          );
          expect(
            tester.widget<Semantics>(tab).properties.selected,
            committed == i,
          );
        }
      }

      expectTabSelection(0, 0);
      final verticalExit = await tester.startGesture(tab0Center);
      await verticalExit.moveTo(tab1Center);
      await tester.pump();
      expectTabSelection(1, 0);
      await verticalExit.moveBy(const Offset(0, -100));
      await tester.pump();
      expectTabSelection(0, 0);
      expect(harness.selectCalls, isEmpty);
      await verticalExit.up();
      await tester.pumpAndSettle();
      expect(harness.selectCalls, isEmpty);

      final gesture = await tester.startGesture(tab0Center);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(liftedLens, findsOneWidget);

      final delta = tab2Center - tab0Center;
      const steps = 10.0;
      var previousCenterX = tester.getCenter(liftedLens).dx;
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(delta / steps);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        final centerX = tester.getCenter(liftedLens).dx;
        expect(centerX, greaterThanOrEqualTo(previousCenterX - .001));
        previousCenterX = centerX;
        if (i == 4) expectTabSelection(1, 0);
      }
      expect(previousCenterX, greaterThan(tab1Center.dx));
      expect(liftedLens, findsOneWidget);
      expectTabSelection(2, 0);
      expect(harness.selectCalls, isEmpty);
      final labelBeforeSettling = label(2);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(label(2), same(labelBeforeSettling));
      }
      expect(tester.getCenter(liftedLens).dx, closeTo(tab2Center.dx, 3));

      await tester.pumpAndSettle();
      final scale = find.byKey(const ValueKey('dock-shell-scale'));
      expect(tester.widget<Transform>(scale).transform.storage[0], 1);
      expect(liftedLens, findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(harness.selectCalls, [2]);
      expect(harness.selected, 2);
      expectTabSelection(2, 2);
      expect(liftedLens, findsNothing);
      expect(tester.getCenter(restingLens).dx, closeTo(tab2Center.dx, 1));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'horizontal drag scrubs the 4-slot AppShell dock and cancels without selecting',
    (tester) async {
      await mount(tester, pinned: PinnedDockFeature.library);
      final dock = find.byType(GlassNavigation);
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));

      final tab0Center = tester.getCenter(find.byKey(const ValueKey('tab-0')));
      final tab3Center = tester.getCenter(find.byKey(const ValueKey('tab-3')));

      final gesture = await tester.startGesture(tab0Center);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(liftedLens, findsOneWidget);

      final delta = tab3Center - tab0Center;
      const steps = 12.0;
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(delta / steps);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dock).selected, 3);
      expect(tester.widget<GlassNavigation>(dock).position, closeTo(3.0, .001));
      expect(liftedLens, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);

      final cancelGesture = await tester.startGesture(tab3Center);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(liftedLens, findsOneWidget);
      final beforeCancelCenterX = tester.getCenter(liftedLens).dx;
      await cancelGesture.moveBy(const Offset(-60, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await cancelGesture.moveBy(const Offset(-60, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(liftedLens, findsOneWidget);
      expect(tester.getCenter(liftedLens).dx, lessThan(beforeCancelCenterX));
      await cancelGesture.cancel();
      await tester.pumpAndSettle();
      expect(tester.widget<GlassNavigation>(dock).selected, 3);
      expect(liftedLens, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reduced motion never lifts the lens and still selects immediately',
    (tester) async {
      final harness = await _pumpStandaloneDock(
        tester,
        dark: false,
        disableAnimations: true,
      );
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));

      expect(
        find.descendant(
          of: find.byType(GlassNavigation),
          matching: find.byType(MiuixPressable),
        ),
        findsNWidgets(3),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tab-0'))),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(liftedLens, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      await gesture.moveBy(const Offset(120, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(liftedLens, findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);

      await tester.tap(find.byKey(const ValueKey('tab-2')));
      await tester.pump();
      expect(harness.selected, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'degraded glass, blur, floating and high-contrast modes never lift the lens',
    (tester) async {
      for (final (settings, highContrast) in const [
        (AppearanceSettings(glass: false), false),
        (AppearanceSettings(blur: false), false),
        (AppearanceSettings(floating: false), false),
        (AppearanceSettings(), true),
      ]) {
        await _pumpStandaloneDock(
          tester,
          dark: false,
          settings: settings,
          highContrast: highContrast,
        );
        final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));
        expect(
          find.descendant(
            of: find.byType(GlassNavigation),
            matching: find.byType(MiuixPressable),
          ),
          findsNWidgets(3),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('tab-0'))),
        );
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(liftedLens, findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BackdropSuspensionScope suspends dock and lifted lens filters while held',
    (tester) async {
      final harness = await _pumpStandaloneDock(tester, dark: false);
      final liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));
      final dockBlur = find.byKey(const ValueKey('dock-blur'));
      final liftedBlur = find.byKey(const ValueKey('dock-lifted-lens-blur'));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tab-0'))),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(liftedLens, findsOneWidget);
      expect(tester.widget<BackdropFilter>(dockBlur).enabled, isTrue);
      expect(tester.widget<BackdropFilter>(liftedBlur).enabled, isTrue);

      harness.setSuspended(true);
      await tester.pump();
      expect(tester.widget<BackdropFilter>(dockBlur).enabled, isFalse);
      expect(tester.widget<BackdropFilter>(liftedBlur).enabled, isFalse);

      harness.setSuspended(false);
      await tester.pump();
      expect(tester.widget<BackdropFilter>(dockBlur).enabled, isTrue);
      expect(tester.widget<BackdropFilter>(liftedBlur).enabled, isTrue);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(liftedLens, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Impeller Glisse dock and lifted lens compose shader filters for both modes',
    (tester) async {
      final program = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
      );
      expect(program, isNotNull);

      void expectFilter(String key, Matcher description) {
        final finder = find.byKey(ValueKey(key));
        final filter = tester.widget<BackdropFilter>(finder);
        expect(filter.filter, isNull);
        expect(filter.filterConfig!.debugShortDescription, description);
        final renderFilter = tester.renderObject<RenderBackdropFilter>(finder);
        final layer = renderFilter.layer;
        expect(layer?.filter?.debugShortDescription, description);
      }

      for (final dark in [false, true]) {
        final harness = await _pumpStandaloneDock(
          tester,
          dark: dark,
          program: program,
        );
        expectFilter('dock-blur', endsWith(' -> shader'));

        final tab0Center = tester.getCenter(
          find.byKey(const ValueKey('tab-0')),
        );
        final tab2Center = tester.getCenter(
          find.byKey(const ValueKey('tab-2')),
        );
        final gesture = await tester.startGesture(tab0Center);
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expectFilter('dock-lifted-lens-blur', equals('shader'));

        final delta = tab2Center - tab0Center;
        const steps = 10.0;
        for (var i = 0; i < steps; i++) {
          await gesture.moveBy(delta / steps);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(harness.selected, 2);
        expect(find.byKey(const ValueKey('dock-lifted-lens')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
    skip: !ui.ImageFilter.isShaderFilterSupported,
  );
}

class _MotionLibraryReader extends LibrarySeatReader {
  _MotionLibraryReader(this._onAreas);

  final VoidCallback _onAreas;

  @override
  Future<List<LibraryArea>> areas() async {
    _onAreas();
    return const [LibraryArea('32', '二层北区', '图书馆二层')];
  }

  @override
  Future<List<LibrarySeat>> seats(String area, DateTime date) async => const [];

  @override
  Future<void> reset() async {}
}

class _DockHarness {
  int selected = 0;
  final List<int> selectCalls = <int>[];
  bool suspended = false;
  StateSetter? _setState;

  void onSelect(int value) {
    selectCalls.add(value);
    selected = value;
  }

  void setSuspended(bool value) {
    suspended = value;
    _setState?.call(() {});
  }
}

Future<_DockHarness> _pumpStandaloneDock(
  WidgetTester tester, {
  required bool dark,
  AppearanceSettings settings = const AppearanceSettings(),
  bool disableAnimations = false,
  bool highContrast = false,
  ui.FragmentProgram? program,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = _DockHarness();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentAppearanceProvider.overrideWithValue(settings),
        if (program != null) ...[
          liquidGlassSupportedProvider.overrideWithValue(true),
          liquidGlassProgramProvider.overrideWith((ref) async => program),
        ],
      ],
      child: MaterialApp(
        theme: appTheme(
          dark ? Brightness.dark : Brightness.light,
          settings: settings,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: disableAnimations,
            highContrast: highContrast,
          ),
          child: MiuixThemeBridge(child: child!),
        ),
        home: Scaffold(
          bottomNavigationBar: StatefulBuilder(
            builder: (context, setState) {
              harness._setState = setState;
              return BackdropSuspensionScope(
                suspended: harness.suspended,
                child: GlassNavigation(
                  selected: harness.selected,
                  onSelect: (value) => setState(() => harness.onSelect(value)),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}
