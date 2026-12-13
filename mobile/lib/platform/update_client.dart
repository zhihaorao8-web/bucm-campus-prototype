import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../config/update_config.dart';
import '../domain/update/update_manifest.dart';
import '../domain/update/update_policy.dart';
import 'app_platform.dart';
import 'update_verifier.dart';

class UpdateIdentity {
  const UpdateIdentity(
    this.source,
    this.version,
    this.code,
    this.sdk,
    this.signer,
  );
  final UpdateSource source;
  final String version, signer;
  final int code, sdk;

  UpdateDecision evaluate(UpdateManifest candidate, UpdateManifest? previous) =>
      evaluateUpdate(
        candidate,
        previous: previous,
        environment: source.environment,
        build: source.build,
        installedPackage: UpdateConfig.packageName,
        installedSigner: signer,
        installedCode: code,
        sdk: sdk,
      );
}

/// One foreground operation, with no shared cookies, headers or redirects.
class UpdateClient {
  HttpClient? _active;

  Future<UpdateIdentity?> identity() async {
    final environment = UpdateEnvironment.values
        .where((e) => e.name == UpdateConfig.channel)
        .firstOrNull;
    if (environment == null ||
        kProfileMode ||
        !RegExp(r'^[a-z0-9-]{1,40}$').hasMatch(UpdateConfig.keyId) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(UpdateConfig.signer) ||
        await appChannel.invokeMethod<bool>(
              'validateUpdateKey',
              UpdateConfig.spki,
            ) !=
            true) {
      return null;
    }
    final data = await appChannel.invokeMapMethod<String, dynamic>(
      'updateIdentity',
    );
    if (data == null ||
        data['packageName'] != UpdateConfig.packageName ||
        data['signer'] != UpdateConfig.signer ||
        (data['code'] as int) <= 0 ||
        (data['sdk'] as int) < 26) {
      return null;
    }
    return UpdateIdentity(
      UpdateSource(
        environment,
        kReleaseMode ? UpdateBuild.release : UpdateBuild.debug,
      ),
      data['version'] as String,
      data['code'] as int,
      data['sdk'] as int,
      UpdateConfig.signer,
    );
  }

  Future<UpdateManifest> verify(UpdateSource source, Uint8List bytes) =>
      verifyUpdateManifest(
        bytes,
        environment: source.environment,
        build: source.build,
      );

  Future<Uint8List> fetch(UpdateSource source) async {
    final client = _active = HttpClient()
      ..connectionTimeout = UpdateConfig.deadline;
    try {
      return await _read(client, source.feed).timeout(UpdateConfig.deadline);
    } finally {
      if (identical(client, _active)) _active = null;
      client.close(force: true);
    }
  }

  Future<Uint8List> _read(HttpClient client, Uri feed) async {
    final request = await client.getUrl(feed);
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw const HttpException('Update feed unavailable');
    }
    return readManifest(response, response.contentLength);
  }

  void cancel() => _active?.close(force: true);

  Future<void> open(UpdateSource source, UpdateManifest? manifest) {
    final page = manifest == null
        ? source.githubPage
        : source.releasePage(manifest);
    return appChannel.invokeMethod<void>('openUpdatePage', page.toString());
  }
}

Future<Uint8List> readManifest(Stream<List<int>> stream, int length) async {
  const limit = UpdateConfig.maxManifestBytes;
  if (length > limit) throw const FormatException('Oversized manifest');
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (buffer.length + chunk.length > limit) {
      throw const FormatException('Oversized manifest');
    }
    buffer.add(chunk);
  }
  return buffer.takeBytes();
}
