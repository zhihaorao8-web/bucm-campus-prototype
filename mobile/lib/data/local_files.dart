import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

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
}) async {
  final pending = pendingFile(file);
  try {
    await pending.writeAsString(content, flush: true);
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
  if (await file.length() > maxBytes) {
    throw FormatException(tooLargeMessage);
  }
  return jsonDecode(await file.readAsString());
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
