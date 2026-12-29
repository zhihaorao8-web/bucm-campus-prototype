import 'dart:async';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';

const _first = CampusCredentials(
  account: 'synthetic-first',
  password: 'synthetic-first-password',
);
const _second = CampusCredentials(
  account: 'synthetic-second',
  password: 'synthetic-second-password',
);

final _recoveryLoginUrl =
    'https://cas.bucm.edu.cn/cas/login?service='
    '${Uri.encodeQueryComponent(CampusLoginTarget.classroom.entry)}';

class _NoopRecoveryWeb implements InAppWebViewController {
  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
    ContentWorld? contentWorld,
  }) async => fail('unexpected recovery dispatch');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Future<Object?> Function(MethodCall call) handler;

  setUp(() {
    calls = [];
    handler = (call) async => call.method == 'hasSaved' ? false : null;
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  });

  tearDown(
    () => messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null),
  );

  testWidgets(
    'logout and metadata waits expire without overtaking a hung save',
    (tester) async {
      final gate = Completer<void>();
      final events = <String>[];
      handler = (call) async {
        events.add(call.method);
        if (call.method == 'save') await gate.future;
        return false;
      };
      messenger.setMockMethodCallHandler(CampusNativeLogin.schoolChannel, (
        call,
      ) async {
        events.add(call.method);
        return null;
      });
      try {
        final saving = CampusNativeLogin.save(_first);
        await tester.pump();
        final logout = expectLater(
          CampusNativeLogin.clearWithSession(),
          throwsA(isA<TimeoutException>()),
        );
        final check = expectLater(
          CampusNativeLogin.hasSaved(),
          throwsA(isA<TimeoutException>()),
        );
        await tester.pump(CampusLoginPolicy.pageTimeout);
        await Future.wait([logout, check]);
        expect(events, ['save']);
        gate.complete();
        await tester.pump();
        expect(await saving, isFalse);
        expect(events, ['save', 'clearSession', 'hasSaved']);
        expect(await CampusNativeLogin.hasSaved(), isFalse);
      } finally {
        if (!gate.isCompleted) gate.complete();
        messenger.setMockMethodCallHandler(
          CampusNativeLogin.schoolChannel,
          null,
        );
      }
    },
  );

  test(
    'normal save checks canStart once before native and keeps revision',
    () async {
      final events = <String>[];
      handler = (call) async {
        events.add('native:${call.method}');
        return null;
      };
      final revision = CampusNativeLogin.revision;
      final changes = CampusNativeLogin.changes.value;
      var checks = 0;

      final saved = await CampusNativeLogin.save(
        _first,
        canStart: () {
          checks++;
          events.add('canStart');
          return true;
        },
      );

      expect(saved, isTrue);
      expect(checks, 1);
      expect(events, ['canStart', 'native:save']);
      expect(CampusNativeLogin.revision, revision + 1);
      expect(CampusNativeLogin.changes.value, changes + 1);
      expect(calls.single.method, 'save');
      expect(calls.single.arguments, {
        'account': _first.account,
        'password': _first.password,
      });

      expect(await CampusNativeLogin.save(_second), isTrue);
      expect(calls, hasLength(2));
      expect(calls.last.method, 'save');
    },
  );

  test(
    'stale revision skips canStart without dispatching native save',
    () async {
      expect(
        await CampusNativeLogin.save(
          _first,
          revision: CampusNativeLogin.revision,
        ),
        isTrue,
      );
      final revision = CampusNativeLogin.revision;
      var checks = 0;

      final saved = await CampusNativeLogin.save(
        _second,
        revision: revision - 1,
        canStart: () {
          checks++;
          return true;
        },
      );

      expect(saved, isFalse);
      expect(checks, 0);
      expect(CampusNativeLogin.revision, revision);
      expect(calls.where((call) => call.method == 'save'), hasLength(1));
    },
  );

  test(
    'queued save cancelled after enqueue waits its turn and skips native',
    () async {
      final clearStarted = Completer<void>();
      final releaseClear = Completer<void>();
      final events = <String>[];
      handler = (call) async {
        events.add('native:${call.method}:start');
        if (call.method == 'clear') {
          clearStarted.complete();
          await releaseClear.future;
        }
        if (call.method == 'takeForRecovery') return null;
        events.add('native:${call.method}:end');
        return null;
      };

      final clearing = CampusNativeLogin.clear();
      await clearStarted.future;
      var allowed = true;
      var checks = 0;
      final save = CampusNativeLogin.save(
        _first,
        canStart: () {
          checks++;
          events.add('canStart');
          return allowed;
        },
      );
      allowed = false;
      await Future<void>.delayed(Duration.zero);

      expect(checks, 0);
      expect(events, ['native:clear:start']);

      releaseClear.complete();
      await clearing;
      expect(await save, isFalse);
      expect(checks, 1);
      expect(events, ['native:clear:start', 'native:clear:end', 'canStart']);
      expect(calls.where((call) => call.method == 'save'), isEmpty);

      // The cancelled entry did not mark an unconfirmed mutation or block
      // recovery reads.
      expect(
        await CampusNativeLogin.submitSavedRecovery(
          _NoopRecoveryWeb(),
          address: _recoveryLoginUrl,
          target: CampusLoginTarget.classroom,
          isCurrent: () => true,
          beforeSubmit: (_, _) {},
        ),
        CampusRecoverySubmission.unavailable,
      );
      expect(calls.last.method, 'takeForRecovery');

      // The serial queue still accepts later work after the cancelled entry.
      expect(await CampusNativeLogin.save(_second), isTrue);
      expect(calls.where((call) => call.method == 'save').single.arguments, {
        'account': _second.account,
        'password': _second.password,
      });
    },
  );

  test('issued save is not withdrawn by a later canStart failure', () async {
    final saveStarted = Completer<void>();
    final releaseSave = Completer<void>();
    handler = (call) async {
      if (call.method == 'save') {
        saveStarted.complete();
        await releaseSave.future;
      }
      return null;
    };
    var allowed = true;
    var checks = 0;
    final changes = CampusNativeLogin.changes.value;
    final save = CampusNativeLogin.save(
      _first,
      canStart: () {
        checks++;
        return allowed;
      },
    );
    await saveStarted.future;
    allowed = false;
    releaseSave.complete();

    expect(await save, isTrue);
    expect(checks, 1);
    expect(CampusNativeLogin.changes.value, changes + 1);
  });

  test(
    'clear queued after an issued save runs second and ignores late success',
    () async {
      final saveStarted = Completer<void>();
      final releaseSave = Completer<void>();
      final events = <String>[];
      handler = (call) async {
        events.add('native:${call.method}:start');
        if (call.method == 'save') {
          saveStarted.complete();
          await releaseSave.future;
        }
        if (call.method == 'takeForRecovery') return null;
        events.add('native:${call.method}:end');
        return null;
      };
      final revision = CampusNativeLogin.revision;
      final save = CampusNativeLogin.save(
        _first,
        canStart: () {
          events.add('canStart');
          return true;
        },
      );
      await saveStarted.future;
      final clear = CampusNativeLogin.clear();
      await Future<void>.delayed(Duration.zero);

      expect(events, ['canStart', 'native:save:start']);
      expect(calls.map((call) => call.method), ['save']);

      releaseSave.complete();
      expect(await save, isFalse);
      await clear;
      expect(events, [
        'canStart',
        'native:save:start',
        'native:save:end',
        'native:clear:start',
        'native:clear:end',
      ]);
      expect(calls.map((call) => call.method), ['save', 'clear']);
      expect(CampusNativeLogin.revision, revision + 2);

      expect(
        await CampusNativeLogin.submitSavedRecovery(
          _NoopRecoveryWeb(),
          address: _recoveryLoginUrl,
          target: CampusLoginTarget.classroom,
          isCurrent: () => true,
          beforeSubmit: (_, _) {},
        ),
        CampusRecoverySubmission.unavailable,
      );
      expect(calls.last.method, 'takeForRecovery');
    },
  );

  test(
    'late save error leaves queued clear serial and clears unconfirmed state',
    () async {
      final saveStarted = Completer<void>();
      final releaseSave = Completer<void>();
      final events = <String>[];
      handler = (call) async {
        events.add('native:${call.method}:start');
        if (call.method == 'save') {
          saveStarted.complete();
          await releaseSave.future;
          throw PlatformException(code: 'SYNTHETIC_SAVE_FAILED');
        }
        if (call.method == 'takeForRecovery') return null;
        events.add('native:${call.method}:end');
        return null;
      };
      final save = CampusNativeLogin.save(_first, canStart: () => true);
      await saveStarted.future;
      final clear = CampusNativeLogin.clear();
      releaseSave.complete();

      await expectLater(
        save,
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'SYNTHETIC_SAVE_FAILED',
          ),
        ),
      );
      await clear;
      expect(events, [
        'native:save:start',
        'native:clear:start',
        'native:clear:end',
      ]);
      expect(calls.map((call) => call.method), ['save', 'clear']);

      expect(
        await CampusNativeLogin.submitSavedRecovery(
          _NoopRecoveryWeb(),
          address: _recoveryLoginUrl,
          target: CampusLoginTarget.classroom,
          isCurrent: () => true,
          beforeSubmit: (_, _) {},
        ),
        CampusRecoverySubmission.unavailable,
      );
      expect(calls.last.method, 'takeForRecovery');
    },
  );
}
