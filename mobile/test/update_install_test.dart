import 'dart:async';
import 'dart:io';

import 'package:campus_schedule/application/app_update_controller.dart';
import 'package:campus_schedule/application/update_download.dart'
    show UpdateDownloader;
import 'package:campus_schedule/data/update_files.dart';
import 'package:campus_schedule/data/update_repository.dart';
import 'package:campus_schedule/domain/update/update_manifest.dart';
import 'package:campus_schedule/platform/update_transfer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/update_fixture.dart';

class _Installer extends UpdateInstaller {
  int installs = 0, settingsCalls = 0;
  Future<String> Function() result = () async => 'needsPermission';
  String permission = 'denied';
  @override
  Future<String> install(UpdateManifest target) {
    installs++;
    return result();
  }

  @override
  Future<String> settings() async {
    settingsCalls++;
    return permission;
  }
}

void main() {
  late Directory cache;
  late FakeClient client;
  late _Installer installer;
  late UpdateFiles files;
  late UpdateRepository repo;
  late ProviderContainer container;
  late AppUpdateController controller;
  AppUpdateState state() => container.read(appUpdateProvider);

  Future<void> boot({int code = 25}) async {
    final bytes = sample(code: code);
    final manifest = await client.verify(source, bytes);
    files = await UpdateFiles.resolve(manifest, cache: cache);
    await files.prepare(1);
    await files.ready.writeAsBytes([1]);
    await repo.save(
      source,
      UpdateRecord(envelope: bytes, auto: false),
      () => true,
    );
    container = ProviderContainer.test(
      overrides: [
        appUpdateProvider.overrideWith(
          () => AppUpdateController(
            client: client,
            repository: repo,
            installer: installer,
            downloader: UpdateDownloader(
              cache: cache,
              verify: (_) async => true,
            ),
          ),
        ),
      ],
    );
    controller = container.read(appUpdateProvider.notifier);
    await controller.check(automatic: true);
    await controller.installUpdate();
    expect(installer.installs, 0);
    if (code > 24) {
      expect(state().download.phase, DownloadPhase.paused);
      await controller.startDownload();
      expect(state().download.phase, DownloadPhase.ready);
    }
  }

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('synthetic-update-install-');
    repo = UpdateRepository(directory: cache);
    client = FakeClient();
    installer = _Installer();
  });
  tearDown(() async => cache.delete(recursive: true));

  test(
    'settings only on request; granting permission cannot launch installation',
    () async {
      await boot();
      await controller.openInstallSettings();
      expect(installer.settingsCalls, 0);
      await controller.installUpdate();
      expect(state().install, InstallPhase.needsPermission);
      await controller.openInstallSettings();
      expect(state().install, InstallPhase.denied);
      installer.permission = 'authorized';
      await controller.openInstallSettings();
      expect(state().install, InstallPhase.authorized);
      expect(installer.installs, 1);
      final count = client.verifies;
      installer.result = () async => 'cancelled';
      await controller.installUpdate();
      expect(client.verifies, count + 1);
      expect(state().install, InstallPhase.cancelled);
      expect(await files.ready.exists(), isTrue);
      installer.result = () async => 'unavailable';
      await controller.installUpdate();
      expect(state().install, InstallPhase.unavailable);
      expect(await controller.openRelease(), isTrue);
      await controller.cancelDownload();
      expect(state().install, InstallPhase.idle);
      expect(await files.length(), 0);
    },
  );
  test(
    'installer owns the file until return, even across background',
    () async {
      await boot();
      final launched = Completer<void>();
      final done = Completer<String>();
      installer.result = () {
        launched.complete();
        return done.future;
      };
      final handoff = controller.installUpdate();
      await launched.future;
      controller.background();
      await controller.cancelDownload();
      await controller.installUpdate();
      expect(await controller.openRelease(), isFalse);
      expect(state().install, InstallPhase.installing);
      expect(installer.installs, 1);
      expect(await files.ready.exists(), isTrue);
      done.complete('cancelled');
      await handoff;
      expect(state().install, InstallPhase.cancelled);
    },
  );
  test('background during recheck invalidates pending confirmation', () async {
    await boot();
    final handoff = controller.installUpdate();
    controller.background();
    await handoff;
    expect(installer.installs, 0);
    expect(state().install, InstallPhase.cancelled);
  });
  for (final invalidSignature in [false, true]) {
    test(
      'invalid signed envelope or APK clears the file: signature=$invalidSignature',
      () async {
        await boot();
        client.trusted = !invalidSignature;
        installer.result = () async => 'invalid';
        await controller.installUpdate();
        expect(installer.installs, invalidSignature ? 0 : 1);
        expect(state().download.phase, DownloadPhase.invalid);
        expect(await files.length(), 0);
      },
    );
  }
  test(
    'current version cleans the cache and preserves replay protection',
    () async {
      await boot(code: 24);
      expect(state().status, UpdateStatus.current);
      expect(await files.length(), 0);
      expect((await repo.load(source)).envelope, isNotNull);
    },
  );
}
