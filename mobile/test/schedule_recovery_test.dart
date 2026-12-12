import 'dart:convert';
import 'dart:io';
import 'package:campus_schedule/config/storage_policy.dart';
import 'package:flutter/material.dart';
import 'ui_test.dart' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/data/schedule_repository.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/application/schedule_controller.dart';
import 'support/sample_course.dart';
import 'support/memory_schedule_repository.dart';

class RecoveryMemory extends MemoryRepository
    implements RecoverableScheduleRepository {
  RecoveryMemory() : super(ScheduleData(courses: [sample()]));
  bool broken = true;
  @override
  Future<ScheduleData> load() async {
    if (broken) throw const FormatException('synthetic damaged primary');
    return value;
  }

  @override
  Future<ScheduleData?> loadBackup() async => value;
  @override
  Future<ScheduleData> restoreBackup() async {
    broken = false;
    return value;
  }

  @override
  Future<void> clearStored() async {
    value = const ScheduleData();
    broken = false;
  }
}

void main() {
  testWidgets(
    'reimport is primary; backup in more actions restores usable app',
    (tester) async {
      final repo = RecoveryMemory();
      await tester.pumpWidget(ui.app(repo));
      await tester.pumpAndSettle();
      expect(find.text('重新导入'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('today-settings-button')));
      await tester.pumpAndSettle();
      expect(find.text('外观设置'), findsOneWidget);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('今日').last);
      await tester.pumpAndSettle();
      expect(find.text('恢复备份'), findsNothing);
      await tester.tap(find.text('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复备份'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.text('重新导入'), findsNothing);
      expect(repo.broken, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('failed replacement retains primary and valid backup', () async {
    final dir = await Directory.systemTemp.createTemp('synthetic-recovery-');
    addTearDown(() => dir.delete(recursive: true));
    final repo = FileScheduleRepository(directory: dir);
    await repo.save(ScheduleData(courses: [sample()]));
    final file = File('${dir.path}/schedule-v1.json');
    final original = await file.readAsString();
    await Directory('${file.path}.pending').create();
    await expectLater(
      repo.save(ScheduleData(courses: [sample(id: 'new')])),
      throwsA(isA<FileSystemException>()),
    );
    expect(await file.readAsString(), original);
    expect((await repo.loadBackup())!.courses.single.id, 'synthetic-1');
  });

  test(
    'large legacy schedule preserves exact backup bytes through recovery',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'synthetic-large-recovery-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final repo = FileScheduleRepository(directory: dir);
      final course = sample();
      final data = ScheduleData(
        courses: [course],
        summary: '多学期合成导入说明\n' * 6000,
      );
      final primary = File('${dir.path}/${StoragePolicy.scheduleFile}');
      final legacy = jsonEncode(data.toJson()..['schema'] = 1);
      final legacyBytes = utf8.encode('\uFEFF \r\n$legacy\r\n\t');
      final backup = File('${primary.path}.backup');
      await primary.writeAsBytes(legacyBytes);
      expect(
        await primary.length(),
        greaterThan(StoragePolicy.jsonIsolateThresholdBytes),
      );
      expect((await repo.load()).summary, data.summary);
      await repo.save(data);
      expect((await repo.load()).toJson(), data.toJson());
      expect(await backup.readAsBytes(), legacyBytes);

      final invalid = '${legacy.substring(0, legacy.length - 1)}?';
      await primary.writeAsString(invalid);
      await expectLater(repo.load(), throwsFormatException);
      expect((await repo.restoreBackup()).toJson(), data.toJson());
      expect(await backup.readAsBytes(), legacyBytes);
      final damaged = (await dir.list().toList()).whereType<File>().singleWhere(
        (file) => file.uri.pathSegments.last.startsWith(
          '${StoragePolicy.scheduleFile}.damaged-',
        ),
      );
      expect(await damaged.readAsString(), invalid);
    },
  );

  test(
    'damaged primary remains preserved; validated backup restores and explicit clear removes copies',
    () async {
      final dir = await Directory.systemTemp.createTemp('synthetic-recovery-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = FileScheduleRepository(directory: dir);
      await repo.save(ScheduleData(courses: [sample()]));
      await repo.save(ScheduleData(courses: [sample(id: 'second')]));
      expect((await repo.loadBackup())!.courses.single.id, 'synthetic-1');
      final primary = File('${dir.path}/schedule-v1.json');
      await primary.writeAsString('synthetic damaged input');
      await expectLater(repo.load(), throwsFormatException);
      expect((await repo.restoreBackup()).courses.single.id, 'synthetic-1');
      final damaged = (await dir.list().toList())
          .whereType<File>()
          .where((f) => f.path.contains('.damaged-'))
          .single;
      expect(await damaged.readAsString(), 'synthetic damaged input');
      await repo.clearStored();
      expect((await repo.load()).courses, isEmpty);
      expect(await repo.loadBackup(), isNull);
      expect((await dir.list().toList()).length, 1);
    },
  );

  test(
    'invalid backup cannot replace unreadable primary; explicit recovery import can',
    () async {
      final dir = await Directory.systemTemp.createTemp('synthetic-recovery-');
      addTearDown(() => dir.delete(recursive: true));
      final primary = File('${dir.path}/schedule-v1.json');
      await primary.writeAsString('damaged synthetic');
      await File('${primary.path}.backup').writeAsString('invalid backup');
      final repo = FileScheduleRepository(directory: dir);
      await expectLater(repo.restoreBackup(), throwsFormatException);
      expect(await primary.readAsString(), 'damaged synthetic');
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(scheduleProvider.future),
        throwsFormatException,
      );
      expect(
        container
            .read(scheduleProvider.notifier)
            .importBaseline(recoverUnreadable: true)
            .courses,
        isEmpty,
      );
      expect(
        () => container.read(scheduleProvider.notifier).importBaseline(),
        throwsStateError,
      );
      await expectLater(
        container.read(scheduleProvider.notifier).importBatch([
          sample(),
        ], 'synthetic'),
        throwsStateError,
      );
      await container
          .read(scheduleProvider.notifier)
          .importBatch([sample()], 'synthetic', recoverUnreadable: true);
      expect(
        container.read(scheduleProvider).requireValue.courses.single.id,
        'synthetic-1',
      );
      expect((await repo.load()).courses.length, 1);
    },
  );

  test('4200 门大课表 Isolate 读写、备份精确保存与损坏恢复', () async {
    final dir = await Directory.systemTemp.createTemp(
      'synthetic-4200-recovery-',
    );
    addTearDown(() => dir.delete(recursive: true));
    final repo = FileScheduleRepository(directory: dir);
    const count = 4200;
    final courses = [
      for (var i = 0; i < count; i++)
        sample(
          id: 'bulk-$i',
          name: '合成课程${i.toString().padLeft(4, '0')}',
          teacher: '示例教师${i % 31}',
          place: '示例教学楼${i % 47}',
          day: (i % 7) + 1,
          weeks: '1-16',
        ),
    ];
    final data = ScheduleData(courses: courses);
    await repo.save(data);
    final primary = File('${dir.path}/${StoragePolicy.scheduleFile}');
    expect(
      await primary.length(),
      greaterThan(StoragePolicy.jsonIsolateThresholdBytes),
    );

    final loaded = await repo.load();
    expect(loaded.courses.length, count);
    for (final index in [0, count ~/ 2, count - 1]) {
      expect(loaded.courses[index].toJson(), courses[index].toJson());
    }
    expect(loaded.toJson(), data.toJson());

    final firstBytes = await primary.readAsBytes();
    final changed = [...courses];
    changed[1000] = Course.fromJson(
      courses[1000].toJson()..['name'] = '改名课程1000',
    );
    await repo.save(ScheduleData(courses: changed));
    final backup = File('${primary.path}.backup');
    expect(await backup.readAsBytes(), firstBytes);
    final previous = await repo.loadBackup();
    expect(previous!.courses.length, count);
    expect(previous.courses[1000].name, '合成课程1000');
    expect((await repo.load()).courses[1000].name, '改名课程1000');

    const corrupt = 'synthetic damaged 4200 primary';
    await primary.writeAsString(corrupt);
    await expectLater(repo.load(), throwsFormatException);
    final restored = await repo.restoreBackup();
    expect(restored.courses.length, count);
    expect(restored.courses[1000].name, '合成课程1000');
    final damaged = (await dir.list().toList())
        .whereType<File>()
        .where((file) => file.path.contains('.damaged-'))
        .single;
    expect(await damaged.readAsString(), corrupt);
  });
}
