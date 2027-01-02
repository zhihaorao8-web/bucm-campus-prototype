import 'dart:io';
import 'dart:ui' as ui;
import 'package:campus_schedule/application/appearance_controller.dart';
import 'package:campus_schedule/application/classroom_connection_status.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/design/app_tokens.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'package:campus_schedule/domain/classroom_live.dart';
import 'package:campus_schedule/ui/classroom/classroom_live_panel.dart';
import 'package:campus_schedule/ui/classroom/classroom_native_view.dart';
import 'package:campus_schedule/ui/classroom/classroom_recording_skeleton.dart';
import 'package:campus_schedule/ui/common/app_controls.dart';
import 'package:campus_schedule/ui/common/app_theme.dart';
import 'package:campus_schedule/ui/classroom/classroom_connection_card.dart';
import 'package:campus_schedule/ui/classroom/classroom_recording_timeline.dart';
import 'package:campus_schedule/ui/common/app_section_switch.dart';
import 'package:campus_schedule/ui/common/course_surface.dart';
import 'package:campus_schedule/ui/common/liquid_glass_surface.dart';
import 'package:campus_schedule/ui/common/quiet_backdrop.dart';
import 'package:campus_schedule/ui/common/visual_policy.dart'
    show BackdropSuspensionScope;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/memory_appearance.dart';
import 'support/sample_course.dart';

final _course = sample(name: '中医基础理论', teacher: '陈老师', place: '教学楼 203');

RecordingPage _recordingPage() => RecordingPage.fromJson({
  'course': {
    'id': 'rec1',
    'name': _course.name,
    'teacher': _course.teacher,
    'code': '',
    'group': '中医一班',
    'semester': _course.semester,
  },
  'page': 1,
  'pageSize': 10,
  'total': 1,
  'records': [
    {
      'id': 'video',
      'label': '第7周 · 08:30–10:00',
      'place': '教学楼 203',
      'date': '2026-10-19',
      'published': true,
    },
  ],
});

Future<void> _showClassroom(
  WidgetTester tester,
  ScrollController scroll, {
  bool reduced = false,
  bool loading = false,
  bool live = false,
}) => tester.pumpWidget(
  appearanceScope(
    MaterialApp(
      theme: appTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: MiuixThemeBridge(child: child!),
      ),
      home: ClassroomNativeView(
        localCourse: _course,
        catalog: null,
        transitionTag: null,
        date: null,
        onDetails: () {},
        scroll: scroll,
        section: live ? 1 : 0,
        onSection: (_) {},
        livePanel: ClassroomLivePanel(
          phase: ClassroomLivePhase.idle,
          synthetic: false,
          onRefresh: () {},
          onWatch: null,
          onSignIn: null,
          onOpenCourseCenter: null,
          onCancel: null,
        ),
        synthetic: false,
        busy: loading,
        loading: loading,
        recordings: loading ? null : _recordingPage(),
        connectionStatus: ClassroomConnectionStatus(
          loading
              ? ClassroomConnectionPhase.reading
              : ClassroomConnectionPhase.updated,
        ),
        message: null,
        openSchoolPage: () {},
        archive: null,
        refreshRecordings: () {},
        retryCurrent: () {},
        changeCourse: () {},
        collecting: false,
        sourceIndex: 1,
        matchCount: 1,
        timelinePage: 1,
        lessonPage: 1,
        onTimelinePage: (_) {},
        onLessonPage: (_) {},
        playNative: (_, {String? sourceCourseId, GlobalKey? button}) {},
        changePage: (_) {},
        showSemesterSelector: () {},
        connect: () {},
      ),
    ),
  ),
);

double _panelOpacity(WidgetTester tester, Finder panel) => tester
    .widget<Opacity>(
      find.ancestor(of: panel, matching: find.byType(Opacity)).first,
    )
    .opacity;

void main() {
  testWidgets(
    'reversing after 50ms retains the outgoing live layer and resumes blur at rest',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final recording = find.byType(ClassroomConnectionCard);
      final live = find.byType(ClassroomLivePanel);
      bool suspended(Finder panel) => tester
          .widget<BackdropSuspensionScope>(
            find
                .ancestor(
                  of: panel,
                  matching: find.byType(BackdropSuspensionScope),
                )
                .first,
          )
          .suspended;
      await _showClassroom(tester, scroll);
      final origin = tester.getTopLeft(recording);
      expect(suspended(recording), isFalse);
      await _showClassroom(tester, scroll, live: true);
      await tester.pump(const Duration(milliseconds: 50));
      final liveAlpha = _panelOpacity(tester, live);
      final recordedAlpha = _panelOpacity(tester, recording);
      final liveOffset = tester.getTopLeft(live);
      final recordedOffset = tester.getTopLeft(recording);
      expect(liveAlpha, inExclusiveRange(0, 1));
      expect(recordedAlpha, inExclusiveRange(0, 1));
      await _showClassroom(tester, scroll);
      expect(_panelOpacity(tester, recording), recordedAlpha);
      expect(_panelOpacity(tester, live), liveAlpha);
      expect(tester.getTopLeft(recording), recordedOffset);
      expect(tester.getTopLeft(live), liveOffset);
      await tester.pump(const Duration(milliseconds: 50));
      expect(suspended(live), isTrue);
      expect(suspended(recording), isTrue);
      expect(live.hitTestable(), findsNothing);
      expect(_panelOpacity(tester, live), inExclusiveRange(0, liveAlpha));
      expect(
        _panelOpacity(tester, recording),
        inExclusiveRange(recordedAlpha, 1),
      );
      await tester.pump(const Duration(milliseconds: 90));
      expect(live, findsNothing);
      expect(suspended(recording), isTrue);
      await tester.pump(const Duration(milliseconds: 60));
      expect(_panelOpacity(tester, recording), 1);
      expect(tester.getTopLeft(recording), origin);
      // Flutter completes the simulation on the first tick past its duration.
      await tester.pump(const Duration(milliseconds: 16));
      expect(suspended(recording), isFalse);
      expect(live, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final reduced in [false, true]) {
    testWidgets(
      'directory crossfade and mirrored classroom panels isolate outgoing content, reduced=$reduced',
      (tester) async {
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        final skeleton = find.byType(ClassroomRecordingSkeleton);
        final recording = find.byType(ClassroomConnectionCard);
        final live = find.byType(ClassroomLivePanel);
        void expectIsolated(Finder old) {
          expect(old.hitTestable(), findsNothing);
          for (final predicate in <WidgetPredicate>[
            (w) => w is IgnorePointer && w.ignoring,
            (w) => w is ExcludeFocus && w.excluding,
            (w) => w is ExcludeSemantics && w.excluding,
            (w) => w is TickerMode && !w.enabled,
          ]) {
            expect(
              find.ancestor(
                of: old,
                matching: find.byWidgetPredicate(predicate),
              ),
              findsWidgets,
            );
          }
        }

        await _showClassroom(tester, scroll, loading: true, reduced: reduced);
        final loadingLabel = find.semantics.byLabel('正在读取录播目录');
        expect(loadingLabel, findsOne);
        await _showClassroom(tester, scroll, reduced: reduced);
        expect(loadingLabel, findsNothing);
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 60));
          expectIsolated(skeleton);
          expect(
            _panelOpacity(tester, skeleton) + _panelOpacity(tester, recording),
            closeTo(1, .001),
          );
          expect(_panelOpacity(tester, recording), inExclusiveRange(0, 1));
          await tester.pump(const Duration(milliseconds: 120));
        }
        expect(skeleton, findsNothing);
        final left = tester.getTopLeft(recording).dx;
        await _showClassroom(tester, scroll, live: true, reduced: reduced);
        expect(tester.getTopLeft(live).dx, left + (reduced ? 0 : 14));
        if (!reduced) {
          await tester.pump(const Duration(milliseconds: 50));
          expectIsolated(recording);
          expect(tester.getTopLeft(recording).dx, lessThan(left));
          expect(_panelOpacity(tester, live), inExclusiveRange(0, 1));
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(recording, findsNothing);
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.getTopLeft(live).dx, left);
        await _showClassroom(tester, scroll, reduced: reduced);
        expect(tester.getTopLeft(recording).dx, left - (reduced ? 0 : 14));
        if (!reduced) {
          expectIsolated(live);
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(live, findsNothing);
        expect(_panelOpacity(tester, recording), 1);
      },
    );
  }

  testWidgets(
    'shared actions keep 48dp targets and recovery access while busy',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var busy = true;
      var opened = 0, retried = 0, refreshed = 0, rematched = 0;
      late StateSetter update;
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            theme: appTheme(Brightness.dark),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      update = setState;
                      return ClassroomConnectionCard(
                        status: const ClassroomConnectionStatus(
                          ClassroomConnectionPhase.failed,
                        ),
                        directoryLabel: '合成离线目录',
                        busy: busy,
                        onOpenSchool: () => opened++,
                        onRetry: () => retried++,
                        onRefresh: () => refreshed++,
                        onRematch: () => rematched++,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      Finder button(String label) => find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          )
          .first;
      for (final label in ['重试连接', '刷新录播', '重新匹配同名课程']) {
        expect(
          tester.widget<ButtonStyleButton>(button(label)).onPressed,
          isNull,
        );
      }
      await tester.ensureVisible(find.text('打开学校页面'));
      await tester.tap(find.text('打开学校页面'));
      expect(opened, 1);
      update(() => busy = false);
      await tester.pumpAndSettle();
      for (final label in ['重试连接', '刷新录播', '重新匹配同名课程']) {
        await tester.ensureVisible(find.text(label));
        expect(tester.getSize(button(label)).height, greaterThanOrEqualTo(48));
        await tester.tap(find.text(label));
      }
      expect([retried, refreshed, rematched], [1, 1, 1]);
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['blur-off', 'glass-off', 'system-contrast']) {
    testWidgets('classroom section switch retains opaque fallback: $mode', (
      tester,
    ) async {
      final settings = AppearanceSettings(
        blur: mode != 'blur-off',
        glass: mode != 'glass-off',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [currentAppearanceProvider.overrideWithValue(settings)],
          child: MaterialApp(
            theme: appTheme(Brightness.dark),
            home: MediaQuery(
              data: MediaQueryData(highContrast: mode == 'system-contrast'),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppSectionSwitch(
                    tabs: const ['录播', '直播'],
                    selectedIndex: 0,
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final filter = tester.widget<BackdropFilter>(
        find.byKey(const ValueKey('classroom-section-blur')),
      );
      expect(filter.enabled, isFalse);
      final box = (filter.child! as DecoratedBox).decoration as ShapeDecoration;
      expect(box.shape, isA<RoundedSuperellipseBorder>());
      expect(box.color!.a, 1);
      expect(box.gradient, isNull);
      expect(find.byType(LiquidGlassSurface), findsNothing);
      final indicator = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('classroom-section-indicator')),
      );
      final indicatorBox = indicator.decoration as BoxDecoration;
      expect(indicatorBox.color!.a, 1);
      expect(indicatorBox.gradient, isNull);
      expect(indicatorBox.boxShadow, isNull);
      expect(indicatorBox.border, isNotNull);
      expect(tester.takeException(), isNull);
    });
  }

  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'classroom section switch blurs backdrop and switches cleanly dark=$dark scale=$scale',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var selected = 0;
          await tester.pumpWidget(
            appearanceScope(
              MaterialApp(
                theme: appTheme(dark ? Brightness.dark : Brightness.light),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: StatefulBuilder(
                    builder: (context, setState) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: AppSectionSwitch(
                        tabs: const ['录播', '直播'],
                        selectedIndex: selected,
                        onSelected: (v) => setState(() => selected = v),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final filter = tester.widget<BackdropFilter>(
            find.byKey(const ValueKey('classroom-section-blur')),
          );
          expect(filter.enabled, isTrue);
          final indicator = find.byKey(
            const ValueKey('classroom-section-indicator'),
          );
          expect(indicator, findsOneWidget);
          expect(
            find.descendant(
              of: indicator,
              matching: find.byType(LiquidGlassSurface),
            ),
            findsOneWidget,
          );
          for (final label in ['录播', '直播']) {
            expect(
              find.descendant(
                of: find.byType(LiquidGlassSurface),
                matching: find.text(label),
              ),
              findsNothing,
            );
            final text = tester.renderObject<RenderParagraph>(find.text(label));
            expect(text.didExceedMaxLines, isFalse);
          }
          await tester.tap(find.text('直播'));
          await tester.pumpAndSettle();
          expect(selected, 1);
          expect(
            tester.getCenter(indicator).dx,
            closeTo(tester.getCenter(find.text('直播')).dx, 2),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'library section switch uses compact liquid glass lens and slides smoothly dark=$dark scale=$scale',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var selected = 0;
          await tester.pumpWidget(
            appearanceScope(
              MaterialApp(
                theme: appTheme(dark ? Brightness.dark : Brightness.light),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: StatefulBuilder(
                    builder: (context, setState) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: AppSectionSwitch(
                        tabs: const ['选座', '我的预约'],
                        selectedIndex: selected,
                        onSelected: (v) => setState(() => selected = v),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final sectionSwitch = find.byType(AppSectionSwitch);
          final indicator = find.byKey(
            const ValueKey('classroom-section-indicator'),
          );
          final surfaceFinder = find.descendant(
            of: indicator,
            matching: find.byType(LiquidGlassSurface),
          );
          expect(indicator, findsOneWidget);
          expect(
            tester.widget<DecoratedBox>(indicator).decoration,
            isA<BoxDecoration>(),
          );
          expect(surfaceFinder, findsOneWidget);
          final surface = tester.widget<LiquidGlassSurface>(surfaceFinder);
          expect(surface.radius, AppRadius.inset);
          expect(surface.blur, AppLiquidGlass.segmentLensBlur);
          expect(surface.edgeDepth, AppLiquidGlass.segmentLensEdgeDepth);
          expect(surface.refraction, AppLiquidGlass.segmentLensRefraction);
          final switchRect = tester.getRect(sectionSwitch);
          expect(switchRect.height, greaterThanOrEqualTo(50));
          final indicatorRect = tester.getRect(indicator);
          expect(indicatorRect.left, greaterThanOrEqualTo(switchRect.left));
          expect(indicatorRect.right, lessThanOrEqualTo(switchRect.right));
          expect(indicatorRect.top, greaterThanOrEqualTo(switchRect.top));
          expect(indicatorRect.bottom, lessThanOrEqualTo(switchRect.bottom));
          for (final label in ['选座', '我的预约']) {
            expect(find.text(label), findsOneWidget);
            expect(
              find.descendant(of: surfaceFinder, matching: find.text(label)),
              findsNothing,
            );
            expect(
              find.descendant(
                of: find.byType(AppSegmentIndicator),
                matching: find.text(label),
              ),
              findsNothing,
            );
            if (scale <= 1.5) {
              final text = tester.renderObject<RenderParagraph>(
                find.text(label),
              );
              expect(text.didExceedMaxLines, isFalse);
            }
          }
          final beforeDx = tester.getCenter(indicator).dx;
          final targetDx = tester.getCenter(find.text('我的预约')).dx;
          await tester.tap(find.text('我的预约'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 60));
          final midDx = tester.getCenter(indicator).dx;
          expect(midDx, greaterThan(beforeDx));
          expect(midDx, lessThan(targetDx));
          await tester.pumpAndSettle();
          expect(selected, 1);
          expect(
            tester.getCenter(indicator).dx,
            closeTo(tester.getCenter(find.text('我的预约')).dx, 2),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'section switch keeps static lens and jumps immediately under reduced motion',
    (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            theme: appTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppSectionSwitch(
                    tabs: const ['选座', '我的预约'],
                    selectedIndex: selected,
                    onSelected: (v) => setState(() => selected = v),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final indicator = find.byKey(
        const ValueKey('classroom-section-indicator'),
      );
      expect(
        find.descendant(
          of: indicator,
          matching: find.byType(LiquidGlassSurface),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('我的预约'));
      await tester.pump();
      expect(selected, 1);
      expect(
        tester.getCenter(indicator).dx,
        closeTo(tester.getCenter(find.text('我的预约')).dx, 2),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AppSegmentIndicator keeps plain DecoratedBox compatibility when liquidGlass is false',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              height: 48,
              child: Stack(
                children: [
                  AppSegmentIndicator(
                    selected: 1,
                    count: 2,
                    indicatorKey: ValueKey('compat-indicator'),
                    decoration: BoxDecoration(
                      color: Colors.blue,
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LiquidGlassSurface), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppSegmentIndicator),
          matching: find.byType(IgnorePointer),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AppSegmentIndicator),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      final compat = find.byKey(const ValueKey('compat-indicator'));
      final box =
          tester.widget<DecoratedBox>(compat).decoration as BoxDecoration;
      expect(box.color, Colors.blue);
      expect(tester.getCenter(compat).dx, closeTo(150, 1));
      expect(tester.takeException(), isNull);
    },
  );

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'connection card and playback timeline lay out cleanly at width 320 scale=$scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var refreshes = 0;
        var rematches = 0;
        var played = '';
        final archive = ClassroomArchive([
          RecordingPage.fromJson({
            'course': {
              'id': 'c-1',
              'name': '推拿手法学',
              'teacher': '薛卫国',
              'code': '101',
              'group': '针灸推拿学202402班',
              'semester': '2026-2027-1',
            },
            'page': 1,
            'pageSize': 2,
            'total': 3,
            'records': [
              {
                'id': 'r-1',
                'label': '2026-11-09 08:30-11:15',
                'date': '2026-11-09',
                'place': '针推实践教学实训502室',
                'published': true,
              },
              {
                'id': 'r-2',
                'label': '2026-11-02 08:30-11:15',
                'date': '2026-11-02',
                'place': '针推实践教学实训502室',
                'published': false,
              },
            ],
          }),
          RecordingPage.fromJson({
            'course': {
              'id': 'c-1',
              'name': '推拿手法学',
              'teacher': '薛卫国',
              'code': '101',
              'group': '针灸推拿学202402班',
              'semester': '2026-2027-1',
            },
            'page': 2,
            'pageSize': 2,
            'total': 3,
            'records': [
              {
                'id': 'r-3',
                'label': '2026-10-26 08:30-11:15',
                'date': '2026-10-26',
                'place': '针推实践教学实训502室',
                'published': true,
              },
            ],
          }),
        ], DateTime.utc(2026, 11, 12, 4, 4));

        await tester.pumpWidget(
          appearanceScope(
            MaterialApp(
              theme: appTheme(Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClassroomConnectionCard(
                        status: const ClassroomConnectionStatus(
                          ClassroomConnectionPhase.idle,
                          '尚未检查本次连接',
                        ),
                        directoryLabel: '已导入的录播列表 · 更新于 2026-11-12 12:04 · 可刷新',
                        summaryLabel: '已按名称合并 1 门学校课程（按日期汇总）',
                        busy: false,
                        onRefresh: () => refreshes++,
                        onRematch: () => rematches++,
                      ),
                      const SizedBox(height: 12),
                      ClassroomRecordingTimeline(
                        archive: archive,
                        date: DateTime(2026, 11, 16),
                        page: 1,
                        lessonPage: 1,
                        onPage: (_) {},
                        onLessonPage: (_) {},
                        onPlay: (r, c, _) => played = '$c:${r.id}',
                        busy: false,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('尚未检查本次连接'), findsOneWidget);
        expect(find.text('已按名称合并 1 门学校课程（按日期汇总）'), findsOneWidget);
        await tester.ensureVisible(find.text('刷新录播'));
        await tester.tap(find.text('刷新录播'));
        await tester.ensureVisible(find.text('重新匹配同名课程'));
        await tester.tap(find.text('重新匹配同名课程'));
        expect(refreshes, 1);
        expect(rematches, 1);

        await tester.ensureVisible(find.text('回放来源（1）'));
        await tester.tap(find.text('回放来源（1）'));
        await tester.pumpAndSettle();
        expect(find.text('3 条录播'), findsOneWidget);

        expect(find.text('当天暂无录播，可查看其他日期。'), findsOneWidget);
        expect(find.text('已发布'), findsOneWidget);
        expect(find.text('未发布或暂不可观看'), findsOneWidget);

        await tester.ensureVisible(find.text('2026-11-09 08:30-11:15'));
        await tester.tap(find.text('2026-11-09 08:30-11:15'));
        expect(played, 'c-1:r-1');

        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('optional preview render of polished classroom playback view', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final bytes = await File('C:/Windows/Fonts/msyh.ttc').readAsBytes();
      await (FontLoader(
        'PreviewChinese',
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    });
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 2080);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final archive = ClassroomArchive([
      RecordingPage.fromJson({
        'course': {
          'id': 'c-1',
          'name': '推拿手法学',
          'teacher': '薛卫国',
          'code': '101',
          'group': '针灸推拿学202402班',
          'semester': '2026-2027-1',
        },
        'page': 1,
        'pageSize': 2,
        'total': 2,
        'records': [
          {
            'id': 'r-1',
            'label': '2026-11-09 08:30-11:15',
            'date': '2026-11-09',
            'place': '针推实践教学实训502室',
            'published': true,
          },
          {
            'id': 'r-2',
            'label': '2026-11-02 08:30-11:15',
            'date': '2026-11-02',
            'place': '针推实践教学实训502室',
            'published': true,
          },
        ],
      }),
    ], DateTime.utc(2026, 11, 12, 4, 4));
    for (final dark in [false, true]) {
      final boundary = GlobalKey();
      await tester.pumpWidget(
        appearanceScope(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(dark ? Brightness.dark : Brightness.light)
                  .copyWith(
                    textTheme: appTheme(
                      dark ? Brightness.dark : Brightness.light,
                    ).textTheme.apply(fontFamily: 'PreviewChinese'),
                  ),
              home: QuietBackdrop(
                tab: 1,
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  appBar: AppBar(
                    backgroundColor: Colors.transparent,
                    title: const Text('课程课堂'),
                  ),
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        QuietCard(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '推拿手法学',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text('薛卫国\n2026-2027-1'),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        AppSectionSwitch(
                          tabs: const ['录播', '直播'],
                          selectedIndex: 0,
                          onSelected: (_) {},
                        ),
                        const SizedBox(height: 16),
                        ClassroomConnectionCard(
                          status: const ClassroomConnectionStatus(
                            ClassroomConnectionPhase.idle,
                            '尚未检查本次连接',
                          ),
                          directoryLabel:
                              '已导入的录播列表 · 更新于 2026-11-12 12:04 · 可刷新',
                          summaryLabel: '已按名称合并 1 门学校课程（按日期汇总）',
                          busy: false,
                          onRefresh: () {},
                          onRematch: () {},
                        ),
                        const SizedBox(height: 12),
                        ClassroomRecordingTimeline(
                          archive: archive,
                          date: DateTime(2026, 11, 16),
                          page: 1,
                          lessonPage: 1,
                          onPage: (_) {},
                          onLessonPage: (_) {},
                          onPlay: (_, _, _) {},
                          busy: false,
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
      await tester.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File(
          '../dist/flutter-preview/classroom-polish-${dark ? 'dark' : 'light'}.png',
        );
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  }, skip: !const bool.fromEnvironment('CAPTURE_PREVIEW'));
}
