import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/design/backdrop_styles.dart';
import 'package:campus_schedule/ui/classroom/classroom_section_switch.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/schedule/week_navigation.dart';
import 'package:campus_schedule/ui/shell/glass_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    debugPrint('LG3_SCREENSHOT_DIR ${Directory.systemTemp.path}');
  });

  testWidgets(
    'liquid controls remain interactive at narrow width and large text',
    (tester) async {
      expect(ui.ImageFilter.isShaderFilterSupported, isTrue);
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          var selected = 0;
          var daily = false;
          var section = 0;
          var library = 0;
          final capture = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                currentAppearanceProvider.overrideWithValue(
                  const AppearanceSettings(
                    pinnedDockFeature: PinnedDockFeature.library,
                  ),
                ),
                liquidGlassProgramProvider.overrideWith((ref) async => program),
              ],
              child: MaterialApp(
                builder: (context, child) => MiuixThemeBridge(
                  child: Material(
                    type: MaterialType.transparency,
                    child: child!,
                  ),
                ),
                theme: ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
                home: Center(
                  child: SizedBox(
                    width: 320,
                    height: 440,
                    child: MediaQuery(
                      data: MediaQueryData(
                        textScaler: TextScaler.linear(scale),
                        disableAnimations: false,
                      ),
                      child: LiquidGlassCaptureScope(
                        boundaryKey: capture,
                        pixelRatio: _capturePixelRatio,
                        child: RepaintBoundary(
                          key: capture,
                          child: StatefulBuilder(
                            builder: (context, setState) => Stack(
                              fit: StackFit.expand,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: dark
                                          ? [
                                              Colors.indigo,
                                              Colors.black,
                                              Colors.teal,
                                            ]
                                          : [
                                              Colors.lightBlue,
                                              Colors.white,
                                              Colors.amber,
                                            ],
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.topCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      children: [
                                        ScheduleModeSwitch(
                                          daily: daily,
                                          onChanged: (value) =>
                                              setState(() => daily = value),
                                        ),
                                        const SizedBox(height: 16),
                                        ClassroomSectionSwitch(
                                          tabs: const ['录播', '直播'],
                                          selectedIndex: section,
                                          onSelected: (value) =>
                                              setState(() => section = value),
                                        ),
                                        const SizedBox(height: 16),
                                        ClassroomSectionSwitch(
                                          tabs: const ['选座', '我的预约'],
                                          selectedIndex: library,
                                          onSelected: (value) =>
                                              setState(() => library = value),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: GlassNavigation(
                                    selected: selected,
                                    onSelect: (index) =>
                                        setState(() => selected = index),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          _expectRestingControls();
          await tester.tap(find.text('日'));
          await tester.pumpAndSettle();
          expect(daily, isTrue);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('直播'));
          await tester.pumpAndSettle();
          expect(section, 1);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('我的预约'));
          await tester.pumpAndSettle();
          expect(library, 1);
          expect(tester.takeException(), isNull);
          for (final index in [3, 1, 0]) {
            await tester.tap(find.byKey(ValueKey('tab-$index')));
            await tester.pumpAndSettle();
            expect(selected, index);
            expect(tester.takeException(), isNull);
          }
          _expectRestingControls();
          final variant = '${dark ? 'dark' : 'light'}-$scale';
          final resting = (await _capture(
            tester,
            capture,
            'liquid-controls-$variant.png',
            includePixels: true,
          ))!;

          final tab0Center = tester.getCenter(
            find.byKey(const ValueKey('tab-0')),
          );
          final tab1Center = tester.getCenter(
            find.byKey(const ValueKey('tab-1')),
          );
          final tab3Center = tester.getCenter(
            find.byKey(const ValueKey('tab-3')),
          );
          final restingHeight = tester
              .getSize(find.byKey(const ValueKey('dock-lens')))
              .height;
          final gesture = await tester.startGesture(tab0Center);
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 20));
          }
          _expectLiftedLens(tester);
          expect(find.byType(LiquidGlassSurface), findsNWidgets(5));
          final lift =
              (tester.getSize(_liftedLens).height - restingHeight) /
              AppLiquidGlass.liftedLensGrowY;
          expect(
            lift,
            greaterThan(.85),
            reason: 'Capture the fully lifted lens',
          );
          debugPrint(
            'LG3_CONTROLS_LIFT variant=$variant lift=${lift.toStringAsFixed(3)}',
          );
          final lifted = (await _capture(
            tester,
            capture,
            'liquid-controls-lifted-$variant.png',
            includePixels: true,
          ))!;
          final lensInCapture = tester
              .getRect(_liftedLens)
              .shift(-tester.getTopLeft(find.byKey(capture)));
          _expectLiftedPixels(resting, lifted, lensInCapture);

          const steps = 10;
          final step = (tab3Center - tab0Center) / steps.toDouble();
          var previousDx = tester.getCenter(_liftedLens).dx;
          for (var i = 0; i < steps; i++) {
            await _dragStep(tester, gesture, step);
            final dx = tester.getCenter(_liftedLens).dx;
            expect(dx, greaterThanOrEqualTo(previousDx - .001));
            previousDx = dx;
          }
          expect(previousDx, greaterThan(tab1Center.dx));
          await _pumpFrames(tester, 3);
          await gesture.up();
          await tester.pumpAndSettle();
          expect(selected, 3);
          _expectRestingControls();
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
        }
      }
    },
  );

  testWidgets(
    'Glisse floating dock refracts QuietBackdrop and cards across light and dark',
    (tester) async {
      expect(ui.ImageFilter.isShaderFilterSupported, isTrue);
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
      const phoneSize = Size(390, 844);
      const settings = AppearanceSettings(
        lightBackdropTheme: BackdropTheme.wisteriaHaze,
        darkBackdropTheme: BackdropTheme.aurora,
      );
      for (final dark in [false, true]) {
        final capture = GlobalKey();
        final variant = dark ? 'dark' : 'light';
        var selected = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentAppearanceProvider.overrideWithValue(settings),
              liquidGlassSupportedProvider.overrideWithValue(true),
              liquidGlassProgramProvider.overrideWith((ref) async => program),
            ],
            child: MaterialApp(
              builder: (context, child) => MiuixThemeBridge(child: child!),
              theme: appTheme(
                dark ? Brightness.dark : Brightness.light,
                settings: settings,
              ),
              home: Center(
                child: SizedBox.fromSize(
                  size: phoneSize,
                  child: MediaQuery(
                    data: const MediaQueryData(size: phoneSize),
                    child: LiquidGlassCaptureScope(
                      boundaryKey: capture,
                      pixelRatio: _capturePixelRatio,
                      child: RepaintBoundary(
                        key: capture,
                        child: StatefulBuilder(
                          builder: (context, setState) => Scaffold(
                            extendBody: true,
                            body: QuietBackdrop(
                              tab: selected,
                              child: const _SyntheticCardList(),
                            ),
                            bottomNavigationBar: GlassNavigation(
                              selected: selected,
                              onSelect: (index) =>
                                  setState(() => selected = index),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await _pumpFrames(tester, 6);
        expect(tester.getSize(find.byKey(capture)), phoneSize);
        expect(_liftedLens, findsNothing);
        expect(tester.takeException(), isNull);
        final resting = (await _capture(
          tester,
          capture,
          'liquid-dock-backdrop-$variant-rest.png',
          includePixels: true,
        ))!;

        final scheduler = SchedulerBinding.instance;
        final timings = <ui.FrameTiming>[];
        final ui.TimingsCallback onTimings = timings.addAll;
        final start = scheduler.currentSystemFrameTimeStamp.inMicroseconds;
        scheduler.addTimingsCallback(onTimings);
        try {
          final tab0Center = tester.getCenter(
            find.byKey(const ValueKey('tab-0')),
          );
          final tab1Center = tester.getCenter(
            find.byKey(const ValueKey('tab-1')),
          );
          final tab2Center = tester.getCenter(
            find.byKey(const ValueKey('tab-2')),
          );
          final gesture = await tester.startGesture(tab0Center);
          await _pumpFrames(tester, 4);
          _expectLiftedLens(tester);
          const steps = 12;
          final step = (tab2Center - tab0Center) / steps.toDouble();
          for (var i = 0; i < steps; i++) {
            await _dragStep(tester, gesture, step);
            if (i == 5) {
              _expectLiftedLens(tester);
              expect(
                tester.getCenter(_liftedLens).dx,
                closeTo(tab1Center.dx, step.dx * 4),
              );
              final origin = tester.getTopLeft(find.byKey(capture));
              final lens = tester.getRect(_liftedLens).shift(-origin);
              final label = tester.getRect(find.text('课表')).shift(-origin);
              expect(label.top, greaterThan(lens.center.dy));
              expect(lens.contains(label.bottomRight), isTrue);
              expect(lens.contains(label.topLeft), isTrue);
              final lifted = (await _capture(
                tester,
                capture,
                'liquid-dock-backdrop-$variant-lifted.png',
                includePixels: true,
              ))!;
              _expectLabelInk(resting, lifted, label);
              debugPrint(
                'LG3_LENS dark=$dark rect=$lens '
                'originPx=${lens.topLeft * _capturePixelRatio}',
              );
            }
          }
          await _pumpFrames(tester, 3);
          await gesture.up();
          await _pumpFrames(tester, 12);
          expect(selected, 2);
          expect(_liftedLens, findsNothing);
          expect(tester.takeException(), isNull);

          final end = scheduler.currentSystemFrameTimeStamp.inMicroseconds;
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
          // The engine can deliver its final frame timing batch asynchronously.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1100)),
          );
          final interactionTimings = timings.where((timing) {
            final vsync = timing.timestampInMicroseconds(
              ui.FramePhase.vsyncStart,
            );
            return vsync > start && vsync <= end;
          }).toList();
          _reportTimings(dark, interactionTimings);
          expect(interactionTimings, isNotEmpty);
        } finally {
          scheduler.removeTimingsCallback(onTimings);
        }
      }
    },
  );
}

final _liftedLens = find.byKey(const ValueKey('dock-lifted-lens'));
const _capturePixelRatio = 2.0;

void _expectRestingControls() {
  final lens = find.byKey(const ValueKey('dock-lens'));
  expect(find.byType(LiquidGlassSurface), findsNWidgets(4));
  expect(lens, findsOneWidget);
  expect(_liftedLens, findsNothing);
  expect(
    find.descendant(of: lens, matching: find.byType(BackdropFilter)),
    findsNothing,
  );
}

void _expectLiftedLens(WidgetTester tester) {
  final filters = find.byType(BackdropFilter);
  final liftedFilter = find.byKey(const ValueKey('dock-lifted-lens-blur'));
  expect(_liftedLens, findsOneWidget);
  expect(liftedFilter, findsOneWidget);
  final filter = tester.widget<BackdropFilter>(liftedFilter);
  expect(filter.enabled, isTrue);
  expect(filter.filterConfig!.debugShortDescription, 'shader');
  final layer = tester.renderObject<RenderBackdropFilter>(liftedFilter).layer;
  expect(layer?.filter?.debugShortDescription, 'shader');
  expect(find.descendant(of: filters, matching: filters), findsNothing);
}

Future<void> _pumpFrames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _dragStep(
  WidgetTester tester,
  TestGesture gesture,
  Offset step,
) async {
  await gesture.moveBy(step);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

typedef _Pixels = ({Uint8List rgba, int width, int height});

Future<_Pixels?> _capture(
  WidgetTester tester,
  GlobalKey key,
  String name, {
  bool includePixels = false,
}) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return tester.runAsync<_Pixels?>(() async {
    final image = await boundary.toImage(pixelRatio: _capturePixelRatio);
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File(
        '${Directory.systemTemp.path}/$name',
      ).writeAsBytes(Uint8List.sublistView(png));
      if (!includePixels) return null;
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return (
        rgba: Uint8List.sublistView(rgba),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  });
}

void _expectLiftedPixels(_Pixels resting, _Pixels lifted, Rect lens) {
  expect(lifted.width, resting.width);
  expect(lifted.height, resting.height);
  expect(lifted.rgba.length, resting.rgba.length);
  var changed = 0;
  for (var i = 0; i < resting.rgba.length; i++) {
    if ((resting.rgba[i] - lifted.rgba[i]).abs() > 2) changed++;
  }
  expect(changed, greaterThan(500), reason: 'Lift must change the GPU image');
  for (final position in [
    Alignment.center,
    const Alignment(-.5, -.5),
    const Alignment(.5, -.5),
    const Alignment(-.5, .5),
    const Alignment(.5, .5),
  ]) {
    final point = position.withinRect(lens) * _capturePixelRatio;
    final alpha = (point.dy.floor() * lifted.width + point.dx.floor()) * 4 + 3;
    expect(
      lifted.rgba[alpha],
      greaterThan(0),
      reason: 'Lens alpha at $position',
    );
  }
}

void _expectLabelInk(_Pixels resting, _Pixels lifted, Rect label) {
  double brightness(_Pixels image, int x, int y) {
    final i = (y * image.width + x) * 4;
    return .2126 * image.rgba[i] +
        .7152 * image.rgba[i + 1] +
        .0722 * image.rgba[i + 2];
  }

  double horizontalEdge(_Pixels image, int x, int y) =>
      brightness(image, x + 1, y) - brightness(image, x - 1, y);

  final band = Rect.fromPoints(
    label.topLeft * _capturePixelRatio,
    label.bottomRight * _capturePixelRatio,
  );
  var restingInkEdges = 0;
  var retainedInkEdges = 0;
  for (var y = band.top.ceil(); y < band.bottom.floor(); y++) {
    for (var x = band.left.ceil(); x < band.right.floor(); x++) {
      final reference = horizontalEdge(resting, x, y);
      if (reference.abs() < 28) continue;
      restingInkEdges++;
      // A lifted lens magnifies the label slightly. Look for the same edge
      // polarity near its resting pixel and require it to keep its contrast.
      var best = 0.0;
      for (var dy = -3; dy <= 3; dy++) {
        for (var dx = -3; dx <= 3; dx++) {
          final contrast =
              horizontalEdge(lifted, x + dx, y + dy) * reference.sign;
          if (contrast > best) best = contrast;
        }
      }
      if (best >= reference.abs() * .6 && best >= 24) retainedInkEdges++;
    }
  }
  expect(restingInkEdges, greaterThan(30), reason: 'Resting 课表 glyph edges');
  expect(
    retainedInkEdges / restingInkEdges,
    greaterThan(.6),
    reason: 'Lifted 课表 label must retain its foreground ink edges',
  );
  debugPrint(
    'LG3_LABEL_INK retained=$retainedInkEdges resting=$restingInkEdges',
  );
}

void _reportTimings(bool dark, List<ui.FrameTiming> timings) {
  String summary(String name, Duration Function(ui.FrameTiming) select) {
    if (timings.isEmpty) {
      return '${name}_p50=n/a ${name}_p95=n/a ${name}_max=n/a';
    }
    final sorted = timings.map(select).toList()..sort();
    String percentile(double fraction) {
      final duration = sorted[(sorted.length * fraction).ceil() - 1];
      return (duration.inMicroseconds / 1000).toStringAsFixed(3);
    }

    return '${name}_p50=${percentile(.50)} '
        '${name}_p95=${percentile(.95)} ${name}_max=${percentile(1)}';
  }

  debugPrint(
    'LG3_FRAME_TIMINGS dark=$dark count=${timings.length} '
    '${summary('ui', (timing) => timing.buildDuration)} '
    '${summary('raster', (timing) => timing.rasterDuration)} '
    '${summary('total_span', (timing) => timing.totalSpan)} units=ms',
  );
}

class _SyntheticCardList extends StatelessWidget {
  const _SyntheticCardList();

  @override
  Widget build(BuildContext context) {
    const colors = [
      Color(0xFF185ADB),
      Color(0xFFAD1964),
      Color(0xFF006F62),
      Color(0xFF563ECE),
      Color(0xFFB13F29),
      Color(0xFF075B91),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      itemCount: colors.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 124,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ColoredBox(
                    color: colors[index],
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '示例课程 ${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ColoredBox(
                  color: colors[(index + 2) % colors.length],
                  child: const SizedBox(width: 80),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
