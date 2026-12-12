import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../config/update_config.dart';
import '../domain/update/update_policy.dart';
import 'local_files.dart';

/// Preferences and replay watermark are one atomic snapshot per stream.
/// Only the original signed envelope may be used to restore a candidate.
class UpdateRecord {
  const UpdateRecord({
    this.auto = true,
    this.attempt,
    this.skippedCode,
    this.skippedName,
    this.envelope,
  });
  final bool auto;
  final DateTime? attempt;
  final int? skippedCode;
  final String? skippedName;
  final Uint8List? envelope;

  UpdateRecord change({
    bool? auto,
    DateTime? attempt,
    Uint8List? envelope,
    int? skip,
    String? name,
    bool clear = false,
  }) => UpdateRecord(
    auto: auto ?? this.auto,
    attempt: attempt ?? this.attempt,
    envelope: envelope ?? this.envelope,
    skippedCode: clear ? null : skip ?? skippedCode,
    skippedName: clear ? null : name ?? skippedName,
  );

  Map<String, dynamic> toJson() => {
    'auto': auto,
    'attempt': attempt?.millisecondsSinceEpoch,
    'skip': skippedCode,
    'name': skippedName,
    'signed': envelope == null ? null : base64Encode(envelope!),
  };

  factory UpdateRecord.fromJson(Map<String, dynamic> data) {
    if (!data.keys.toSet().containsAll([
      'auto',
      'attempt',
      'skip',
      'name',
      'signed',
    ])) {
      throw const FormatException('Incomplete update record');
    }
    final skip = data['skip'] as int?;
    final name = data['name'] as String?;
    if ((skip == null) != (name == null) ||
        (skip != null && skip <= 0) ||
        (name != null &&
            !RegExp(r'^[0-9]{1,9}([.][0-9]{1,9}){1,2}$').hasMatch(name))) {
      throw const FormatException('Invalid skip');
    }
    return UpdateRecord(
      auto: data['auto'] as bool,
      attempt: data['attempt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              data['attempt'] as int,
              isUtc: true,
            ),
      skippedCode: skip,
      skippedName: name,
      envelope: data['signed'] == null
          ? null
          : base64Decode(data['signed'] as String),
    );
  }
}

class UpdateRepository {
  UpdateRepository({this.directory});
  final Directory? directory;
  Future<File> _file(UpdateSource source) => applicationFile(
    'updates-v1-${source.environment.name}-${source.build.name}.json',
    directory: directory,
  );

  Future<UpdateRecord> load(UpdateSource source) async {
    final file = await _file(source);
    if (!await file.exists()) return const UpdateRecord();
    return UpdateRecord.fromJson(
      await readBoundedJson(
            file,
            maxBytes: UpdateConfig.recordLimit,
            tooLargeMessage: 'Update record too large',
          )
          as Map<String, dynamic>,
    );
  }

  // The controller serializes read/modify/write and supplies its generation guard.
  Future<bool> save(
    UpdateSource source,
    UpdateRecord record,
    bool Function() valid,
  ) async => writeAtomicJson(
    await _file(source),
    record.toJson(),
    sizeLimit: (UpdateConfig.recordLimit, 'Update record too large'),
    canCommit: valid,
  );
}
