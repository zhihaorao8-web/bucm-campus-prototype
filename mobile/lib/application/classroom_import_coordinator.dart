import '../data/classroom_library.dart';
import '../domain/classroom.dart';
import '../domain/schedule.dart';
import '../platform/classroom_api_reader.dart';
import '../platform/test_diagnostics.dart';
import '../platform/session_epoch_guard.dart';
import 'classroom_import_collection.dart';

enum DirectoryCollectionResult { ready, unsupported, cancelled }

sealed class ClassroomImportStep {
  const ClassroomImportStep();
}

class ReadSource extends ClassroomImportStep {
  const ReadSource(this.course);
  final ClassroomCourse course;
}

class ReadSourcePage extends ClassroomImportStep {
  const ReadSourcePage(this.page);
  final int page;
}

class ReopenCatalog extends ClassroomImportStep {
  const ReopenCatalog();
}

class SaveSourceGroup extends ClassroomImportStep {
  const SaveSourceGroup();
}

/// Owns one name group's verified pages and guarded commit. The page decides
/// when to show authentication, navigate a source, or advance the bulk queue.
class ClassroomImportCoordinator {
  ClassroomImportCoordinator({
    required this.library,
    DateTime Function()? clock,
    TestDiagnostics? diagnostics,
  }) : revision = library.revision,
       clock = clock ?? DateTime.now,
       diagnostics = diagnostics ?? TestDiagnostics.shared;
  final ClassroomLibrary library;
  final int revision;
  final DateTime Function() clock;
  final TestDiagnostics diagnostics;
  final collection = ClassroomImportCollection();
  bool _reading = false;

  final _session = schoolSessionEpoch.capture();
  bool get valid =>
      revision == library.revision && schoolSessionEpoch.isCurrent(_session);
  bool get collecting => collection.matches != null;

  /// Catalog and record notifications can overlap during authentication.
  /// Keep the lock until navigation or the atomic save has also returned.
  Future<void> readOnce(Future<void> Function() read) async {
    if (_reading || !valid) return;
    _reading = true;
    try {
      await read();
    } finally {
      _reading = false;
    }
  }

  Future<ClassroomImportStep?> startGroup({
    required List<ClassroomCourse> matches,
    required bool Function() active,
    RecordingApiCall? direct,
  }) async {
    collection.prepare(matches);
    if (!collection.complete && direct != null) {
      final result = await readDirect(
        semester: matches.first.semester,
        courses: matches,
        call: direct,
        active: active,
      );
      if (!active() || result == DirectoryCollectionResult.cancelled) {
        return null;
      }
    }
    return collection.complete
        ? const SaveSourceGroup()
        : ReadSource(collection.nextSource);
  }

  ClassroomImportStep acceptPage(RecordingPage page) {
    final next = collection.addPage(page, clock());
    if (next != null) return ReadSourcePage(next);
    return collection.complete
        ? const SaveSourceGroup()
        : const ReopenCatalog();
  }

  Future<DirectoryCollectionResult> readDirect({
    required String semester,
    required List<ClassroomCourse> courses,
    required RecordingApiCall call,
    required bool Function() active,
  }) async {
    final pages = await ClassroomApiReader(call, diagnostics: diagnostics).read(
      semester: semester,
      courses: courses,
      skipCourseIds: collection.reusableSourceIds,
      active: active,
    );
    if (!active()) return DirectoryCollectionResult.cancelled;
    if (pages == null) return DirectoryCollectionResult.unsupported;
    // A successful direct read restarts the unfinished source at page one.
    collection.clearPages();
    for (final page in pages) {
      collection.addPage(page, clock());
    }
    if (!collection.complete) throw const FormatException();
    return DirectoryCollectionResult.ready;
  }

  Future<ClassroomArchive?> commit(
    Course course, {
    bool Function()? active,
  }) async {
    if (active != null && !active()) return null;
    if (!valid) throw const FormatException();
    final saved = collection.merge(clock());
    try {
      await library.save(course, saved, revision: revision);
    } catch (_) {
      diagnostics.record(TestEvent.importSaveFailed);
      rethrow;
    }
    if (active != null && !active()) return null;
    if (!valid) throw const FormatException();
    diagnostics.record(TestEvent.importSaved);
    return saved;
  }
}
