import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../config/storage_policy.dart';
import '../domain/blackboard.dart';
import 'local_files.dart';

typedef PracticeMark = ({
  bool favorite,
  int attempts,
  int successes,
  bool missed,
});

const emptyMark = (favorite: false, attempts: 0, successes: 0, missed: false);

/// A lookup digest, not encryption. Never persist review content, options,
/// URLs, identifiers from the school or the user's choices.
String questionKey(BlackboardChoice question, String source) => sha256
    .convert(
      utf8.encode(
        jsonEncode([
          source,
          question.stem,
          question.options,
          question.type.name,
          question.correct.toList()..sort(),
        ]),
      ),
    )
    .toString();

class PracticeStore {
  PracticeStore({this.directory});

  final Directory? directory;
  static final _queue = SerialTaskQueue();
  static final _validKey = RegExp(r'^[a-f0-9]{64}$');
  static int _generation = 0;
  int get generation => _generation;

  Future<File> _file() =>
      applicationFile(StoragePolicy.practiceFile, directory: directory);

  Future<Map<String, PracticeMark>> _read(File file) async {
    if (!await file.exists()) return {};
    final json = await readBoundedJson(
      file,
      maxBytes: StoragePolicy.practiceBytes,
      tooLargeMessage: '本机记录过大',
    );
    if (json is! Map || json.length > StoragePolicy.practiceEntries) {
      throw const FormatException('本机记录格式错误');
    }
    final result = <String, PracticeMark>{};
    for (final entry in json.entries) {
      if (entry.key case String key when _validKey.hasMatch(key)) {
        if (entry.value case [
          bool fav,
          int n,
          int ok,
          bool missed,
        ] when ok >= 0 && n >= ok && (!missed || n > ok)) {
          result[key] = (
            favorite: fav,
            attempts: n,
            successes: ok,
            missed: missed,
          );
          continue;
        }
      }
      throw const FormatException('本机记录格式错误');
    }
    return result;
  }

  Future<Map<String, PracticeMark>> read() async {
    late Map<String, PracticeMark> result;
    await _queue.run(() async {
      result = await _read(await _file());
    });
    return result;
  }

  Future<PracticeMark> update(
    String key,
    PracticeMark Function(PracticeMark) change,
    int generation, {
    bool Function()? canCommit,
  }) async {
    if (!_validKey.hasMatch(key)) throw ArgumentError('无效题目标识');
    bool current() => generation == _generation && (canCommit?.call() ?? true);
    late PracticeMark next;
    await _queue.run(() async {
      if (!current()) throw StateError('记录已清空');
      final file = await _file();
      final rows = await _read(file);
      next = change(rows.remove(key) ?? emptyMark);
      if (next.favorite || next.attempts != 0) rows[key] = next;
      if (rows.length > StoragePolicy.practiceEntries) {
        throw StateError('记录已满');
      }
      final saved = await writeAtomicJson(
        file,
        {
          for (final MapEntry(key: key, value: m) in rows.entries)
            key: [m.favorite, m.attempts, m.successes, m.missed],
        },
        sizeLimit: (StoragePolicy.practiceBytes, '本机记录过大'),
        canCommit: current,
      );
      if (!saved) throw StateError('记录已清空');
    });
    return next;
  }

  Future<void> clear() {
    ++_generation;
    return _queue.run(() async {
      final file = await _file();
      for (final target in [file, pendingFile(file)]) {
        if (await target.exists()) await target.delete();
      }
    });
  }
}
