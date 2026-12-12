import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/classroom_library.dart';
import '../data/classroom_playback_progress.dart';
import '../platform/campus_native_login.dart';
import '../platform/classroom_session_cache.dart';
import '../platform/session_epoch_guard.dart';
import '../platform/test_diagnostics.dart';
import 'classroom_stores.dart';

final schoolSessionControllerProvider = Provider<SchoolSessionController>(
  (ref) => SchoolSessionController(
    ref.watch(classroomLibraryProvider),
    ref.watch(classroomProgressStoreProvider),
  ),
);

/// The native channel gives one overall acknowledgement. An error for one
/// step does not establish whether any other step succeeded.
enum NativeSessionClear { completed, credentialsFailed, webViewFailed, unknown }

/// Only sanitized outcomes cross into the UI. A failed file operation may
/// already have removed some of the files in that store.
class SessionClearFailure implements Exception {
  const SessionClearFailure({
    required this.libraryCleared,
    required this.progressCleared,
    required this.native,
  });

  final bool libraryCleared;
  final bool progressCleared;
  final NativeSessionClear native;
}

/// One logout per application scope. Independent credential and schedule
/// clears never enter this coordinator.
class SchoolSessionController {
  SchoolSessionController(this._library, this._progress);

  final ClassroomLibrary _library;
  final ClassroomPlaybackProgressStore _progress;
  Future<void>? _pending;

  Future<void> clearSession() {
    final pending = _pending;
    if (pending != null) return pending;

    // Publish before synchronous epoch/store notifications can re-enter.
    final operation = Completer<void>();
    _pending = operation.future;
    operation.complete(_clear().whenComplete(() => _pending = null));
    return operation.future;
  }

  Future<void> _clear() async {
    invalidateSchoolSession();
    TestDiagnostics.shared.clear();
    ClassroomSessionCache.shared.clear();
    // Start every invalidation before yielding, even if another step fails.
    final (library, progress, native) = await (
      _clearStore(_library.clear),
      _clearStore(_progress.clear),
      _clearNativeSession(),
    ).wait;
    if (!library || !progress || native != NativeSessionClear.completed) {
      throw SessionClearFailure(
        libraryCleared: library,
        progressCleared: progress,
        native: native,
      );
    }
  }

  static Future<bool> _clearStore(Future<void> Function() clear) async {
    try {
      await clear();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<NativeSessionClear> _clearNativeSession() async {
    try {
      await CampusNativeLogin.clearWithSession();
      return NativeSessionClear.completed;
    } on PlatformException catch (error) {
      return switch (error.code) {
        'CREDENTIAL_CLEAR' => NativeSessionClear.credentialsFailed,
        'WEBVIEW_PREPARE' ||
        'WEBVIEW_CLEAR' => NativeSessionClear.webViewFailed,
        _ => NativeSessionClear.unknown,
      };
    } catch (_) {
      return NativeSessionClear.unknown;
    }
  }
}
