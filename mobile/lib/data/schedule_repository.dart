import 'dart:io';

import '../config/storage_policy.dart';
import '../domain/schedule.dart';
import 'local_files.dart';

ScheduleData _decodeScheduleJson(Object? decoded) =>
    ScheduleData.fromJson(decoded as Map<String, dynamic>);

void _validateScheduleJson(Object? decoded) => _decodeScheduleJson(decoded);

Map<String, dynamic> _encodeScheduleData(ScheduleData data) => data.toJson();

abstract interface class ScheduleRepository {
  Future<ScheduleData> load();
  Future<void> save(ScheduleData data);
}

abstract interface class RecoverableScheduleRepository
    implements ScheduleRepository {
  Future<ScheduleData?> loadBackup();
  Future<ScheduleData> restoreBackup();
  Future<void> clearStored();
}

class FileScheduleRepository implements RecoverableScheduleRepository {
  FileScheduleRepository({this.directory});
  final Directory? directory;
  static const _tooLargeMessage = '课表缓存超出限制';

  Future<File> _file() =>
      applicationFile(StoragePolicy.scheduleFile, directory: directory);

  @override
  Future<ScheduleData> load() async {
    final file = await _file();
    if (!await file.exists()) return const ScheduleData();
    return _read(file);
  }

  Future<ScheduleData> _read(File file) => readBoundedDecoded(
    file,
    maxBytes: StoragePolicy.scheduleBytes,
    tooLargeMessage: _tooLargeMessage,
    decode: _decodeScheduleJson,
  );

  Future<List<int>> _readValidatedBytes(File file) => readValidatedJsonBytes(
    file,
    maxBytes: StoragePolicy.scheduleBytes,
    tooLargeMessage: _tooLargeMessage,
    validate: _validateScheduleJson,
  );

  static bool _shouldOffloadSchedule(ScheduleData data) =>
      data.courses.length >= 64 || data.summary.length >= 16384;

  @override
  Future<ScheduleData?> loadBackup() async {
    final backup = File('${(await _file()).path}.backup');
    return await backup.exists() ? _read(backup) : null;
  }

  @override
  Future<ScheduleData> restoreBackup() async {
    final backup = await loadBackup();
    if (backup == null) throw const FormatException('没有可恢复的有效备份');
    await save(backup);
    return backup;
  }

  @override
  Future<void> clearStored() async {
    final file = await _file();
    final base = file.uri.pathSegments.last;
    for (final entry in await file.parent.list(followLinks: false).toList()) {
      final name = entry.uri.pathSegments.last;
      if (entry is File &&
          (name == '$base.backup' ||
              name == '$base.backup.pending' ||
              name.startsWith('$base.damaged-'))) {
        await entry.delete();
      }
    }
    await writeAtomicJson(file, const ScheduleData().toJson());
  }

  @override
  Future<void> save(ScheduleData data) async {
    if (data.isDemo) throw StateError('示例不能写入本人课表');
    final file = await _file();
    if (await file.exists()) {
      try {
        final bytes = await _readValidatedBytes(file);
        await writeAtomicBytes(File('${file.path}.backup'), bytes);
      } on FormatException {
        await file.copy(
          '${file.path}.damaged-${DateTime.now().microsecondsSinceEpoch}',
        );
      } on TypeError {
        await file.copy(
          '${file.path}.damaged-${DateTime.now().microsecondsSinceEpoch}',
        );
      }
    }
    await writeAtomicEncoded(
      file,
      data,
      encode: _encodeScheduleData,
      offload: _shouldOffloadSchedule(data),
    );
  }
}
