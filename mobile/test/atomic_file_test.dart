import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:campus_schedule/config/storage_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/data/local_files.dart';

void main() {
  late Directory folder;
  late File file;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('synthetic-atomic-');
    file = await applicationFile('synthetic.json', directory: folder);
  });
  tearDown(() async => folder.delete(recursive: true));

  test('JSON reader checks the byte limit before decoding', () async {
    await file.writeAsString('{"value":"时"}');
    final length = await file.length();
    expect(
      await readBoundedJson(file, maxBytes: length, tooLargeMessage: 'too big'),
      {'value': '时'},
    );
    await expectLater(
      readBoundedJson(file, maxBytes: length - 1, tooLargeMessage: 'too big'),
      throwsA(
        isA<FormatException>().having((e) => e.message, 'message', 'too big'),
      ),
    );
    await file.writeAsString('invalid');
    await expectLater(
      readBoundedJson(file, maxBytes: length, tooLargeMessage: 'too big'),
      throwsFormatException,
    );
  });

  test('queue preserves call order and continues after a failure', () async {
    final queue = SerialTaskQueue();
    final started = Completer<void>();
    final release = Completer<void>();
    final calls = <String>[];
    final first = queue.run(() async {
      calls.add('first');
      started.complete();
      await release.future;
      throw StateError('synthetic failure');
    });
    final failure = expectLater(first, throwsStateError);
    final second = queue.run(() async => calls.add('second'));
    final drained = queue.pending;

    await started.future;
    expect(calls, ['first']);
    release.complete();
    await failure;
    await drained;
    expect(calls, ['first', 'second']);
    await second;
  });

  test(
    'large JSON keeps UTF-8 byte limits and the staged commit guard',
    () async {
      final value = {'value': '合成\n"😀' * 16000};
      final encoded = jsonEncode(value);
      final size = utf8.encode(encoded).length;
      expect(size, greaterThan(StoragePolicy.jsonIsolateThresholdBytes));
      await file.writeAsString('synthetic previous');
      await expectLater(
        writeAtomicJson(file, value, sizeLimit: (size - 1, 'too big')),
        throwsA(
          isA<FormatException>().having((e) => e.message, 'message', 'too big'),
        ),
      );
      expect(
        await writeAtomicJson(
          file,
          value,
          sizeLimit: (size, 'too big'),
          canCommit: () {
            expect(pendingFile(file).readAsStringSync(), encoded);
            return false;
          },
        ),
        isFalse,
      );
      expect(await file.readAsString(), 'synthetic previous');
      expect(await pendingFile(file).exists(), isFalse);
      expect(
        await writeAtomicJson(file, value, sizeLimit: (size, 'too big')),
        isTrue,
      );
      expect(
        await readBoundedJson(file, maxBytes: size, tooLargeMessage: 'too big'),
        value,
      );
    },
  );

  test('successful replacement preserves text and removes staging', () async {
    await file.writeAsString('synthetic old');
    expect(await writeAtomicText(file, 'synthetic 新内容'), isTrue);
    expect(await file.readAsString(), 'synthetic 新内容');
    expect(await pendingFile(file).exists(), isFalse);
  });

  test(
    'account guard runs after staging and rejects stale replacement',
    () async {
      await file.writeAsString('synthetic old');
      var guarded = false;
      expect(
        await writeAtomicText(
          file,
          'synthetic stale',
          canCommit: () {
            guarded = true;
            expect(pendingFile(file).readAsStringSync(), 'synthetic stale');
            return false;
          },
        ),
        isFalse,
      );
      expect(guarded, isTrue);
      expect(await file.readAsString(), 'synthetic old');
      expect(await pendingFile(file).exists(), isFalse);
    },
  );

  test(
    'failed staging preserves the old target and blocking directory',
    () async {
      await file.writeAsString('synthetic old');
      final blocking = Directory(pendingFile(file).path);
      await blocking.create();
      await expectLater(
        writeAtomicText(file, 'synthetic next'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await file.readAsString(), 'synthetic old');
      expect(await blocking.exists(), isTrue);
    },
  );

  test(
    'failed rename removes staging without removing target directory',
    () async {
      final target = Directory(file.path);
      await target.create();
      final sentinel = File('${target.path}/synthetic.txt');
      await sentinel.writeAsString('synthetic retained');
      await expectLater(
        writeAtomicText(file, 'synthetic next'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await sentinel.readAsString(), 'synthetic retained');
      expect(await pendingFile(file).exists(), isFalse);
    },
  );

  test(
    'guard failure propagates and cleans staging without replacing data',
    () async {
      await file.writeAsString('synthetic old');
      await expectLater(
        writeAtomicText(
          file,
          'synthetic next',
          canCommit: () {
            throw StateError('synthetic guard failure');
          },
        ),
        throwsStateError,
      );
      expect(await file.readAsString(), 'synthetic old');
      expect(await pendingFile(file).exists(), isFalse);
    },
  );
}
