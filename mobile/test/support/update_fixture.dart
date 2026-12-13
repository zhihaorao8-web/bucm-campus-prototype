import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:campus_schedule/config/update_config.dart';
import 'package:campus_schedule/domain/update/update_manifest.dart';
import 'package:campus_schedule/domain/update/update_policy.dart';
import 'package:campus_schedule/platform/update_client.dart';

const source = UpdateSource(UpdateEnvironment.test, UpdateBuild.release);
final signer = 'a' * 64;

Uint8List sample({
  int code = 25,
  int seq = 1,
  int sdk = 26,
  String? cert,
  int size = 1,
}) {
  final payload = utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'keyId': 'test',
      'environment': 'test',
      'sequence': seq,
      'packageName': UpdateConfig.packageName,
      'versionCode': code,
      'versionName': '0.$code',
      'buildType': 'release',
      'minSdk': sdk,
      'publishedAt': '2026-12-12T00:00:00Z',
      'sourceSha': 'c' * 40,
      'changelog': {
        'features': ['合成'],
        'improvements': [],
        'fixes': [],
      },
      'apk': {
        'fileName': 'campus-schedule-0.$code-android-release.apk',
        'size': size,
        'sha256': 'b' * 64,
        'signerSha256': cert ?? signer,
      },
    }),
  );
  return utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'keyId': 'test',
      'payload': base64Encode(payload),
      'signature': 'AA==',
    }),
  );
}

class FakeClient extends UpdateClient {
  var requests = 0, verifies = 0, cancelled = 0;
  var trusted = true;
  Future<Uint8List> Function() response = () async => sample();
  final started = Completer<void>();
  Uri? page;
  @override
  Future<UpdateIdentity?> identity() async =>
      UpdateIdentity(source, '0.64', 24, 32, signer);
  @override
  Future<Uint8List> fetch(UpdateSource source) {
    requests++;
    if (!started.isCompleted) started.complete();
    return response();
  }

  @override
  void cancel() {
    cancelled++;
  }

  @override
  Future<UpdateManifest> verify(UpdateSource source, Uint8List bytes) {
    verifies++;
    return UpdateManifest.verify(
      bytes,
      environment: source.environment,
      build: source.build,
      check: (_, _, _) async => trusted,
    );
  }

  @override
  Future<void> open(UpdateSource source, UpdateManifest? manifest) async {
    page = manifest == null ? source.githubPage : source.releasePage(manifest);
  }
}
