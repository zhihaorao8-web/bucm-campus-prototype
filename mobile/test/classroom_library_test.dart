import 'dart:io';
import 'dart:convert';
import 'package:campus_schedule/config/storage_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/data/classroom_library.dart';
import 'package:campus_schedule/domain/classroom.dart';
import 'package:campus_schedule/domain/schedule.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/application/school_session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:campus_schedule/ui/classroom/classroom_course_page.dart';
import 'support/sample_course.dart';
import 'support/memory_classroom_library.dart';
import 'support/memory_appearance.dart';

enum _BulkMode { playable, unpublished }

class _ClearOnSerializeArchive extends ClassroomArchive {
  _ClearOnSerializeArchive(ClassroomArchive archive, this._clear)
    : super(archive.pages, archive.importedAt);

  final Future<void> Function() _clear;
  Future<void>? clearFuture;

  @override
  Map<String, Object?> toJson() {
    clearFuture ??= _clear();
    return super.toJson();
  }
}

void main() {
  late Directory directory;
  late ClassroomLibrary library;
  final local = Course.fromJson(sample().toJson()..['dataSource'] = 'school');
  RecordingPage page(
    int index, {
    int total = 3,
    String course = 'school-synthetic',
    List<int>? ids,
  }) => RecordingPage.fromJson({
    'course': {
      'id': course,
      'name': local.name,
      'teacher': '示例教师',
      'code': 'S1',
      'group': '合成班',
      'semester': local.semester,
      'token': 'NEVER_EXPORT',
    },
    'page': index,
    'pageSize': 2,
    'total': total,
    'records': (ids ?? (index == 1 ? [1, 2] : [3]))
        .map(
          (id) => {
            'id': 'synthetic-$id',
            'label': '示例录播$id',
            'date': '2026-10-01',
            'place': '示例教室',
            'published': true,
            'mediaUrl': 'NEVER_EXPORT',
          },
        )
        .toList(),
  });
  ClassroomArchive archive() =>
      ClassroomArchive([page(1), page(2)], DateTime.utc(2031, 1, 1));
  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'synthetic-classroom-library-',
    );
    library = ClassroomLibrary(directory: directory);
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });
  test('native logout failure cannot restore a cleared catalog', () async {
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var attempts = 0;
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
      _,
    ) async {
      if (++attempts == 1) throw PlatformException(code: 'CREDENTIAL_CLEAR');
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, null);
    });
    final session = ProviderContainer.test().read(
      schoolSessionControllerProvider,
    );
    final shared = ClassroomLibrary.shared;
    final revision = shared.revision;
    final catalog = ClassroomArchive.merge([archive()], DateTime.utc(2031));
    await shared.save(local, catalog, revision: revision);
    expect(await shared.lookup(local), isNotNull);
    await expectLater(
      session.clearSession(),
      throwsA(isA<SessionClearFailure>()),
    );
    await shared.save(local, catalog, revision: revision);
    expect(await shared.lookup(local), isNull);
    expect(
      await File('${directory.path}/${StoragePolicy.libraryFile}').exists(),
      isFalse,
    );
    await session.clearSession();
    expect(attempts, 2);
    expect(await shared.lookup(local), isNull);
  });
  test(
    'retired associations are ignored and removed only on explicit clear',
    () async {
      final obsolete = File('${directory.path}/classroom-links-v1.json');
      final pending = File('${obsolete.path}.pending');
      final schedule = File('${directory.path}/schedule-v1.json');
      final appearance = File('${directory.path}/appearance-v1.json');
      await obsolete.writeAsString('synthetic unreadable legacy association');
      await pending.writeAsString('synthetic obsolete pending');
      await schedule.writeAsString('synthetic schedule preserved');
      await appearance.writeAsString('synthetic preferences preserved');
      expect(await library.lookup(local), isNull);
      expect(await obsolete.exists(), isTrue);
      await library.clear();
      expect(await obsolete.exists(), isFalse);
      expect(await pending.exists(), isFalse);
      expect(await schedule.readAsString(), 'synthetic schedule preserved');
      expect(
        await appearance.readAsString(),
        'synthetic preferences preserved',
      );
      await library.clear();
    },
  );
  test(
    'legacy full-width keys remain readable and display original school titles',
    () async {
      final oldLocal = Course.fromJson(local.toJson()..['name'] = '合成课程Ⅱ（方向甲）');
      final data = page(1, total: 1, ids: [1]).toJson();
      (data['course'] as Map)['name'] = oldLocal.name;
      final oldArchive = ClassroomArchive([
        RecordingPage.fromJson(data),
      ], DateTime.utc(2031));
      final oldKey = jsonEncode([
        oldLocal.semester,
        oldLocal.id,
        oldLocal.name,
      ]);
      await File('${directory.path}/classroom-library-v1.json').writeAsString(
        jsonEncode({
          'schema': 1,
          'courses': {oldKey: oldArchive.toJson()},
        }),
      );
      expect(ClassroomLibrary.key(oldLocal), oldKey);
      expect((await library.lookup(oldLocal))?.course.name, oldLocal.name);
      final halfLocal = Course.fromJson(
        oldLocal.toJson()..['name'] = '合成课程Ⅱ(方向甲)',
      );
      await library.save(
        halfLocal,
        ClassroomArchive.merge([oldArchive], DateTime.utc(2031)),
        revision: library.revision,
      );
      expect((await library.lookup(halfLocal))?.course.name, oldLocal.name);
      expect((await library.availability([oldLocal, halfLocal])).length, 2);
    },
  );
  test(
    'local availability distinguishes unknown, empty, unpublished and playable, clearing invalidates badges',
    () async {
      expect(await library.availability([local]), isEmpty);
      var notifications = 0;
      library.changes.addListener(() => notifications++);
      await library.save(
        local,
        ClassroomArchive.merge([archive()], DateTime.utc(2031)),
        revision: library.revision,
      );
      final renamedId = Course.fromJson(
        local.toJson()..['id'] = 'new-local-id',
      );
      final unrelated = Course.fromJson(
        local.toJson()
          ..['id'] = 'other'
          ..['name'] = '其他课程',
      );
      final available = await library.availability([
        local,
        renamedId,
        unrelated,
      ]);
      expect(
        available[ClassroomLibrary.key(local)],
        RecordingAvailability.available,
      );
      expect(
        available[ClassroomLibrary.key(renamedId)],
        RecordingAvailability.available,
      );
      expect(available.containsKey(ClassroomLibrary.key(unrelated)), isFalse);
      final privatePage = page(1, total: 1, ids: [1]).toJson();
      for (final record in privatePage['records'] as List) {
        (record as Map)['published'] = false;
      }
      await library.save(
        local,
        ClassroomArchive([
          RecordingPage.fromJson(privatePage),
        ], DateTime.utc(2031)),
        revision: library.revision,
      );
      expect(
        (await library.availability([local]))[ClassroomLibrary.key(local)],
        RecordingAvailability.unpublished,
      );
      await library.save(
        local,
        ClassroomArchive([page(1, total: 0, ids: [])], DateTime.utc(2031)),
        revision: library.revision,
      );
      expect(
        (await library.availability([local]))[ClassroomLibrary.key(local)],
        RecordingAvailability.empty,
      );
      await library.clear();
      expect(await library.availability([local]), isEmpty);
      expect(notifications, 4);
    },
  );

  test('完整分页可跨实例读取，页码与录播ID映射保留，只持久化白名单字段', () async {
    await library.save(local, archive(), revision: library.revision);
    final restored = await ClassroomLibrary(directory: directory).lookup(local);
    expect(restored!.total, 3);
    expect(restored.pages.length, 2);
    expect(restored.sourcePage('school-synthetic', 'synthetic-3')?.page, 2);
    expect(restored.sourcePage('school-synthetic', 'missing'), isNull);
    final raw = await File(
      '${directory.path}/classroom-library-v1.json',
    ).readAsString();
    expect(raw, isNot(contains('NEVER_EXPORT')));
    expect(raw, isNot(contains('mediaUrl')));
  });
  test(
    'large legacy archive retains complete pages and account isolation',
    () async {
      const pages = 64;
      final large = ClassroomArchive([
        for (var i = 1; i <= pages; i++)
          RecordingPage.fromJson(
            page(i, total: pages * 2, ids: [i * 2 - 1, i * 2]).toJson()..update(
              'records',
              (records) => [
                for (final record in records as List)
                  {...record as Map, 'label': '合成' * 200},
              ],
            ),
          ),
      ], DateTime.utc(2031));
      final file = File('${directory.path}/${StoragePolicy.libraryFile}');
      final other = Course.fromJson(
        local.toJson()..['id'] = 'other-source-slot',
      );
      final otherArchive = ClassroomArchive([
        page(1, total: 1, course: 'other-school', ids: [1]),
      ], DateTime.utc(2031));
      await file.writeAsString(
        jsonEncode({
          'schema': 1,
          'courses': {
            ClassroomLibrary.key(local): large.toJson(),
            ClassroomLibrary.key(other): otherArchive.toJson(),
          },
        }),
      );
      expect(
        await file.length(),
        greaterThan(StoragePolicy.jsonIsolateThresholdBytes),
      );
      expect((await library.lookup(local))?.toJson(), large.toJson());

      final revision = library.revision;
      final destination = Course.fromJson(local.toJson()..['id'] = 'new-slot');
      final refreshed = ClassroomArchive(large.pages, DateTime.utc(2032));
      await library.save(destination, refreshed, revision: revision);
      final saved = jsonDecode(await file.readAsString()) as Map;
      expect(saved['schema'], 2);
      final expected = refreshed.toJson();
      expect(saved['courses'], {
        ClassroomLibrary.key(local): expected,
        ClassroomLibrary.key(other): otherArchive.toJson(),
        ClassroomLibrary.key(destination): expected,
      });
      final reader = ClassroomLibrary(directory: directory);
      expect(
        (await reader.lookup(
          local,
        ))?.sourcePage('school-synthetic', 'synthetic-128')?.page,
        pages,
      );
      await library.clear();
      await library.save(local, large, revision: revision);
      expect(await file.exists(), isFalse);
      expect(await library.lookup(local), isNull);
    },
  );
  test('不完整、重复、课程改变或分页总数变化时不接受，已有目录不被改写', () async {
    await library.save(local, archive(), revision: library.revision);
    for (final pages in [
      [page(1)],
      [
        page(1),
        page(2, ids: [2]),
      ],
      [page(1), page(2, course: 'another')],
      [
        page(1),
        page(2, total: 4, ids: [3, 4]),
      ],
    ]) {
      expect(
        () => ClassroomArchive(pages, DateTime.now()),
        throwsFormatException,
      );
    }
    expect((await library.lookup(local))!.total, 3);
  });
  test('空课程可完整导入，单门移除保留其他课程，学期ID名称隔离', () async {
    final other = Course.fromJson(local.toJson()..['id'] = 'another');
    await library.save(local, archive(), revision: library.revision);
    final empty = ClassroomArchive([
      page(1, total: 0, ids: [], course: 'other-school'),
    ], DateTime.now());
    await library.save(other, empty, revision: library.revision);
    expect((await library.lookup(other))!.total, 0);
    expect(
      await library.lookup(
        Course.fromJson(local.toJson()..['semester'] = '2032-2033-1'),
      ),
      isNull,
    );
    expect(
      await library.lookup(Course.fromJson(local.toJson()..['name'] = '其他合成课')),
      isNull,
    );
    await library.remove(local);
    expect(await library.lookup(local), isNull);
    expect((await library.lookup(other))!.total, 0);
  });
  test('退出登录清理目录并拒绝旧导入迟到写回，新代次仍可导入', () async {
    final revision = library.revision;
    await library.save(local, archive(), revision: revision);
    await library.clear();
    await library.save(local, archive(), revision: revision);
    expect(await library.lookup(local), isNull);
    await library.save(local, archive(), revision: library.revision);
    expect((await library.lookup(local))!.total, 3);
  });
  test('损坏文件不会默默删除，合成示例和跨学期写入被拒绝', () async {
    await expectLater(
      library.save(
        Course.fromJson(local.toJson()..['dataSource'] = 'synthetic'),
        archive(),
        revision: library.revision,
      ),
      throwsFormatException,
    );
    await expectLater(
      library.save(
        Course.fromJson(local.toJson()..['semester'] = '2032-2033-1'),
        archive(),
        revision: library.revision,
      ),
      throwsFormatException,
    );
    final file = File('${directory.path}/classroom-library-v1.json');
    await file.writeAsString(jsonEncode({'schema': 99, 'courses': {}}));
    await expectLater(library.lookup(local), throwsFormatException);
    expect(await file.exists(), isTrue);
  });
  test('非匹配条目的录播损坏时拒绝整次写入且不通知', () async {
    final unrelated = Course.fromJson(
      local.toJson()..['id'] = 'unrelated-slot',
    );
    final invalid = ClassroomArchive([
      page(1, total: 1, course: 'other-school', ids: [1]),
    ], DateTime.utc(2031)).toJson();
    final invalidPage = (invalid['pages'] as List).single as Map;
    final invalidRecord = (invalidPage['records'] as List).single as Map;
    invalidRecord['published'] = 'invalid';
    final file = File('${directory.path}/${StoragePolicy.libraryFile}');
    final before = jsonEncode({
      'schema': 2,
      'courses': {
        ClassroomLibrary.key(local): archive().toJson(),
        ClassroomLibrary.key(unrelated): invalid,
      },
    });
    await file.writeAsString(before);
    final changes = library.changes.value;
    final refreshed = ClassroomArchive([
      page(1, total: 1, ids: [9]),
    ], DateTime.utc(2032));
    await expectLater(
      library.save(local, refreshed, revision: library.revision),
      throwsFormatException,
    );
    expect(await file.readAsString(), before);
    expect(library.changes.value, changes);
  });
  test('同一学校课程的多个课表项在单课刷新后共享新目录', () async {
    final other = Course.fromJson(local.toJson()..['id'] = 'second-slot');
    await library.save(local, archive(), revision: library.revision);
    await library.save(other, archive(), revision: library.revision);
    final refreshed = ClassroomArchive([
      page(1, total: 1, ids: [9]),
    ], DateTime.now());
    await library.save(local, refreshed, revision: library.revision);
    expect((await library.lookup(other))!.total, 1);
    expect(
      (await library.lookup(other))!.pages.first.records.single.id,
      'synthetic-9',
    );
  });
  test('队列中的导入在清除登录后不得重新写回旧目录', () async {
    final write = library.save(local, archive(), revision: library.revision);
    final clear = library.clear();
    await Future.wait([write, clear]);
    expect(await library.lookup(local), isNull);
  });
  test('导入读取旧目录后、原子提交前清除登录时放弃写入', () async {
    final revision = library.revision;
    final existing = archive();
    await library.save(local, existing, revision: revision);
    final file = File('${directory.path}/${StoragePolicy.libraryFile}');
    final pending = File('${file.path}.pending');
    expect(await file.exists(), isTrue);

    final beforeClear = library.changes.value;
    final notifications = <int>[];
    library.changes.addListener(() => notifications.add(library.changes.value));
    final interrupted = _ClearOnSerializeArchive(existing, library.clear);
    expect(interrupted.clearFuture, isNull);
    await library.save(local, interrupted, revision: revision);
    expect(interrupted.clearFuture, isNotNull);
    expect(library.revision, revision + 1);
    await interrupted.clearFuture!;

    expect(await file.exists(), isFalse);
    expect(await pending.exists(), isFalse);
    expect(notifications, [beforeClear + 1]);

    await library.save(local, existing, revision: revision);
    expect(await file.exists(), isFalse);
    expect(await pending.exists(), isFalse);
    expect(notifications, [beforeClear + 1]);
  });
  testWidgets('已导入课程直接显示列表和本地分页，不执行学校访问检测', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await library.save(local, archive(), revision: library.revision);
    });
    final restored = await tester.runAsync(() => library.lookup(local));
    var probes = 0;
    await tester.pumpWidget(
      appearanceScope(
        MaterialApp(
          home: ClassroomCoursePage(
            course: local,
            library: MemoryClassroomLibrary(restored),
            onDetails: (_) {},
            probe: (_) async {
              probes++;
              throw StateError('Must not connect');
            },
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pumpAndSettle();
    expect(
      find.text('更新于 ${schoolTimestamp(restored!.importedAt)}'),
      findsOneWidget,
    );
    expect(find.text('示例录播1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('示例录播1')).dy,
      lessThan(tester.getTopLeft(find.text('回放来源（1）')).dy),
    );
    await tester.ensureVisible(find.text('下一页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(find.text('示例录播3'), findsOneWidget);
    expect(probes, 0);
    await tester.pumpWidget(const SizedBox());
  });

  const bulkCourseCount = 60;
  const bulkPageSize = 10;
  const bulkPages = 10;
  const bulkTotal = bulkPageSize * bulkPages;

  Course bulkCourse(int index, {String? name}) => Course.fromJson(
    sample(
      id: 'bulk-$index',
      name: name ?? '合成课程${index.toString().padLeft(2, '0')}',
      teacher: '示例教师${index % 7}',
      place: '示例教学楼${index % 13}',
    ).toJson()..['dataSource'] = 'school',
  );

  Map<String, Object?> bulkPageJson(
    Course course, {
    required int page,
    required int total,
    required List<Map<String, Object?>> records,
  }) => {
    'course': {
      'id': 'school-${course.id}',
      'name': course.name,
      'teacher': course.teacher,
      'code': 'C${course.id}',
      'group': '合成班',
      'semester': course.semester,
    },
    'page': page,
    'pageSize': bulkPageSize,
    'total': total,
    'records': records,
  };

  Map<String, Object?> bulkRecord(
    String id, {
    required bool published,
    required int ordinal,
  }) => {
    'id': id,
    'label': '录播 $id',
    'date': isoDate(DateTime(2026, 9, 1).add(Duration(days: ordinal))),
    'place': '示例教室',
    'published': published,
  };

  _BulkMode bulkMode(int index) {
    if (index % 10 == 0) return _BulkMode.unpublished;
    return _BulkMode.playable;
  }

  RecordingAvailability bulkAvailability(_BulkMode mode) =>
      mode == _BulkMode.playable
      ? RecordingAvailability.available
      : RecordingAvailability.unpublished;

  ClassroomArchive bulkArchive(Course course, _BulkMode mode) {
    final published = mode == _BulkMode.playable;
    return ClassroomArchive([
      for (var page = 1; page <= bulkPages; page++)
        RecordingPage.fromJson(
          bulkPageJson(
            course,
            page: page,
            total: bulkTotal,
            records: [
              for (var record = 1; record <= bulkPageSize; record++)
                bulkRecord(
                  '${course.id}-$page-$record',
                  published: published,
                  ordinal: (page - 1) * bulkPageSize + record,
                ),
            ],
          ),
        ),
    ], DateTime.utc(2031, 1, 1));
  }

  ClassroomArchive largeArchive(Course course, int pages) => ClassroomArchive([
    for (var page = 1; page <= pages; page++)
      RecordingPage.fromJson(
        bulkPageJson(
          course,
          page: page,
          total: pages * bulkPageSize,
          records: [
            for (var record = 1; record <= bulkPageSize; record++)
              bulkRecord(
                '${course.id}-$page-$record',
                published: true,
                ordinal: (page - 1) * bulkPageSize + record,
              ),
          ],
        ),
      ),
  ], DateTime.utc(2031, 1, 1));

  test('6000 条录播大库 save/lookup/availability 准确、schema 2 且零重复读盘', () async {
    final courses = [for (var i = 0; i < bulkCourseCount; i++) bulkCourse(i)];
    final archives = [
      for (var i = 0; i < bulkCourseCount; i++)
        bulkArchive(courses[i], bulkMode(i)),
    ];
    final revision = library.revision;
    for (var i = 0; i < courses.length; i++) {
      await library.save(courses[i], archives[i], revision: revision);
    }

    final file = File('${directory.path}/${StoragePolicy.libraryFile}');
    expect(
      await file.length(),
      greaterThan(StoragePolicy.jsonIsolateThresholdBytes),
    );
    final raw = jsonDecode(await file.readAsString()) as Map;
    expect(raw['schema'], 2);
    expect((raw['courses'] as Map).length, bulkCourseCount);
    expect(archives.map((archive) => archive.total), everyElement(bulkTotal));

    for (final index in [0, bulkCourseCount ~/ 2, bulkCourseCount - 1]) {
      final restored = await library.lookup(courses[index]);
      expect(restored, isNotNull);
      expect(restored!.toJson(), archives[index].toJson());
    }

    final sameA = bulkCourse(1000, name: '同名合成课程');
    final sameB = bulkCourse(1001, name: '同名合成课程');
    final merged = ClassroomArchive.merge([
      bulkArchive(sameA, _BulkMode.playable),
      bulkArchive(sameB, _BulkMode.unpublished),
    ], DateTime.utc(2031, 1, 2));
    await library.save(sameA, merged, revision: library.revision);
    final byName = await library.lookup(sameB);
    expect(byName?.nameMatched, isTrue);
    expect(byName?.course.matches(sameB), isTrue);
    expect(byName?.total, bulkTotal * 2);

    final availability = await library.availability(courses);
    expect(availability.length, bulkCourseCount);
    for (var i = 0; i < courses.length; i++) {
      expect(
        availability[ClassroomLibrary.key(courses[i])],
        bulkAvailability(bulkMode(i)),
      );
    }

    final reads = library.debugDiskReadCount;
    for (var round = 0; round < 3; round++) {
      await library.availability(courses);
      await library.lookup(courses.first);
      await library.lookup(courses[bulkCourseCount ~/ 2]);
    }
    for (var i = 0; i < 3; i++) {
      await library.save(
        courses[i],
        bulkArchive(courses[i], _BulkMode.playable),
        revision: library.revision,
      );
    }
    await library.availability(courses);
    expect(library.debugDiskReadCount, reads);
  });

  test('新实例冷读同一大文件 debugDiskReadCount == 1 且后续 0 新增读盘', () async {
    final courses = [for (var i = 0; i < bulkCourseCount; i++) bulkCourse(i)];
    final revision = library.revision;
    for (var i = 0; i < courses.length; i++) {
      await library.save(
        courses[i],
        bulkArchive(courses[i], bulkMode(i)),
        revision: revision,
      );
    }

    final reader = ClassroomLibrary(directory: directory);
    addTearDown(reader.changes.dispose);
    expect(reader.debugDiskReadCount, 0);
    final availability = await reader.availability(courses);
    expect(availability.length, bulkCourseCount);
    expect(reader.debugDiskReadCount, 1);
    await reader.lookup(courses.first);
    await reader.lookup(courses[bulkCourseCount ~/ 2]);
    await reader.availability(courses);
    expect(reader.debugDiskReadCount, 1);
  });

  test('热缓存下外部覆写无效 JSON 立即 fail-closed 且 save 不覆盖不通知', () async {
    final course = bulkCourse(0);
    final archive = bulkArchive(course, _BulkMode.playable);
    await library.save(course, archive, revision: library.revision);
    expect(
      (await library.availability([course]))[ClassroomLibrary.key(course)],
      RecordingAvailability.available,
    );

    final file = File('${directory.path}/${StoragePolicy.libraryFile}');
    final changes = library.changes.value;
    final corrupt = '{"schema":2,"courses":${'x' * 48}';
    await file.writeAsString(corrupt);

    await expectLater(library.lookup(course), throwsFormatException);
    await expectLater(library.availability([course]), throwsFormatException);
    await expectLater(
      library.save(course, archive, revision: library.revision),
      throwsFormatException,
    );
    expect(await file.readAsString(), corrupt);
    expect(library.changes.value, changes);
  });

  test('热缓存下外部损坏单条录播 published 字段立即 fail-closed', () async {
    final course = bulkCourse(0);
    await library.save(
      course,
      bulkArchive(course, _BulkMode.playable),
      revision: library.revision,
    );
    expect(
      (await library.availability([course]))[ClassroomLibrary.key(course)],
      RecordingAvailability.available,
    );

    final file = File('${directory.path}/${StoragePolicy.libraryFile}');
    final before = await file.stat();
    final original = await file.readAsString();
    expect(original, contains('"published":true'));
    final corrupt = original.replaceFirst(
      '"published":true',
      '"published":1000',
    );
    await file.writeAsString(corrupt);
    // The content length is unchanged. Move the modification time far enough
    // for filesystems whose timestamps have a coarser resolution.
    await file.setLastModified(before.modified.add(const Duration(seconds: 4)));
    expect(await file.length(), before.size);

    await expectLater(library.lookup(course), throwsFormatException);
    await expectLater(library.availability([course]), throwsFormatException);
    await expectLater(
      library.save(
        course,
        bulkArchive(course, _BulkMode.playable),
        revision: library.revision,
      ),
      throwsFormatException,
    );
    expect(await file.readAsString(), corrupt);
  });

  test('大档案 clear 并发代次竞态：磁盘不残留、缓存清空、新代次生效', () async {
    final course = bulkCourse(0);
    final large = largeArchive(course, 400);
    final revision = library.revision;
    await library.save(course, large, revision: revision);
    final file = File('${directory.path}/${StoragePolicy.libraryFile}');
    expect(
      await file.length(),
      greaterThan(StoragePolicy.jsonIsolateThresholdBytes),
    );
    expect((await library.lookup(course))!.total, 4000);
    expect(await library.availability([course]), hasLength(1));

    final interrupted = _ClearOnSerializeArchive(large, library.clear);
    await library.save(course, interrupted, revision: revision);
    expect(interrupted.clearFuture, isNotNull);
    await interrupted.clearFuture;

    expect(await file.exists(), isFalse);
    expect(await library.lookup(course), isNull);
    expect(await library.availability([course]), isEmpty);

    await library.save(course, large, revision: revision);
    expect(await library.lookup(course), isNull);
    expect(await file.exists(), isFalse);

    await library.save(course, large, revision: library.revision);
    expect((await library.lookup(course))!.total, 4000);
    expect(await library.availability([course]), hasLength(1));
  });
}
