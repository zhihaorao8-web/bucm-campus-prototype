import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/update_config.dart';
import '../data/local_files.dart';
import '../data/update_repository.dart';
import '../domain/update/update_manifest.dart';
import '../domain/update/update_policy.dart';
import '../platform/update_client.dart';
import '../platform/update_transfer.dart';
import 'update_download.dart';

export 'update_download.dart' show DownloadPhase, UpdateDownload;

enum InstallPhase {
  idle,
  checking,
  needsPermission,
  authorizing,
  denied,
  authorized,
  installing,
  cancelled,
  unavailable;

  bool get busy =>
      this == checking || this == authorizing || this == installing;
}

enum UpdateStatus {
  loading,
  unconfigured,
  idle,
  checking,
  current,
  available,
  networkError,
  invalid,
  incompatible,
  storageError,
}

class AppUpdateState {
  const AppUpdateState({
    this.status = UpdateStatus.loading,
    this.autoEnabled = true,
    this.lastCheck,
    this.skippedCode,
    this.skippedName,
    this.manifest,
    this.currentVersion = '',
    this.sdk = 0,
    this.debug = false,
    this.download = const UpdateDownload(),
    this.install = InstallPhase.idle,
  });
  final InstallPhase install;
  final UpdateDownload download;
  final UpdateStatus status;
  final bool autoEnabled, debug;
  final DateTime? lastCheck;
  final int? skippedCode;
  final String? skippedName;
  final UpdateManifest? manifest;
  final String currentVersion;
  final int sdk;
  bool get skipped =>
      manifest != null && (skippedCode ?? 0) >= manifest!.versionCode;
  bool get hasBadge =>
      status == UpdateStatus.available && (download.active || !skipped);
}

final appUpdateProvider = NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);

class AppUpdateController extends Notifier<AppUpdateState> {
  AppUpdateController({
    UpdateClient? client,
    UpdateRepository? repository,
    UpdateDownloader? downloader,
    UpdateInstaller? installer,
    DateTime Function()? clock,
  }) : _downloader =
           downloader ?? UpdateDownloader(cache: repository?.directory),
       _installer = installer ?? UpdateInstaller(),
       _client = client ?? UpdateClient(),
       _repository = repository ?? UpdateRepository(),
       _clock = clock ?? DateTime.now;

  final UpdateClient _client;
  final UpdateInstaller _installer;
  InstallPhase _install = InstallPhase.idle;
  int _foregroundEpoch = 0;
  final UpdateDownloader _downloader;
  final UpdateRepository _repository;
  final DateTime Function() _clock;
  final _writes = SerialTaskQueue();
  late Future<void> _ready;
  UpdateIdentity? _identity;
  UpdateRecord _record = const UpdateRecord();
  UpdateManifest? _accepted;
  UpdateStatus _resting = UpdateStatus.idle;
  int _generation = 0;
  int? _later;
  bool _running = false, _automatic = false, _opening = false;

  @override
  AppUpdateState build() {
    _downloader.onChange = () {
      if (_downloader.value.phase != DownloadPhase.ready) {
        _install = InstallPhase.idle;
      }
      _publish(_resting);
    };
    ref.onDispose(() {
      _downloader.dispose();
      _generation++;
      _client.cancel();
    });
    _ready = _load();
    return const AppUpdateState();
  }

  void _publish(UpdateStatus status) {
    if (!ref.mounted) return;
    state = AppUpdateState(
      status: status,
      download: _downloader.value,
      install: _install,
      autoEnabled: _identity != null && _record.auto,
      lastCheck: _record.attempt?.toLocal(),
      skippedCode: _record.skippedCode,
      skippedName: _record.skippedName,
      manifest: _accepted,
      currentVersion: _identity?.version ?? '',
      sdk: _identity?.sdk ?? 0,
      debug: _identity?.source.build == UpdateBuild.debug,
    );
  }

  UpdateStatus _classify(UpdateIdentity identity, UpdateManifest value) =>
      switch (identity.evaluate(value, _accepted)) {
        UpdateDecision.available => UpdateStatus.available,
        UpdateDecision.current => UpdateStatus.current,
        UpdateDecision.incompatible => UpdateStatus.incompatible,
        UpdateDecision.downgrade => UpdateStatus.invalid,
        UpdateDecision.wrongTarget || UpdateDecision.replay =>
          throw const FormatException('Rejected manifest'),
      };

  Future<void> _load() async {
    try {
      final identity = await _client.identity();
      if (identity == null || !ref.mounted) {
        _publish(UpdateStatus.unconfigured);
        return;
      }
      final record = await _repository.load(identity.source);
      if (!ref.mounted) return;
      if (record.envelope case final bytes?) {
        final value = await _client.verify(identity.source, bytes);
        _resting = _classify(identity, value);
        _accepted = value;
        if (_resting == UpdateStatus.available && ref.mounted) {
          await _downloader.recover(value);
        } else if (ref.mounted && identity.code >= value.versionCode) {
          await _downloader.removeInstalled(value);
        }
      }
      _record = record;
      _identity = identity;
      _publish(_resting);
    } catch (_) {
      // Do not silently discard an unreadable anti-replay watermark.
      _publish(UpdateStatus.storageError);
    }
  }

  Future<bool> _write(
    UpdateRecord Function(UpdateRecord) change, {
    int? generation,
    UpdateManifest? accepted,
    UpdateStatus? status,
  }) async {
    bool valid() =>
        ref.mounted && (generation == null || generation == _generation);
    var saved = false;
    try {
      await _writes.run(() async {
        if (!valid() || _identity == null) return;
        final next = change(_record);
        if (await _repository.save(_identity!.source, next, valid) &&
            ref.mounted) {
          _record = next;
          // If lifecycle changes during the atomic rename, the new watermark
          // is already committed. Keep it for the next comparison, but let
          // the generation check suppress all presentation of the late result.
          if (accepted != null) {
            _accepted = accepted;
            _resting = status!;
          }
          saved = true;
        }
      });
    } catch (_) {
      if (valid() && !_downloader.value.active) {
        _publish(UpdateStatus.storageError);
      }
    }
    return saved && valid();
  }

  Future<bool> check({required bool automatic}) async {
    if (_running || _downloader.value.active) return false;
    _running = true;
    _automatic = automatic;
    final generation = ++_generation;
    bool active() => ref.mounted && generation == _generation;
    try {
      if (!automatic &&
          state.status == UpdateStatus.storageError &&
          _identity == null) {
        _ready = _load();
      }
      await _ready;
      await _writes.pending;
      final identity = _identity;
      if (!active() || identity == null || _downloader.value.active) {
        return false;
      }
      final now = _clock().toUtc();
      final last = _record.attempt;
      if (automatic &&
          (!_record.auto ||
              (last != null &&
                  !now.isBefore(last) &&
                  now.difference(last) < UpdateConfig.checkInterval))) {
        return false;
      }
      _publish(UpdateStatus.checking);
      // Persist before networking so offline/failed attempts are throttled too.
      if (!await _write(
            (r) => r.change(attempt: now),
            generation: generation,
          ) ||
          !active()) {
        return false;
      }
      final bytes = await _client.fetch(identity.source);
      if (!active()) return false;
      final value = await _client.verify(identity.source, bytes);
      if (!active()) return false;
      final status = _classify(identity, value);
      if (!await _write(
            (r) => r.change(
              envelope: bytes,
              clear:
                  value.versionCode > (r.skippedCode ?? 0) ||
                  identity.code >= (r.skippedCode ?? 0),
            ),
            generation: generation,
            accepted: value,
            status: status,
          ) ||
          !active()) {
        return false;
      }
      _publish(status);
      return status == UpdateStatus.available &&
          (!automatic || (state.hasBadge && _later != value.versionCode));
    } on FormatException {
      if (active()) _publish(UpdateStatus.invalid);
    } catch (_) {
      if (active()) _publish(UpdateStatus.networkError);
    } finally {
      if (active()) _running = false;
    }
    return false;
  }

  void background() {
    _foregroundEpoch++;
    _downloader.pause();
    _cancelCheck();
  }

  void _cancelCheck() {
    if (!_running) return;
    ++_generation;
    _running = false;
    _client.cancel();
    if (state.status == UpdateStatus.checking) _publish(_resting);
  }

  void later() => _later = _accepted?.versionCode;

  Future<bool> _preference(UpdateRecord Function(UpdateRecord) change) async {
    if (!await _write(change) || !ref.mounted) return false;
    _publish(state.status);
    return true;
  }

  Future<bool> setAuto(bool value) {
    if (!value && _automatic) _cancelCheck();
    return _preference((r) => r.change(auto: value));
  }

  Future<bool> skip() async {
    final m = _accepted;
    if (state.status != UpdateStatus.available ||
        m == null ||
        _downloader.value.active) {
      return false;
    }
    return _preference(
      (r) => r.change(skip: m.versionCode, name: m.versionName),
    );
  }

  Future<bool> restore() => _preference((r) => r.change(clear: true));

  Future<void> startDownload() async {
    final target = _accepted;
    if (_running ||
        _opening ||
        target == null ||
        state.manifest != target ||
        state.status != UpdateStatus.available ||
        _identity?.evaluate(target, target) != UpdateDecision.available) {
      return;
    }
    await _downloader.start(target);
  }

  void pauseDownload() => _downloader.pause();

  Future<void> cancelDownload() async {
    if (_install.busy) return;
    final target = _accepted;
    if (target != null) await _downloader.cancel(target);
  }

  bool get _canInstall =>
      !_running &&
      !_opening &&
      !_install.busy &&
      !_downloader.clearing &&
      _downloader.value.phase == DownloadPhase.ready &&
      state.status == UpdateStatus.available &&
      _accepted != null &&
      state.manifest == _accepted;

  void _setInstall(InstallPhase phase) {
    _install = phase;
    _publish(_resting);
  }

  Future<void> openInstallSettings() async {
    if (!_canInstall ||
        (_install != InstallPhase.needsPermission &&
            _install != InstallPhase.denied)) {
      return;
    }
    _setInstall(InstallPhase.authorizing);
    try {
      final result = await _installer.settings();
      if (ref.mounted) {
        _setInstall(switch (result) {
          'authorized' => InstallPhase.authorized,
          'denied' => InstallPhase.denied,
          _ => InstallPhase.unavailable,
        });
      }
    } catch (_) {
      if (ref.mounted) _setInstall(InstallPhase.unavailable);
    }
  }

  /// A new explicit confirmation is required after every settings round trip.
  Future<void> installUpdate() async {
    if (!_canInstall) return;
    final target = _accepted!;
    final epoch = _foregroundEpoch;
    _setInstall(InstallPhase.checking);
    try {
      final identity = await _client.identity();
      final envelope = _record.envelope;
      if (!ref.mounted) return;
      if (identity == null || envelope == null) throw const FormatException();
      final signed = await _client.verify(identity.source, envelope);
      if (!ref.mounted) return;
      if (signed.payloadBase64 != target.payloadBase64 ||
          identity.evaluate(signed, target) != UpdateDecision.available) {
        throw const FormatException();
      }
      if (epoch != _foregroundEpoch) {
        _setInstall(InstallPhase.cancelled);
        return;
      }
      _setInstall(InstallPhase.installing);
      final result = await _installer.install(signed);
      if (!ref.mounted) return;
      if (result == 'invalid') throw const FormatException();
      _setInstall(switch (result) {
        'needsPermission' => InstallPhase.needsPermission,
        'cancelled' => InstallPhase.cancelled,
        _ => InstallPhase.unavailable,
      });
    } on FormatException {
      if (!ref.mounted) return;
      try {
        await _downloader.cancel(target, invalid: true);
      } on Object {
        // The downloader already published storageError.
      }
    } catch (_) {
      if (ref.mounted) _setInstall(InstallPhase.unavailable);
    }
  }

  Future<bool> openRelease() async {
    if (state.status != UpdateStatus.available ||
        _accepted == null ||
        state.manifest != _accepted) {
      return false;
    }
    return _open(_accepted);
  }

  Future<bool> openArchive() => _open(null);

  Future<bool> _open(UpdateManifest? manifest) async {
    if (_opening || _install.busy) return false;
    _opening = true;
    try {
      await _client.open(
        _identity?.source ??
            const UpdateSource(
              UpdateEnvironment.production,
              UpdateBuild.release,
            ),
        manifest,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      _opening = false;
    }
  }
}
