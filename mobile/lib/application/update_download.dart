import 'dart:async';
import 'dart:io';

import '../config/update_config.dart';
import '../data/local_files.dart';
import '../data/update_files.dart';
import '../domain/update/update_manifest.dart';
import '../platform/update_transfer.dart';

enum DownloadPhase {
  idle,
  downloading,
  paused,
  verifying,
  ready,
  networkError,
  storageError,
  invalid,
}

class UpdateDownload {
  const UpdateDownload({this.phase = DownloadPhase.idle, this.bytes = 0});
  final DownloadPhase phase;
  final int bytes;
  bool get active => phase != DownloadPhase.idle;
}

/// One writer per app session. Invalidate callbacks synchronously, then wait
/// for the old file descriptor to close before a resume or deletion.
class UpdateDownloader {
  UpdateDownloader({
    this.cache,
    this.createTransfer = UpdateTransfer.new,
    this.verify = verifyUpdateApk,
  });

  final Directory? cache;
  final UpdateTransfer Function() createTransfer;
  final Future<bool> Function(UpdateManifest) verify;
  final _queue = SerialTaskQueue();
  UpdateTransfer? _transfer;
  int _written = 0;
  int _generation = 0;
  bool _clearing = false;
  UpdateDownload value = const UpdateDownload();
  void Function()? onChange;

  void _emit(DownloadPhase phase, [int bytes = 0]) {
    value = UpdateDownload(phase: phase, bytes: bytes);
    onChange?.call();
  }

  Future<UpdateFiles> _files(UpdateManifest target) =>
      UpdateFiles.resolve(target, cache: cache);

  bool get clearing => _clearing;

  Future<void> removeInstalled(UpdateManifest target) async {
    try {
      await (await _files(target)).clear();
    } on FileSystemException {
      // Cache eviction is best effort; preserve the signed replay watermark.
    }
  }

  /// Never resume network access on startup. A full cached file also needs
  /// an explicit resume before becoming trusted again.
  Future<void> recover(UpdateManifest target) async {
    final generation = _generation;
    try {
      final files = await _files(target);
      final length = await files.length();
      if (generation != _generation) return;
      if (length > target.size) {
        await files.clear();
      } else if (length > 0) {
        value = UpdateDownload(phase: DownloadPhase.paused, bytes: length);
      }
    } on FileSystemException {
      // Optional cache availability must not disable browser fallback.
    }
  }

  Future<void> start(UpdateManifest target) async {
    if (_clearing || _transfer != null || value.phase == DownloadPhase.ready) {
      return;
    }
    final generation = ++_generation;
    bool current() => generation == _generation;
    final transfer = _transfer = createTransfer();
    _written = value.bytes;
    _emit(DownloadPhase.downloading, value.bytes);
    await _queue.run(() async {
      var bytes = value.bytes;
      try {
        if (!current()) return;
        final files = await _files(target);
        if (!current()) return;
        bytes = await files.prepare(target.size);
        if (!current()) return;
        _written = bytes;
        if (bytes < target.size) {
          final response = await transfer.open(target, bytes);
          if (!current()) return;
          final timer = Stopwatch()..start();
          await files.write(
            offset: response.offset,
            size: target.size,
            body: response.body,
            current: current,
            progress: (count) {
              if (!current()) return;
              _written = count;
              bytes = count;
              if (timer.elapsed >= UpdateConfig.progressInterval ||
                  count == target.size ||
                  count == response.offset) {
                timer.reset();
                _emit(DownloadPhase.downloading, count);
              }
            },
          );
        }
        if (!current()) return;
        transfer.close();
        _emit(DownloadPhase.verifying, bytes);
        if (!current()) return;
        if (!await verify(target)) {
          throw const FormatException('APK verification failed');
        }
        if (!current()) return;
        await files.part.rename(files.ready.path);
        if (current()) _emit(DownloadPhase.ready, bytes);
      } on VerificationPaused {
        if (current()) _emit(DownloadPhase.paused, bytes);
      } on FormatException {
        if (!current()) return;
        try {
          await (await _files(target)).clear();
          if (current()) _emit(DownloadPhase.invalid);
        } catch (_) {
          if (current()) _emit(DownloadPhase.storageError);
        }
      } on FileSystemException {
        if (current()) _emit(DownloadPhase.storageError, bytes);
      } on Object {
        if (current()) {
          _emit(
            value.phase == DownloadPhase.verifying
                ? DownloadPhase.storageError
                : DownloadPhase.networkError,
            bytes,
          );
        }
      } finally {
        transfer.close();
        if (current()) _transfer = null;
      }
    });
  }

  void _stop() {
    _generation++;
    if (value.phase == DownloadPhase.verifying && verify == verifyUpdateApk) {
      unawaited(stopUpdateVerification());
    }
    _transfer?.close();
    _transfer = null;
  }

  void pause() {
    if (_transfer == null || _clearing) return;
    _stop();
    _emit(DownloadPhase.paused, _written);
  }

  Future<void> cancel(UpdateManifest target, {bool invalid = false}) async {
    if (_clearing || !value.active) return;
    _clearing = true;
    _stop();
    try {
      await _queue.run(() async => (await _files(target)).clear());
      _emit(invalid ? DownloadPhase.invalid : DownloadPhase.idle);
    } catch (_) {
      _emit(DownloadPhase.storageError, value.bytes);
      rethrow;
    } finally {
      _clearing = false;
    }
  }

  void dispose() {
    onChange = null;
    _stop();
  }
}
