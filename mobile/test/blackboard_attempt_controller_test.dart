import 'dart:async';

import 'package:campus_schedule/application/blackboard_attempt_controller.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('${BlackboardAttemptController.viewType}/31');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late BlackboardAttemptController controller;
  late Future<Object?> Function() verify;
  late Future<Object?> Function() destroy;

  Future<void> event(String method, Object? args) async {
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, args)),
      null,
    );
  }

  Future<void> ready(String kind, int generation) =>
      event('ready', {'kind': kind, 'generation': generation});
  Future<void> instructions() async {
    await controller.attach(31);
    await ready('RULES', 7);
  }

  Iterable<String> getCalls() => calls.map((e) => e.method);

  setUp(() {
    calls.clear();
    controller = BlackboardAttemptController();
    verify = () async => '[true,true]';
    destroy = () async => {'destroyed': true, 'valid': true};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'start' => null,
        'rules' => await verify(),
        'destroy' => await destroy(),
        _ => throw StateError('unexpected method'),
      };
    });
  });
  tearDown(() {
    controller.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('only one explicit attach and only rules allow inspection', () async {
    expect(calls, isEmpty);
    await controller.attach(31);
    await controller.attach(31);
    var i = 0;
    for (final pair in [
      ('AUTH', AttemptStage.auth),
      ('SCHOOL', AttemptStage.school),
      ('CATALOG', AttemptStage.catalog),
    ]) {
      await ready(pair.$1, ++i);
      expect(controller.stage, pair.$2);
      expect(controller.showWeb, isTrue);
      await controller.inspect();
      expect(getCalls(), ['start']);
      await event('loading', null);
    }
    await ready('RULES', 7);
    expect(controller.canInspect, isTrue);
    final first = controller.inspect();
    await controller.inspect();
    await first;
    expect(controller.stage, AttemptStage.restricted);
    expect(controller.multipleAllowed, isTrue);
    expect(controller.resumeAllowed, isTrue);
    expect(controller.showWeb, isFalse);
    await controller.attach(31);
    await controller.inspect();
    controller.close();
    expect(getCalls(), ['start', 'rules', 'destroy']);
    for (final call in calls.skip(1)) {
      expect(call.arguments, {'generation': 7});
    }
  });

  test(
    'no release of flags before matching teardown, no inference from silence',
    () async {
      final receipt = Completer<Object?>();
      final retiring = Completer<void>();
      destroy = () {
        retiring.complete();
        return receipt.future;
      };
      verify = () async => '[false,true]';
      await instructions();
      final reading = controller.inspect();
      await retiring.future;
      expect(controller.stage, AttemptStage.checking);
      expect(controller.canInspect, isFalse);
      expect(controller.multipleAllowed, isFalse);
      receipt.complete({'destroyed': true, 'valid': true});
      await reading;
      expect(controller.stage, AttemptStage.restricted);
      expect(controller.resumeAllowed, isFalse);
      expect(controller.multipleAllowed, isTrue);
    },
  );

  for (final outcome in [
    'wrong generation',
    'missing',
    'malformed',
    'malformed flags',
    'channel error',
  ]) {
    test('does not publish invalid flags or receipt: $outcome', () async {
      switch (outcome) {
        case 'wrong generation':
          destroy = () async => {'destroyed': true, 'valid': false};
        case 'missing':
          destroy = () async => null;
        case 'malformed':
          destroy = () async => {'destroyed': 1};
        case 'malformed flags':
          verify = () async => '[1,true]';
        case 'channel error':
          verify = () async => throw PlatformException(code: 'fixture');
      }
      await instructions();
      await controller.inspect();
      expect(
        controller.stage,
        ['missing', 'malformed'].contains(outcome)
            ? AttemptStage.unconfirmed
            : AttemptStage.failed,
      );
      expect(controller.multipleAllowed, isFalse);
      expect(controller.resumeAllowed, isFalse);
      expect(getCalls(), ['start', 'rules', 'destroy']);
    });
  }

  for (final during in ['rules', 'destroy']) {
    for (final cause in ['close', 'logout', 'navigation']) {
      test('$cause invalidates pending $during and never reopens', () async {
        final pending = Completer<Object?>();
        final started = Completer<void>();
        Future<Object?> stall() {
          started.complete();
          return pending.future;
        }

        if (during == 'rules') {
          verify = stall;
        } else {
          destroy = stall;
        }
        await instructions();
        final operation = controller.inspect();
        await started.future;
        switch (cause) {
          case 'close':
            controller.close();
          case 'logout':
            invalidateSchoolSession();
          case 'navigation':
            await event('loading', null);
        }
        expect(controller.showWeb, isFalse);
        pending.complete(
          during == 'rules'
              ? '[true,true]'
              : {'destroyed': true, 'valid': true},
        );
        await operation;
        await controller.attach(31);
        expect(
          controller.stage,
          cause == 'navigation' ? AttemptStage.failed : AttemptStage.closed,
        );
        expect(controller.resumeAllowed, isFalse);
        expect(controller.multipleAllowed, isFalse);
        expect(getCalls(), ['start', 'rules', 'destroy']);
      });
    }
  }
  test('native teardown is terminal, no reattach or second destroy', () async {
    await instructions();
    await event('cancelled', true);
    await controller.attach(31);
    await controller.inspect();
    expect(controller.stage, AttemptStage.failed);
    expect(controller.showWeb, isFalse);
    expect(getCalls(), ['start']);
  });
  for (final closed in [true, false]) {
    test('native pause before Flutter close, receipt=$closed', () async {
      await controller.attach(31);
      await event('backgrounded', closed);
      controller.close();
      await controller.attach(31);
      expect(
        controller.stage,
        closed ? AttemptStage.closed : AttemptStage.unconfirmed,
      );
      expect(controller.showWeb, isFalse);
      expect(getCalls(), ['start']);
    });
  }
  test('stale page is rejected', () async {
    await controller.attach(31);
    await ready('CATALOG', 5);
    await event('loading', null);
    await ready('RULES', 5);
    expect(controller.stage, AttemptStage.failed);
    expect(getCalls(), ['start', 'destroy']);
  });
  test('debug document cannot enter production', () async {
    await controller.attach(31);
    await ready('FIXTURE', 1);
    expect(controller.stage, AttemptStage.failed);
    expect(getCalls(), ['start', 'destroy']);
  });
  testWidgets('load timer expires without replaying connection', (
    tester,
  ) async {
    controller.dispose();
    controller = BlackboardAttemptController();
    await controller.attach(31);
    await ready('SCHOOL', 1);
    await event('loading', null);
    await tester.pump(CampusLoginPolicy.pageTimeout);
    expect(controller.stage, AttemptStage.failed);
    expect(getCalls(), ['start', 'destroy']);
  });
  testWidgets('timeout cannot deliver late receipt', (tester) async {
    final late = Completer<Object?>();
    destroy = () => late.future;
    await instructions();
    final checking = controller.inspect();
    await tester.pump();
    await tester.pump(CampusLoginPolicy.asyncReadinessTimeout);
    await checking;
    late.complete({'destroyed': true, 'valid': true});
    await tester.pump();
    expect(controller.stage, AttemptStage.unconfirmed);
    expect(controller.multipleAllowed, isFalse);
    expect(getCalls(), ['start', 'rules', 'destroy']);
  });
}
