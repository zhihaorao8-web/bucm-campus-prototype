import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/classroom_access.dart';
import 'package:campus_schedule/platform/classroom_session_cache.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/ui/classroom/classroom_course_page.dart';
import 'package:campus_schedule/application/classroom_connection_status.dart';
import 'package:campus_schedule/application/classroom_import_progress.dart';
import 'package:campus_schedule/ui/classroom/classroom_bulk_import_view.dart';
import 'package:campus_schedule/design/app_semantic_colors.dart';
import 'package:campus_schedule/ui/common/app_inline_alert.dart';
import 'package:campus_schedule/ui/common/app_key_value_row.dart';
import 'support/sample_course.dart';
import 'support/memory_classroom_library.dart';
import 'support/memory_appearance.dart';
import 'support/campus_login_webview.dart';
import 'classroom_recovery_page_test.dart' as fake;

class PlaybackLoginPlatform extends fake.RecoveryPlatform {
  PlaybackLoginPlatform(super.controller);
  final login = CampusLoginTestPlatform();
  InAppWebViewKeepAlive? previous;

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    if (params.keepAlive == null) {
      return login.createPlatformInAppWebViewWidget(params);
    }
    if (previous != params.keepAlive) {
      previous = params.keepAlive;
      controller.created = false;
    }
    return super.createPlatformInAppWebViewWidget(params);
  }
}

class NameImportController extends fake.RecoveryController {
  String phase = 'catalog', selectedId = 'a';
  String? pendingState;
  String? firstPlayState;
  VoidCallback? onFirstPlay;
  bool vpnLoginShell = false;
  WebUri? currentUrl;
  int prematureRoutes = 0;
  bool failSecond = true;
  final visited = <String>[];
  final played = <String>[];
  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    currentUrl = urlRequest.url;
    final params = viewParams!;
    final web = params.controllerFromPlatform!(this);
    params.onLoadStart!(web, currentUrl);
    params.onLoadStop!(web, currentUrl);
  }

  @override
  dynamic getViewId() => 'synthetic-view';
  @override
  Future<WebUri?> getUrl() async =>
      currentUrl ?? (vpnLoginShell ? WebUri(vpnEntry) : null);
  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    reads++;
    if (source == campusVpnLoginScript) return vpnLoginShell;
    if (pendingState != null) {
      if (source.contains('var command =')) {
        final command =
            jsonDecode(
                  RegExp(r'var command = (.*);').firstMatch(source)!.group(1)!,
                )
                as Map;
        if (command['action'] == 'catalogRoute') prematureRoutes++;
        return jsonEncode({
          'state': pendingState == 'serviceAuthentication'
              ? 'navigate'
              : pendingState,
        });
      }
      return jsonEncode({
        'state': switch (pendingState) {
          'authentication' || 'serviceAuthentication' => pendingState,
          _ => 'waiting',
        },
      });
    }
    if (!source.contains('var command =')) {
      return jsonEncode({'state': 'waiting'});
    }
    final command =
        jsonDecode(RegExp(r'var command = (.*);').firstMatch(source)!.group(1)!)
            as Map;
    switch (command['action']) {
      case 'catalogRoute':
        phase = 'catalog';
        return jsonEncode({'state': 'opening'});
      case 'choose':
        selectedId = command['id'] as String;
        visited.add(selectedId);
        phase = 'records';
        return jsonEncode({'state': 'opening'});
      case 'play':
        if (firstPlayState case final state?) {
          firstPlayState = null;
          onFirstPlay?.call();
          return jsonEncode({'state': state});
        }
        played.add(selectedId);
        return jsonEncode({'state': 'opening'});
      case 'returnRecords':
        return jsonEncode({'state': 'opening'});
      default:
        if (phase == 'catalog') {
          return jsonEncode({
            'state': 'catalog',
            'courses': [sourceCourse('a'), sourceCourse('b')],
          });
        }
        if (selectedId == 'b' && failSecond) {
          return jsonEncode({'state': 'error'});
        }
        return jsonEncode({
          'state': 'records',
          ...single(selectedId).pages.single.toJson(),
        });
    }
  }

  Map<String, Object?> sourceCourse(String id) => source(id).toJson();
}

class EmptyNameLibrary extends CapturingNameLibrary {
  @override
  Future<ClassroomArchive?> lookup(Course course) async => null;
}

class CapturingNameLibrary extends ClassroomLibrary {
  ClassroomArchive value = single('a');
  int saves = 0;
  @override
  Future<ClassroomArchive?> lookup(Course course) async => value;
  @override
  Future<void> save(
    Course course,
    ClassroomArchive archive, {
    required int revision,
  }) async {
    value = archive;
    saves++;
  }
}

final local = Course.fromJson(sample().toJson()..['dataSource'] = 'school');
ClassroomCourse source(String id, {String? name, String? semester}) =>
    ClassroomCourse(
      id: id,
      name: name ?? local.name,
      semester: semester ?? local.semester,
      teacher: '来源教师$id',
      code: 'S$id',
      group: '合成班$id',
    );
ClassroomArchive single(String id, {String? name, String? semester}) =>
    ClassroomArchive([
      RecordingPage.fromJson({
        'course': source(id, name: name, semester: semester).toJson(),
        'page': 1,
        'pageSize': 10,
        'total': 1,
        'records': [
          {
            'id': 'shared-record-id',
            'label': '来源$id的回放',
            'date': '2026-10-01',
            'place': '合成教室',
            'published': true,
            'mediaUrl': 'NEVER_EXPORT',
          },
        ],
      }),
    ], DateTime.utc(2031, 1, 1));
ClassroomArchive merged() => ClassroomArchive.merge([
  single('a'),
  single('b'),
], DateTime.utc(2031, 1, 2));

void main() {
  setUpAll(() async {
    await rootBundle.loadString('assets/classroom.js');
    await rootBundle.loadString('assets/classroom-entry.js');
  });
  for (final (status, tone, title) in [
    (ImportTaskStatus.completed, AppTone.success, '导入完成'),
    (ImportTaskStatus.unmatched, AppTone.warning, '未找到匹配课程'),
    (ImportTaskStatus.failed, AppTone.danger, '本轮未导入课程'),
    (ImportTaskStatus.cancelled, AppTone.warning, '导入已停止'),
  ]) {
    testWidgets('bulk result distinguishes $status at 320dp with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final progress = ClassroomImportProgress([local])
        ..update(
          0,
          status,
          status == ImportTaskStatus.failed ? '保存目录失败，原目录保留。' : null,
        );
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: ClassroomBulkImportView(
              message: null,
              localCourse: local,
              importProgress: progress,
              importFinished: true,
              importIndex: 0,
              completedTasksKey: GlobalKey(),
              pageCount: 0,
              busy: false,
              loading: false,
              connectionStatus: const ClassroomConnectionStatus(
                ClassroomConnectionPhase.updated,
              ),
              openSchoolPage: () {},
              openCourse: (_) {},
              retryFailedImports: () {},
              retryCurrent: () {},
              skipFailedImport: null,
            ),
          ),
        ),
      );
      final alert = tester.widget<AppInlineAlert>(find.byType(AppInlineAlert));
      expect(alert.tone, tone);
      expect(alert.title, title);
      expect(find.textContaining('个学校来源'), findsNothing);
      expect(find.text('同学期同名课程合并导入。'), findsNothing);
      if (status == ImportTaskStatus.completed) {
        expect(alert.message, '共 1 组');
      } else if (status == ImportTaskStatus.unmatched) {
        expect(alert.message, '请核对学期与课程名称');
      } else if (status == ImportTaskStatus.cancelled) {
        expect(alert.message, '已导入课程保留');
      }
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        find.text('只重试失败项'),
        status == ImportTaskStatus.failed ? findsOneWidget : findsNothing,
      );
      if (status == ImportTaskStatus.failed) {
        expect(alert.message, contains('保存目录失败，原目录保留。'));
      }
      expect(tester.takeException(), isNull);
    });
  }
  for (final expired in [false, true]) {
    testWidgets('online directory restores only catalog expired=$expired', (
      tester,
    ) async {
      ClassroomSessionCache.shared.clear();
      final recovery = SyntheticRecovery(tester);
      final controller = NameImportController()..failSecond = false;
      if (expired) {
        controller.pendingState = 'authentication';
        controller.currentUrl = WebUri(
          'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fqhz.bucm.edu.cn%2Fcc%2F',
        );
      }
      final platform = PlaybackLoginPlatform(controller);
      InAppWebViewPlatform.instance = platform;
      final library = EmptyNameLibrary();
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            home: ClassroomCoursePage(
              course: local,
              library: library,
              onDetails: (_) {},
              probe: (_) async => const AccessProbe(ProbeState.available),
            ),
          ),
        ),
      );
      Future<void> ticks(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.pump(const Duration(seconds: 2));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
      }

      await ticks(4);
      if (expired) {
        controller.pendingState = null;
        controller.currentUrl = WebUri(classroomProbe);
        await recovery.authenticate(tester, platform.login.views.single);
      } else {
        expect(platform.login.views, isEmpty);
        expect(recovery.calls, isEmpty);
      }
      await ticks(14);
      expect(controller.visited, ['a', 'b']);
      expect(library.saves, 1);
      expect(controller.played, isEmpty);
      await tester.pumpWidget(const SizedBox());
      ClassroomSessionCache.shared.clear();
    });
  }
  for (final (pending, route, outcome) in [
    ('loading', vpnEntry, 'resume'),
    ('navigate', vpnEntry, 'resume'),
    ('authentication', vpnEntry, 'resume'),
    ('serviceAuthentication', vpnEntry, 'resume'),
    ('serviceAuthentication', vpnEntry, 'cancel'),
    ('authentication', classroomProbe, 'resume'),
    ('authentication', classroomProbe, 'cancel'),
    ('authentication', classroomProbe, 'switch-account'),
    ('authentication', classroomProbe, 'forbidden'),
    ('authentication', classroomProbe, 'expired-again'),
    ('play-command', classroomProbe, 'resume'),
    ('play-command', classroomProbe, 'background'),
    ('vpn-root', vpnEntry, 'resume'),
  ]) {
    testWidgets('录播任务恢复 $pending $route $outcome', (tester) async {
      final cache = ClassroomSessionCache.shared;
      cache.clear();
      cache.putWorkspace(
        ClassroomSession(
          view: InAppWebViewKeepAlive(),
          records: single('b').pages.single,
          entry: route,
          fetchedAt: DateTime.now(),
        ),
        revision: cache.revision,
      );
      final recovery = SyntheticRecovery(tester);
      final duringPreparation =
          pending == 'play-command' || pending == 'vpn-root';
      final controller = NameImportController()
        ..failSecond = false
        ..pendingState = duringPreparation ? null : pending
        ..firstPlayState = switch (pending) {
          'play-command' => 'authentication',
          'vpn-root' => 'navigate',
          _ => null,
        }
        ..vpnLoginShell = pending == 'vpn-root';
      if (outcome == 'background') {
        controller.onFirstPlay = () => tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.paused);
      }
      final platform = PlaybackLoginPlatform(controller);
      InAppWebViewPlatform.instance = platform;
      const channel = MethodChannel('cn.bucm.campus/playback');
      final nativeCalls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        nativeCalls.add(call.method);
        if (call.method == 'prepare') {
          throw PlatformException(code: 'SYNTHETIC_STOP');
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        appearanceScope(
          MaterialApp(
            home: ClassroomCoursePage(
              course: local,
              library: MemoryClassroomLibrary(merged()),
              onDetails: (_) {},
              probe: (_) async =>
                  throw StateError('retained view must be reused'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('来源a的回放'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('来源a的回放'));
      Future<void> ticks(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.pump(const Duration(seconds: 2));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
      }

      await ticks(3);
      expect(controller.prematureRoutes, 0);
      expect(controller.played, isEmpty);
      expect(find.text('学校数据已变化，请刷新列表后重试。'), findsNothing);
      if (outcome == 'background') {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(platform.login.views, isEmpty);
        expect(recovery.calls, isEmpty);
        expect(find.text('请返回录播后重新选择回放。'), findsOneWidget);
        expect(find.text('来源a的回放'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        cache.clear();
        return;
      }
      if (pending == 'serviceAuthentication') {
        expect(platform.login.views, isEmpty);
        expect(find.textContaining('登录后继续观看原回放'), findsOneWidget);
        expect(nativeCalls, isNot(contains('prepare')));
        if (outcome == 'cancel') {
          await tester.tap(find.byTooltip('返回课程'));
          await tester.pump();
        }
      } else if (pending == 'authentication' || duringPreparation) {
        final login = platform.login.views.single;
        final target = route == vpnEntry
            ? CampusLoginTarget.vpn
            : CampusLoginTarget.classroom;
        expect(
          login.params.initialUrlRequest?.url.toString(),
          target.loginEntry,
        );
        expect(
          nativeCalls.where((action) => action == 'begin'),
          hasLength(duringPreparation ? 1 : 0),
        );
        if (outcome == 'switch-account') {
          final messenger = tester.binding.defaultBinaryMessenger;
          final folder = await tester.runAsync(
            () =>
                Directory.systemTemp.createTemp('synthetic-classroom-logout-'),
          );
          const paths = MethodChannel('plugins.flutter.io/path_provider');
          messenger.setMockMethodCallHandler(paths, (_) async => folder!.path);
          messenger.setMockMethodCallHandler(
            CampusNativeLogin.schoolChannel,
            (_) async => null,
          );
          addTearDown(() async {
            messenger.setMockMethodCallHandler(paths, null);
            messenger.setMockMethodCallHandler(
              CampusNativeLogin.schoolChannel,
              null,
            );
            await folder!.delete(recursive: true);
          });
          await tester.runAsync(
            tester
                .container()
                .read(schoolSessionControllerProvider)
                .clearSession,
          );
        }
        if (outcome == 'cancel' || outcome == 'switch-account') {
          await tester.pageBack();
        } else {
          if (target == CampusLoginTarget.classroom && outcome == 'resume') {
            await recovery.authenticate(tester, login);
          } else if (target == CampusLoginTarget.classroom) {
            login.controller.execute = (_) => jsonEncode({'state': 'loading'});
            login.visit(target.entry);
            await ticks(1);
            expect(find.text('校园账号登录'), findsOneWidget);
            expect(nativeCalls, isNot(contains('prepare')));
          }
          controller.phase = 'catalog';
          controller.vpnLoginShell = false;
          login.controller.execute = (script) => target == CampusLoginTarget.vpn
              ? true
              : jsonEncode({'state': 'catalog'});
          if (target != CampusLoginTarget.classroom || outcome != 'resume') {
            login.visit(target.entry);
          }
        }
      }
      controller.pendingState = switch (outcome) {
        'forbidden' => 'forbidden',
        'expired-again' => 'authentication',
        _ => null,
      };
      await ticks(10);
      if (outcome == 'expired-again') {
        expect(platform.login.views, hasLength(1));
        expect(find.textContaining('学校会话仍不可用'), findsOneWidget);
      }
      expect(
        controller.visited,
        outcome == 'resume' ? ['a', if (duringPreparation) 'a'] : isEmpty,
      );
      expect(controller.played, outcome == 'resume' ? ['a'] : isEmpty);
      expect(
        nativeCalls.where((action) => action == 'prepare'),
        hasLength(outcome == 'resume' ? 1 : 0),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      cache.clear();
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('统一导入逐门汇总，第二来源失败保留旧目录，重试复用第一来源并一次保存完整集合', (tester) async {
    final controller = NameImportController();
    final library = CapturingNameLibrary();
    InAppWebViewPlatform.instance = fake.RecoveryPlatform(controller);
    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          home: ClassroomCoursePage(
            course: local,
            importCourses: [
              local,
              Course.fromJson(
                local.toJson()
                  ..['id'] = 'unmatched-local'
                  ..['name'] = '未匹配合成课程',
              ),
            ],
            library: library,
            onDetails: (_) {},
            probe: (_) async => const AccessProbe(ProbeState.available),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    Future<void> ticks(int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(seconds: 2));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
    }

    await ticks(12);
    expect(controller.visited, ['a', 'b']);
    expect(library.saves, 0);
    expect(library.value.nameMatched, isFalse);
    expect(find.text('失败（1）'), findsOneWidget);
    expect(find.text('重试这门课'), findsOneWidget);
    expect(find.text('若无后续课程，将显示本轮结果。'), findsNothing);
    await tester.ensureVisible(find.text('跳过，继续下一门'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过，继续下一门'));
    await ticks(8);
    expect(find.text('未匹配（1）'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('完成'), findsNothing);
    expect(find.text('返回'), findsOneWidget);
    expect(
      tester.widget<AppInlineAlert>(find.byType(AppInlineAlert)).tone,
      AppTone.danger,
    );
    final rows = tester
        .widget<AppKeyValueGroup>(find.byType(AppKeyValueGroup))
        .rows;
    expect(
      {for (final row in rows) row.label: row.value},
      {'已处理': '2 / 2 组', '成功': '0 组', '未匹配': '1 组', '失败': '1 组'},
    );
    expect(rows.every((r) => r.tabular), isTrue);
    controller.failSecond = false;
    await tester.ensureVisible(find.text('只重试失败项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('只重试失败项'));
    await tester.pump();
    await ticks(12);
    expect(find.text('部分课程已导入'), findsOneWidget);
    expect(
      tester.widget<AppInlineAlert>(find.byType(AppInlineAlert)).tone,
      AppTone.warning,
    );
    expect(find.text('只重试失败项'), findsNothing);
    expect(controller.visited, ['a', 'b', 'b']);
    expect(library.saves, 1);
    expect(library.value.courses.length, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    ClassroomSessionCache.shared.clear();
    final playback = NameImportController()..failSecond = false;
    InAppWebViewPlatform.instance = fake.RecoveryPlatform(playback);
    const channel = MethodChannel('cn.bucm.campus/playback');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'prepare') {
        throw PlatformException(code: 'SYNTHETIC_STOP');
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          home: ClassroomCoursePage(
            course: local,
            library: library,
            onDetails: (_) {},
            probe: (_) async => const AccessProbe(ProbeState.available),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('下一页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('来源b的回放'));
    await tester.tap(find.text('来源b的回放'));
    await ticks(10);
    expect(playback.visited, ['b']);
    expect(playback.played, ['b']);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    ClassroomSessionCache.shared.clear();
    expect(tester.takeException(), isNull);
  });
  test('仅按同学期名称匹配所有老师和班级，拒绝模糊名和冲突ID', () {
    final matches = matchingClassroomCourses(local, [
      source('b'),
      source('a'),
      source('old', semester: '2033-2034-1'),
      source('different', name: '${local.name}（选修）'),
    ]);
    expect(matches.map((c) => c.id), ['a', 'b']);
    expect(
      () => matchingClassroomCourses(local, [
        source('a'),
        source('a', name: '其他课程'),
      ]),
      throwsFormatException,
    );
  });
  test('合并完整来源、保留复合播放身份，拒绝跨名/跨学期/嵌套目录', () {
    final archive = merged();
    expect(archive.total, 2);
    expect(archive.courses.length, 2);
    expect(
      archive.sourcePage('a', 'shared-record-id')!.course.teacher,
      '来源教师a',
    );
    expect(
      archive.sourcePage('b', 'shared-record-id')!.course.teacher,
      '来源教师b',
    );
    expect(archive.displayPage(archive.pages[1]), 2);
    expect(ClassroomArchive.fromJson(archive.toJson()).sources!.length, 2);
    expect(jsonEncode(archive.toJson()), isNot(contains('NEVER_EXPORT')));
    for (final bad in [
      single('b', name: '其他课程'),
      single('b', semester: '2033-2034-1'),
      single('a'),
      archive,
    ]) {
      expect(
        () => ClassroomArchive.merge([single('a'), bad], DateTime.now()),
        throwsFormatException,
      );
    }
  });
  test('旧单来源兼容，新汇总同步同名排课项并供新教师课表项复用', () async {
    final dir = await Directory.systemTemp.createTemp('synthetic-name-merge-');
    try {
      final library = ClassroomLibrary(directory: dir);
      final other = Course.fromJson(
        local.toJson()
          ..['id'] = 'other-slot'
          ..['teacher'] = '其他老师',
      );
      await library.save(local, single('a'), revision: library.revision);
      final file = File('${dir.path}/classroom-library-v1.json');
      final old = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      old['schema'] = 1;
      await file.writeAsString(jsonEncode(old));
      expect((await library.lookup(local))!.nameMatched, isFalse);
      await library.save(other, single('b'), revision: library.revision);
      final otherSemester = Course.fromJson(
        local.toJson()..['semester'] = '2033-2034-1',
      );
      final otherName = Course.fromJson(local.toJson()..['name'] = '其他合成课程');
      final otherSemesterArchive = single(
        'a',
        semester: otherSemester.semester,
      );
      final otherNameArchive = single('c', name: otherName.name);
      await library.save(
        otherSemester,
        otherSemesterArchive,
        revision: library.revision,
      );
      await library.save(
        otherName,
        otherNameArchive,
        revision: library.revision,
      );
      final refreshed = merged();
      await library.save(local, refreshed, revision: library.revision);
      final saved = jsonDecode(await file.readAsString()) as Map;
      expect(saved['schema'], 2);
      final expected = refreshed.toJson();
      expect(saved['courses'], {
        ClassroomLibrary.key(local): expected,
        ClassroomLibrary.key(other): expected,
        ClassroomLibrary.key(otherSemester): otherSemesterArchive.toJson(),
        ClassroomLibrary.key(otherName): otherNameArchive.toJson(),
      });
      final changed = Course.fromJson(
        other.toJson()..['id'] = 'new-teacher-slot',
      );
      expect((await library.lookup(changed))!.courses.length, 2);
      expect(
        await library.lookup(
          Course.fromJson(changed.toJson()..['semester'] = '2033-2034-1'),
        ),
        isNull,
      );
      await library.save(
        local,
        ClassroomArchive.merge([single('b')], DateTime.now()),
        revision: library.revision,
      );
      expect((await library.lookup(other))!.courses.single.id, 'b');
      final epoch = library.revision;
      await library.clear();
      await library.save(local, merged(), revision: epoch);
      expect(await library.lookup(local), isNull);
    } finally {
      await dir.delete(recursive: true);
    }
  });
  testWidgets('离线目录按日期汇总不同来源，同名不同老师均可见且不执行网络检测', (tester) async {
    var probes = 0;
    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          home: ClassroomCoursePage(
            course: local,
            library: MemoryClassroomLibrary(merged()),
            onDetails: (_) {},
            probe: (_) async {
              probes++;
              throw StateError('no network');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('已按名称合并 2 门'), findsOneWidget);
    expect(find.text('来源a的回放'), findsOneWidget);
    expect(find.text('来源b的回放'), findsOneWidget);
    expect(find.text('第 1 页 · 共 2 条'), findsOneWidget);
    expect(probes, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('直连目录认证取消后停止轮询、不重弹且区分hasSaved与读密', (tester) async {
    ClassroomSessionCache.shared.clear();
    var hasSavedCalls = 0;
    var takeForRecoveryCalls = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      if (call.method == 'hasReadySaved') {
        hasSavedCalls++;
        return true;
      }
      if (call.method == 'takeForRecovery') {
        takeForRecoveryCalls++;
        return null;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
    );

    final controller = NameImportController()
      ..pendingState = 'authentication'
      ..currentUrl = WebUri(
        'https://cas.bucm.edu.cn/cas/login?service=https%3A%2F%2Fqhz.bucm.edu.cn%2Fcc%2F',
      );
    final platform = PlaybackLoginPlatform(controller);
    InAppWebViewPlatform.instance = platform;

    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          home: ClassroomCoursePage(
            course: local,
            library: MemoryClassroomLibrary(null),
            onDetails: (_) {},
            probe: (_) async => const AccessProbe(ProbeState.available),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(hasSavedCalls, 1);
    expect(takeForRecoveryCalls, 0);
    expect(platform.login.views, hasLength(1));
    expect(find.text('校园账号登录'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    final readsAfterCancel = controller.reads;
    expect(readsAfterCancel, greaterThan(0));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(platform.login.views, hasLength(1));
    expect(find.text('校园账号登录'), findsNothing);
    expect(controller.reads, readsAfterCancel);
    expect(takeForRecoveryCalls, 0);
    expect(find.text('本次连接已暂停'), findsOneWidget);
    expect(find.text('已取消登录，可点击重试连接或打开学校页面继续。'), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);
    expect(find.text('打开学校页面'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    ClassroomSessionCache.shared.clear();
    expect(tester.takeException(), isNull);
  });

  testWidgets('点播遇到上游不可用时停止恢复、保留原目录且不弹登录或读密', (tester) async {
    final cache = ClassroomSessionCache.shared..clear();
    cache.putWorkspace(
      ClassroomSession(
        view: InAppWebViewKeepAlive(),
        records: single('b').pages.single,
        entry: classroomProbe,
        fetchedAt: DateTime.now(),
      ),
      revision: cache.revision,
    );
    var takeForRecoveryCalls = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      if (call.method == 'takeForRecovery') {
        takeForRecoveryCalls++;
        return null;
      }
      return call.method == 'hasReadySaved' ? true : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
    );

    final controller = NameImportController()
      ..failSecond = false
      ..pendingState = 'serviceUnavailable';
    final platform = PlaybackLoginPlatform(controller);
    InAppWebViewPlatform.instance = platform;

    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          home: ClassroomCoursePage(
            course: local,
            library: MemoryClassroomLibrary(merged()),
            onDetails: (_) {},
            probe: (_) async =>
                throw StateError('retained view must be reused'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('来源a的回放'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('来源a的回放'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(platform.login.views, isEmpty);
    expect(takeForRecoveryCalls, 0);
    expect(controller.played, isEmpty);
    expect(find.text('学校服务暂时无法连接'), findsOneWidget);
    expect(find.text('来源a的回放'), findsOneWidget);
    expect(find.text('来源b的回放'), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    cache.clear();
    expect(tester.takeException(), isNull);
  });
}
