import '../config/runtime_config.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../domain/schedule.dart';
import 'campus_native_login.dart';
import 'classroom_session_cache.dart';
import 'test_diagnostics.dart';
import '../data/classroom_library.dart';
import '../data/classroom_playback_progress.dart';

bool schoolUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      (uri.host == 'bucm.edu.cn' || uri.host.endsWith('.bucm.edu.cn'));
}

bool authenticationUrl(String value) {
  if (schoolUrl(value)) return true;
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      const {
        'open.weixin.qq.com',
        'work.weixin.qq.com',
        'login.work.weixin.qq.com',
        'open.work.weixin.qq.com',
      }.contains(uri.host);
}

class ParsedBatch {
  ParsedBatch(this.payload);
  final Map<String, dynamic> payload;
  String get semester => payload['semester'] as String? ?? '';
  bool get hasUnscheduled => payload['hasUnscheduled'] == true;
  int get count => (payload['candidates'] as List).length;
}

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

/// Transitional Android HSSF adapter. No credentials cross the Dart channel.
/// UI, persistence and calendar logic are Dart; iOS/Windows XLS adapters are pending.
class SchoolAdapter {
  static const channel = MethodChannel(AppChannels.school);
  static final _session = ValueNotifier(0);
  static ValueListenable<int> get sessionChanges => _session;
  Future<ParsedBatch> download(
    String url,
    String userAgent,
    String semester,
  ) async {
    if (!schoolUrl(url)) throw const FormatException('只允许学校 HTTPS 导出');
    final value = await channel.invokeMethod<String>('download', {
      'url': url,
      'userAgent': userAgent,
      'semester': semester,
    });
    return ParsedBatch(jsonDecode(value!) as Map<String, dynamic>);
  }

  Future<List<Course>> validate(
    ParsedBatch batch,
    String semester,
    DateTime monday,
  ) async {
    final value = await channel.invokeMethod<String>('validate', {
      'payload': jsonEncode(batch.payload),
      'semester': semester,
      'monday': isoDate(monday),
    });
    return (jsonDecode(value!) as List)
        .map((c) => Course.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  Future<ParsedBatch> parseDom(
    Map<String, dynamic> table,
    String semester,
  ) async {
    final value = await channel.invokeMethod<String>('parseDom', {
      'table': jsonEncode(table),
      'semester': semester,
    });
    return ParsedBatch(jsonDecode(value!) as Map<String, dynamic>);
  }

  Future<void> clearSession() async {
    _session.value++;
    TestDiagnostics.shared.clear();
    ClassroomSessionCache.shared.clear();
    // Start every invalidation before yielding, even if another step fails.
    final (library, progress, native) = await (
      _clearStore(ClassroomLibrary.shared.clear),
      _clearStore(ClassroomPlaybackProgressStore.shared.clear),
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
      await CampusNativeLogin.clearWithSession(
        () => channel.invokeMethod<void>('clearSession'),
      );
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
