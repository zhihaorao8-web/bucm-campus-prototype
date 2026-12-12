import 'dart:async';

import '../data/classroom_library.dart';
import '../data/classroom_playback_progress.dart';
import '../domain/classroom.dart';
import '../platform/classroom_access.dart';
import '../platform/session_epoch_guard.dart';
import 'classroom_connection_coordinator.dart';
import 'classroom_playback_preparation.dart';

enum ClassroomPlaybackStep { selectSource, changePage, prepare }

/// One user selection survives document changes and at most one login.
/// Two taps on the same recording still have different request identities.
class ClassroomPlaybackRequest {
  ClassroomPlaybackRequest._(this.source, String recordId, this._epoch)
    : identity = ClassroomPlaybackIdentity(
        semester: source.course.semester,
        courseId: source.course.id,
        recordId: recordId,
      );

  final RecordingPage source;
  final ClassroomPlaybackIdentity identity;
  final int _epoch;
  bool _loginAttempted = false;
  bool get loginAttempted => _loginAttempted;

  ClassroomPlaybackStep stepFor(ClassroomCourse? course, int? page) {
    if (course?.id != identity.courseId ||
        course?.semester != identity.semester) {
      return ClassroomPlaybackStep.selectSource;
    }
    return page == source.page
        ? ClassroomPlaybackStep.prepare
        : ClassroomPlaybackStep.changePage;
  }

  ClassroomRecording? resolve(RecordingPage page) {
    if (stepFor(page.course, page.page) != ClassroomPlaybackStep.prepare) {
      return null;
    }
    final matches = page.records.where((r) => r.id == identity.recordId);
    return matches.length == 1 && matches.single.published
        ? matches.single
        : null;
  }
}

/// Per course route. Document reads, school sessions and native preparations
/// have different lifetimes. No WebView, route or widget is retained here.
class ClassroomCourseController {
  ClassroomCourseController({ProbeEndpoint? probe})
    : connection = ClassroomConnectionCoordinator(probe: probe);

  final ClassroomConnectionCoordinator connection;
  ClassroomPlaybackRequest? _request;
  ClassroomPlaybackPreparation? _preparation;
  ({ClassroomCourse course, int? page})? _document;
  bool _directoryAttempted = false;
  bool _loginOpen = false;
  bool _disposed = false;

  bool get loginOpen => _loginOpen;
  bool get canRecoverDirectory =>
      !_disposed && !_directoryAttempted && !_loginOpen;
  bool claimDirectoryLogin() {
    if (!canRecoverDirectory) return false;
    _directoryAttempted = true;
    return true;
  }

  Future<bool> login(Future<bool> Function() open) async {
    if (_disposed || _loginOpen) return false;
    _loginOpen = true;
    try {
      return await open();
    } finally {
      _loginOpen = false;
    }
  }

  int? get documentPage => _document?.page;
  void setDocument(ClassroomCourse course, int page) =>
      _document = (course: course, page: page);
  void returnToSource(ClassroomPlaybackRequest request) =>
      _document = (course: request.source.course, page: null);
  void forgetDocument() => _document = null;

  bool current(ClassroomPlaybackRequest request) =>
      !_disposed &&
      identical(request, _request) &&
      schoolSessionEpoch.isCurrent(request._epoch);

  ClassroomPlaybackRequest? get pending {
    final request = _request;
    return request != null && _preparation == null && current(request)
        ? request
        : null;
  }

  ClassroomPlaybackStep? select({
    required ClassroomRecording record,
    required String courseId,
    required String semester,
    required ClassroomArchive? archive,
    required RecordingPage? displayed,
  }) {
    if (_disposed || !record.published) return null;
    final source = archive == null
        ? displayed
        : archive.sourcePage(courseId, record.id);
    if (source == null ||
        source.course.id != courseId ||
        source.course.semester != semester) {
      return null;
    }
    final ClassroomPlaybackRequest request;
    try {
      request = ClassroomPlaybackRequest._(
        source,
        record.id,
        schoolSessionEpoch.capture(),
      );
    } on FormatException {
      return null;
    }
    if (request.resolve(source) == null) return null;
    cancelPlayback();
    _request = request;
    return request.stepFor(_document?.course, _document?.page);
  }

  bool claimPlaybackLogin(ClassroomPlaybackRequest request) {
    if (pending != request || _loginOpen || request.loginAttempted) {
      return false;
    }
    request._loginAttempted = true;
    return true;
  }

  ClassroomPlaybackPreparation beginPreparation(
    ClassroomPlaybackRequest request,
    Future<Map<String, dynamic>> Function(Map<String, dynamic>) command,
  ) {
    if (pending != request) throw StateError('录播请求已失效');
    connection.cancelPoll();
    final identity = request.identity;
    late final ClassroomPlaybackPreparation preparation;
    preparation = ClassroomPlaybackPreparation(
      command: (data) => command({
        ...data,
        'courseId': identity.courseId,
        'semester': identity.semester,
        'page': request.source.page,
      }),
      active: () => current(request) && _preparation == preparation,
    );
    return _preparation = preparation;
  }

  void finish(
    ClassroomPlaybackPreparation preparation, {
    required bool retryLogin,
  }) {
    if (_preparation != preparation) return;
    _preparation = null;
    if (!retryLogin) _request = null;
  }

  void cancelPlayback() {
    _request = null;
    final preparation = _preparation;
    _preparation = null;
    if (preparation != null) unawaited(preparation.release());
  }

  int reconnect() {
    _directoryAttempted = false;
    forgetDocument();
    // A queued selection needs its new document. An in-flight native call
    // belongs to the old document and cannot be handed to a player.
    if (_preparation != null) cancelPlayback();
    connection.cancelPoll();
    return connection.advance();
  }

  void dispose() {
    _disposed = true;
    cancelPlayback();
    connection.dispose();
  }
}
