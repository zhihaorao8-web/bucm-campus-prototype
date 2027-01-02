import 'dart:math' as math;

import 'package:campus_schedule/design/app_semantic_colors.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/app_anchored_menu.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_icon_controls.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_info_disclosure.dart';
import 'package:campus_schedule/ui/common/app_inline_alert.dart';
import 'package:campus_schedule/ui/common/app_key_value_row.dart';
import 'package:campus_schedule/ui/common/app_motion_primitives.dart';
import 'package:campus_schedule/ui/common/app_route_selector.dart';
import 'package:campus_schedule/ui/common/app_sheet_header.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _frame(
  Widget child, {
  double scale = 1,
  bool hc = false,
  Brightness brightness = Brightness.light,
}) => ProviderScope(
  child: MaterialApp(
    theme: appTheme(brightness),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale), highContrast: hc),
      child: child!,
    ),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(width: 320, child: child),
      ),
    ),
  ),
);

void main() {
  test('FluidSpring skips subpixel tail frames and lands exactly', () {
    final spring = FluidSpring(0);
    final fine = FluidSpring(
      0,
      positionTolerance: 1e-4,
      velocityTolerance: 1e-3,
    );
    for (final motion in [spring, fine]) {
      motion.animateTo(1, AppMotion.fluidSpring);
    }
    for (var frame = 0; frame < 120 && spring.active; frame++) {
      spring.advance(1 / 60);
      fine.advance(1 / 60);
    }
    expect(fine.active, isTrue);
    expect((fine.value - 1).abs(), lessThan(5e-4));
    expect(fine.velocity.abs(), lessThan(5e-3));
    expect(spring.active, isFalse);
    expect(spring.value, 1);
    expect(spring.velocity, 0);
    expect(spring.advance(1 / 60), isFalse);
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'expansion arrow settles with no active ticker (reduced=$reduced)',
      (tester) async {
        await tester.pumpWidget(
          _frame(
            MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: const AppExpansionTile(
                title: Text('展开'),
                children: [Text('详情')],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final spring = find.byType(FluidSpringValue);
        final rotation = find
            .descendant(of: spring, matching: find.byType(Transform))
            .first;
        double cosine() =>
            tester.widget<Transform>(rotation).transform.entry(0, 0);
        final style = tester
            .widget<ExpansionTile>(find.byType(ExpansionTile))
            .expansionAnimationStyle!;
        expect(style.duration, reduced ? Duration.zero : AppMotion.segment);
        expect(
          tester.widget<FluidSpringValue>(spring).spring,
          AppMotion.snappySpring,
        );
        expect(cosine(), 1);
        for (final expand in [true, false]) {
          // Invoke the tile action without starting a separate Material tap ripple.
          tester.widget<ListTile>(find.byType(ListTile)).onTap!();
          await tester.pump();
          expect(
            tester.widget<FluidSpringValue>(spring).target,
            expand ? math.pi : 0,
          );
          if (!reduced) {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 70));
            expect(cosine(), allOf(greaterThan(-1), lessThan(1)));
            await tester.pumpAndSettle();
          }
          expect(cosine(), expand ? -1 : 1);
          expect(tester.binding.transientCallbackCount, 0);
          expect(find.text('详情'), expand ? findsOneWidget : findsNothing);
        }
      },
    );
  }

  testWidgets(
    'zero, missing and multiline values keep separate semantics at large sizes',
    (tester) async {
      for (final scale in [1.0, 1.5, 2.0]) {
        await tester.pumpWidget(
          _frame(
            const AppKeyValueGroup(
              rows: [
                AppKeyValueRow(label: '分数', value: '0', tabular: true),
                AppKeyValueRow(label: '等级', value: null),
                AppKeyValueRow(label: '课程', value: '一门需要换行的课程名称'),
              ],
            ),
            scale: scale,
          ),
        );
        expect(find.bySemanticsLabel('分数，0'), findsOneWidget);
        expect(find.bySemanticsLabel('等级，未提供'), findsOneWidget);
        final key = tester.getRect(find.text('分数'));
        final value = tester.getRect(find.text('0'));
        if (scale == 1) {
          expect(value.left, greaterThan(key.right));
        } else {
          expect(value.top - key.bottom, 4);
          expect(tester.getRect(find.text('等级')).top - value.bottom, 12);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'disclosure uses the menu scrim and reserves the heavy border for high contrast',
    (tester) async {
      for (final brightness in Brightness.values) {
        for (final hc in [false, true]) {
          await tester.pumpWidget(
            _frame(
              const AppInfoDisclosure(label: '线路说明', content: '根据当前网络选择。'),
              brightness: brightness,
              hc: hc,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byType(AppInfoDisclosure));
          await tester.pumpAndSettle();
          final content = find.text('根据当前网络选择。');
          final context = tester.element(content);
          final colors = Theme.of(context).colorScheme;
          final surface = tester.widget<Material>(
            find.ancestor(of: content, matching: find.byType(Material)).first,
          );
          final border = (surface.shape! as OutlinedBorder).side;
          expect(
            surface.color,
            hc ? colors.surface : colors.surfaceContainerHigh,
          );
          expect(border.color, hc ? colors.outline : colors.outlineVariant);
          expect(border.width, hc ? 2 : 1);
          expect(surface.elevation, hc ? 0 : greaterThan(0));
          expect(
            ModalRoute.of(context)!.barrierColor,
            Colors.black.withValues(alpha: .14),
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
      }
    },
  );
  testWidgets(
    'alerts keep symmetric padding except single compact lines, action independent',
    (tester) async {
      var called = 0;
      for (final hc in [false, true]) {
        await tester.pumpWidget(
          _frame(
            Column(
              children: [
                const AppInlineAlert(
                  tone: AppTone.info,
                  message: '说明',
                  compact: true,
                ),
                AppInlineAlert(
                  tone: AppTone.warning,
                  title: '核对预约',
                  message: '请检查所选时段和座位。',
                  actionLabel: '重试',
                  liveRegion: true,
                  onAction: () => called++,
                ),
              ],
            ),
            scale: 2,
            hc: hc,
          ),
        );
        final alerts = find.byType(AppInlineAlert);
        EdgeInsetsGeometry padding(int i) => tester
            .widget<Padding>(
              find
                  .descendant(of: alerts.at(i), matching: find.byType(Padding))
                  .first,
            )
            .padding;
        expect(
          padding(0),
          hc
              ? const EdgeInsets.all(12)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        );
        expect(padding(1), const EdgeInsets.all(12));
        expect(find.bySemanticsLabel('注意，核对预约，请检查所选时段和座位。'), findsOneWidget);
        expect(
          tester.getSize(find.byType(OutlinedButton)).height,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(find.text('重试'));
        expect(tester.takeException(), isNull);
      }
      expect(called, 2);
    },
  );
  testWidgets(
    'disclosure supports touch, escape and a persistent sheet close action',
    (tester) async {
      for (final mode in AppInfoMode.values) {
        await tester.pumpWidget(
          _frame(
            AppInfoDisclosure(label: '规则', content: '说明正文', mode: mode),
            scale: mode == AppInfoMode.sheet ? 2 : 1,
          ),
        );
        expect(
          tester.getSize(find.byType(IconButton)).shortestSide,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(find.byType(IconButton));
        await tester.pumpAndSettle();
        expect(find.text('说明正文'), findsOneWidget);
        if (mode == AppInfoMode.sheet) {
          expect(find.byType(AppSheetHeader), findsOneWidget);
          expect(find.byType(QuietSheet), findsOneWidget);
          final close = find.byTooltip('关闭');
          expect(tester.getSize(close).shortestSide, greaterThanOrEqualTo(48));
          await tester.tap(close);
        } else if (mode == AppInfoMode.tooltip) {
          Tooltip.dismissAllToolTips();
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await tester.pumpAndSettle();
        expect(find.text('说明正文'), findsNothing);
      }
    },
  );
  testWidgets(
    'optional handle has one 36 by 4 mark and close stays above scrolling content',
    (tester) async {
      for (final handle in [true, false]) {
        await tester.pumpWidget(
          _frame(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showQuietSheet<void>(
                  context,
                  headerBuilder: (_) =>
                      AppSheetHeader(title: '预约说明', showDragHandle: handle),
                  builder: (_) => ListView.builder(
                    itemCount: 40,
                    itemBuilder: (_, i) => Text('条款 $i'),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
            scale: 2,
          ),
        );
        await tester.tap(find.text('打开'));
        await tester.pumpAndSettle();
        final mark = find.descendant(
          of: find.byType(AppSheetHeader),
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.width == 36 && w.height == 4,
          ),
        );
        expect(mark, handle ? findsOneWidget : findsNothing);
        final before = tester.getRect(find.byTooltip('关闭'));
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byTooltip('关闭')), before);
        await tester.tap(find.byTooltip('关闭'));
        await tester.pumpAndSettle();
      }
    },
  );
  testWidgets(
    'three route options flip above a low anchor, preserve selection and cancel',
    (tester) async {
      String? picked;
      const popup = ValueKey('routes');
      await tester.pumpWidget(
        _frame(
          Align(
            alignment: Alignment.bottomCenter,
            child: AppRouteSelector(
              label: '校园网直连',
              onOpen: (anchor) async {
                picked = await showAppRouteMenu<String>(
                  context: anchor,
                  anchorContext: anchor,
                  menuKey: popup,
                  selected: 'portal',
                  options: const [
                    AppMenuOption(value: 'vpn', label: '学校 WebVPN'),
                    AppMenuOption(value: 'portal', label: '校园门户'),
                    AppMenuOption(value: 'teaching', label: '校园网直连'),
                  ],
                );
              },
            ),
          ),
          scale: 2,
          hc: true,
        ),
      );
      final ink = find.descendant(
        of: find.byType(AppRouteSelector),
        matching: find.byType(Ink),
      );
      final trigger = find.descendant(
        of: find.byType(AppRouteSelector),
        matching: find.byType(InkWell),
      );
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(popup)).bottom,
        closeTo(tester.getRect(ink).top - 8, 1),
      );
      expect(find.text('校园门户'), findsOneWidget);
      await tester.tap(find.text('学校 WebVPN'));
      await tester.pumpAndSettle();
      expect(picked, 'vpn');
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(picked, isNull);
    },
  );

  testWidgets(
    'FluidSpringValue retargets smoothly and snaps immediately under reduced motion',
    (tester) async {
      for (final reduced in [false, true]) {
        double latest = 0;
        double target = 0;
        late StateSetter setOuterState;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: StatefulBuilder(
              builder: (context, setState) {
                setOuterState = setState;
                return FluidSpringValue(
                  target: target,
                  builder: (context, value, _) {
                    latest = value;
                    return const SizedBox.shrink();
                  },
                );
              },
            ),
          ),
        );
        expect(latest, 0);
        expect(tester.binding.transientCallbackCount, 0);

        setOuterState(() => target = 1.0);
        await tester.pump();
        if (reduced) {
          expect(latest, 1.0);
          expect(tester.binding.transientCallbackCount, 0);
        } else {
          await tester.pump(const Duration(milliseconds: 80));
          expect(latest, greaterThan(0.1));
          expect(latest, lessThan(1.05));
          // Mid-flight retarget reverses smoothly and settles with zero tickers.
          setOuterState(() => target = -1.0);
          await tester.pumpAndSettle();
          expect(latest, closeTo(-1.0, 1e-3));
          expect(tester.binding.transientCallbackCount, 0);
        }
      }
    },
  );

  testWidgets(
    'AppActionButton press scale stays passive for enabled and disabled states',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _frame(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppActionButton(
                label: '查询',
                icon: AppIcons.search,
                prominent: true,
                onPressed: () => taps++,
              ),
              const AppActionButton(
                label: '禁用',
                icon: AppIcons.search,
                onPressed: null,
              ),
            ],
          ),
        ),
      );
      final enabledButton = find.widgetWithText(FilledButton, '查询');
      final gesture = await tester.startGesture(
        tester.getCenter(enabledButton),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.tap(find.text('禁用'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
