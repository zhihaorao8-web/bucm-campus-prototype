import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/classroom_limits.dart';
import '../config/storage_policy.dart';
import '../domain/classroom.dart';
import '../domain/schedule.dart';
import 'local_files.dart';

const _tooLargeMessage = '录播目录文件过大';

/// Complete metadata pages only. Media descriptors and credentials never enter
/// this model or file. Incomplete imports cannot replace a previous archive.
enum RecordingAvailability { empty, unpublished, available }

class ClassroomArchive {
  ClassroomArchive._(this.pages, this.importedAt, this.sources);
  final List<ClassroomArchive>? sources;
  ClassroomArchive(List<RecordingPage> values, this.importedAt)
    : sources = null,
      pages = List.unmodifiable(values) {
    if (pages.isEmpty || pages.length > ClassroomLimits.pages) {
      throw const FormatException('录播分页数量不支持');
    }
    final first = pages.first;
    final expected = (first.total / first.pageSize).ceil().clamp(
      1,
      ClassroomLimits.pages,
    );
    final ids = <String>{};
    if (first.total > ClassroomLimits.records || pages.length != expected) {
      throw const FormatException('录播尚未完整导入');
    }
    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      if (page.page != i + 1 ||
          page.course.id != first.course.id ||
          page.course.semester != first.course.semester ||
          page.total != first.total ||
          page.pageSize != first.pageSize ||
          page.records.length !=
              (i == pages.length - 1
                  ? first.total - i * first.pageSize
                  : first.pageSize) ||
          page.records.any((record) => !ids.add(record.id))) {
        throw const FormatException('录播分页已变化，请重新导入');
      }
    }
  }
  final List<RecordingPage> pages;
  final DateTime importedAt;
  bool get nameMatched => sources != null;
  List<ClassroomCourse> get courses =>
      (sources ?? [this]).map((v) => v.course).toList();
  factory ClassroomArchive.merge(
    List<ClassroomArchive> values,
    DateTime importedAt,
  ) {
    if (values.isEmpty ||
        values.length > ClassroomLimits.sources ||
        values.any((v) => v.sources != null)) {
      throw const FormatException('同名课程目录不完整');
    }
    final first = values.first.course;
    if (values.map((v) => v.course.id).toSet().length != values.length ||
        values.any(
          (v) =>
              v.course.semester != first.semester ||
              classroomName(v.course.name) != classroomName(first.name),
        ) ||
        values.fold<int>(0, (n, v) => n + v.total) > ClassroomLimits.records ||
        values.fold<int>(0, (n, v) => n + v.pages.length) >
            ClassroomLimits.pages) {
      throw const FormatException('同名课程目录不一致');
    }
    final sorted = [...values]
      ..sort((a, b) => a.course.id.compareTo(b.course.id));
    return ClassroomArchive._(
      List.unmodifiable(sorted.expand((v) => v.pages)),
      importedAt,
      List.unmodifiable(sorted),
    );
  }
  ClassroomCourse get course => pages.first.course;
  int get total =>
      sources?.fold<int>(0, (n, v) => n + v.total) ?? pages.first.total;
  late final _availability = total == 0
      ? RecordingAvailability.empty
      : pages.any((page) => page.records.any((record) => record.published))
      ? RecordingAvailability.available
      : RecordingAvailability.unpublished;
  int displayPage(RecordingPage page) =>
      pages.indexWhere(
        (v) => v.course.id == page.course.id && v.page == page.page,
      ) +
      1;
  RecordingPage? sourcePage(String courseId, String recordId) => pages
      .where(
        (page) =>
            page.course.id == courseId &&
            page.records.any((r) => r.id == recordId),
      )
      .firstOrNull;
  Map<String, Object?> toJson() => {
    'importedAt': importedAt.toUtc().toIso8601String(),
    if (sources == null)
      'pages': pages.map((page) => page.toJson()).toList()
    else
      'sources': sources!.map((v) => v.toJson()).toList(),
  };
  factory ClassroomArchive.fromJson(Map<String, dynamic> json) {
    if (json['sources'] != null) {
      final sources = json['sources'] as List;
      if (sources.length > ClassroomLimits.sources ||
          sources.any((v) => v is! Map || v.containsKey('sources'))) {
        throw const FormatException();
      }
      return ClassroomArchive.merge(
        sources
            .map(
              (v) => ClassroomArchive.fromJson(
                Map<String, dynamic>.from(v as Map),
              ),
            )
            .toList(),
        DateTime.parse(json['importedAt'] as String),
      );
    }
    final values = json['pages'] as List;
    if (values.length > ClassroomLimits.sources) throw const FormatException();
    return ClassroomArchive(
      List.unmodifiable(
        values.map(
          (value) => _StoredRecordingPage.fromJson(
            Map<String, dynamic>.from(value as Map),
          ),
        ),
      ),
      DateTime.parse(json['importedAt'] as String),
    );
  }
}

// RecordingPage exposes a mutable list. Keep that list private in stored
// snapshots while continuing to use its JSON validation and field whitelist.
class _StoredRecordingPage extends RecordingPage {
  _StoredRecordingPage.fromJson(super.json) : super.fromJson() {
    _snapshot = UnmodifiableListView(super.records);
  }

  _StoredRecordingPage.snapshot(RecordingPage page)
    : super.fromJson({
        'course': page.course.toJson(),
        'page': page.page,
        'pageSize': page.pageSize,
        'total': page.total,
        'records': const [],
      }) {
    if (page.records.length > pageSize) {
      throw const FormatException('录播分页信息不支持');
    }
    final records = page.records.map(_snapshotRecording).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    _snapshot = UnmodifiableListView(records);
  }

  List<ClassroomRecording>? _snapshot;

  @override
  List<ClassroomRecording> get records => _snapshot ?? super.records;
}

ClassroomRecording _snapshotRecording(ClassroomRecording record) {
  final date = record.date;
  if (classroomText(record.id).isEmpty || date.year.abs() < 1000) {
    throw const FormatException('学校录播信息不完整');
  }
  classroomText(record.label);
  classroomText(record.place);
  if (record.runtimeType == ClassroomRecording &&
      !date.isUtc &&
      date == DateTime(date.year, date.month, date.day)) {
    return record;
  }
  return ClassroomRecording(
    id: record.id,
    label: record.label,
    date: DateTime(date.year, date.month, date.day),
    place: record.place,
    published: record.published,
  );
}

ClassroomArchive _snapshotArchive(ClassroomArchive archive) {
  if (archive.runtimeType != ClassroomArchive) {
    return _snapshotArchive(ClassroomArchive.fromJson(archive.toJson()));
  }
  final importedAt = archive.importedAt.toUtc();
  final sources = archive.sources;
  if (sources != null) {
    return ClassroomArchive.merge(
      sources.map(_snapshotArchive).toList(),
      importedAt,
    );
  }
  if (archive.importedAt.isUtc &&
      archive.pages.every((page) => page is _StoredRecordingPage)) {
    return archive;
  }
  return ClassroomArchive([
    for (final page in archive.pages)
      if (page is _StoredRecordingPage)
        page
      else if (page.runtimeType == RecordingPage)
        _StoredRecordingPage.snapshot(page)
      else
        _StoredRecordingPage.fromJson(page.toJson()),
  ], importedAt);
}

String _nameKey(String semester, String name) =>
    jsonEncode([semester, classroomName(name)]);

class _LibraryIndex {
  const _LibraryIndex(
    this.exact,
    this.byName,
    this.exactAvailability,
    this.nameAvailability,
    this.totalRecords,
  );

  static const empty = _LibraryIndex({}, {}, {}, {}, 0);

  factory _LibraryIndex.fromExact(Map<String, ClassroomArchive> entries) {
    final byName = <String, ClassroomArchive>{};
    final exactAvailability = <String, RecordingAvailability>{};
    final nameAvailability = <String, RecordingAvailability>{};
    var totalRecords = 0;
    for (final entry in entries.entries) {
      final archive = entry.value;
      totalRecords += archive.total;
      exactAvailability[entry.key] = archive._availability;
      if (!archive.nameMatched) continue;
      final name = _nameKey(archive.course.semester, archive.course.name);
      final previous = byName[name];
      if (previous == null ||
          previous.importedAt.isBefore(archive.importedAt)) {
        byName[name] = archive;
        nameAvailability[name] = archive._availability;
      }
    }
    return _LibraryIndex(
      Map.unmodifiable(entries),
      Map.unmodifiable(byName),
      Map.unmodifiable(exactAvailability),
      Map.unmodifiable(nameAvailability),
      totalRecords,
    );
  }

  final Map<String, ClassroomArchive> exact;
  final Map<String, ClassroomArchive> byName;
  final Map<String, RecordingAvailability> exactAvailability;
  final Map<String, RecordingAvailability> nameAvailability;
  final int totalRecords;
}

_LibraryIndex _decodeLibraryIndex(Object? decoded) {
  final data = decoded as Map;
  final entries = data['courses'];
  if (!const {1, 2}.contains(data['schema']) ||
      entries is! Map<String, dynamic> ||
      entries.length > ClassroomLimits.localCourses) {
    throw const FormatException('录播目录格式不支持');
  }
  return _LibraryIndex.fromExact({
    for (final entry in entries.entries)
      entry.key: ClassroomArchive.fromJson(entry.value as Map<String, dynamic>),
  });
}

Map<String, dynamic> _encodeLibraryExact(Map<String, ClassroomArchive> exact) {
  final snapshots = Map<ClassroomArchive, Map<String, Object?>>.identity();
  return {
    'schema': 2,
    'courses': {
      for (final entry in exact.entries)
        entry.key: snapshots.putIfAbsent(entry.value, entry.value.toJson),
    },
  };
}

typedef _LibraryFileStat = ({bool exists, int size, int modifiedUs});

class ClassroomLibrary {
  ClassroomLibrary({this.directory});
  static final shared = ClassroomLibrary();
  final Directory? directory;
  final _tasks = SerialTaskQueue();
  int _revision = 0;
  int get revision => _revision;
  _LibraryIndex? _cachedIndex;
  int? _cachedRevision;
  _LibraryFileStat? _cachedStat;
  ({_LibraryFileStat stat, Future<_LibraryIndex> result})? _inFlightLoad;
  int _diskReadCount = 0;

  @visibleForTesting
  int get debugDiskReadCount => _diskReadCount;

  final changes = ValueNotifier<int>(0);
  void _changed() => changes.value++;
  static String key(Course course) => jsonEncode([
    course.semester,
    course.id,
    classroomStoredName(course.name),
  ]);
  Future<File> _file() =>
      applicationFile(StoragePolicy.libraryFile, directory: directory);

  Future<_LibraryFileStat> _readFileStat(File file) async =>
      _fileStat(await file.stat());

  _LibraryFileStat _fileStat(FileStat stat) =>
      stat.type == FileSystemEntityType.notFound
      ? (exists: false, size: 0, modifiedUs: 0)
      : (
          exists: true,
          size: stat.size,
          modifiedUs: stat.modified.microsecondsSinceEpoch,
        );

  Future<_LibraryIndex> _getIndex(
    File file, {
    required int expectedRevision,
  }) async {
    final stat = await _readFileStat(file);
    if (expectedRevision != _revision) return _LibraryIndex.empty;
    final cached = _cachedIndex;
    if (cached != null &&
        _cachedRevision == expectedRevision &&
        _cachedStat == stat) {
      return cached;
    }
    final inFlight = _inFlightLoad;
    if (inFlight != null && inFlight.stat == stat) return inFlight.result;

    final load = (stat: stat, result: _readIndex(file, stat));
    _inFlightLoad = load;
    try {
      final index = await load.result;
      if (expectedRevision == _revision && _inFlightLoad == load) {
        _cache(index, expectedRevision, stat);
      }
      return index;
    } finally {
      if (_inFlightLoad == load) _inFlightLoad = null;
    }
  }

  Future<_LibraryIndex> _readIndex(File file, _LibraryFileStat stat) async {
    if (!stat.exists) return _LibraryIndex.empty;
    if (stat.size > StoragePolicy.libraryBytes) {
      throw const FormatException(_tooLargeMessage);
    }
    _diskReadCount++;
    return readBoundedDecoded(
      file,
      maxBytes: StoragePolicy.libraryBytes,
      tooLargeMessage: _tooLargeMessage,
      decode: _decodeLibraryIndex,
    );
  }

  void _cache(_LibraryIndex index, int revision, _LibraryFileStat stat) {
    _cachedIndex = index;
    _cachedRevision = revision;
    _cachedStat = stat;
    _inFlightLoad = null;
  }

  void _invalidateIndex() {
    _cachedIndex = null;
    _cachedRevision = null;
    _cachedStat = null;
    _inFlightLoad = null;
  }

  Future<ClassroomArchive?> lookup(Course course) async {
    final revision = _revision;
    await _tasks.pending;
    if (revision != _revision) return null;
    final index = await _getIndex(await _file(), expectedRevision: revision);
    final archive =
        index.exact[key(course)] ??
        index.byName[_nameKey(course.semester, course.name)];
    return revision == _revision &&
            archive != null &&
            archive.course.matches(course)
        ? archive
        : null;
  }

  /// Project the current directory snapshot onto the supplied timetable.
  Future<Map<String, RecordingAvailability>> availability(
    List<Course> courses,
  ) async {
    final revision = _revision;
    await _tasks.pending;
    if (revision != _revision) return const {};
    final index = await _getIndex(await _file(), expectedRevision: revision);
    final output = <String, RecordingAvailability>{};
    for (final course in courses) {
      if (course.dataSource == 'synthetic') continue;
      final storageKey = key(course);
      final exact = index.exact[storageKey];
      if (exact != null) {
        if (exact.course.matches(course)) {
          output[storageKey] = index.exactAvailability[storageKey]!;
        }
        continue;
      }
      final name = _nameKey(course.semester, course.name);
      if (index.byName[name]?.course.matches(course) ?? false) {
        output[storageKey] = index.nameAvailability[name]!;
      }
    }
    return revision == _revision ? Map.unmodifiable(output) : const {};
  }

  Future<void> save(
    Course course,
    ClassroomArchive archive, {
    required int revision,
  }) {
    return _tasks.run(() async {
      if (revision != _revision) return;
      if ((archive.nameMatched
              ? !archive.course.matches(course)
              : archive.course.semester != course.semester) ||
          course.dataSource == 'synthetic') {
        throw const FormatException();
      }
      final file = await _file();
      final current = await _getIndex(file, expectedRevision: revision);
      if (revision != _revision) return;
      final safe = _snapshotArchive(archive);
      if (revision != _revision) return;
      final safeCourse = safe.course;
      final safeName = safe.nameMatched ? classroomName(safeCourse.name) : null;
      final nextExact = Map.of(current.exact);
      for (final entry in current.exact.entries) {
        final previousCourse = entry.value.course;
        if (previousCourse.semester == safeCourse.semester &&
            (safeName != null
                ? classroomName(previousCourse.name) == safeName
                : previousCourse.id == safeCourse.id)) {
          nextExact[entry.key] = safe;
        }
      }
      nextExact[key(course)] = safe;
      if (nextExact.length > ClassroomLimits.localCourses) {
        throw const FormatException('录播目录格式不支持');
      }
      await _writeIndex(file, nextExact, revision);
    });
  }

  Future<void> remove(Course course) {
    final revision = _revision;
    return _tasks.run(() async {
      if (revision != _revision) return;
      final file = await _file();
      final current = await _getIndex(file, expectedRevision: revision);
      final storageKey = key(course);
      if (revision != _revision || !current.exact.containsKey(storageKey)) {
        return;
      }
      final nextExact = Map.of(current.exact)..remove(storageKey);
      await _writeIndex(file, nextExact, revision);
    });
  }

  Future<void> _writeIndex(
    File file,
    Map<String, ClassroomArchive> exact,
    int revision,
  ) async {
    final next = _LibraryIndex.fromExact(exact);
    _LibraryFileStat? stagedStat;
    if (await writeAtomicEncoded(
      file,
      next.exact,
      encode: _encodeLibraryExact,
      offload: next.exact.length >= 4 || next.totalRecords >= 64,
      sizeLimit: (StoragePolicy.libraryBytes, _tooLargeMessage),
      canCommit: () {
        if (revision != _revision) return false;
        stagedStat = _fileStat(pendingFile(file).statSync());
        return true;
      },
    )) {
      final stat = await _readFileStat(file);
      if (revision != _revision) return;
      // Only cache the file we staged, even if an external replacement won
      // the race between rename and the stat of the destination.
      if (stat.exists && stat == stagedStat) {
        _cache(next, revision, stat);
      } else {
        _invalidateIndex();
      }
      _changed();
    }
  }

  Future<void> clear() {
    _revision++;
    _invalidateIndex();
    final operation = _tasks.run(() async {
      final file = await _file();
      final obsolete = File(
        '${file.parent.path}/${StoragePolicy.obsoleteLinksFile}',
      );
      for (final target in [
        file,
        pendingFile(file),
        obsolete,
        pendingFile(obsolete),
      ]) {
        if (await target.exists()) await target.delete();
      }
    });
    _changed();
    return operation;
  }
}
