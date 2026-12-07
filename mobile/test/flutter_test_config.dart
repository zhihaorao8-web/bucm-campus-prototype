import 'dart:async';

import 'package:campus_schedule/platform/restricted_webview.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Flutter host tests simulate TargetPlatform.android. Prepare the fake
  // platform before the test's first frame, without calling a native bridge.
  setUp(() async {
    debugWebViewPrepareHandler = () async {};
    await ensureWebViewDebuggingDisabled();
  });
  tearDown(debugResetWebViewDebuggingGuard);
  await testMain();
}
