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

class Headers extends Fake implements HttpHeaders {
  final values = <String, List<String>>{};
  @override
  List<String>? operator [](String name) => values[name];
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name] = [value.toString()];
  }
}

class Reply extends Fake implements HttpClientResponse {
  Reply(
    this.statusCode, {
    this.contentLength = -1,
    this.chunks = const [],
    String? range,
    String? location,
  }) {
    if (range != null) headers.set('content-range', range);
    if (location != null) headers.set('location', location);
  }
  @override
  final int statusCode;
  @override
  final int contentLength;
  final List<List<int>> chunks;
  @override
  final Headers headers = Headers();
  @override
  bool get isRedirect => statusCode == 302;
  @override
  Stream<List<int>> timeout(
    Duration timeLimit, {
    void Function(EventSink<List<int>>)? onTimeout,
  }) => Stream.fromIterable(chunks);
}

class Request extends Fake implements HttpClientRequest {
  Request(this.reply);
  final Reply reply;
  @override
  final headers = Headers();
  @override
  bool followRedirects = true;
  @override
  Future<HttpClientResponse> close() async => reply;
}

class Transport extends Fake implements HttpClient {
  Transport(this.request);
  final Request request;
  Uri? url;
  bool closed = false;
  @override
  bool autoUncompress = true;
  @override
  Duration? connectionTimeout;
  @override
  Future<HttpClientRequest> getUrl(Uri uri) async {
    url = uri;
    return request;
  }

  @override
  void close({bool force = false}) {
    closed = force;
  }
}

class DelayedTransfer extends UpdateTransfer {
  final started = Completer<void>();
  final response = Completer<ApkResponse>();
  @override
  Future<ApkResponse> open(UpdateManifest target, int offset) {
    started.complete();
    return response.future;
  }
}

void main() {
  late Directory cache;
  late UpdateFiles files;
  late UpdateManifest target;
  late UpdateDownloader download;
  late FakeClient client;
  late List<Transport> requests;
  late bool trusted;
  late int verifies;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('u3-');
    client = FakeClient()..response = () async => sample(size: 5);
    target = await client.verify(source, await client.response());
    files = await UpdateFiles.resolve(target, cache: cache);
    requests = [];
    trusted = true;
    verifies = 0;
    download = UpdateDownloader(
      cache: cache,
      verify: (m) async {
        verifies++;
        expect(m.sha256, target.sha256);
        return trusted;
      },
    );
  });
  tearDown(() async {
    download.dispose();
    await cache.delete(recursive: true);
  });
  Future<void> respond(
    List<Reply> replies, [
    Future<void> Function()? run,
  ]) async {
    await HttpOverrides.runZoned(
      run ?? () => download.start(target),
      createHttpClient: (_) {
        final http = Transport(Request(replies.removeAt(0)));
        requests.add(http);
        return http;
      },
    );
    expect(replies, isEmpty);
    for (final http in requests) {
      expect(http.request.followRedirects, isFalse);
      expect(http.autoUncompress, isFalse);
      expect(http.closed, isTrue);
      expect(http.request.headers['accept-encoding'], ['identity']);
    }
  }

  test(
    'partial response survives restart, resumes at exact offset with fresh CNB redirect',
    () async {
      await respond([
        Reply(
          200,
          chunks: [
            [1, 2],
          ],
        ),
      ]);
      expect(download.value.phase, DownloadPhase.networkError);
      await download.recover(target);
      expect(download.value.phase, DownloadPhase.paused);
      expect(download.value.bytes, 2);
      final location = 'https://asset.cnb.cool/assets/t/${'a' * 27}';
      await respond([
        Reply(302, location: location),
        Reply(
          206,
          range: 'bytes 2-4/5',
          contentLength: 3,
          chunks: [
            [3],
            [4, 5],
          ],
        ),
      ]);
      expect(requests[1].url, source.download(target));
      expect(requests[2].url.toString(), location);
      for (final http in requests.skip(1)) {
        expect(http.request.headers['range'], ['bytes=2-']);
      }
      expect(download.value.phase, DownloadPhase.ready);
      expect(await files.ready.readAsBytes(), [1, 2, 3, 4, 5]);
      expect(await files.part.exists(), isFalse);
      expect(verifies, 1);
      await download.recover(target);
      expect(download.value.phase, DownloadPhase.paused);
      await respond([]);
      expect(verifies, 2);
      await download.cancel(target);
      expect(await files.ready.exists(), isFalse);
      expect(download.value.active, isFalse);
    },
  );

  test('server ignores Range: truncate before writing full body', () async {
    await files.prepare(5);
    await files.part.writeAsBytes([9, 9]);
    await respond([
      Reply(
        200,
        contentLength: 5,
        chunks: [
          [1, 2, 3, 4, 5],
        ],
      ),
    ]);
    expect(requests.single.request.headers['range'], ['bytes=2-']);
    expect(await files.ready.readAsBytes(), [1, 2, 3, 4, 5]);
  });

  test(
    'reject malformed ranges, oversized chunks, untrusted redirect and second hop',
    () async {
      final location = 'https://asset.cnb.cool/assets/t/${'b' * 27}';
      for (final replies in [
        [Reply(206, range: 'bytes 0-4/5')],
        [Reply(206, range: 'bytes 2-4/6')],
        [Reply(206, range: 'bytes 2-4/5', contentLength: 5)],
        [Reply(200)..headers.set(HttpHeaders.contentEncodingHeader, 'gzip')],
        [Reply(200, range: 'bytes 0-4/5')],
        [
          Reply(302)..headers.values['location'] = [location, location],
        ],
        [
          Reply(
            200,
            chunks: [
              [1, 2, 3, 4, 5, 6],
            ],
          ),
        ],
        [Reply(416)],
        [Reply(302, location: 'https://other.invalid/a')],
        [Reply(302, location: location), Reply(302, location: location)],
      ]) {
        await files.prepare(5);
        await files.part.writeAsBytes([1, 2]);
        await respond(replies);
        expect(download.value.phase, DownloadPhase.invalid);
        expect(await files.part.exists(), isFalse);
        expect(await files.ready.exists(), isFalse);
      }
      expect(verifies, 0);
    },
  );

  test('corrupt APK removed, retry restarts without Range', () async {
    trusted = false;
    await respond([
      Reply(
        200,
        chunks: [
          [1, 2, 3, 4, 5],
        ],
      ),
    ]);
    expect(download.value.phase, DownloadPhase.invalid);
    expect(await files.part.exists(), isFalse);
    trusted = true;
    await respond([
      Reply(
        200,
        chunks: [
          [1, 2, 3, 4, 5],
        ],
      ),
    ]);
    expect(requests.last.request.headers['range'], isNull);
    expect(download.value.phase, DownloadPhase.ready);
  });

  test('unwritable cache fails before the first request', () async {
    final blocked = File('${cache.path}/blocked');
    await blocked.writeAsString('unchanged');
    download = UpdateDownloader(cache: Directory(blocked.path));
    await respond([]);
    expect(download.value.phase, DownloadPhase.storageError);
    expect(await blocked.readAsString(), 'unchanged');
    expect(requests, isEmpty);
  });

  test(
    'restart verifies the saved manifest and waits for explicit resume',
    () async {
      final repository = UpdateRepository(directory: cache);
      await repository.save(
        source,
        UpdateRecord(envelope: await client.response()),
        () => true,
      );
      await files.prepare(target.size);
      await files.part.writeAsBytes([1, 2]);
      final container = ProviderContainer.test(
        overrides: [
          appUpdateProvider.overrideWith(
            () => AppUpdateController(
              client: client,
              repository: repository,
              downloader: download,
            ),
          ),
        ],
      );
      final controller = container.read(appUpdateProvider.notifier);
      final count = client.verifies;
      expect(await controller.check(automatic: true), isFalse);
      expect(client.verifies, count + 1);
      expect(client.requests, 0);
      expect(download.value.phase, DownloadPhase.paused);
      expect(download.value.bytes, 2);
      await respond([
        Reply(
          206,
          range: 'bytes 2-4/5',
          chunks: [
            [3, 4, 5],
          ],
        ),
      ], controller.startDownload);
      expect(download.value.phase, DownloadPhase.ready);
      expect(await files.ready.readAsBytes(), [1, 2, 3, 4, 5]);
      expect(await controller.check(automatic: true), isFalse);
      await controller.cancelDownload();
      expect(await files.length(), 0);
      expect((await repository.load(source)).envelope, isNotNull);
    },
  );

  test(
    'cancel during verification suppresses late success and clears file',
    () async {
      final pending = Completer<bool>();
      final started = Completer<void>();
      download = UpdateDownloader(
        cache: cache,
        verify: (_) {
          started.complete();
          return pending.future;
        },
      );
      final states = <DownloadPhase>[];
      download.onChange = () => states.add(download.value.phase);
      await files.prepare(5);
      await files.part.writeAsBytes([1, 2, 3, 4, 5]);
      final task = download.start(target);
      await started.future;
      final cancel = download.cancel(target);
      pending.complete(true);
      await Future.wait([task, cancel]);
      expect(states, isNot(contains(DownloadPhase.ready)));
      expect(download.value.phase, DownloadPhase.idle);
      expect(await files.length(), 0);
    },
  );

  test(
    'foreground controller gates eligibility, suppresses duplicate, pauses and ignores late response',
    () async {
      final first = DelayedTransfer();
      var calls = 0;
      download = UpdateDownloader(
        cache: cache,
        createTransfer: () {
          calls++;
          return first;
        },
      );
      final container = ProviderContainer.test(
        overrides: [
          appUpdateProvider.overrideWith(
            () => AppUpdateController(
              client: client,
              repository: UpdateRepository(directory: cache),
              downloader: download,
            ),
          ),
        ],
      );
      final controller = container.read(appUpdateProvider.notifier);
      await controller.startDownload();
      expect(calls, 0);
      expect(await controller.check(automatic: false), isTrue);
      final pending = controller.startDownload();
      await first.started.future;
      await controller.startDownload();
      expect(calls, 1);
      expect(await controller.skip(), isFalse);
      expect(await controller.check(automatic: true), isFalse);
      await controller.setAuto(false);
      expect(download.value.phase, DownloadPhase.downloading);
      controller.background();
      expect(download.value.phase, DownloadPhase.paused);
      first.response.complete((offset: 0, body: Stream.value([1, 2, 3, 4, 5])));
      await pending;
      expect(download.value.phase, DownloadPhase.paused);
      expect(await files.length(), 0);
      expect(await controller.check(automatic: false), isFalse);
      expect(await controller.openRelease(), isTrue);
      await controller.cancelDownload();
      expect(download.value.active, isFalse);
      expect(await controller.check(automatic: false), isTrue);
    },
  );
}
