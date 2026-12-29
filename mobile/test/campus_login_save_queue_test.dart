import 'dart:async';

import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/campus_native_login.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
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

class _RecoveryWeb implements InAppWebViewController {
  int dispatches = 0;

  @override
  Future<CallAsyncJavaScriptResult?> callAsyncJavaScript({
    required String functionBody,
    Map<String, dynamic> arguments = const {},
    ContentWorld? contentWorld,
  }) async {
    dispatches++;
    return CallAsyncJavaScriptResult(value: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, Object> _reserved() => {
  'account': _first.account,
  'password': _first.password,
  'reservation': 'synthetic-save-receipt',
};

Future<CampusRecoverySubmission> _recover(InAppWebViewController web) =>
    CampusNativeLogin.submitSavedRecovery(
      web,
      address: _recoveryLoginUrl,
      target: CampusLoginTarget.classroom,
      isCurrent: () => true,
      beforeSubmit: (_, _) {},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Future<Object?> Function(MethodCall call) handler;

  Future<void> resetProtection() async {
    handler = (call) async => null;
    await CampusNativeLogin.clear();
    calls.clear();
  }

  setUp(() {
    calls = [];
    handler = (call) async => call.method == 'hasSaved' ? false : null;
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  });

  tearDown(() async {
    await resetProtection();
    messenger.setMockMethodCallHandler(CampusNativeLogin.channel, null);
  });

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

  test('session invalidated in the queue prevents native save', () async {
    final gate = Completer<bool>();
    handler = (call) async => gate.future;
    final read = CampusNativeLogin.hasSaved();
    final save = CampusNativeLogin.save(_first);
    invalidateSchoolSession();
    gate.complete(false);

    expect(await read, isFalse);
    expect(await save, isFalse);
    expect(calls.map((call) => call.method), ['hasSaved']);
  });

  test(
    'verified stale receipt counts as saved and allows the next foreground recovery',
    () async {
      var taken = false;
      handler = (call) async {
        if (call.method == 'save') {
          throw PlatformException(
            code: 'CREDENTIAL_STALE',
            details: 'verified',
          );
        }
        if (call.method == 'takeForRecovery' && !taken) {
          taken = true;
          return _reserved();
        }
        return null;
      };
      final revision = CampusNativeLogin.revision;
      final changes = CampusNativeLogin.changes.value;

      expect(await CampusNativeLogin.save(_first), isTrue);
      expect(CampusNativeLogin.revision, revision + 1);
      expect(CampusNativeLogin.changes.value, changes + 1);
      expect(calls.map((call) => call.method), ['save']);

      final web = _RecoveryWeb();
      expect(await _recover(web), CampusRecoverySubmission.submitted);
      expect(web.dispatches, 1);

      // The next recovery is allowed but still consumes only one reservation.
      final second = _RecoveryWeb();
      expect(await _recover(second), CampusRecoverySubmission.unavailable);
      expect(second.dispatches, 0);
      expect(calls.map((call) => call.method), [
        'save',
        'takeForRecovery',
        'takeForRecovery',
      ]);
    },
  );

  test(
    'notStarted receipt restores prior protection without notifying or saving',
    () async {
      handler = (call) async {
        if (call.method == 'save') {
          throw PlatformException(
            code: 'CREDENTIAL_STALE',
            details: 'notStarted',
          );
        }
        if (call.method == 'takeForRecovery') return _reserved();
        return null;
      };
      final revision = CampusNativeLogin.revision;
      final changes = CampusNativeLogin.changes.value;

      expect(await CampusNativeLogin.save(_first), isFalse);
      expect(CampusNativeLogin.revision, revision + 1);
      expect(CampusNativeLogin.changes.value, changes);
      expect(calls.map((call) => call.method), ['save']);

      final web = _RecoveryWeb();
      expect(await _recover(web), CampusRecoverySubmission.submitted);
      expect(web.dispatches, 1);
    },
  );

  test('notStarted receipt cannot clear a previous unconfirmed save', () async {
    var firstSave = true;
    handler = (call) async {
      if (call.method == 'save') {
        if (firstSave) {
          firstSave = false;
          throw PlatformException(code: 'CREDENTIAL_SAVE');
        }
        throw PlatformException(
          code: 'CREDENTIAL_STALE',
          details: 'notStarted',
        );
      }
      if (call.method == 'takeForRecovery') return _reserved();
      return null;
    };
    final changes = CampusNativeLogin.changes.value;

    await expectLater(
      CampusNativeLogin.save(_first),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'CREDENTIAL_SAVE',
        ),
      ),
    );
    expect(CampusNativeLogin.changes.value, changes);

    expect(await CampusNativeLogin.save(_second), isFalse);
    expect(CampusNativeLogin.changes.value, changes);

    final web = _RecoveryWeb();
    expect(await _recover(web), CampusRecoverySubmission.unavailable);
    expect(web.dispatches, 0);
    expect(calls.where((call) => call.method == 'takeForRecovery'), isEmpty);
  });

  test(
    'missing, malformed, unknown and other save errors rethrow and keep blocking',
    () async {
      final failures = <(String, PlatformException)>[
        (
          'CREDENTIAL_STALE without details',
          PlatformException(code: 'CREDENTIAL_STALE'),
        ),
        (
          'CREDENTIAL_STALE empty details',
          PlatformException(code: 'CREDENTIAL_STALE', details: ''),
        ),
        (
          'CREDENTIAL_STALE unknown details',
          PlatformException(code: 'CREDENTIAL_STALE', details: 'unknown'),
        ),
        (
          'CREDENTIAL_STALE wrong-case details',
          PlatformException(code: 'CREDENTIAL_STALE', details: 'VERIFIED'),
        ),
        (
          'CREDENTIAL_STALE malformed details',
          PlatformException(
            code: 'CREDENTIAL_STALE',
            details: {'outcome': 'verified'},
          ),
        ),
        (
          'other code with verified details',
          PlatformException(code: 'CREDENTIAL_SAVE', details: 'verified'),
        ),
        ('other code', PlatformException(code: 'KEYSTORE')),
      ];
      for (final (label, failure) in failures) {
        await resetProtection();
        handler = (call) async {
          if (call.method == 'save') throw failure;
          if (call.method == 'hasSaved' || call.method == 'hasReadySaved') {
            return true;
          }
          return null;
        };
        final changes = CampusNativeLogin.changes.value;

        await expectLater(
          CampusNativeLogin.save(_first),
          throwsA(
            isA<PlatformException>()
                .having((error) => error.code, 'code', failure.code)
                .having((error) => error.details, 'details', failure.details),
          ),
          reason: label,
        );
        expect(CampusNativeLogin.changes.value, changes, reason: label);
        expect(
          await CampusNativeLogin.hasSavedForRecovery(),
          isTrue,
          reason: label,
        );
        expect(await CampusNativeLogin.hasSaved(), isTrue, reason: label);
        final web = _RecoveryWeb();
        expect(
          await _recover(web),
          CampusRecoverySubmission.unavailable,
          reason: label,
        );
        expect(web.dispatches, 0, reason: label);
        expect(
          calls.where((call) => call.method == 'takeForRecovery'),
          isEmpty,
          reason: label,
        );
      }
    },
  );

  test(
    'clear queued after a save is not unlocked or notified by an old receipt',
    () async {
      for (final details in ['verified', 'notStarted']) {
        await resetProtection();
        final started = Completer<void>();
        final gate = Completer<void>();
        final events = <String>[];
        handler = (call) async {
          events.add('start:${call.method}');
          if (call.method == 'save') {
            started.complete();
            await gate.future;
            throw PlatformException(code: 'CREDENTIAL_STALE', details: details);
          }
          events.add('end:${call.method}');
          return null;
        };
        final revision = CampusNativeLogin.revision;
        final changes = CampusNativeLogin.changes.value;

        final save = CampusNativeLogin.save(_first);
        await started.future;
        final clear = CampusNativeLogin.clear();
        expect(CampusNativeLogin.changes.value, changes + 1);
        gate.complete();

        expect(await save, isFalse, reason: details);
        expect(CampusNativeLogin.changes.value, changes + 1, reason: details);
        await clear;
        expect(CampusNativeLogin.revision, revision + 2);
        expect(CampusNativeLogin.changes.value, changes + 1);
        expect(events, ['start:save', 'start:clear', 'end:clear']);
        expect(calls.map((call) => call.method), ['save', 'clear']);
      }
    },
  );

  test(
    'replacement save is not unlocked or notified by an old receipt',
    () async {
      for (final details in ['verified', 'notStarted']) {
        await resetProtection();
        final started = Completer<void>();
        final gate = Completer<void>();
        final accounts = <Object?>[];
        var first = true;
        handler = (call) async {
          if (call.method == 'save') {
            accounts.add(call.arguments['account']);
            if (first) {
              first = false;
              started.complete();
              await gate.future;
              throw PlatformException(
                code: 'CREDENTIAL_STALE',
                details: details,
              );
            }
          }
          return null;
        };
        final changes = CampusNativeLogin.changes.value;

        final save = CampusNativeLogin.save(_first);
        await started.future;
        final replacement = CampusNativeLogin.save(_second);
        gate.complete();

        expect(await save, isFalse, reason: details);
        expect(await replacement, isTrue, reason: details);
        expect(CampusNativeLogin.changes.value, changes + 1, reason: details);
        expect(accounts, [_first.account, _second.account]);
        expect(calls.map((call) => call.method), ['save', 'save']);
      }
    },
  );

  test(
    'session invalidation is not unlocked or notified by a late save result',
    () async {
      for (final details in <String?>['verified', 'notStarted', null]) {
        await resetProtection();
        final started = Completer<void>();
        final gate = Completer<void>();
        final label = details ?? 'success';
        handler = (call) async {
          if (call.method == 'save') {
            started.complete();
            await gate.future;
            if (details != null) {
              throw PlatformException(
                code: 'CREDENTIAL_STALE',
                details: details,
              );
            }
            return null;
          }
          if (call.method == 'takeForRecovery') return _reserved();
          return null;
        };
        final changes = CampusNativeLogin.changes.value;

        final save = CampusNativeLogin.save(_first);
        await started.future;
        invalidateSchoolSession();
        gate.complete();

        expect(await save, isFalse, reason: label);
        expect(CampusNativeLogin.changes.value, changes, reason: label);
        final web = _RecoveryWeb();
        expect(
          await _recover(web),
          CampusRecoverySubmission.unavailable,
          reason: label,
        );
        expect(web.dispatches, 0, reason: label);
        expect(
          calls.where((call) => call.method == 'takeForRecovery'),
          isEmpty,
          reason: label,
        );
      }
    },
  );
}
