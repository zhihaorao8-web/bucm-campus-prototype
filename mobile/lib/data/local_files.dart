import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

import '../config/storage_policy.dart';

/// Resolve existing app-private file names. Repositories still own their schema,
/// backup policy and write queue; this helper never enumerates user data.
Future<File> applicationFile(String name, {Directory? directory}) async {
  final folder = directory ?? await getApplicationSupportDirectory();
  await folder.create(recursive: true);
  return File('${folder.path}/$name');
}

File pendingFile(File file) => File('${file.path}.pending');

/// Stage and flush beside the target before rename. The synchronous guard is
/// checked after staging, so a cleared account cannot commit a stale write.
/// False means discarded, not saved. Callers must serialize writes per target.
Future<bool> writeAtomicText(
  File file,
  String content, {
  bool Function()? canCommit,
}) => _writeAtomic(
  file,
  (pending) => pending.writeAsString(content, flush: true),
  canCommit,
);

/// Stage and flush the supplied bytes before checking the commit guard.
Future<bool> writeAtomicBytes(
  File file,
  List<int> bytes, {
  bool Function()? canCommit,
}) => _writeAtomic(
  file,
  (pending) => pending.writeAsBytes(bytes, flush: true),
  canCommit,
);

/// Encode JSON as UTF-8 once, then use the same atomic staging and commit guard.
/// The callers pass a snapshot of JSON primitives, lists and maps.
Future<bool> writeAtomicJson(
  File file,
  Map<String, dynamic> value, {
  (int, String)? sizeLimit,
  bool Function()? canCommit,
}) async {
  final bytes =
      _remainingJsonBudget(value, StoragePolicy.jsonIsolateThresholdBytes) <= 0
      ? await _encodeLargeJson(value)
      : JsonUtf8Encoder().convert(value);
  if (sizeLimit case (
    final maxBytes,
    final message,
  ) when bytes.length > maxBytes) {
    throw FormatException(message);
  }
  return writeAtomicBytes(file, bytes, canCommit: canCommit);
}

Future<List<int>> _encodeLargeJson(Map<String, dynamic> value) =>
    Isolate.run(() => JsonUtf8Encoder().convert(value));

// Estimate only enough of the prefix to decide where to encode. An approximate
// UTF-16 weight keeps the scan cheap. Exact limits use the encoded byte count.
int _remainingJsonBudget(Object? value, int remaining) {
  if (value is String) return remaining - value.length * 2 - 3;
  if (value is List) {
    for (final item in value) {
      remaining = _remainingJsonBudget(item, remaining);
      if (remaining <= 0) break;
    }
    return remaining - 3;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      remaining = _remainingJsonBudget(entry.key, remaining) - 1;
      if (remaining <= 0) break;
      remaining = _remainingJsonBudget(entry.value, remaining);
      if (remaining <= 0) break;
    }
    return remaining - 3;
  }
  return remaining - 26;
}

Future<bool> _writeAtomic(
  File file,
  Future<File> Function(File) stage,
  bool Function()? canCommit,
) async {
  final pending = pendingFile(file);
  try {
    await stage(pending);
    if (canCommit != null && !canCommit()) return false;
    await pending.rename(file.path);
    return true;
  } finally {
    if (await pending.exists()) await pending.delete();
  }
}

/// Read a length-checked JSON file. Callers own the decoded type and schema.
Future<Object?> readBoundedJson(
  File file, {
  required int maxBytes,
  required String tooLargeMessage,
}) async {
  final bytes = await _readJsonBytes(
    file.path,
    maxBytes,
    tooLargeMessage,
    deferAt: StoragePolicy.jsonIsolateThresholdBytes,
  );
  return bytes == null
      ? _readLargeJson(file.path, maxBytes, tooLargeMessage)
      : jsonDecode(utf8.decode(bytes));
}

Future<Object?> _readLargeJson(String path, int maxBytes, String message) =>
    Isolate.run(() async {
      final bytes = await _readJsonBytes(path, maxBytes, message);
      return jsonDecode(utf8.decode(bytes!));
    });

/// Read and decode one bounded snapshot, retaining its original UTF-8 bytes.
Future<({List<int> bytes, Object? decoded})> readBoundedJsonWithBytes(
  File file, {
  required int maxBytes,
  required String tooLargeMessage,
}) async {
  final path = file.path;
  final bytes = await _readJsonBytes(
    path,
    maxBytes,
    tooLargeMessage,
    deferAt: StoragePolicy.jsonIsolateThresholdBytes,
  );
  return bytes == null
      ? _readLargeJsonWithBytes(path, maxBytes, tooLargeMessage)
      : (bytes: bytes, decoded: jsonDecode(utf8.decode(bytes)));
}

Future<({List<int> bytes, Object? decoded})> _readLargeJsonWithBytes(
  String path,
  int maxBytes,
  String message,
) => Isolate.run(() async {
  // Read inside the worker so only the result crosses the isolate boundary.
  final bytes = (await _readJsonBytes(path, maxBytes, message))!;
  return (bytes: bytes, decoded: jsonDecode(utf8.decode(bytes)));
});

Future<List<int>?> _readJsonBytes(
  String path,
  int maxBytes,
  String message, {
  int? deferAt,
}) async {
  final input = await File(path).open();
  try {
    final length = await input.length();
    if (length > maxBytes) throw FormatException(message);
    if (deferAt != null && length >= deferAt) return null;
    final bytes = await input.read(length + 1);
    if (bytes.length > maxBytes) throw FormatException(message);
    if (bytes.length > length) {
      throw const FormatException('本地 JSON 文件在读取期间发生变化');
    }
    return bytes;
  } finally {
    await input.close();
  }
}

/// Run writes in call order. An operation's failure reaches its caller, and
/// the next operation still runs.
class SerialTaskQueue {
  Future<void> _tail = Future.value();

  /// Wait for the operations queued at the time this future is obtained.
  Future<void> get pending => _tail;

  Future<void> run(Future<void> Function() task) {
    final operation = _tail.then((_) => task());
    _tail = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }
}
