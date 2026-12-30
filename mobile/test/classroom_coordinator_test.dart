import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/classroom_connection_coordinator.dart';
import 'package:campus_schedule/application/classroom_course_controller.dart';
import 'package:campus_schedule/application/classroom_import_coordinator.dart';
import 'package:campus_schedule/config/classroom_limits.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/classroom_access.dart';
import 'package:campus_schedule/platform/classroom_api_reader.dart';
import 'package:campus_schedule/platform/classroom_read_progress.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:campus_schedule/platform/test_diagnostics.dart';
import 'classroom_name_merge_test.dart' show source, single, local;

class GuardedLibrary extends ClassroomLibrary {
  ClassroomArchive value = single('old');
  int epoch = 0, saves = 0;
  bool fail = false;
  Completer<void>? pending;
  @override
  int get revision => epoch;
  @override
  Future<void> save(
    Course course,
    ClassroomArchive archive, {
    required int revision,
  }) async {
    if (pending != null) await pending!.future;
    if (fail) throw StateError('synthetic write failure');
    if (revision != epoch) return;
    value = archive;
    saves++;
  }
}

void main() {
  RecordingPage page(int index, {bool published = true}) {
    final json = single('a').pages.single.toJson();
    final record = (json['records'] as List).single as Map;
    record['id'] = 'record-$index';
    record['published'] = published;
    return RecordingPage.fromJson(
      json
        ..['page'] = index
        ..['pageSize'] = 1
        ..['total'] = 2,
    );
  }

  test(
    'DOM source pages must be complete before a single group save',
    () async {
      final library = GuardedLibrary();
      final coordinator = ClassroomImportCoordinator(library: library);
      Future<ClassroomImportStep?> start() => coordinator.startGroup(
        matches: [source('a'), source('b')],
        active: () => true,
      );
      expect((await start() as ReadSource).course.id, 'a');
      expect((coordinator.acceptPage(page(2)) as ReadSourcePage).page, 1);
      expect((coordinator.acceptPage(page(1)) as ReadSourcePage).page, 2);
      expect(coordinator.acceptPage(page(2)), isA<ReopenCatalog>());
      expect((await start() as ReadSource).course.id, 'b');
      expect(library.saves, 0);
      expect(
        coordinator.acceptPage(single('b').pages.single),
        isA<SaveSourceGroup>(),
      );
      expect(await coordinator.commit(local, active: () => false), isNull);
      expect(library.saves, 0);
      final archive = await coordinator.commit(local);
      expect(archive!.pages.map((p) => (p.course.id, p.page)), [
        ('a', 1),
        ('a', 2),
        ('b', 1),
      ]);
      expect(library.saves, 1);
    },
  );

  test('selection keeps its page and login budget across reconnects', () async {
    final controller = ClassroomCourseController();
    addTearDown(controller.dispose);
    final archive = ClassroomArchive([page(1), page(2)], DateTime.utc(2026));
    final record = archive.pages.last.records.single;
    ClassroomPlaybackStep? select() => controller.select(
      record: record,
      courseId: 'a',
      semester: local.semester,
      archive: archive,
      displayed: archive.pages.first,
    );
    controller.setDocument(source('a'), 1);
    expect(select(), ClassroomPlaybackStep.changePage);
    final first = controller.pending!;
    expect(first.source.page, 2);
    expect(first.resolve(page(1)), isNull);
    expect(first.resolve(page(2, published: false)), isNull);
    expect(first.resolve(page(2))!.id, record.id);
    expect(controller.claimPlaybackLogin(first), isTrue);
    controller.reconnect();
    expect(controller.pending, same(first));
    expect(controller.claimPlaybackLogin(first), isFalse);
    expect(select(), ClassroomPlaybackStep.selectSource);
    final second = controller.pending!;
    expect(controller.current(first), isFalse);
    expect(controller.claimPlaybackLogin(first), isFalse);
    expect(controller.claimPlaybackLogin(second), isTrue);
    invalidateSchoolSession();
    expect(controller.current(second), isFalse);
    expect(controller.pending, isNull);
    expect(controller.claimPlaybackLogin(second), isFalse);
  });

  test(
    'one directory attempt per connection and no overlapping routes',
    () async {
      final controller = ClassroomCourseController();
      expect(controller.claimDirectoryLogin(), isTrue);
      final gate = Completer<bool>();
      final first = controller.login(() => gate.future);
      expect(await controller.login(() => fail('duplicate login')), isFalse);
      gate.complete(false);
      expect(await first, isFalse);
      controller.connection.advance();
      expect(controller.claimDirectoryLogin(), isFalse);
      controller.reconnect();
      expect(controller.claimDirectoryLogin(), isTrue);
      await expectLater(
        controller.login(() async => throw StateError('synthetic')),
        throwsStateError,
      );
      expect(controller.loginOpen, isFalse);
      controller.dispose();
      expect(controller.claimDirectoryLogin(), isFalse);
      expect(await controller.login(() => fail('disposed')), isFalse);
    },
  );

  test(
    'late automatic route cannot replace a newer explicit selection',
    () async {
      final reply = Completer<AccessProbe>();
      final connection = ClassroomConnectionCoordinator(
        probe: (_) => reply.future,
      );
      addTearDown(connection.dispose);
      final old = connection.select(
        ClassroomAccess.automatic,
        ticket: connection.advance(),
      );
      final current = await connection.select(
        ClassroomAccess.vpn,
        ticket: connection.advance(),
      );
      reply.complete(const AccessProbe(ProbeState.available));
      expect(await old, isNull);
      expect(current!.mode, ClassroomAccess.vpn);
    },
  );

  test('reachable official authentication keeps direct access', () async {
    final probes = <String>[];
    final connection = ClassroomConnectionCoordinator(
      probe: (url) async {
        probes.add(url);
        return const AccessProbe(ProbeState.authentication);
      },
    );
    addTearDown(connection.dispose);
    final decision = await connection.select(
      ClassroomAccess.automatic,
      ticket: connection.advance(),
    );
    expect(decision!.mode, ClassroomAccess.direct);
    expect(decision.url, 'https://qhz.bucm.edu.cn/cc/');
    expect(probes, ['https://qhz.bucm.edu.cn/cc/']);
  });

  testWidgets('a replaced document cannot unlock or reschedule its successor', (
    tester,
  ) async {
    final diagnostics = TestDiagnostics(enabled: true);
    final connection = ClassroomConnectionCoordinator(diagnostics: diagnostics);
    addTearDown(connection.dispose);
    final old = Completer<void>();
    final active = Completer<void>();
    final oldRead = connection.inspectOnce(() => old.future);
    connection.schedulePoll(null, () => fail('old poll'));
    connection.advance();
    final newRead = connection.inspectOnce(() => active.future);
    old.complete();
    await oldRead;
    await connection.inspectOnce(() async => fail('concurrent read'));
    var polls = 0;
    connection.schedulePoll(null, () => polls++);
    await tester.pump(ClassroomLimits.dataPoll);
    expect(polls, 0);
    active.complete();
    await newRead;
    await tester.pump(ClassroomLimits.dataPoll);
    expect(polls, 1);
    expect(diagnostics.events.single['event'], 'inspectionFinished');
    expect(
      diagnostics.events.single.keys,
      unorderedEquals(['timeUtc', 'event', 'elapsedMs', 'count']),
    );
  });

  test(
    'explicit direct uses the verified /cc/ entry without probing',
    () async {
      final probes = <String>[];
      final connection = ClassroomConnectionCoordinator(
        probe: (url) async {
          probes.add(url);
          return const AccessProbe(ProbeState.unavailable);
        },
      );
      addTearDown(connection.dispose);
      final direct = await connection.select(
        ClassroomAccess.direct,
        ticket: connection.advance(),
      );
      final vpn = await connection.select(
        ClassroomAccess.vpn,
        ticket: connection.advance(),
      );
      expect(direct, isNotNull);
      expect(direct!.mode, ClassroomAccess.direct);
      expect(direct.url, 'https://qhz.bucm.edu.cn/cc/');
      expect(direct.url, isNot('https://i.bucm.edu.cn/tp_nup/'));
      expect(vpn!.mode, ClassroomAccess.vpn);
      expect(vpn.url, 'https://webvpn.bucm.edu.cn/');
      expect(probes, isEmpty);
    },
  );

  testWidgets('replacing and disposing polls cancels stale callbacks', (
    tester,
  ) async {
    final connection = ClassroomConnectionCoordinator();
    var reads = 0;
    connection.schedulePoll(
      ClassroomReadStage.authentication,
      () => reads += 10,
    );
    connection.schedulePoll(null, () => reads++);
    await tester.pump(ClassroomLimits.dataPoll);
    expect(reads, 1);
    connection.schedulePoll(ClassroomReadStage.authentication, () => reads++);
    connection.dispose();
    await tester.pump(ClassroomLimits.authenticationPoll);
    expect(reads, 1);
    expect(connection.current(connection.generation), isFalse);
  });

  test('partial source group and failed save keep previous archive', () async {
    final library = GuardedLibrary();
    final coordinator = ClassroomImportCoordinator(library: library);
    coordinator.collection.prepare([source('a'), source('b')]);
    coordinator.collection.addPage(
      single('a').pages.single,
      DateTime.utc(2026),
    );
    await expectLater(coordinator.commit(local), throwsFormatException);
    expect(library.saves, 0);
    coordinator.collection.addPage(
      single('b').pages.single,
      DateTime.utc(2026),
    );
    library.fail = true;
    await expectLater(coordinator.commit(local), throwsStateError);
    expect(library.value.course.id, 'old');
    library.fail = false;
    final saved = await coordinator.commit(local);
    expect(saved!.courses.map((course) => course.id), ['a', 'b']);
    expect(library.saves, 1);
  });

  test('account revision invalidates a pending group commit', () async {
    final library = GuardedLibrary()..pending = Completer<void>();
    final coordinator = ClassroomImportCoordinator(library: library);
    coordinator.collection.prepare([source('a')]);
    coordinator.collection.addPage(
      single('a').pages.single,
      DateTime.utc(2026),
    );
    final result = coordinator.commit(local);
    library.epoch++;
    library.pending!.complete();
    await expectLater(result, throwsFormatException);
    expect(library.saves, 0);
    expect(library.value.course.id, 'old');
  });

  test(
    'direct transport unsupported or cancelled leaves collection untouched',
    () async {
      final coordinator = ClassroomImportCoordinator(library: GuardedLibrary());
      coordinator.collection.prepare([source('a')]);
      final commands = <String>[];
      final result = await coordinator.readDirect(
        semester: local.semester,
        courses: [source('a')],
        active: () => true,
        call: (command) async {
          commands.add(command['action'] as String);
          return {'state': 'unsupported'};
        },
      );
      expect(result, DirectoryCollectionResult.unsupported);
      expect(commands, ['catalog', 'cancel']);
      await expectLater(
        coordinator.readDirect(
          semester: local.semester,
          courses: [source('a')],
          active: () => false,
          call: (_) async => {},
        ),
        throwsA(
          isA<ClassroomApiFailure>().having(
            (e) => e.state,
            'state',
            'cancelled',
          ),
        ),
      );
      expect(coordinator.collection.completed, isEmpty);
    },
  );
}
