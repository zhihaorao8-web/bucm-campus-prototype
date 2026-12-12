import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../config/update_config.dart';
import '../domain/update/update_manifest.dart';
import '../domain/update/update_policy.dart';
import 'app_platform.dart';

typedef ApkResponse = ({int offset, Stream<List<int>> body});

/// Single use. Even on resume, start at CNB with a new client for each hop.
class UpdateTransfer {
  HttpClient? _client;
  bool _closed = false;

  void close() {
    _closed = true;
    _client?.close(force: true);
    _client = null;
  }

  Future<HttpClientResponse> _request(Uri url, int offset) async {
    if (_closed) throw const HttpException('Cancelled');
    _client?.close(force: true);
    final client = _client = HttpClient()
      ..connectionTimeout = UpdateConfig.deadline
      ..autoUncompress = false;
    final request = await client.getUrl(url);
    if (_closed) {
      request.abort();
      throw const HttpException('Cancelled');
    }
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (offset > 0) {
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
    }
    return request.close();
  }

  Future<ApkResponse> open(UpdateManifest target, int offset) async {
    final source = UpdateSource(target.environment, target.build);
    final start = source.download(target);
    var response = await _request(start, offset).timeout(UpdateConfig.deadline);
    if (response.isRedirect) {
      final location = _header(response, HttpHeaders.locationHeader);
      final next = source.redirect(
        target,
        from: start,
        location: location ?? '',
      );
      response = await _request(next, offset).timeout(UpdateConfig.deadline);
    }
    if (response.isRedirect || response.statusCode == 416) {
      throw const FormatException('Invalid update response');
    }
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.partialContent) {
      throw const HttpException('Attachment unavailable');
    }
    final encoding = _header(response, HttpHeaders.contentEncodingHeader);
    if (encoding != null && encoding.toLowerCase() != 'identity') {
      throw const FormatException('Encoded update response');
    }
    final range = _header(response, HttpHeaders.contentRangeHeader);
    final append = response.statusCode == HttpStatus.partialContent;
    final expected = 'bytes $offset-${target.size - 1}/${target.size}';
    if (append ? range != expected : range != null) {
      throw const FormatException('Unexpected update range');
    }
    // A server ignoring Range may send the full object. Truncate, never append.
    final position = append ? offset : 0;
    if (response.contentLength != -1 &&
        response.contentLength != target.size - position) {
      throw const FormatException('Unexpected update length');
    }
    return (
      offset: position,
      body: response.timeout(UpdateConfig.downloadIdleTimeout),
    );
  }

  String? _header(HttpClientResponse response, String name) {
    final values = response.headers[name];
    if (values == null) return null;
    if (values.length != 1) throw const FormatException('Ambiguous header');
    return values.single;
  }
}

class VerificationPaused implements Exception {}

Future<void> stopUpdateVerification() async {
  try {
    await appChannel.invokeMethod<void>('cancelUpdateVerification');
  } catch (_) {
    // The generation guard still rejects any late verification result.
  }
}

Map<String, Object> _packageArguments(UpdateManifest target) => {
  'environment': target.environment.name,
  'build': target.build.name,
  'size': target.size,
  'sha256': target.sha256,
  'signer': target.signerSha256,
  'code': target.versionCode,
  'version': target.versionName,
  'minSdk': target.minSdk,
};

class UpdateInstaller {
  Future<String> settings() async =>
      await appChannel.invokeMethod<String>('openInstallSettings') ??
      'unavailable';

  Future<String> install(UpdateManifest target) async {
    try {
      return await appChannel.invokeMethod<String>(
            'installUpdateApk',
            _packageArguments(target),
          ) ??
          'unavailable';
    } on PlatformException catch (error) {
      if (error.code == 'UPDATE_PAUSED') return 'cancelled';
      rethrow;
    }
  }
}

Future<bool> verifyUpdateApk(UpdateManifest target) async {
  try {
    return await appChannel.invokeMethod<bool>(
          'verifyUpdateApk',
          _packageArguments(target),
        ) ==
        true;
  } on PlatformException catch (error) {
    if (error.code == 'UPDATE_PAUSED') throw VerificationPaused();
    rethrow;
  }
}
