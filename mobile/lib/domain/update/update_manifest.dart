import 'dart:convert';
import 'dart:typed_data';

import '../../config/update_config.dart';

typedef UpdateSignatureCheck =
    Future<bool> Function(String keyId, Uint8List payload, Uint8List signature);

/// Only constructed after signature and schema checks. A cached payload must
/// pass through [verify] again before use.
final class UpdateManifest {
  const UpdateManifest._({
    required this.environment,
    required this.build,
    required this.sequence,
    required this.versionName,
    required this.versionCode,
    required this.minSdk,
    required this.publishedAt,
    required this.sourceSha,
    required this.changelog,
    required this.fileName,
    required this.size,
    required this.sha256,
    required this.signerSha256,
    required this.payloadBase64,
  });

  final UpdateEnvironment environment;
  final UpdateBuild build;
  final int sequence, versionCode, minSdk, size;
  final String versionName, sourceSha, fileName, sha256, signerSha256;
  final DateTime publishedAt;
  final Map<String, List<String>> changelog;
  final String payloadBase64;

  static Future<UpdateManifest> verify(
    Uint8List bytes, {
    required UpdateSignatureCheck check,
    required UpdateEnvironment environment,
    required UpdateBuild build,
  }) async {
    if (bytes.isEmpty || bytes.length > UpdateConfig.maxManifestBytes) {
      throw const FormatException('Invalid envelope length');
    }
    final envelope = _decode(bytes, 'schemaVersion keyId payload signature');
    final keyId = _text(envelope, 'keyId', RegExp(r'^[a-z0-9-]{1,40}$'));
    final payload = _base64(envelope['payload']);
    final signature = _base64(envelope['signature']);
    if (signature.length > 72 || !await check(keyId, payload, signature)) {
      throw const FormatException('Invalid update signature');
    }

    final data = _decode(
      payload,
      'schemaVersion keyId environment sequence packageName versionName '
      'versionCode buildType minSdk publishedAt sourceSha changelog apk',
    );
    if (data['keyId'] != keyId ||
        data['environment'] != environment.name ||
        data['packageName'] != UpdateConfig.packageName ||
        data['buildType'] != build.name) {
      throw const FormatException('Mismatched update target');
    }

    final name = _text(
      data,
      'versionName',
      RegExp(r'^[0-9]{1,9}\.[0-9]{1,9}(?:\.[0-9]{1,9})?$'),
    );
    final date = _text(
      data,
      'publishedAt',
      RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'),
    );
    final instant = DateTime.parse(date);
    if (instant.toIso8601String() != date.replaceFirst('Z', '.000Z')) {
      throw const FormatException('Invalid publication date');
    }
    final changes = _object(data['changelog'], 'features improvements fixes');
    final notes = <String, List<String>>{};
    for (final entry in changes.entries) {
      final lines = entry.value;
      if (lines is! List ||
          lines.length > 32 ||
          lines.any(
            (s) =>
                s is! String ||
                s.trim().isEmpty ||
                s.length > 512 ||
                s.contains(RegExp(r'[\x00-\x1f\x7f]')),
          )) {
        throw const FormatException('Invalid release notes');
      }
      notes[entry.key] = List<String>.unmodifiable(lines);
    }
    final apk = _object(data['apk'], 'fileName size sha256 signerSha256');
    final file = 'campus-schedule-$name-android-${build.name}.apk';
    if (apk['fileName'] != file) {
      throw const FormatException('Wrong APK file');
    }
    final digest = RegExp(r'^[a-f0-9]{64}$');
    return UpdateManifest._(
      environment: environment,
      build: build,
      sequence: _number(data, 'sequence'),
      versionCode: _number(data, 'versionCode'),
      versionName: name,
      minSdk: _number(data, 'minSdk', min: 26, max: 1000),
      publishedAt: instant,
      sourceSha: _text(data, 'sourceSha', RegExp(r'^[a-f0-9]{40}$')),
      changelog: Map.unmodifiable(notes),
      fileName: file,
      size: _number(apk, 'size', max: UpdateConfig.maxApkBytes),
      sha256: _text(apk, 'sha256', digest),
      signerSha256: _text(apk, 'signerSha256', digest),
      payloadBase64: envelope['payload'] as String,
    );
  }
}

Map<String, dynamic> _object(Object? value, String fields) {
  final expected = fields.split(' ');
  if (value is! Map<String, dynamic> ||
      value.length != expected.length ||
      !expected.every(value.containsKey)) {
    throw const FormatException('Invalid manifest fields');
  }
  return value;
}

Map<String, dynamic> _decode(Uint8List bytes, String fields) {
  final text = utf8.decode(bytes);
  // Reject an unexpected nested collection before recursive re-encoding.
  final decoded = jsonDecode(
    text,
    reviver: (key, value) {
      if (value is Map && key != null) {
        if (!const {'apk', 'changelog'}.contains(key) ||
            value.values.any((v) => v is Map)) {
          throw const FormatException('Invalid nested update object');
        }
      } else if (value is List) {
        if (!const {'features', 'improvements', 'fixes'}.contains(key) ||
            value.any((v) => v is! String)) {
          throw const FormatException('Invalid nested update list');
        }
      }
      return value;
    },
  );
  final value = _object(decoded, fields);
  // v1 wire format is compact JSON. Round-tripping rejects duplicate keys.
  if (value['schemaVersion'] is! int ||
      value['schemaVersion'] != 1 ||
      jsonEncode(value) != text ||
      utf8.encode(text).length != bytes.length) {
    throw const FormatException('Invalid manifest encoding');
  }
  return value;
}

Uint8List _base64(Object? value) {
  if (value is String && value.isNotEmpty) {
    final result = base64Decode(value);
    if (base64Encode(result) == value) return result;
  }
  throw const FormatException('Invalid base64');
}

String _text(Map<String, dynamic> data, String key, RegExp pattern) {
  final value = data[key];
  if (value is! String || !pattern.hasMatch(value)) {
    throw FormatException('Invalid $key');
  }
  return value;
}

int _number(
  Map<String, dynamic> data,
  String key, {
  int min = 1,
  int max = 2147483647,
}) {
  final value = data[key];
  if (value is! int || value < min || value > max) {
    throw FormatException('Invalid $key');
  }
  return value;
}
