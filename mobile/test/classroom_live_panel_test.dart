import 'package:campus_schedule/ui/common/app_info_disclosure.dart';
import 'package:campus_schedule/ui/common/app_icons.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/classroom_live.dart';
import 'package:campus_schedule/ui/classroom/classroom_live_panel.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_skeleton.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_appearance.dart';

ClassroomLiveSlot _slot({
  String teacher = '教师甲',
  String room = '教室甲',
  String begin = '10:00',
  String end = '10:40',
}) => ClassroomLiveSlot.fromJson({
  'timetableId': 'timetable-1',
  'courseCode': 'code-1',
  'schoolCourseId': 'course-1',
  'roomId': 'room-1',
  'term': '202620271',
  'name': '示例课程',
  'teacher': teacher,
  'room': room,
  'begin': begin,
  'end': end,
  'flag': '1',
});

class _Taps {
  int refresh = 0, watch = 0, signIn = 0, open = 0, cancel = 0;
}

Widget _panel(
  _Taps taps,
  ClassroomLivePhase phase, {
  bool synthetic = false,
  ClassroomLiveSlot? slot,
  GlobalKey? watchButtonKey,
}) => ClassroomLivePanel(
  phase: phase,
  synthetic: synthetic,
  slot: slot,
  watchButtonKey: watchButtonKey,
  onRefresh: () => taps.refresh++,
  onWatch: () => taps.watch++,
  onSignIn: () => taps.signIn++,
  onOpenCourseCenter: () => taps.open++,
  onCancel: () => taps.cancel++,
);

Widget _wrap(
  Widget child, {
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
  bool highContrast = false,
  bool disableAnimations = true,
}) => appearanceScope(
  MaterialApp(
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
    home: Scaffold(
      body: SafeArea(child: SingleChildScrollView(child: child)),
    ),
  ),
);

void main() {
  testWidgets('renders the exact title and subtitle for all 17 phases', (
    tester,
  ) async {
    final cases = <ClassroomLivePhase, (String, String)>{
      ClassroomLivePhase.idle: ('查看本节课堂直播', '切换至此页签后可查询本人当日有权限的 HTTPS 直连直播场次。'),
      ClassroomLivePhase.loading: ('今日直播', '直播权限与观看范围'),
      ClassroomLivePhase.ready: ('可进入直播', '直播权限与观看范围'),
      ClassroomLivePhase.preparing: ('正在核对直播权限并准备画面', '正在复核本场直播权限与媒体流，请稍候。'),
      ClassroomLivePhase.upcoming: ('本节直播尚未开始', '今日已匹配到本课程安排，请在上课时段内重新查询。'),
      ClassroomLivePhase.ended: ('本节直播已结束', '今日对应场次已下播，可切换至「录播」查看课程回放。'),
      ClassroomLivePhase.noMatch: ('今日暂无匹配直播', '仅支持查看当日且与当前课表名称、学期和时段一致的直播场次。'),
      ClassroomLivePhase.ambiguous: (
        '存在多场同名直播',
        '当前时段存在多条同名场次无法唯一确定，请打开官方课程中心手动选择。',
      ),
      ClassroomLivePhase.forbidden: ('暂无直播观看权限', '学校平台返回当前账号无本场直播观看权限。'),
      ClassroomLivePhase.authentication: ('需要登录校园账号', '本人手动认证 · 不自动提交密码'),
      ClassroomLivePhase.centerFailure: (
        '课程中心加载失败',
        '轻新课堂课程中心加载失败、超时或当前客户端不兼容，请重新查询或打开官方课程中心。',
      ),
      ClassroomLivePhase.permissionFailure: (
        '无法核实直播权限',
        '未能从学校平台核实本场直播权限，暂无法确认观看资格，请重新查询或打开官方课程中心。',
      ),
      ClassroomLivePhase.scheduleFailure: (
        '无法获取直播课时',
        '未能获取或核对今日直播课时数据，请重新查询或打开官方课程中心查看。',
      ),
      ClassroomLivePhase.changed: ('直播场次已变化', '原匹配的直播场次状态或时段已发生变化，请重新查询最新安排。'),
      ClassroomLivePhase.mediaFailure: (
        '直播媒体准备失败',
        '直播媒体流查询或播放准备失败，请重新查询后再试，或打开官方课程中心观看。',
      ),
      ClassroomLivePhase.watermarkFailure: (
        '水印配置暂不可用',
        '未能获取可用的学校直播水印配置，暂无法进入播放，请重新查询或打开官方课程中心。',
      ),
      ClassroomLivePhase.unavailable: (
        '暂无法读取直播',
        '当前网络、学校直连服务或水印/流信息暂不可用（首版暂不支持 WebVPN 直播）。',
      ),
    };
    expect(cases.length, ClassroomLivePhase.values.length);
    for (final entry in cases.entries) {
      await tester.pumpWidget(
        _wrap(
          _panel(
            _Taps(),
            entry.key,
            slot: entry.key == ClassroomLivePhase.ready ? _slot() : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(entry.value.$1),
        findsOneWidget,
        reason: '${entry.key} title',
      );
      if (entry.key == ClassroomLivePhase.authentication) {
        expect(
          tester
              .widget<AppActionButton>(
                find.widgetWithText(AppActionButton, '登录校园账号'),
              )
              .icon,
          AppIcons.globe,
        );
      }
      expect(
        find.byType(AppSkeletonScope),
        entry.key == ClassroomLivePhase.loading ? findsOneWidget : findsNothing,
      );
      if (entry.key == ClassroomLivePhase.ready ||
          entry.key == ClassroomLivePhase.loading) {
        final help = find.byType(AppInfoDisclosure);
        expect(
          find.descendant(
            of: help,
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == entry.value.$2,
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(help);
        await tester.pumpAndSettle();
        expect(find.text(entry.value.$2), findsOneWidget);
        expect(find.textContaining('复核场次权限与学校水印配置'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      } else {
        expect(
          find.text(entry.value.$2),
          findsOneWidget,
          reason: '${entry.key} subtitle',
        );
      }
      expect(tester.takeException(), isNull, reason: '${entry.key} layout');
    }
  });

  testWidgets('wires every action callback for all 17 phases', (tester) async {
    final cases = <ClassroomLivePhase, List<(String, int Function(_Taps))>>{
      ClassroomLivePhase.idle: [
        ('查询直播', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.loading: [
        ('取消', (t) => t.cancel),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.ready: [
        ('进入直播', (t) => t.watch),
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.preparing: [
        ('取消', (t) => t.cancel),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.upcoming: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.ended: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.noMatch: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.ambiguous: [
        ('打开官方课程中心', (t) => t.open),
        ('重新查询', (t) => t.refresh),
      ],
      ClassroomLivePhase.forbidden: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.authentication: [
        ('登录校园账号', (t) => t.signIn),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.centerFailure: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.permissionFailure: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.scheduleFailure: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.changed: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.mediaFailure: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.watermarkFailure: [
        ('重新查询', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
      ClassroomLivePhase.unavailable: [
        ('重试', (t) => t.refresh),
        ('打开官方课程中心', (t) => t.open),
      ],
    };
    expect(cases.length, ClassroomLivePhase.values.length);
    for (final entry in cases.entries) {
      final taps = _Taps();
      await tester.pumpWidget(
        _wrap(
          _panel(
            taps,
            entry.key,
            slot: entry.key == ClassroomLivePhase.ready ? _slot() : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final action in entry.value) {
        final label = action.$1;
        expect(
          find.widgetWithText(AppActionButton, label),
          findsOneWidget,
          reason: '${entry.key} renders $label',
        );
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        expect(action.$2(taps), 1, reason: '${entry.key} $label fires');
      }
      expect(tester.takeException(), isNull, reason: '${entry.key} taps');
    }
  });

  testWidgets(
    'classified failure and changed phases reuse requery keys without claiming forbidden',
    (tester) async {
      const classifiedPhases = [
        ClassroomLivePhase.centerFailure,
        ClassroomLivePhase.permissionFailure,
        ClassroomLivePhase.scheduleFailure,
        ClassroomLivePhase.changed,
        ClassroomLivePhase.mediaFailure,
        ClassroomLivePhase.watermarkFailure,
      ];
      for (final phase in classifiedPhases) {
        await tester.pumpWidget(_wrap(_panel(_Taps(), phase)));
        await tester.pumpAndSettle();

        final refresh = tester.widget<AppActionButton>(
          find.byKey(const ValueKey('classroom-live-refresh')),
        );
        expect(refresh.label, '重新查询', reason: '$phase refresh label');
        expect(refresh.prominent, isTrue, reason: '$phase refresh prominent');
        expect(
          refresh.outlined,
          isFalse,
          reason: '$phase refresh not outlined',
        );

        final openCenter = tester.widget<AppActionButton>(
          find.byKey(const ValueKey('classroom-live-open-center')),
        );
        expect(
          openCenter.label,
          '打开官方课程中心',
          reason: '$phase open center label',
        );
        expect(
          openCenter.prominent,
          isFalse,
          reason: '$phase open center not prominent',
        );
        expect(
          openCenter.outlined,
          isTrue,
          reason: '$phase open center outlined',
        );
        expect(
          find.byKey(const ValueKey('classroom-live-signin')),
          findsNothing,
          reason: '$phase does not render sign-in key',
        );
        expect(
          find.byKey(const ValueKey('classroom-live-watch')),
          findsNothing,
          reason: '$phase does not render watch key',
        );
        if (phase == ClassroomLivePhase.permissionFailure) {
          expect(find.textContaining('暂无直播观看权限'), findsNothing);
          expect(find.textContaining('无本场直播观看权限'), findsNothing);
          expect(find.textContaining('无权限'), findsNothing);
          expect(find.textContaining('被拒绝'), findsNothing);
        }
        expect(tester.takeException(), isNull, reason: '$phase layout');
      }
    },
  );

  testWidgets(
    'synthetic course overrides every phase and hides school actions',
    (tester) async {
      for (final phase in ClassroomLivePhase.values) {
        await tester.pumpWidget(
          _wrap(
            _panel(
              _Taps(),
              phase,
              synthetic: true,
              slot: phase == ClassroomLivePhase.ready ? _slot() : null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('示例课程不连接学校直播'),
          findsOneWidget,
          reason: '$phase synthetic title',
        );
        expect(
          find.text('合成示例课程不会访问学校网络或读取个人会话，请导入本人课表后在真实课程页查看当日直播。'),
          findsOneWidget,
          reason: '$phase synthetic subtitle',
        );
        expect(
          find.byType(AppActionButton),
          findsNothing,
          reason: '$phase hides school buttons',
        );
        expect(
          find.byType(SchoolPageLoadingView),
          findsNothing,
          reason: '$phase hides loader',
        );
        expect(find.byType(AppSkeletonScope), findsNothing);
        expect(
          tester.takeException(),
          isNull,
          reason: '$phase synthetic layout',
        );
      }
    },
  );

  testWidgets('ready shows slot metadata and respects a custom watch key', (
    tester,
  ) async {
    final taps = _Taps();
    final watchKey = GlobalKey();
    await tester.pumpWidget(
      _wrap(
        _panel(
          taps,
          ClassroomLivePhase.ready,
          slot: _slot(),
          watchButtonKey: watchKey,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('可进入直播'), findsOneWidget);
    expect(find.text('直播已就绪'), findsNothing);
    expect(
      tester.widget<AppInfoDisclosure>(find.byType(AppInfoDisclosure)).content,
      contains('复核场次权限与学校水印配置'),
    );
    expect(find.text('10:00–10:40'), findsOneWidget);
    expect(find.text('教师甲 · 教室甲'), findsOneWidget);

    final watch = tester.widget<AppActionButton>(find.byKey(watchKey));
    expect(watch.label, '进入直播');
    expect(watch.onPressed, isNotNull);
    expect(find.byKey(const ValueKey('classroom-live-watch')), findsNothing);

    await tester.tap(find.byKey(watchKey));
    expect(taps.watch, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ready handles a null slot and empty teacher/room cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_panel(_Taps(), ClassroomLivePhase.ready)));
    await tester.pumpAndSettle();
    expect(find.text('可进入直播'), findsOneWidget);
    expect(find.text('10:00–10:40'), findsNothing);
    expect(find.text('进入直播'), findsOneWidget);
    expect(find.text('重新查询'), findsOneWidget);
    expect(find.text('打开官方课程中心'), findsOneWidget);
    expect(find.byKey(const ValueKey('classroom-live-watch')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrap(
        _panel(
          _Taps(),
          ClassroomLivePhase.ready,
          slot: _slot(teacher: '', room: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('10:00–10:40'), findsOneWidget);
    expect(find.text(' · '), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrap(
        _panel(
          _Taps(),
          ClassroomLivePhase.ready,
          slot: _slot(teacher: '', room: '教室甲'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('教室甲'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _wrap(
        _panel(
          _Taps(),
          ClassroomLivePhase.ready,
          slot: _slot(teacher: '教师甲', room: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('教师甲'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'loading and preparing keep the loader static when animations are disabled',
    (tester) async {
      for (final phase in [
        ClassroomLivePhase.loading,
        ClassroomLivePhase.preparing,
      ]) {
        final taps = _Taps();
        await tester.pumpWidget(
          _wrap(_panel(taps, phase), disableAnimations: true),
        );
        await tester.pumpAndSettle();

        if (phase == ClassroomLivePhase.loading) {
          expect(find.byType(SchoolPageLoadingView), findsNothing);
          expect(find.byType(AppSkeletonScope), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(AppSkeletonScope),
              matching: find.byType(ShaderMask),
            ),
            findsNothing,
          );
        } else {
          final loader = tester.widget<SchoolPageLoadingView>(
            find.byType(SchoolPageLoadingView),
          );
          expect(loader.animate, isFalse);
          expect(loader.compact, isTrue);
          expect(
            loader.openSchoolButtonKey,
            const ValueKey('classroom-live-open-center'),
          );
        }
        expect(
          find.byKey(const ValueKey('classroom-live-open-center')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('classroom-live-cancel')),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('取消'));
        await tester.tap(find.text('取消'));
        expect(taps.cancel, 1, reason: '$phase cancel fires');

        await tester.ensureVisible(find.text('打开官方课程中心'));
        await tester.tap(find.text('打开官方课程中心'));
        expect(taps.open, 1, reason: '$phase open fires');
        expect(tester.takeException(), isNull, reason: '$phase layout');
      }
    },
  );

  testWidgets('query shimmer stops under TickerMode and reduced motion', (
    tester,
  ) async {
    final masks = find.descendant(
      of: find.byType(AppSkeletonScope),
      matching: find.byType(ShaderMask),
    );
    Widget query({required bool active}) => _wrap(
      TickerMode(
        enabled: active,
        child: _panel(_Taps(), ClassroomLivePhase.loading),
      ),
      disableAnimations: false,
    );
    await tester.pumpWidget(query(active: true));
    await tester.pump();
    expect(masks, findsOneWidget);
    expect(find.textContaining('正在查询'), findsNothing);
    expect(find.bySemanticsLabel('正在查询今日直播'), findsOneWidget);
    await tester.pumpWidget(query(active: false));
    await tester.pumpAndSettle();
    expect(masks, findsNothing);
    await tester.pumpWidget(query(active: true));
    expect(masks, findsOneWidget);
    await tester.pumpWidget(
      _wrap(
        _panel(_Taps(), ClassroomLivePhase.loading),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(masks, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'query hides stale slot, reserves time position and exits on results',
    (tester) async {
      final taps = _Taps();
      final slot = _slot();
      for (final result in [
        ClassroomLivePhase.ready,
        ClassroomLivePhase.noMatch,
      ]) {
        await tester.pumpWidget(
          _wrap(_panel(taps, ClassroomLivePhase.loading, slot: slot)),
        );
        await tester.pumpAndSettle();
        final placeholder = find.byType(AppSkeletonMask);
        final top = tester.getTopLeft(placeholder).dy;
        expect(find.text('10:00–10:40'), findsNothing);
        expect(find.textContaining('教师甲'), findsNothing);
        expect(find.text('进入直播'), findsNothing);
        await tester.tapAt(tester.getCenter(placeholder));
        expect(
          taps.watch + taps.open + taps.refresh + taps.cancel + taps.signIn,
          0,
        );
        await tester.pumpWidget(
          _wrap(
            _panel(
              taps,
              result,
              slot: result == ClassroomLivePhase.ready ? slot : null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppSkeletonScope), findsNothing);
        expect(find.bySemanticsLabel('正在查询今日直播'), findsNothing);
        if (result == ClassroomLivePhase.ready) {
          expect(
            tester.getTopLeft(find.text('10:00–10:40')).dy,
            closeTo(top, 1),
          );
          expect(find.text('进入直播'), findsOneWidget);
        } else {
          expect(find.text('今日暂无匹配直播'), findsOneWidget);
          expect(find.text('进入直播'), findsNothing);
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('responsive and accessibility matrix: 320dp at 2.0x', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final scenarios = <String, Widget Function(_Taps)>{
      'ready-long': (t) => _panel(
        t,
        ClassroomLivePhase.ready,
        slot: _slot(teacher: '很长的教师姓名用于测试换行情况', room: '非常长的教室名称用于测试换行情况'),
      ),
      'loading': (t) => _panel(t, ClassroomLivePhase.loading),
      'authentication': (t) => _panel(t, ClassroomLivePhase.authentication),
      'ambiguous': (t) => _panel(t, ClassroomLivePhase.ambiguous),
      'center-failure': (t) => _panel(t, ClassroomLivePhase.centerFailure),
      'permission-failure': (t) =>
          _panel(t, ClassroomLivePhase.permissionFailure),
      'schedule-failure': (t) => _panel(t, ClassroomLivePhase.scheduleFailure),
      'changed': (t) => _panel(t, ClassroomLivePhase.changed),
      'media-failure': (t) => _panel(t, ClassroomLivePhase.mediaFailure),
      'watermark-failure': (t) =>
          _panel(t, ClassroomLivePhase.watermarkFailure),
      'unavailable': (t) => _panel(t, ClassroomLivePhase.unavailable),
      'synthetic': (t) =>
          _panel(t, ClassroomLivePhase.ready, synthetic: true, slot: _slot()),
    };

    for (final dark in [false, true]) {
      for (final highContrast in [false, true]) {
        for (final scenario in scenarios.entries) {
          final label = '${scenario.key} dark=$dark highContrast=$highContrast';
          await tester.pumpWidget(
            _wrap(
              scenario.value(_Taps()),
              brightness: dark ? Brightness.dark : Brightness.light,
              textScale: 2.0,
              highContrast: highContrast,
              disableAnimations: true,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$label overflow');

          final buttons = find.byType(AppActionButton);
          final count = buttons.evaluate().length;
          for (var i = 0; i < count; i++) {
            final rect = tester.getRect(buttons.at(i));
            expect(
              rect.height,
              greaterThanOrEqualTo(AppLayout.minTap),
              reason: '$label button $i height',
            );
            expect(rect.left, greaterThanOrEqualTo(0), reason: '$label left');
            expect(rect.right, lessThanOrEqualTo(320), reason: '$label right');
          }
        }
      }
    }
  });
}
