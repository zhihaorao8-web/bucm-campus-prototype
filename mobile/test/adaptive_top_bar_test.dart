import 'package:campus_schedule/ui/common/app_adaptive_top_bar.dart';
import 'package:campus_schedule/ui/common/app_route_selector.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/settings/settings_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _page(
  Widget body,
  double scale, {
  bool highContrast = false,
  bool reduced = false,
  double side = 0,
}) => ProviderScope(
  overrides: [ambientMotionEnabledProvider.overrideWithValue(false)],
  child: MaterialApp(
    theme: appTheme(highContrast ? Brightness.dark : Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        highContrast: highContrast,
        disableAnimations: reduced,
        padding: EdgeInsets.fromLTRB(side, 24, side, 0),
      ),
      child: MiuixThemeBridge(child: child!),
    ),
    home: body,
  ),
);

void _narrow(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      '320dp settings title is readable expanded and collapsed, scale=$scale',
      (tester) async {
        _narrow(tester);
        const title = '课程成绩查询';
        const route = ValueKey('route'), pin = ValueKey('pin');
        await tester.pumpWidget(
          _page(
            SettingsScaffold(
              title: title,
              actions: [
                AppRouteSelector(
                  buttonKey: route,
                  label: '学校 WebVPN',
                  onOpen: (_) {},
                ),
                const SizedBox(width: 8),
                IconButton(
                  key: pin,
                  onPressed: () {},
                  icon: const Icon(Icons.push_pin),
                ),
              ],
              children: [
                for (var i = 0; i < 45; i++) ListTile(title: Text('合成 $i')),
              ],
            ),
            scale,
            highContrast: scale == 2,
            reduced: scale == 2,
          ),
        );
        await tester.pumpAndSettle();
        final header = find.byType(AppAdaptiveTopBar);
        final bar = tester.widget<AppAdaptiveTopBar>(header);
        expect(bar.blurred, scale != 2);
        expect(
          find.byType(MiuixTopAppBar),
          scale == 1 ? findsOneWidget : findsNothing,
        );
        void verify() {
          final box = tester.getRect(header);
          // Native MIUIX keeps the fully clipped large paragraph mounted.
          // At the collapsed endpoint only the last (small) title is visible.
          final labels = find.descendant(
            of: header,
            matching: find.text(title),
          );
          final label =
              bar.scrollBehavior.state.collapsedFraction >=
                  MiuixTopAppBarDefaults.smallTitleRevealFraction
              ? labels.last
              : labels.first;
          final area = tester.getRect(label);
          expect(
            tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
            isFalse,
          );
          expect(area.bottom, lessThanOrEqualTo(box.bottom + .1));
          expect(area.left, greaterThanOrEqualTo(0));
          expect(area.right, lessThanOrEqualTo(320));
          for (final key in [route, pin]) {
            final action = tester.getRect(find.byKey(key));
            expect(action.shortestSide, greaterThanOrEqualTo(48));
            expect(action.overlaps(area), isFalse);
            expect(find.byKey(key).hitTestable(), findsOneWidget);
          }
          if (scale > 1) expect(find.bySemanticsLabel(title), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        verify();
        final expanded = tester.getSize(header).height;
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -480));
        await tester.pumpAndSettle();
        expect(tester.getSize(header).height, lessThan(expanded));
        verify();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
        await tester.pumpAndSettle();
        verify();
      },
    );
  }
  testWidgets(
    'classroom pinned title respects full 2x scaler and completion hit target',
    (tester) async {
      _narrow(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      var completed = false;
      await tester.pumpWidget(
        _page(
          Scaffold(
            body: CustomScrollView(
              controller: scroll,
              slivers: [
                QuietSliverAppBar(
                  scroll: scroll,
                  title: '课程课堂',
                  actionLabel: '完成',
                  action: () => completed = true,
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 1600)),
              ],
            ),
          ),
          2,
          side: 12,
        ),
      );
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(find.text('课程课堂'));
      expect(paragraph.textScaler.scale(22), 44);
      expect(paragraph.didExceedMaxLines, isFalse);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quiet-appbar-scrim')), findsOneWidget);
      expect(
        tester
            .getRect(find.text('完成'))
            .overlaps(tester.getRect(find.text('课程课堂'))),
        isFalse,
      );
      await tester.tap(find.text('完成'));
      await tester.pump();
      expect(completed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
