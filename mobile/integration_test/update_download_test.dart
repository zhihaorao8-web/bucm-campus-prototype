import 'dart:convert';
import 'dart:io';

import 'package:campus_schedule/application/update_download.dart';
import 'package:campus_schedule/config/update_config.dart';
import 'package:campus_schedule/data/update_files.dart';
import 'package:campus_schedule/domain/update/update_manifest.dart';
import 'package:campus_schedule/domain/update/update_policy.dart';
import 'package:campus_schedule/platform/update_client.dart';
import 'package:campus_schedule/platform/update_transfer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _MeasuredTransfer extends UpdateTransfer {
  _MeasuredTransfer(this.positions);
  final List<int> positions;

  @override
  Future<ApkResponse> open(UpdateManifest target, int offset) async {
    final response = await super.open(target, offset);
    positions.add(response.offset);
    return response;
  }
}

/// Opt-in transport and archive test, not the production eligibility check.
/// Never install this file. Only use an isolated emulator and test pins.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'test feed attachment resumes and passes Android archive checks',
    (tester) async {
      const network = bool.fromEnvironment('U3_PUBLIC_SAMPLE');
      if (!network) fail('Enable U3_PUBLIC_SAMPLE on an isolated emulator');
      final client = UpdateClient();
      final identity = (await client.identity())!;
      expect(identity.source.environment, UpdateEnvironment.test);
      const source = UpdateSource(UpdateEnvironment.test, UpdateBuild.release);
      final target = await client.verify(
        source,
        base64Decode(const String.fromEnvironment('U2_SAMPLE')),
      );
      expect(target.versionName, '0.64');
      expect(target.signerSha256, identity.signer);
      expect(identity.evaluate(target, null), UpdateDecision.wrongTarget);
      final files = await UpdateFiles.resolve(target);
      final positions = <int>[];
      final download = UpdateDownloader(
        createTransfer: () => _MeasuredTransfer(positions),
      );
      addTearDown(() async {
        download.dispose();
        await files.clear();
      });
      await files.clear();
      download.onChange = () {
        final current = download.value;
        if (current.phase == DownloadPhase.downloading &&
            current.bytes > 0 &&
            current.bytes < target.size) {
          download.pause();
        }
      };
      await download.start(target);
      expect(download.value.phase, DownloadPhase.paused);
      final offset = await files.part.length();
      expect(offset, inExclusiveRange(0, target.size));
      download.onChange = null;
      await download.start(target);
      expect(download.value.phase, DownloadPhase.ready);
      expect(positions, [0, offset]);
      expect(await files.ready.length(), target.size);
      expect(await files.part.exists(), isFalse);
      await files.ready.rename(files.part.path);
      final handle = await files.part.open(mode: FileMode.append);
      await handle.setPosition(0);
      await handle.writeByte(0);
      await handle.close();
      expect(await files.part.length(), target.size);
      expect(await verifyUpdateApk(target), isFalse);
      await download.cancel(target);
      expect(await files.part.exists(), isFalse);
      expect(await files.ready.exists(), isFalse);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
