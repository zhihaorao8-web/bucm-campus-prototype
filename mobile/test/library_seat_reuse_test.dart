import 'dart:async';

import 'package:campus_schedule/application/library_seat_queries.dart';
import 'package:campus_schedule/config/network_policy.dart';
import 'package:campus_schedule/platform/library_seat_reader.dart';
import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:campus_schedule/platform/session_epoch_guard.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/campus_login_webview.dart';

const _libraryHome = SchoolEndpoints.librarySeatHome;
const _libraryOther = 'https://kjyy.bucm.edu.cn/#/ic/seat';

class _ReusePlatform extends InAppWebViewPlatform {
  _ReusePlatform(this.configure);

  final void Function(_ReuseView view) configure;
  final views = <_ReuseView>[];

  @override
  PlatformHeadlessInAppWebView createPlatformHeadlessInAppWebView(
    PlatformHeadlessInAppWebViewCreationParams params,
  ) {
    final view = _ReuseView(params);
    configure(view);
    views.add(view);
    return view;
  }
}

class _ReuseView extends PlatformHeadlessInAppWebView {
  _ReuseView(super.params) : super.implementation();

  final controller = CampusLoginTestController();
  Future<void> Function()? onRun;
  bool starting = false;
  int prematureDisposals = 0;
  int disposals = 0;

  InAppWebViewController get web =>
      params.controllerFromPlatform!(controller) as InAppWebViewController;

  @override
  Future<void> run() async {
    starting = true;
    try {
      await onRun?.call();
    } finally {
      starting = false;
    }
  }

  @override
  Future<void> dispose() async {
    if (starting) {
      prematureDisposals++;
      return;
    }
    disposals++;
  }

  void emitLoadStart(String address) {
    final url = WebUri(address);
    controller.address = url;
    params.onLoadStart?.call(web, url);
  }

  void emitPageCommitVisible(String address) {
    final url = WebUri(address);
    controller.address = url;
    params.onPageCommitVisible?.call(web, url);
  }

  void emitLoadStop(String address) {
    final url = WebUri(address);
    controller.address = url;
    params.onLoadStop?.call(web, url);
  }

  void emitMainFrameError({
    String address = _libraryHome,
    WebResourceErrorType? type,
  }) {
    params.onReceivedError?.call(
      web,
      WebResourceRequest(url: WebUri(address), isForMainFrame: true),
      WebResourceError(
        type: type ?? WebResourceErrorType.CANNOT_CONNECT_TO_HOST,
        description: 'synthetic error',
      ),
    );
  }

  void emitMainFrameHttpError(int statusCode, {String address = _libraryHome}) {
    params.onReceivedHttpError?.call(
      web,
      WebResourceRequest(url: WebUri(address), isForMainFrame: true),
      WebResourceResponse(statusCode: statusCode, reasonPhrase: 'synthetic'),
    );
  }
}

class _ReuseHandle {
  _ReuseHandle(Future<LibraryReuseResult> future) {
    future.then<void>(
      (value) {
        result = value;
        settled = true;
      },
      onError: (Object error, StackTrace stack) {
        failure = error;
        settled = true;
      },
    );
  }

  LibraryReuseResult? result;
  Object? failure;
  bool settled = false;
}

_ReusePlatform _installPlatform({
  required void Function(_ReuseView view) configure,
}) {
  final previous = InAppWebViewPlatform.instance;
  final platform = _ReusePlatform(configure);
  InAppWebViewPlatform.instance = platform;
  addTearDown(() {
    if (previous != null) InAppWebViewPlatform.instance = previous;
  });
  return platform;
}

Future<void> _pump(WidgetTester tester, [int turns = 8]) async {
  for (var i = 0; i < turns; i++) {
    await tester.pump();
  }
}

void _toBackground(WidgetTester tester) {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
}

void _restoreLifecycle(WidgetTester tester) {
  addTearDown(() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.paused) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    }
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    debugResetWebViewDebuggingGuard();
    debugWebViewPrepareHandler = () async {};
  });

  tearDown(() {
    debugWebViewPrepareHandler = null;
  });

  testWidgets('normal reuse reaches ready and disposes its view exactly once', (
    tester,
  ) async {
    late _ReuseView view;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) async => true;
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitLoadStop(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.failure, isNull);
    expect(handle.result, LibraryReuseResult.ready);
    expect(view.controller.asyncCalls, hasLength(1));
    expect(view.disposals, 1);
    await reader.reset();
    expect(view.disposals, 1);
  });

  testWidgets('duplicate callbacks for one document start only one probe', (
    tester,
  ) async {
    late _ReuseView view;
    final response = Completer<bool>();
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) => response.future;
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitPageCommitVisible(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(view.controller.asyncCalls, hasLength(1));
    expect(handle.settled, isFalse);
    view.emitLoadStop(_libraryHome);
    view.emitPageCommitVisible(_libraryHome);
    await _pump(tester);
    expect(view.controller.asyncCalls, hasLength(1));
    expect(view.disposals, 0);
    response.complete(true);
    await _pump(tester);
    expect(handle.result, LibraryReuseResult.ready);
    expect(view.disposals, 1);
    await reader.reset();
  });

  testWidgets('false probe result keeps polling on the virtual clock', (
    tester,
  ) async {
    late _ReuseView view;
    var probes = 0;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) async {
          probes++;
          return probes >= 2;
        };
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitLoadStop(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(probes, 1);
    expect(handle.settled, isFalse);
    await tester.pump(const Duration(milliseconds: 499));
    expect(probes, 1);
    expect(handle.settled, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    await _pump(tester);
    expect(probes, 2);
    expect(handle.result, LibraryReuseResult.ready);
    expect(view.disposals, 1);
    await tester.pump(const Duration(milliseconds: 600));
    expect(probes, 2);
    await reader.reset();
  });

  testWidgets(
    'a genuine new document restarts probing and ignores stale result',
    (tester) async {
      late _ReuseView view;
      final first = Completer<bool>();
      var probes = 0;
      _installPlatform(
        configure: (v) {
          view = v;
          v.controller.executeAsync = (_, _) {
            probes++;
            return probes == 1 ? first.future : Future<bool>.value(true);
          };
          v.onRun = () async {
            v.emitLoadStart(_libraryHome);
            v.emitLoadStop(_libraryHome);
          };
        },
      );
      final reader = LibrarySeatReader();
      final handle = _ReuseHandle(reader.tryReuseCampusSession());
      await _pump(tester);
      expect(probes, 1);
      expect(handle.settled, isFalse);
      view.emitLoadStart(_libraryOther);
      view.emitLoadStop(_libraryOther);
      await _pump(tester);
      expect(probes, 2);
      expect(handle.result, LibraryReuseResult.ready);
      expect(view.disposals, 1);
      first.complete(false);
      await _pump(tester);
      expect(handle.result, LibraryReuseResult.ready);
      expect(probes, 2);
      expect(view.disposals, 1);
      await reader.reset();
    },
  );

  testWidgets('reuse does not start a WebView while already backgrounded', (
    tester,
  ) async {
    _restoreLifecycle(tester);
    _toBackground(tester);
    final platform = _installPlatform(configure: (_) {});
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.result, LibraryReuseResult.cancelled);
    expect(platform.views, isEmpty);
    await reader.reset();
  });

  testWidgets('background cancels reuse, its poll and late callbacks', (
    tester,
  ) async {
    _restoreLifecycle(tester);
    late _ReuseView view;
    var probes = 0;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) async {
          probes++;
          return false;
        };
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitLoadStop(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(probes, 1);
    expect(handle.settled, isFalse);
    _toBackground(tester);
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.result, LibraryReuseResult.cancelled);
    expect(view.disposals, 1);
    await tester.pump(const Duration(milliseconds: 500));
    await _pump(tester);
    expect(probes, 1);
    view.emitLoadStop(_libraryHome);
    await _pump(tester);
    expect(probes, 1);
    expect(view.disposals, 1);
    await reader.reset();
  });

  testWidgets('late startup after query reset only releases the old view', (
    tester,
  ) async {
    final starts = [Completer<void>(), Completer<void>()];
    var created = 0;
    final platform = _installPlatform(
      configure: (view) {
        final start = starts[created++];
        view.onRun = () => start.future;
        view.controller.executeAsync = (_, _) async => true;
      },
    );
    final queries = LibrarySeatQueries(LibrarySeatReader());
    addTearDown(queries.dispose);
    final old = _ReuseHandle(queries.tryReuseCampusSession());
    await _pump(tester);
    await queries.resetReaderForAuthentication();
    await _pump(tester);
    expect(old.result, LibraryReuseResult.cancelled);
    final next = _ReuseHandle(queries.tryReuseCampusSession());
    await _pump(tester);
    final first = platform.views.first;
    final second = platform.views.last;
    expect(platform.views, hasLength(2));
    starts.first.complete();
    first.emitLoadStop(_libraryHome);
    await _pump(tester);
    expect(first.prematureDisposals, 0);
    expect(first.disposals, 1);
    expect(second.disposals, 0);
    expect(next.settled, isFalse);
    starts.last.complete();
    await _pump(tester);
    second.emitLoadStop(_libraryHome);
    await _pump(tester);
    expect(next.result, LibraryReuseResult.ready);
    await queries.clearSession();
    expect(first.disposals, 1);
    expect(second.disposals, 1);
    expect(second.prematureDisposals, 0);
  });

  testWidgets('reset while view.run is pending cancels promptly once', (
    tester,
  ) async {
    late _ReuseView view;
    final runGate = Completer<void>();
    var probes = 0;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) async {
          probes++;
          return true;
        };
        v.onRun = () => runGate.future;
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(handle.settled, isFalse);
    expect(view.disposals, 0);
    await reader.reset();
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.result, LibraryReuseResult.cancelled);
    expect(view.prematureDisposals, 0);
    expect(view.disposals, 0);
    runGate.completeError(StateError('synthetic late run failure'));
    view.emitLoadStop(_libraryHome);
    await _pump(tester);
    expect(probes, 0);
    expect(handle.result, LibraryReuseResult.cancelled);
    expect(view.disposals, 1);
    await reader.reset();
    expect(view.disposals, 1);
  });

  testWidgets(
    'timeout while view.run is pending settles once and disposes once',
    (tester) async {
      late _ReuseView view;
      final runGate = Completer<void>();
      _installPlatform(
        configure: (v) {
          view = v;
          v.onRun = () => runGate.future;
        },
      );
      final reader = LibrarySeatReader();
      final handle = _ReuseHandle(reader.tryReuseCampusSession());
      await _pump(tester);
      expect(handle.settled, isFalse);
      await tester.pump(LibrarySeatPolicy.sessionReuseTimeout);
      await _pump(tester);
      expect(handle.settled, isTrue);
      expect(handle.result, LibraryReuseResult.timeout);
      expect(view.prematureDisposals, 0);
      expect(view.disposals, 0);
      runGate.complete();
      await _pump(tester);
      expect(handle.result, LibraryReuseResult.timeout);
      expect(view.disposals, 1);
      await reader.reset();
      expect(view.disposals, 1);
    },
  );

  testWidgets('probe timeout fires once and ignores late JS readiness', (
    tester,
  ) async {
    late _ReuseView view;
    final probeGate = Completer<bool>();
    var probes = 0;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) {
          probes++;
          return probeGate.future;
        };
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitLoadStop(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(probes, 1);
    await tester.pump(const Duration(milliseconds: 5900));
    expect(handle.settled, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.result, LibraryReuseResult.timeout);
    expect(probes, 2);
    expect(view.disposals, 1);
    probeGate.complete(true);
    await _pump(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(probes, 2);
    expect(handle.result, LibraryReuseResult.timeout);
    expect(view.disposals, 1);
    await reader.reset();
    expect(view.disposals, 1);
  });

  testWidgets('probe exception returns unavailable immediately and once', (
    tester,
  ) async {
    late _ReuseView view;
    var probes = 0;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) async {
          probes++;
          throw PlatformException(code: 'SYNTHETIC_PROBE');
        };
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitLoadStop(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.failure, isNull);
    expect(handle.result, LibraryReuseResult.unavailable);
    expect(probes, 1);
    expect(view.disposals, 1);
    view.emitMainFrameError();
    await _pump(tester);
    expect(handle.result, LibraryReuseResult.unavailable);
    expect(view.disposals, 1);
    await reader.reset();
  });

  testWidgets('session invalidation cancels once and ignores late readiness', (
    tester,
  ) async {
    late _ReuseView view;
    final probeGate = Completer<bool>();
    var probes = 0;
    _installPlatform(
      configure: (v) {
        view = v;
        v.controller.executeAsync = (_, _) {
          probes++;
          return probeGate.future;
        };
        v.onRun = () async {
          v.emitLoadStart(_libraryHome);
          v.emitLoadStop(_libraryHome);
        };
      },
    );
    final reader = LibrarySeatReader();
    final handle = _ReuseHandle(reader.tryReuseCampusSession());
    await _pump(tester);
    expect(probes, 1);
    invalidateSchoolSession();
    await _pump(tester);
    expect(handle.settled, isTrue);
    expect(handle.result, LibraryReuseResult.cancelled);
    expect(view.disposals, 1);
    probeGate.complete(true);
    await _pump(tester);
    expect(probes, 1);
    expect(handle.result, LibraryReuseResult.cancelled);
    expect(view.disposals, 1);
    await reader.reset();
  });

  testWidgets(
    'late main-frame errors after ready do not overwrite the result',
    (tester) async {
      late _ReuseView view;
      _installPlatform(
        configure: (v) {
          view = v;
          v.controller.executeAsync = (_, _) async => true;
          v.onRun = () async {
            v.emitLoadStart(_libraryHome);
            v.emitLoadStop(_libraryHome);
          };
        },
      );
      final reader = LibrarySeatReader();
      final handle = _ReuseHandle(reader.tryReuseCampusSession());
      await _pump(tester);
      expect(handle.result, LibraryReuseResult.ready);
      expect(view.disposals, 1);
      view.emitMainFrameError(type: WebResourceErrorType.TIMEOUT);
      view.emitMainFrameHttpError(503);
      await _pump(tester);
      expect(handle.result, LibraryReuseResult.ready);
      expect(view.disposals, 1);
      await reader.reset();
    },
  );

  testWidgets(
    'reset and a new reuse stay isolated while old callbacks arrive',
    (tester) async {
      late _ReuseView firstView;
      late _ReuseView secondView;
      final firstProbe = Completer<bool>();
      final secondProbe = Completer<bool>();
      var created = 0;
      var secondProbes = 0;
      _installPlatform(
        configure: (v) {
          if (created++ == 0) {
            firstView = v;
            v.controller.executeAsync = (_, _) => firstProbe.future;
            v.onRun = () async {
              v.emitLoadStart(_libraryHome);
              v.emitLoadStop(_libraryHome);
            };
          } else {
            secondView = v;
            v.controller.executeAsync = (_, _) {
              secondProbes++;
              return secondProbe.future;
            };
            v.onRun = () async {
              v.emitLoadStart(_libraryHome);
              v.emitLoadStop(_libraryHome);
            };
          }
        },
      );
      final reader = LibrarySeatReader();
      final first = _ReuseHandle(reader.tryReuseCampusSession());
      await _pump(tester);
      expect(first.settled, isFalse);
      final resetDone = reader.reset();
      final second = _ReuseHandle(reader.tryReuseCampusSession());
      await resetDone;
      await _pump(tester);
      expect(first.settled, isTrue);
      expect(first.result, LibraryReuseResult.cancelled);
      expect(firstView.disposals, 1);
      expect(second.settled, isFalse);
      expect(secondProbes, 1);
      expect(secondView.disposals, 0);
      firstProbe.complete(true);
      firstView.emitLoadStop(_libraryHome);
      firstView.emitMainFrameError();
      await _pump(tester);
      expect(firstView.disposals, 1);
      expect(secondView.disposals, 0);
      expect(secondProbes, 1);
      expect(second.settled, isFalse);
      secondProbe.complete(true);
      await _pump(tester);
      expect(second.result, LibraryReuseResult.ready);
      expect(secondView.disposals, 1);
      expect(firstView.disposals, 1);
      await reader.reset();
      expect(firstView.disposals, 1);
      expect(secondView.disposals, 1);
    },
  );
}
