import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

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
}) async => writeAtomicEncoded(
  file,
  value,
  encode: _identity,
  offload:
      _remainingJsonBudget(value, StoragePolicy.jsonIsolateThresholdBytes) <= 0,
  sizeLimit: sizeLimit,
  canCommit: canCommit,
);

T _identity<T>(T value) => value;

/// Encode a domain snapshot before staging it on the caller's isolate.
/// [encode] must be a top-level or static function when [offload] is true.
Future<bool> writeAtomicEncoded<T>(
  File file,
  T value, {
  required Map<String, dynamic> Function(T value) encode,
  required bool offload,
  (int, String)? sizeLimit,
  bool Function()? canCommit,
}) async {
  final bytes = offload
      ? (await _encodeLargeValue(
          value,
          encode,
          sizeLimit,
        )).materialize().asUint8List()
      : _encodeJson(encode(value), sizeLimit);
  return writeAtomicBytes(file, bytes, canCommit: canCommit);
}

Future<TransferableTypedData> _encodeLargeValue<T>(
  T value,
  Map<String, dynamic> Function(T) encode,
  (int, String)? sizeLimit,
) => Isolate.run(
  () => TransferableTypedData.fromList([_encodeJson(encode(value), sizeLimit)]),
);

Uint8List _encodeJson(Map<String, dynamic> value, (int, String)? sizeLimit) {
  final bytes = JsonUtf8Encoder().convert(value);
  if (sizeLimit case (
    final maxBytes,
    final message,
  ) when bytes.length > maxBytes) {
    throw FormatException(message);
  }
  return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
}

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
}) => readBoundedDecoded(
  file,
  maxBytes: maxBytes,
  tooLargeMessage: tooLargeMessage,
  decode: _identity,
);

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

/// Decode and validate a bounded JSON snapshot on the isolate that reads it.
/// [decode] must be a top-level or static function.
Future<T> readBoundedDecoded<T>(
  File file, {
  required int maxBytes,
  required String tooLargeMessage,
  required T Function(Object? decoded) decode,
}) async {
  final path = file.path;
  final bytes = await _readJsonBytes(
    path,
    maxBytes,
    tooLargeMessage,
    deferAt: StoragePolicy.jsonIsolateThresholdBytes,
  );
  return bytes == null
      ? _readLargeDecoded(path, maxBytes, tooLargeMessage, decode)
      : decode(jsonDecode(utf8.decode(bytes)));
}

Future<T> _readLargeDecoded<T>(
  String path,
  int maxBytes,
  String message,
  T Function(Object?) decode,
) => Isolate.run(() async {
  final bytes = (await _readJsonBytes(path, maxBytes, message))!;
  return decode(jsonDecode(utf8.decode(bytes)));
});

/// Validate a bounded JSON snapshot and return its exact original bytes.
/// [validate] must be a top-level or static function.
Future<List<int>> readValidatedJsonBytes(
  File file, {
  required int maxBytes,
  required String tooLargeMessage,
  required void Function(Object? decoded) validate,
}) async {
  final path = file.path;
  final bytes = await _readJsonBytes(
    path,
    maxBytes,
    tooLargeMessage,
    deferAt: StoragePolicy.jsonIsolateThresholdBytes,
  );
  if (bytes == null) {
    final transferred = await _readLargeValidatedBytes(
      path,
      maxBytes,
      tooLargeMessage,
      validate,
    );
    return transferred.materialize().asUint8List();
  }
  validate(jsonDecode(utf8.decode(bytes)));
  return bytes;
}

Future<TransferableTypedData> _readLargeValidatedBytes(
  String path,
  int maxBytes,
  String message,
  void Function(Object?) validate,
) => Isolate.run(() async {
  final bytes = (await _readJsonBytes(path, maxBytes, message))!;
  validate(jsonDecode(utf8.decode(bytes)));
  return TransferableTypedData.fromList([bytes]);
});

Future<Uint8List?> _readJsonBytes(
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
