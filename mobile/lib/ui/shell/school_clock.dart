import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/schedule.dart';

final schoolTimeSourceProvider = Provider<DateTime Function()>(
  (ref) => schoolNow,
);

final schoolClockProvider = NotifierProvider.autoDispose<SchoolClock, DateTime>(
  SchoolClock.new,
);

class SchoolClock extends Notifier<DateTime> {
  @override
  DateTime build() {
    final readTime = ref.watch(schoolTimeSourceProvider);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    var foreground =
        lifecycle == null ||
        lifecycle == AppLifecycleState.resumed ||
        lifecycle == AppLifecycleState.inactive;
    var listening = true;
    Timer? timer;
    void stop() {
      timer?.cancel();
      timer = null;
    }

    void start() {
      if (!foreground || !listening) return;
      timer ??= Timer.periodic(
        const Duration(seconds: 30),
        (_) => state = readTime(),
      );
    }

    final listener = AppLifecycleListener(
      onStateChange: (lifecycle) {
        if (lifecycle == AppLifecycleState.resumed) {
          foreground = true;
          if (listening) state = readTime();
          start();
        } else if (lifecycle != AppLifecycleState.inactive) {
          foreground = false;
          stop();
        }
      },
    );
    ref.onCancel(() {
      listening = false;
      stop();
    });
    ref.onResume(() {
      listening = true;
      start();
      // A page can resume its subscription during a widget build.
      scheduleMicrotask(() {
        if (listening && foreground) state = readTime();
      });
    });
    ref.onDispose(() {
      listening = false;
      listener.dispose();
      stop();
    });
    start();
    return readTime();
  }
}
