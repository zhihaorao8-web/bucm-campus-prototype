import 'dart:async';
import 'dart:convert';

import 'package:campus_schedule/application/schedule_controller.dart';
import 'package:campus_schedule/application/schedule_import_coordinator.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/config/runtime_config.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/school_adapter.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/ui/schedule/import_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/campus_login_webview.dart';
import 'support/memory_schedule_repository.dart';
import 'support/sample_course.dart';

const _school = SchoolEndpoints.teaching;
const _export = '${_school}synthetic.xls';

class _Importer extends SchoolAdapter {
  final calls = <String>[];
  Completer<void>? validating;
  ParsedBatch batch(String term) => ParsedBatch({
    'semester': term,
    'candidates': [1, 2],
  });

  @override
  Future<ParsedBatch> download(
    String url,
    String userAgent,
    String semester,
  ) async {
    calls.add('xls:$semester');
    return batch(semester);
  }

  @override
  Future<ParsedBatch> parseDom(
    Map<String, dynamic> table,
    String semester,
  ) async {
    calls.add('dom:${table['id']}');
    return batch(semester);
  }

  @override
  Future<List<Course>> validate(
    ParsedBatch batch,
    String semester,
    DateTime monday,
  ) async {
    calls.add('validate:$semester:${isoDate(monday)}');
    await validating?.future;
    return [sample(id: 'new', term: semester, termStart: isoDate(monday))];
  }
}

const _clicked = {'state': 'exportClicked', 'semester': '2026-2027-1'};
const _full = {
  'full': true,
  'semester': '2027-2028-1',
  'hasUnscheduled': true,
  'tables': [
    {
      'id': 1,
      'candidates': [1],
    },
    {
      'id': 2,
      'candidates': [1, 2],
    },
  ],
};

class _Fixture {
  final adapter = _Importer();
  final saved = ScheduleData(courses: [sample()]);
  late final repo = MemoryRepository(saved);
  late final container = ProviderContainer(
    overrides: [repositoryProvider.overrideWithValue(repo)],
  );
  final popups = <bool>[];
  final imported = <String>[];
  final prompts = <String>[];
  int? choice = 1;
  ImportTerm? answer;
  int logins = 0, polls = 0;
  String address = _school;
  bool login = false;
  Future<Map<String, dynamic>> Function() evaluate = () async => _clicked;

  late final flow = ScheduleImportCoordinator(
    adapter: adapter,
    schedule: () => container.read(scheduleProvider.notifier),
    inspect: ({required pageRead}) async {
      polls++;
      return (address: address, authentication: login, evaluate: evaluate);
    },
    setPopups: (enabled) async => popups.add(enabled),
    authenticate: (_) async {
      logins++;
    },
    chooseTable: (counts) async {
      expect(counts, [1, 2]);
      return choice;
    },
    configureTerm: (term) async {
      prompts.add(term);
      return answer;
    },
    onImported: imported.add,
    recoverUnreadable: false,
  );

  static Future<_Fixture> open() async {
    final f = _Fixture();
    addTearDown(f.container.dispose);
    addTearDown(f.flow.dispose);
    await f.container.read(scheduleProvider.future);
    return f;
  }
}

void main() {
  testWidgets(
    'school entry remains labelled and tappable at 320dp with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previous = InAppWebViewPlatform.instance;
      final platform = CampusLoginTestPlatform();
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(
              MemoryRepository(const ScheduleData()),
            ),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const ImportPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('学校 WebVPN'), findsOneWidget);
      expect(find.text('自动导入'), findsOneWidget);
      await tester.tap(find.text('学校 WebVPN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('数字北中医'), findsOneWidget);
      expect(find.text('教务系统（校内）'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'term start requires an explicit Monday selected from the calendar',
    (tester) async {
      final key = GlobalKey<FormFieldState<DateTime>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ImportMondayField(fieldKey: key)),
        ),
      );
      expect(key.currentState!.validate(), isFalse);
      await tester.pump();
      await tester.tap(find.text('选择日期'));
      await tester.pumpAndSettle();
      final dialog = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(dialog.initialDate, isNull);
      expect(dialog.initialEntryMode, DatePickerEntryMode.calendarOnly);
      for (var day = 7; day <= 13; day++) {
        expect(
          dialog.selectableDayPredicate!(DateTime(2026, 9, day)),
          day == 7,
        );
      }
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(key.currentState!.value, isNull);
      await tester.tap(find.text('选择日期'));
      await tester.pumpAndSettle();
      final calendar = find.byType(CalendarDatePicker);
      final today = tester.widget<CalendarDatePicker>(calendar).currentDate;
      final firstDay = DateTime(today.year, today.month);
      final firstMonday = calendarAdd(
        firstDay,
        (DateTime.monday - firstDay.weekday) % 7,
      );
      await tester.tap(
        find.descendant(
          of: calendar,
          matching: find.text('${firstMonday.day}'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      expect(key.currentState!.value, firstMonday);
      expect(find.text(isoDate(firstMonday)), findsOneWidget);
      expect(key.currentState!.validate(), isTrue);
    },
  );

  testWidgets('import keeps a single hidden web view through route exit', (
    tester,
  ) async {
    final platform = CampusLoginTestPlatform();
    final previous = InAppWebViewPlatform.instance;
    InAppWebViewPlatform.instance = platform;
    if (previous != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previous);
    }
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(navigatorKey: nav, home: const Scaffold()),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<String>(builder: (_) => const ImportPage()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final view = platform.views.single;
    final visible = find.byType(InAppWebView);
    final mounted = find.byType(InAppWebView, skipOffstage: false);
    expect(visible, findsNothing);
    expect(mounted, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-open-school-page')));
    await tester.pump();
    expect(visible, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-hide-school-page')));
    await tester.pump();
    expect(visible, findsNothing);
    expect(platform.views.single, same(view));

    await tester.binding.handlePopRoute();
    await tester.pump();
    view.visit(_school);
    final accepted = await view.params.onCreateWindow!(
      view.web,
      CreateWindowAction(
        request: URLRequest(url: WebUri(_school)),
        isForMainFrame: true,
        hasGesture: true,
        windowId: 1,
      ),
    );
    expect(accepted, isFalse);
    await tester.pump(const Duration(milliseconds: 16));
    expect(mounted, findsOneWidget);
    expect(visible, findsNothing);
    await tester.pumpAndSettle();
    expect(mounted, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test(
    'only the exact saved semester or confirmed school date supplies a Monday',
    () {
      final saved = ScheduleData(
        courses: [
          sample(termStart: '2026-09-14'),
          sample(id: 'other', term: '2027-2028-1', termStart: '2027-09-06'),
        ],
      );
      expect(
        defaultImportTerm(saved, '2026-2027-1')?.$2,
        DateTime(2026, 9, 14),
      );
      expect(defaultImportTerm(saved, '2027-2028-1')?.$2, DateTime(2027, 9, 6));
      expect(
        defaultImportTerm(const ScheduleData(), '2026-2027-1')?.$2,
        DateTime(2026, 9, 7),
      );
      expect(defaultImportTerm(saved, ''), isNull);
      expect(defaultImportTerm(saved, '2027-2028-2'), isNull);
    },
  );

  testWidgets(
    'a replaced document is polled again but cannot supply DOM rows',
    (tester) async {
      final f = await _Fixture.open();
      f.evaluate = () async => throw const ImportDocumentChanged();
      await f.flow.start();
      expect(f.flow.running, isTrue);
      f.evaluate = () async => _clicked;
      await tester.pump(ImportPolicy.navigationPoll);
      expect(f.flow.waitingFile, isTrue);
      f.evaluate = () async => throw const ImportDocumentChanged();
      await f.flow.extract();
      expect(f.flow.running || f.flow.busy, isFalse);
      expect(f.adapter.calls, isEmpty);
      expect(f.repo.value, same(f.saved));
    },
  );

  testWidgets(
    'navigation polls at the configured interval and stops at the limit',
    (tester) async {
      final f = await _Fixture.open();
      f.evaluate = () async => {'state': 'waiting'};
      await f.flow.start();
      await f.flow.start();
      expect(f.polls, 1);
      for (var i = 0; i < ImportPolicy.maxNavigationSteps; i++) {
        await tester.pump(ImportPolicy.navigationPoll);
      }
      expect(f.polls, ImportPolicy.maxNavigationSteps);
      expect(f.flow.running, isFalse);
      expect(f.popups, [true, false]);
      expect(f.adapter.calls, isEmpty);
    },
  );

  test(
    'an early XLS callback waits for the clicked semester and saves once',
    () async {
      final f = await _Fixture.open();
      final script = Completer<Map<String, dynamic>>();
      final evaluating = Completer<void>();
      f.evaluate = () {
        evaluating.complete();
        return script.future;
      };
      final start = f.flow.start();
      await evaluating.future;
      final one = f.flow.download(_export, '');
      final two = f.flow.download(_export, '');
      expect(f.adapter.calls, isEmpty);
      script.complete(_clicked);
      await Future.wait([start, one, two]);
      expect(f.adapter.calls, [
        'xls:2026-2027-1',
        'validate:2026-2027-1:2026-09-07',
      ]);
      expect(f.prompts, isEmpty);
      expect(f.imported, ['2026-2027-1']);
      expect(f.repo.value.courses.single.id, 'new');
      expect(f.repo.value.summary, contains('官方 Excel导入'));
      expect(f.repo.value.summary, contains('合并 1 项完全重复'));
    },
  );

  test(
    'cancel invalidates a pending navigation and its early export before restart',
    () async {
      final f = await _Fixture.open();
      final entered = Completer<void>();
      final stale = Completer<Map<String, dynamic>>();
      f.evaluate = () {
        entered.complete();
        return stale.future;
      };
      final first = f.flow.start();
      await entered.future;
      final late = f.flow.download(_export, '');
      await f.flow.cancel();
      await late;
      f.evaluate = () async => {'state': 'ambiguous'};
      await f.flow.start();
      stale.complete(_clicked);
      await first;
      expect(f.flow.running, isFalse);
      expect(f.flow.status, contains('无法唯一确认'));
      expect(f.adapter.calls, isEmpty);
    },
  );

  test('manual export requires a fresh gesture and a school address', () async {
    final f = await _Fixture.open();
    await f.flow.start();
    await f.flow.cancel();
    f.flow.manualExportGesture();
    await f.flow.download('https://example.invalid/a.xls', '');
    expect(f.adapter.calls, isEmpty);
    await f.flow.download(_export, '');
    await f.flow.download(_export, '');
    expect(f.adapter.calls, ['xls:']);
    expect(f.prompts, ['']);
    expect(f.repo.value, same(f.saved));
  });

  test(
    'authentication only opens login, no polling or automatic fallback',
    () async {
      final f = await _Fixture.open();
      f.login = true;
      await f.flow.start();
      await f.flow.extract();
      expect(f.logins, 2);
      expect(f.polls, 2);
      expect(f.flow.running || f.flow.busy, isFalse);
      expect(f.adapter.calls, isEmpty);
    },
  );

  test(
    'DOM needs full coverage, a table and explicit confirmation for a new term',
    () async {
      final f = await _Fixture.open();
      f.evaluate = () async => {'full': false, 'refreshing': true};
      await f.flow.extract();
      expect(f.flow.status, contains('仍在刷新'));
      f.evaluate = () async => _full;
      f.choice = null;
      await f.flow.extract();
      expect(f.adapter.calls, isEmpty);
      f.choice = 1;
      await f.flow.extract();
      expect(f.prompts, ['2027-2028-1']);
      expect(f.adapter.calls, ['dom:2']);
      expect(f.repo.value, same(f.saved));
      f.answer = ('2027-2028-1', DateTime(2027, 9, 6));
      await f.flow.extract();
      expect(f.adapter.calls.last, 'validate:2027-2028-1:2027-09-06');
      expect(f.repo.value.courses.map((c) => c.id), ['synthetic-1', 'new']);
      expect(f.repo.value.summary, contains('无课表课程'));
      expect(f.imported, ['2027-2028-1']);
    },
  );

  for (final failure in ['cancel', 'validation', 'storage']) {
    test(
      '$failure during XLS processing retains persisted and published courses',
      () async {
        final f = await _Fixture.open();
        final gate = f.adapter.validating = Completer<void>();
        await f.flow.start();
        final read = f.flow.download(_export, '');
        await Future<void>.delayed(Duration.zero);
        expect(f.adapter.calls.last, startsWith('validate:'));
        if (failure == 'cancel') await f.flow.cancel('已取消');
        f.repo.fail = failure == 'storage';
        if (failure == 'validation') {
          gate.completeError(const FormatException());
        } else {
          gate.complete();
        }
        await read;
        expect(f.repo.value, same(f.saved));
        expect(f.container.read(scheduleProvider).requireValue, same(f.saved));
        expect(f.imported, isEmpty);
        expect(f.flow.busy, isFalse);
        expect(f.flow.status, contains(failure == 'cancel' ? '已取消' : '旧课表未改动'));
      },
    );
  }

  for (final stop in ['pause', 'logout', 'timeout', 'authentication']) {
    testWidgets('late export is ignored after $stop', (tester) async {
      final platform = CampusLoginTestPlatform();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      final calls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SchoolAdapter.channel, (call) async {
        calls.add(call.method);
        throw PlatformException(code: 'unexpected');
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SchoolAdapter.channel, null),
      );
      final saved = ScheduleData(courses: [sample()]);
      final repo = MemoryRepository(saved);
      rootBundle.evict(AppAssets.exportNavigation);
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        final name = utf8.decode(
          message!.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ),
        );
        return name == AppAssets.exportNavigation
            ? ByteData.sublistView(utf8.encode('synthetic navigation'))
            : null;
      });
      addTearDown(() {
        rootBundle.evict(AppAssets.exportNavigation);
        messenger.setMockMessageHandler('flutter/assets', null);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(home: ImportPage()),
        ),
      );
      await tester.pump();
      final view = platform.views.single;
      view.visit(_school);
      view.controller.execute = (_) => {
        'state': 'exportClicked',
        'semester': '2026-2027-1',
      };
      await tester.pump();
      await tester.tap(find.text('自动导入'));
      await tester.pump();
      await tester.pump();
      expect(find.text('已触发学校官方导出，正在等待文件。'), findsOneWidget);
      switch (stop) {
        case 'pause':
          await tester.tap(find.text('暂停导入'));
        case 'logout':
          invalidateSchoolSession();
        case 'timeout':
          await tester.pump(ImportPolicy.exportWait);
        case 'authentication':
          view.visit('https://cas.bucm.edu.cn/cas/login');
      }
      await tester.pump();
      view.params.onDownloadStartRequest!(
        view.web,
        DownloadStartRequest(url: WebUri(_export), contentLength: 0),
      );
      await tester.pump();
      expect(calls, isEmpty);
      expect(repo.value, same(saved));
      expect(find.text('暂停导入'), findsNothing);
      if (stop == 'pause') {
        await tester.tap(find.byKey(const ValueKey('import-open-school-page')));
        await tester.pump();
        await tester.tapAt(tester.getCenter(find.byType(InAppWebView)));
        view.params.onDownloadStartRequest!(
          view.web,
          DownloadStartRequest(url: WebUri(_export), contentLength: 0),
        );
        await tester.pump();
        expect(calls, ['download']);
        expect(repo.value, same(saved));
      }
      await tester.pumpWidget(const SizedBox());
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
