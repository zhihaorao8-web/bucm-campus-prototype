import 'dart:async';

import 'package:campus_schedule/config/runtime_config.dart';
import 'package:campus_schedule/platform/campus_login_navigation.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/teaching_exam_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/campus_login_webview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(AppChannels.app);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const placeholder = SizedBox(key: ValueKey('waiting'));
  const errorIndicator = SizedBox(key: ValueKey('failed'));

  setUp(() {
    debugResetWebViewDebuggingGuard();
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  CampusLoginTestPlatform fakeWebViewPlatform() {
    final previous = InAppWebViewPlatform.instance;
    final platform = CampusLoginTestPlatform();
    InAppWebViewPlatform.instance = platform;
    if (previous != null) {
      addTearDown(() => InAppWebViewPlatform.instance = previous);
    }
    return platform;
  }

  test('Android waits for one native confirmation shared by callers', () async {
    final reply = Completer<bool>();
    final called = Completer<void>();
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) {
      expect(call.method, 'prepareWebView');
      expect(call.arguments, isNull);
      calls++;
      called.complete();
      return reply.future;
    });

    final first = ensureWebViewDebuggingDisabled();
    expect(ensureWebViewDebuggingDisabled(), same(first));
    await called.future;
    expect(isWebViewDebuggingDisabled, isFalse);
    expect(ensureWebViewDebuggingDisabled(), same(first));

    reply.complete(true);
    await first;
    expect(isWebViewDebuggingDisabled, isTrue);
    await ensureWebViewDebuggingDisabled();
    expect(calls, 1);
  });

  test('Android rejects absent and negative native confirmations', () async {
    await expectLater(
      ensureWebViewDebuggingDisabled(),
      throwsA(isA<MissingPluginException>()),
    );
    expect(isWebViewDebuggingDisabled, isFalse);

    for (final reply in [null, false]) {
      messenger.setMockMethodCallHandler(channel, (_) async => reply);
      await expectLater(
        ensureWebViewDebuggingDisabled(),
        throwsA(isA<StateError>()),
      );
      expect(isWebViewDebuggingDisabled, isFalse);
    }
    messenger.setMockMethodCallHandler(channel, (_) async => true);
    await ensureWebViewDebuggingDisabled();
    expect(isWebViewDebuggingDisabled, isTrue);
  });

  testWidgets(
    'a visible WebView waits, then subsequent gates mount immediately',
    (tester) async {
      final platform = fakeWebViewPlatform();
      final prepared = Completer<void>();
      debugWebViewPrepareHandler = () => prepared.future;

      Widget gate(Key key) => RestrictedWebViewGate(
        key: key,
        placeholder: placeholder,
        builder: (_) {
          expect(isWebViewDebuggingDisabled, isTrue);
          return InAppWebView();
        },
      );

      await tester.pumpWidget(gate(const ValueKey('first')));
      expect(find.byWidget(placeholder), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(platform.views, isEmpty);

      prepared.complete();
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView), findsOneWidget);
      expect(platform.views, hasLength(1));
      await tester.pumpWidget(gate(const ValueKey('second')));
      expect(find.byType(InAppWebView), findsOneWidget);
      expect(platform.views, hasLength(2));
    },
  );

  testWidgets(
    'a preparation error keeps the failed gate closed and permits retry',
    (tester) async {
      final platform = fakeWebViewPlatform();
      final error = PlatformException(code: 'WEBVIEW_PREPARE');
      messenger.setMockMethodCallHandler(channel, (_) async => throw error);
      var builds = 0;

      Widget gate(Key key) => RestrictedWebViewGate(
        key: key,
        placeholder: placeholder,
        errorBuilder: (_, failure) {
          expect(failure, isA<PlatformException>());
          expect((failure as PlatformException).code, error.code);
          return errorIndicator;
        },
        builder: (_) {
          builds++;
          return InAppWebView();
        },
      );

      await tester.pumpWidget(gate(const ValueKey('failed-attempt')));
      await tester.pumpAndSettle();
      expect(find.byWidget(errorIndicator), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(platform.views, isEmpty);
      expect(builds, 0);
      expect(isWebViewDebuggingDisabled, isFalse);

      messenger.setMockMethodCallHandler(channel, (_) async => true);
      await tester.pumpWidget(gate(const ValueKey('retry')));
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView), findsOneWidget);
      expect(platform.views, hasLength(1));
    },
  );

  testWidgets('non-Android gates build in the first frame without the bridge', (
    tester,
  ) async {
    debugWebViewPrepareHandler = () async => fail('Unexpected preparation');
    const child = SizedBox(key: ValueKey('ready'));
    await tester.pumpWidget(
      RestrictedWebViewGate(placeholder: placeholder, builder: (_) => child),
    );
    expect(isWebViewDebuggingDisabled, isTrue);
    expect(find.byWidget(child), findsOneWidget);
    expect(find.byWidget(placeholder), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  group('headless entry points', () {
    late _HeadlessProbe platform;
    late Completer<void> prepared;
    late Completer<void> started;

    setUp(() {
      platform = _HeadlessProbe();
      final previous = InAppWebViewPlatform.instance;
      InAppWebViewPlatform.instance = platform;
      if (previous != null) {
        addTearDown(() => InAppWebViewPlatform.instance = previous);
      }
      prepared = Completer<void>();
      started = Completer<void>();
      debugWebViewPrepareHandler = () {
        started.complete();
        return prepared.future;
      };
    });

    test('library reads stop when reset during preparation', () async {
      final reader = LibrarySeatReader();
      addTearDown(reader.reset);
      final unavailable = expectLater(
        reader.areas(),
        throwsA(LibraryReadFailure.unavailable),
      );
      await started.future;
      expect(platform.constructions, 0);
      await reader.reset();
      prepared.complete();
      await unavailable;
      expect(platform.constructions, 0);
    });

    test('library session reuse stops when reset during preparation', () async {
      final reader = LibrarySeatReader();
      addTearDown(reader.reset);
      final reuse = reader.tryReuseCampusSession();
      await started.future;
      expect(platform.constructions, 0);
      await reader.reset();
      prepared.complete();
      expect(await reuse, isFalse);
      expect(platform.constructions, 0);
    });

    test(
      'teaching connection stops when cancelled during preparation',
      () async {
        final session = TeachingExamSession();
        addTearDown(session.dispose);
        final connecting = session.connect(CampusLoginTarget.teaching);
        await started.future;
        expect(platform.constructions, 0);
        session.cancel();
        prepared.complete();
        await connecting;
        expect(platform.constructions, 0);
      },
    );
  });
}

class _HeadlessProbe extends InAppWebViewPlatform {
  int constructions = 0;

  @override
  PlatformHeadlessInAppWebView createPlatformHeadlessInAppWebView(
    PlatformHeadlessInAppWebViewCreationParams params,
  ) {
    constructions++;
    throw StateError('Unexpected headless WebView');
  }
}
