import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../config/update_config.dart';
import '../domain/update/update_manifest.dart';

/// App-private cache only. Names never contain remote filenames or redirects.
/// The Android verifier independently derives the staging path.
class UpdateFiles {
  UpdateFiles._(this.part, this.ready);
  final File part, ready;

  static Future<UpdateFiles> resolve(
    UpdateManifest target, {
    Directory? cache,
  }) async {
    final Directory root;
    try {
      root = cache ?? await getTemporaryDirectory();
    } catch (_) {
      throw const FileSystemException('Update cache unavailable');
    }
    final channel = '${target.environment.name}-${target.build.name}';
    final stem =
        '${root.path}/${UpdateConfig.downloadFolder}/$channel/${target.sha256}';
    return UpdateFiles._(File('$stem.part.apk'), File('$stem.apk'));
  }

  Future<void> clear() async {
    for (final file in [part, ready]) {
      if (await file.exists()) await file.delete();
    }
  }

  Future<int> length() async {
    if (await ready.exists()) return ready.length();
    return await part.exists() ? part.length() : 0;
  }

  /// A previously completed APK must pass the same checks again after restart.
  Future<int> prepare(int size) async {
    await part.parent.create(recursive: true);
    if (await ready.exists()) {
      await ready.rename(part.path);
    }
    final offset = await length();
    if (offset > size) throw const FormatException('Oversized partial file');
    return offset;
  }

  Future<void> write({
    required int offset,
    required int size,
    required Stream<List<int>> body,
    required bool Function() current,
    required void Function(int) progress,
  }) async {
    final output = await part.open(
      mode: offset == 0 ? FileMode.write : FileMode.append,
    );
    try {
      if (await output.length() != offset) {
        throw const FormatException('Partial file changed');
      }
      var received = offset;
      progress(received);
      await for (final chunk in body) {
        if (!current()) return;
        if (chunk.length > size - received) {
          throw const FormatException('Oversized attachment');
        }
        await output.writeFrom(chunk);
        received += chunk.length;
        progress(received);
      }
      if (received != size) throw const HttpException('Incomplete attachment');
      await output.flush();
    } finally {
      await output.close();
    }
  }
}
