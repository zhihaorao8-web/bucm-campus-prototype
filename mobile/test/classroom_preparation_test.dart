import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_schedule/application/classroom_playback_preparation.dart';
import 'package:campus_schedule/config/playback_policy.dart';
import 'package:campus_schedule/platform/classroom_player.dart';
import 'classroom_player_test.dart' show snapshot;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('synthetic-preparation');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final actions = <String>[];
  final disposed = <Object?>[];
  late FutureOr<Object?> Function() prepareReply;
  Completer<void>? pendingDispose;

  ClassroomPlaybackPreparation operation({bool Function()? active}) =>
      ClassroomPlaybackPreparation(
        channel: channel,
        active: active ?? () => true,
        command: (_) async => {'state': 'opening'},
      );

  setUp(() {
    actions.clear();
    disposed.clear();
    pendingDispose = null;
    prepareReply = () => snapshot();
    messenger.setMockMethodCallHandler(channel, (call) async {
      actions.add(call.method);
      if (call.method == 'dispose') {
        disposed.add((call.arguments as Map)['session']);
        await pendingDispose?.future;
      }
      return call.method == 'prepare' ? prepareReply() : null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final handoff in [false, true]) {
    test('native session cleanup respects player handoff $handoff', () async {
      final preparation = operation();
      final state = await preparation.prepare(
        'synthetic-view',
        'synthetic-record',
      );
      expect(state!.session, 'synthetic-session');
      if (handoff) preparation.handoff();
      await preparation.release();
      expect(actions, ['begin', 'prepare', if (!handoff) 'dispose', 'cancel']);
      expect(disposed, [if (!handoff) 'synthetic-session']);
      if (handoff) {
        final player = ClassroomPlayerController(state, channel: channel);
        player.dispose();
        await preparation.release();
        expect(disposed, ['synthetic-session']);
      }
    });
  }

  test(
    'invalid views still release the acquired session exactly once',
    () async {
      prepareReply = () => snapshot()..['available'] = <String>[];
      final preparation = operation();
      await expectLater(
        preparation.prepare('synthetic-view', 'synthetic-record'),
        throwsFormatException,
      );
      await preparation.release();
      expect(actions, ['begin', 'prepare', 'dispose', 'cancel']);
      expect(disposed, ['synthetic-session']);
    },
  );

  test('concurrent and repeated release share one cleanup', () async {
    final preparation = operation();
    await preparation.prepare('synthetic-view', 'synthetic-record');
    await Future.wait([preparation.release(), preparation.release()]);
    await preparation.release();
    expect(actions, ['begin', 'prepare', 'dispose', 'cancel']);
    expect(disposed, ['synthetic-session']);
  });

  test('invalid session identifiers cannot target a native group', () async {
    for (final id in [null, 42, '', 'x' * 101]) {
      prepareReply = () => snapshot()..['session'] = id;
      final preparation = operation();
      await expectLater(
        preparation.prepare('synthetic-view', 'synthetic-record'),
        throwsFormatException,
      );
      await preparation.release();
      expect(disposed, isEmpty);
    }
  });

  test('a new begin while dispose is pending supersedes cancel', () async {
    final old = operation();
    await old.prepare('synthetic-view', 'old-record');
    pendingDispose = Completer<void>();
    final releasing = old.release();
    expect(disposed, ['synthetic-session']);

    final next = operation();
    prepareReply = () => snapshot()..['session'] = 'new-session';
    final state = await next.prepare('synthetic-view', 'new-record');
    pendingDispose!.completeError(PlatformException(code: 'EXPIRED'));
    await releasing;
    expect(actions, isNot(contains('cancel')));
    expect(state?.session, 'new-session');
    pendingDispose = null;
    await next.release();
    expect(disposed, ['synthetic-session', 'new-session']);
    expect(actions.last, 'cancel');
  });

  testWidgets('timeout still releases a successful late reply', (tester) async {
    final gate = Completer<Object?>();
    prepareReply = () => gate.future;
    final preparation = operation();
    final timedOut = expectLater(
      preparation.prepare('synthetic-view', 'synthetic-record'),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump();
    expect(actions, ['begin', 'prepare']);
    await tester.pump(PlaybackPolicy.prepareTimeout);
    await timedOut;
    await preparation.release();
    expect(actions, ['begin', 'prepare', 'cancel']);
    gate.complete(snapshot());
    await tester.pump();
    expect(disposed, ['synthetic-session']);
    await preparation.release();
    expect(actions, ['begin', 'prepare', 'cancel', 'dispose']);
  });

  test('late old reply cannot cancel or dispose a newer request', () async {
    final started = Completer<void>();
    final oldReply = Completer<Object?>();
    final newReply = Completer<Object?>();
    prepareReply = () {
      started.complete();
      return oldReply.future;
    };
    final old = operation();
    final previous = old.prepare('synthetic-view', 'old-record');
    await started.future;

    final nextStarted = Completer<void>();
    prepareReply = () {
      nextStarted.complete();
      return newReply.future;
    };
    final next = operation();
    final current = next.prepare('synthetic-view', 'new-record');
    await nextStarted.future;
    oldReply.complete(snapshot()..['session'] = 'old-session');
    expect(await previous, isNull);
    await old.release();
    expect(actions, ['begin', 'prepare', 'begin', 'prepare', 'dispose']);
    expect(disposed, ['old-session']);

    newReply.complete(snapshot()..['session'] = 'new-session');
    expect((await current)?.session, 'new-session');
    await next.release();
    expect(disposed, ['old-session', 'new-session']);
    expect(actions.where((method) => method == 'cancel'), hasLength(1));
  });

  test('cancelled begin cannot issue playback command or prepare', () async {
    var commands = 0;
    final preparation = ClassroomPlaybackPreparation(
      channel: channel,
      active: () => false,
      command: (_) async {
        commands++;
        return {'state': 'opening'};
      },
    );
    expect(
      await preparation.prepare('synthetic-view', 'synthetic-record'),
      isNull,
    );
    await preparation.release();
    expect(commands, 0);
    expect(actions, ['begin', 'cancel']);
  });

  test('official playback rejection cannot start native media', () async {
    final preparation = ClassroomPlaybackPreparation(
      channel: channel,
      active: () => true,
      command: (_) async => {'state': 'authentication'},
    );
    await expectLater(
      preparation.prepare('synthetic-view', 'synthetic-record'),
      throwsA(ClassroomPlaybackAccessFailure.authentication),
    );
    await preparation.release();
    expect(actions, ['begin', 'cancel']);
  });

  test('expired operation after page command cannot prepare media', () async {
    var active = true;
    final preparation = ClassroomPlaybackPreparation(
      channel: channel,
      active: () => active,
      command: (_) async {
        active = false;
        return {'state': 'opening'};
      },
    );
    expect(
      await preparation.prepare('synthetic-view', 'synthetic-record'),
      isNull,
    );
    await preparation.release();
    expect(actions, ['begin', 'cancel']);
  });

  test(
    'late prepared session is released when operation becomes inactive',
    () async {
      final started = Completer<void>();
      final gate = Completer<Object?>();
      var active = true;
      prepareReply = () {
        started.complete();
        return gate.future;
      };
      final preparation = operation(active: () => active);
      final preparing = preparation.prepare(
        'synthetic-view',
        'synthetic-record',
      );
      await started.future;
      active = false;
      gate.complete(snapshot());
      expect(await preparing, isNull);
      await preparation.release();
      expect(actions, ['begin', 'prepare', 'dispose', 'cancel']);
      expect(disposed, ['synthetic-session']);
    },
  );

  test('failure text never reflects raw platform details', () {
    final message = ClassroomPlaybackPreparation.failureMessage(
      PlatformException(
        code: 'UNKNOWN',
        message: 'synthetic-sensitive-details',
      ),
    );
    expect(message, isNot(contains('synthetic-sensitive-details')));
    expect(
      ClassroomPlaybackPreparation.failureMessage(TimeoutException('raw')),
      contains('超时'),
    );
  });
}
