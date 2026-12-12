import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:campus_schedule/config/update_config.dart';
import 'package:campus_schedule/domain/update/update_manifest.dart';
import 'package:campus_schedule/domain/update/update_policy.dart';
import 'package:campus_schedule/platform/update_verifier.dart';
import 'package:flutter_test/flutter_test.dart';

const env = UpdateEnvironment.test;
const release = UpdateBuild.release;
const source = UpdateSource(env, release);
final signer = 'b' * 64;
late Uint8List fixture;
late Map<String, dynamic> envelope;

Map<String, dynamic> data() =>
    jsonDecode(utf8.decode(base64Decode(envelope['payload'] as String)))
        as Map<String, dynamic>;

Uint8List wire(Map<String, dynamic> contents) => utf8.encode(
  jsonEncode({
    ...envelope,
    'payload': base64Encode(utf8.encode(jsonEncode(contents))),
  }),
);

// Only used to isolate the post-verification schema and policy tests.
Future<UpdateManifest> parse(
  Map<String, dynamic> contents, {
  UpdateBuild build = release,
  UpdateEnvironment environment = env,
}) => UpdateManifest.verify(
  wire(contents),
  build: build,
  environment: environment,
  check: (_, _, _) async => true,
);

Future<UpdateManifest> read(Uint8List bytes) => UpdateManifest.verify(
  bytes,
  build: release,
  environment: env,
  check: (id, body, sig) async =>
      id == 'ephemeral' &&
      base64Encode(body) == envelope['payload'] &&
      base64Encode(sig) == envelope['signature'],
);

UpdateDecision decision(
  UpdateManifest m, {
  int code = 10,
  int sdk = 26,
  String? certificate,
  UpdateManifest? previous,
  UpdateBuild build = release,
}) => evaluateUpdate(
  m,
  previous: previous,
  environment: env,
  build: build,
  installedPackage: UpdateConfig.packageName,
  installedCode: code,
  installedSigner: certificate ?? signer,
  sdk: sdk,
);

void main() {
  setUpAll(() async {
    // Generate a fresh envelope and verify those exact bytes (plus tampered
    // variants) with the Android Java class before exercising Dart decoding.
    final result = await Process.run(
      Platform.isWindows ? 'python' : 'python3',
      ['../tests/test_update_manifest.py', '--fixture'],
      stdoutEncoding: null,
    );
    expect(result.exitCode, 0, reason: result.stderr.toString());
    fixture = Uint8List.fromList(result.stdout as List<int>);
    envelope = jsonDecode(utf8.decode(fixture)) as Map<String, dynamic>;
  });

  test(
    'offline generator to Android verifier to Dart, no implicit trust',
    () async {
      final m = await read(fixture);
      expect(m.changelog['features'], ['合成更新']);
      expect(m.sourceSha, 'a' * 40);
      expect(m.size, 17);
      expect(m.versionName, '1.10');
      expect(m.sequence, 20);
      expect(m.publishedAt, DateTime.utc(2026));
      await expectLater(
        verifyUpdateManifest(fixture, environment: env, build: release),
        throwsFormatException,
      );
      for (final edit in [
        {'signature': 'AA=='},
        {'keyId': 'unknown'},
        {'payload': 'e30='},
        {'payload': '%'},
        {'signature': ''},
        {'schemaVersion': 2},
        {'extra': true},
      ]) {
        await expectLater(
          read(utf8.encode(jsonEncode({...envelope, ...edit}))),
          throwsFormatException,
        );
      }
      await expectLater(
        read(wire(data()..['versionCode'] = 12)),
        throwsFormatException,
      );
    },
  );
  test(
    'reject unsigned U0, oversized, duplicate keys, invalid UTF-8',
    () async {
      for (final bytes in [
        utf8.encode('{"testOnly":true,"versionCode":24}'),
        Uint8List(UpdateConfig.maxManifestBytes + 1),
        utf8.encode(utf8.decode(fixture).replaceFirst('{', '{"keyId":"fake",')),
        Uint8List.fromList([255]),
      ]) {
        await expectLater(read(bytes), throwsFormatException);
      }
    },
  );
  test('signed target and field boundaries', () async {
    for (final change in <Map<String, Object?>>[
      {'versionCode': 0},
      {'versionCode': 11.0},
      {'sequence': -1},
      {'sequence': true},
      {'versionName': '../../2'},
      {'versionName': '1.0.0.0'},
      {'versionName': '1.0\n'},
      {'sourceSha': 'bad'},
      {'minSdk': 25},
      {'packageName': 'other'},
      {'buildType': 'debug'},
      {'environment': 'production'},
      {'keyId': 'changed'},
      {'publishedAt': '2026-02-30T00:00:00Z'},
      {'schemaVersion': 1.0},
      {
        'changelog': {
          'features': [1],
          'improvements': [],
          'fixes': [],
        },
      },
      {'url': 'https://other.invalid'},
      {'apk': null},
    ]) {
      await expectLater(
        parse(data()..addAll(change)),
        throwsFormatException,
        reason: change.keys.first,
      );
    }
    for (final edit in [
      {'size': 0},
      {'size': 1 << 31},
      {'sha256': 'g' * 64},
      {'signerSha256': 'bad'},
      {'url': 'https://other.invalid'},
      {'fileName': 'campus-schedule-1.10-android-debug.apk'},
    ]) {
      final obj = data();
      (obj['apk'] as Map).addAll(edit);
      await expectLater(parse(obj), throwsFormatException);
    }
  });

  test(
    'version codes, SDK, signer, sequence and conflicting replays',
    () async {
      final m = await read(fixture);
      expect(decision(m), UpdateDecision.available);
      expect(decision(m, code: 11), UpdateDecision.current);
      expect(decision(m, code: 12), UpdateDecision.downgrade);
      expect(decision(m, sdk: 25), UpdateDecision.incompatible);
      expect(decision(m, certificate: 'c' * 64), UpdateDecision.wrongTarget);
      expect(decision(m, build: UpdateBuild.debug), UpdateDecision.wrongTarget);
      expect(decision(m, previous: m), UpdateDecision.available);
      expect(
        decision(m, previous: await parse(data()..['sequence'] = 21)),
        UpdateDecision.replay,
      );
      expect(
        decision(m, previous: await parse(data()..['minSdk'] = 27)),
        UpdateDecision.replay,
      );
    },
  );

  test('fixed repositories, distinct feeds, tags and file names', () async {
    const prod = UpdateSource(UpdateEnvironment.production, release);
    const debug = UpdateSource(env, UpdateBuild.debug);
    final m = await read(fixture);
    expect(
      prod.feed.toString(),
      'https://cnb.cool/xiaoxinger/releases/-/git/raw/main/android/latest.json',
    );
    expect(debug.feed.path, endsWith('/android/debug.json'));
    expect(
      source.download(m).toString(),
      'https://cnb.cool/xiaoxinger/update-test/-/releases/download/v1.10-test/campus-schedule-1.10-android-release.apk',
    );
    expect(source.releasePage(m).path, endsWith('/tag/v1.10-test'));
    expect(source.githubPage.host, 'github.com');
    expect(() => prod.download(m), throwsFormatException);
    expect(() => debug.download(m), throwsFormatException);
    final obj = data()..['buildType'] = 'debug';
    obj['apk']['fileName'] = 'campus-schedule-1.10-android-debug.apk';
    expect(
      debug.download(await parse(obj, build: UpdateBuild.debug)).path,
      endsWith('-debug.apk'),
    );
    await expectLater(
      parse(data(), environment: UpdateEnvironment.production),
      throwsFormatException,
    );
  });

  test('a single HTTPS redirect only from the exact attachment', () async {
    final m = await read(fixture);
    final url = source.download(m);
    final path = '/assets/t/${'a' * 27}';
    final good = 'https://asset.cnb.cool$path';
    Uri follow(String s, {Uri? from}) =>
        source.redirect(m, from: from ?? url, location: s);
    expect(follow(good).host, 'asset.cnb.cool');
    expect(follow('https://asset.cnb.cool:443$path').port, 443);
    for (final bad in [
      'http://asset.cnb.cool$path',
      'https://asset.cnb.cool.evil.invalid$path',
      'https://user@asset.cnb.cool$path',
      'https://asset.cnb.cool:444$path',
      'https://asset.cnb.cool/x/..$path',
      'https://asset.cnb.cool/%2e%2e$path',
      'https://asset.cnb.cool/other',
      '$good#x',
      '$good?next=1',
      '$good\n',
      '//asset.cnb.cool$path',
      url.toString(),
    ]) {
      expect(() => follow(bad), throwsFormatException);
    }
    for (final from in [
      source.feed,
      source.releasePage(m),
      Uri.parse(good),
      url.replace(query: 'extra'),
    ]) {
      expect(() => follow(good, from: from), throwsFormatException);
    }
  });
}
