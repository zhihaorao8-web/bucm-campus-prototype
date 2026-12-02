import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:flutter/material.dart';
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
