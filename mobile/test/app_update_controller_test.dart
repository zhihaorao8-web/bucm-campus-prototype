import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:campus_schedule/application/app_update_controller.dart';
import 'package:campus_schedule/config/update_config.dart';
import 'package:campus_schedule/data/update_repository.dart';
import 'package:campus_schedule/domain/update/update_manifest.dart';
import 'package:campus_schedule/domain/update/update_policy.dart';
import 'package:campus_schedule/platform/update_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const source = UpdateSource(UpdateEnvironment.test, UpdateBuild.release);
final signer = 'a' * 64;

Uint8List sample({int code = 25, int seq = 1, int sdk = 26, String? cert}) {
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
        'size': 1,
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

class FeedHttp extends Fake implements HttpClient {
  final request = FeedRequest();
  final urls = <Uri>[];
  bool closed = false;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    urls.add(url);
    return request;
  }

  @override
  void close({bool force = false}) => closed = force;
}

class FeedRequest extends Fake implements HttpClientRequest {
  @override
  bool followRedirects = true;
  @override
  Future<HttpClientResponse> close() async => RedirectResponse();
}

class RedirectResponse extends Fake implements HttpClientResponse {
  @override
  int get statusCode => HttpStatus.found;
}

void main() {
  late FakeClient client;
  late UpdateRepository repository;
  late DateTime now;
  late ProviderContainer container;
  late AppUpdateController controller;
  AppUpdateState current() => container.read(appUpdateProvider);
  void start() {
    container = ProviderContainer(
      overrides: [
        appUpdateProvider.overrideWith(
          () => AppUpdateController(
            client: client,
            repository: repository,
            clock: () => now,
          ),
        ),
      ],
    );
    controller = container.read(appUpdateProvider.notifier);
  }

  Future<bool> auto() => controller.check(automatic: true);
  Future<bool> manual() => controller.check(automatic: false);
  setUp(() async {
    final directory = await Directory.systemTemp.createTemp('updates-');
    addTearDown(() => directory.delete(recursive: true));
    now = DateTime.utc(2026, 12, 12);
    client = FakeClient();
    repository = UpdateRepository(directory: directory);
    start();
  });
  tearDown(() => container.dispose());

  test('unconfigured build never contacts a feed', () async {
    final disabled = ProviderContainer.test();
    expect(
      await disabled.read(appUpdateProvider.notifier).check(automatic: false),
      isFalse,
    );
    expect(disabled.read(appUpdateProvider).status, UpdateStatus.unconfigured);
  });
  test(
    '24h across restarts, cached bytes reverified, manual ignores auto and skip',
    () async {
      expect(await auto(), isTrue);
      expect(current().hasBadge, isTrue);
      expect(await controller.openRelease(), isTrue);
      expect(client.page, source.releasePage(current().manifest!));
      expect(await controller.skip(), isTrue);
      expect(current().hasBadge, isFalse);
      container.dispose();
      now = now.add(const Duration(hours: 23, minutes: 59));
      start();
      expect(await auto(), isFalse);
      expect(current().skipped, isTrue);
      expect(client.verifies, 2);
      expect(client.requests, 1);
      now = now.add(const Duration(minutes: 1));
      expect(await auto(), isFalse);
      expect(client.requests, 2);
      expect(await controller.setAuto(false), isTrue);
      now = now.add(const Duration(days: 2));
      expect(await auto(), isFalse);
      expect(client.requests, 2);
      expect(await manual(), isTrue);
      expect(await controller.restore(), isTrue);
      expect(current().hasBadge, isTrue);
      expect((await repository.load(source)).auto, isFalse);
      expect(
        (await repository.load(
          const UpdateSource(UpdateEnvironment.test, UpdateBuild.debug),
        )).envelope,
        isNull,
      );
      expect(
        (await repository.load(
          const UpdateSource(UpdateEnvironment.production, UpdateBuild.release),
        )).envelope,
        isNull,
      );
    },
  );
  test('later is session scoped, higher version clears skip', () async {
    await manual();
    controller.later();
    now = now.add(const Duration(days: 1));
    expect(await auto(), isFalse);
    expect(current().hasBadge, isTrue);
    expect(await manual(), isTrue);
    await controller.skip();
    now = now.add(const Duration(days: 1));
    client.response = () async => sample(seq: 2, code: 26);
    expect(await auto(), isTrue);
    expect(current().skippedCode, isNull);
  });
  test(
    'failure is throttled, manual can retry, wrong signer never opens',
    () async {
      client.response = () async => throw TimeoutException('synthetic');
      expect(await auto(), isFalse);
      expect(current().status, UpdateStatus.networkError);
      expect(await auto(), isFalse);
      expect(client.requests, 1);
      client.response = () async => sample(cert: 'd' * 64);
      expect(await manual(), isFalse);
      expect(current().status, UpdateStatus.invalid);
      expect(await controller.openRelease(), isFalse);
      expect(await controller.openArchive(), isTrue);
      expect(client.page, source.githubPage);
      client.response = () async => sample(code: 24);
      expect(await manual(), isFalse);
      expect(current().status, UpdateStatus.current);
      client.response = () async => sample(seq: 2, sdk: 33);
      expect(await manual(), isFalse);
      expect(current().status, UpdateStatus.incompatible);
      expect(await controller.openRelease(), isFalse);
    },
  );
  test(
    'replay, conflict, tampered stored signature fail closed after restart',
    () async {
      client.response = () async => sample(seq: 4);
      expect(await manual(), isTrue);
      container.dispose();
      start();
      for (final seq in [3, 4]) {
        client.response = () async => sample(seq: seq, code: 33);
        expect(await manual(), isFalse);
        expect(current().status, UpdateStatus.invalid);
        expect((await repository.load(source)).envelope, sample(seq: 4));
      }
      container.dispose();
      client.trusted = false;
      start();
      expect(await manual(), isFalse);
      expect(current().status, UpdateStatus.storageError);
      expect(client.requests, 3);
      expect(await controller.setAuto(true), isFalse);
    },
  );
  test(
    'in-flight duplicate, cancellation, and late response after a newer manual check',
    () async {
      final late = Completer<Uint8List>();
      client.response = () => late.future;
      final pending = auto();
      await client.started.future;
      expect(await manual(), isFalse);
      expect(client.requests, 1);
      controller.background();
      expect(client.cancelled, 1);
      client.response = () async => sample(seq: 2);
      expect(await manual(), isTrue);
      late.complete(sample(seq: 3));
      expect(await pending, isFalse);
      expect(current().manifest!.sequence, 2);
      expect((await repository.load(source)).envelope, sample(seq: 2));
    },
  );
  test(
    'switch off during automatic check discards response and persists preference',
    () async {
      final late = Completer<Uint8List>();
      client.response = () => late.future;
      final pending = auto();
      await client.started.future;
      await controller.setAuto(false);
      late.complete(sample());
      expect(await pending, isFalse);
      expect(current().autoEnabled, isFalse);
      expect(current().manifest, isNull);
      expect((await repository.load(source)).auto, isFalse);
    },
  );
  test('only one HTTPS request to exact CNB feed, redirects refused', () async {
    final http = FeedHttp();
    await HttpOverrides.runZoned(() async {
      await expectLater(
        UpdateClient().fetch(source),
        throwsA(isA<HttpException>()),
      );
    }, createHttpClient: (_) => http);
    expect(http.urls, [source.feed]);
    expect(http.request.followRedirects, isFalse);
    expect(http.connectionTimeout, UpdateConfig.deadline);
    expect(http.closed, isTrue);
  });
  test(
    'feed limits apply before and during reading, including chunked bodies',
    () async {
      const limit = UpdateConfig.maxManifestBytes;
      await expectLater(
        readManifest(const Stream.empty(), limit + 1),
        throwsFormatException,
      );
      await expectLater(
        readManifest(
          Stream.fromIterable([
            Uint8List(limit),
            [0],
          ]),
          -1,
        ),
        throwsFormatException,
      );
      expect(await readManifest(Stream.value([1, 2]), -1), [1, 2]);
    },
  );
}
