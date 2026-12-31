import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:campus_schedule/application/classroom_connection_status.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'package:campus_schedule/domain/classroom_live.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/common/app_skeleton.dart';
import 'package:campus_schedule/ui/common/school_loading_view.dart';
import 'package:campus_schedule/ui/classroom/classroom_native_view.dart';
import 'package:campus_schedule/ui/classroom/classroom_live_panel.dart';
import 'package:campus_schedule/ui/classroom/classroom_recording_timeline.dart';
import 'package:campus_schedule/ui/classroom/classroom_recording_skeleton.dart';
import 'support/sample_course.dart';
import 'support/memory_appearance.dart';

const reading = ClassroomConnectionPhase.reading;
final day = DateTime(2026, 10, 19);
final stamp = DateTime.utc(2026, 10, 19, 4, 30);
final course = sample(name: '中医基础理论', teacher: '陈老师', place: '教学楼 203');
RecordingPage makePage() => RecordingPage.fromJson({
  'course': {
    'id': 'rec1',
    'name': course.name,
    'teacher': course.teacher,
    'code': '',
    'group': '中医一班',
    'semester': course.semester,
  },
  'page': 1,
  'pageSize': 10,
  'total': 1,
  'records': [
    {
      'id': 'video',
      'label': '第7周 · 08:30–10:00',
      'place': '教学楼 203',
      'date': day.toIso8601String().split('T').first,
      'published': true,
    },
  ],
});

class _RecordingHost {
  final scroll = ScrollController();
  int opens = 0, plays = 0;
  Widget page({
    ClassroomConnectionPhase phase = reading,
    bool updated = false,
    bool lesson = false,
    bool cached = false,
    bool live = false,
    bool collecting = false,
    bool synthetic = false,
    bool catalogReady = false,
    bool reduced = false,
    bool disabled = false,
  }) {
    final result = updated || cached ? makePage() : null;
    final archive = result == null
        ? null
        : ClassroomArchive.merge([
            ClassroomArchive([result], stamp),
          ], stamp);
    return appearanceScope(
      MaterialApp(
        theme: appTheme(Brightness.light),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            highContrast: reduced,
            disableAnimations: reduced,
            textScaler: TextScaler.linear(reduced ? 2 : 1),
          ),
          child: MiuixThemeBridge(
            child: TickerMode(enabled: !disabled, child: child!),
          ),
        ),
        home: ClassroomNativeView(
          localCourse: course,
          catalog: catalogReady ? const [] : null,
          transitionTag: null,
          date: lesson ? day : null,
          onDetails: () {},
          scroll: scroll,
          section: live ? 1 : 0,
          onSection: (_) {},
          livePanel: const ClassroomLivePanel(
            phase: ClassroomLivePhase.idle,
            synthetic: false,
            onRefresh: null,
            onWatch: null,
            onSignIn: null,
            onOpenCourseCenter: null,
            onCancel: null,
          ),
          synthetic: synthetic,
          busy: !updated,
          loading: !updated,
          recordings: result,
          archive: archive,
          connectionStatus: ClassroomConnectionStatus(
            updated ? ClassroomConnectionPhase.updated : phase,
          ),
          message: updated ? null : '正在读取学校课程目录…',
          openSchoolPage: () {
            opens++;
          },
          refreshRecordings: () {},
          retryCurrent: () {},
          changeCourse: () {},
          collecting: collecting,
          sourceIndex: 1,
          matchCount: 2,
          timelinePage: 1,
          lessonPage: 1,
          onTimelinePage: (_) {},
          onLessonPage: (_) {},
          playNative: (r, {String? sourceCourseId, GlobalKey? button}) {
            plays++;
          },
          changePage: (_) {},
          showSemesterSelector: () {},
          connect: () {},
        ),
      ),
    );
  }
}

void main() {
  final skeleton = find.byType(ClassroomRecordingSkeleton);
  final school = find.byKey(const ValueKey('classroom-loading-open-school'));
  final first = find.byKey(const ValueKey('recording-skeleton-0'));
  final masks = find.descendant(of: first, matching: find.byType(ShaderMask));
  for (final lesson in [false, true]) {
    final title = lesson ? '本次课回放' : '课程回放';
    testWidgets('$title 首次读取保留学校入口，切换结果时首卡不跳动', (tester) async {
      final host = _RecordingHost();
      addTearDown(host.scroll.dispose);
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(host.page(lesson: lesson));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(title), findsOneWidget);
      expect(find.text('2026-10-19'), lesson ? findsOneWidget : findsNothing);
      expect(find.bySemanticsLabel('正在读取录播目录'), findsOneWidget);
      expect(find.textContaining('正在读取'), findsNothing);
      expect(find.byType(SchoolPageLoadingView), findsNothing);
      expect(find.byType(AppSkeletonScope), findsOneWidget);
      expect(masks, findsWidgets);
      expect(find.byType(ClassroomRecordingTile), findsNothing);
      final top = tester.getTopLeft(first).dy;
      expect(first.hitTestable(), findsNothing);
      await tester.tapAt(tester.getCenter(first));
      expect(host.plays, 0);
      expect(host.opens, 0);
      expect(tester.getSize(school).height, greaterThanOrEqualTo(48));
      await tester.tap(school);
      expect(host.opens, 1);
      await tester.pumpWidget(host.page(lesson: lesson, updated: true));
      await tester.pumpAndSettle();
      expect(skeleton, findsNothing);
      expect(find.byType(AppSkeletonScope), findsNothing);
      expect(
        tester.getTopLeft(find.byType(ClassroomRecordingTile).first).dy,
        closeTo(top, 2),
      );
    });
  }
  testWidgets('小屏大字减少动画与禁用 TickerMode 时保留静态占位', (tester) async {
    final host = _RecordingHost();
    addTearDown(host.scroll.dispose);
    await tester.binding.setSurfaceSize(const Size(320, 940));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final lesson in [false, true]) {
      await tester.pumpWidget(host.page(lesson: lesson, reduced: true));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(masks, findsNothing);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(host.page(disabled: true));
    expect(first, findsOneWidget);
    expect(masks, findsNothing);
  });
  testWidgets('已有录播、认证、连接、汇总、选课、示例和直播不显示录播骨架', (tester) async {
    final host = _RecordingHost();
    addTearDown(host.scroll.dispose);
    await tester.pumpWidget(host.page());
    expect(skeleton, findsOneWidget);
    for (final phase in ClassroomConnectionPhase.values.where(
      (phase) => phase != reading,
    )) {
      await tester.pumpWidget(host.page(phase: phase));
      expect(skeleton, findsNothing);
      expect(find.byType(SchoolPageLoadingView), findsOneWidget);
    }
    for (final page in [
      host.page(collecting: true),
      host.page(catalogReady: true),
      host.page(live: true),
      host.page(synthetic: true),
      host.page(cached: true),
    ]) {
      await tester.pumpWidget(page);
      expect(skeleton, findsNothing);
    }
    expect(find.byType(ClassroomRecordingTile), findsOneWidget);
    expect(host.opens + host.plays, 0);
  });
}
