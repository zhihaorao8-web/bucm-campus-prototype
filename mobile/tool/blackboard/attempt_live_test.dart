import 'dart:async';
import 'dart:convert';

import 'package:campus_schedule/platform/blackboard_attempt_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attempt_live.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('bb63/test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final kind in [
    'SCHOOL',
    'CATALOG',
    'LINK',
    'RULES',
    'AUTH',
    'UNKNOWN',
  ]) {
    test(
      '$kind never invokes the question reader, even with both flags',
      () async {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          expect(call.arguments, {'generation': 7});
          if (call.method == 'rules') return '[true,true]';
          return {'destroyed': true, 'valid': true};
        });
        final source = LiveSource(channel, 7, kind);
        await source.verify();
        expect(
          source.confirmed,
          isNot(contains(AttemptRequirement.unlimitedAttempts)),
        );
        expect(source.resume, kind == 'RULES');
        expect(source.multiple, kind == 'RULES');
        expect(await source.readVisible(), isNull);
        final session = BlackboardAttemptSession(
          source: source,
          isForeground: () => true,
        );
        expect(await session.read(), isNull);
        expect(session.failure, AttemptFailure.restricted);
        expect(await source.destroy(), isTrue);
        expect(source.confirmed, isNull);
        expect(calls, [if (kind == 'RULES') 'rules', 'destroy']);
      },
    );
  }

  for (final valid in [false, true]) {
    test(
      'fixture requires same document and destruction receipt valid=$valid',
      () async {
        final pending = Completer<Object?>();
        final destroying = Completer<void>();
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          expect(call.arguments['generation'], 1);
          if (call.method == 'read') {
            return jsonEncode([
              'attempt',
              [
                [
                  1,
                  'radio',
                  'Sample',
                  ['A', 'B'],
                ],
              ],
            ]);
          }
          destroying.complete();
          return pending.future;
        });
        final source = LiveSource(channel, 1, 'FIXTURE');
        final session = BlackboardAttemptSession(
          source: source,
          isForeground: () => true,
        );
        bool finished = false;
        final result = session.read().whenComplete(() => finished = true);
        await destroying.future;
        expect(finished, isFalse);
        pending.complete({'destroyed': true, 'valid': valid});
        expect((await result)?.playable.length, valid ? 1 : null);
        expect(source.destroyed, isTrue);
        expect(await source.destroy(), valid);
        expect(await source.readVisible(), isNull);
        expect(calls, ['read', 'destroy']);
      },
    );
  }
}
