import 'dart:convert';
import 'dart:io';

import '../config/storage_policy.dart';
import 'appearance_repository.dart';
import 'local_files.dart';

class FileAppearanceRepository implements AppearanceRepository {
  FileAppearanceRepository({this.directory});
  final Directory? directory;
  Future<File> _file() =>
      applicationFile(StoragePolicy.appearanceFile, directory: directory);

  @override
  Future<AppearanceSettings> load() async {
    final file = await _file();
    if (!await file.exists()) return const AppearanceSettings();
    return AppearanceSettings.fromJson(
      (await readBoundedJson(
            file,
            maxBytes: StoragePolicy.appearanceBytes,
            tooLargeMessage: '外观设置文件过大',
          ))
          as Map<String, dynamic>,
    );
  }

  @override
  Future<void> save(AppearanceSettings value) async {
    final file = await _file();
    await writeAtomicText(file, jsonEncode(value.toJson()));
  }
}
