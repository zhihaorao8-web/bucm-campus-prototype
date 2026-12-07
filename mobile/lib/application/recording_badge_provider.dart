import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/classroom_library.dart';
import '../domain/schedule.dart';
import 'schedule_controller.dart';

final classroomLibraryProvider = Provider<ClassroomLibrary>(
  (ref) => ClassroomLibrary.shared,
);

final recordingBadgeKeysProvider =
    NotifierProvider.autoDispose<RecordingBadgeController, Set<String>>(
      RecordingBadgeController.new,
    );

bool watchRecordingBadge(WidgetRef ref, Course course) {
  final key = ClassroomLibrary.key(course);
  return ref.watch(
    recordingBadgeKeysProvider.select((keys) => keys.contains(key)),
  );
}

class RecordingBadgeController extends Notifier<Set<String>> {
  Timer? _timer;
  int _ticket = 0;
  late int _revision;

  @override
  Set<String> build() {
    final library = ref.watch(classroomLibraryProvider);
    _revision = library.revision;
    library.changes.addListener(refresh);
    ref.onDispose(() {
      library.changes.removeListener(refresh);
      _timer?.cancel();
      ++_ticket;
    });
    ref.listen(scheduleProvider, (_, next) {
      if (next.hasValue) refresh();
    }, fireImmediately: true);
    return const {};
  }

  void refresh() {
    final providerRef = ref;
    if (!providerRef.mounted) return;
    final library = providerRef.read(classroomLibraryProvider);
    _timer?.cancel();
    final ticket = ++_ticket;
    if (_revision != library.revision) {
      _revision = library.revision;
      state = const {};
    }
    _timer = Timer(const Duration(milliseconds: 150), () async {
      if (!providerRef.mounted || ticket != _ticket) return;
      final saved = providerRef.read(scheduleProvider);
      if (!saved.hasValue) return;
      try {
        final availability = await library.availability(
          saved.requireValue.courses,
        );
        if (providerRef.mounted && ticket == _ticket) {
          state = {
            for (final entry in availability.entries)
              if (entry.value == RecordingAvailability.available) entry.key,
          };
        }
      } catch (_) {
        if (providerRef.mounted && ticket == _ticket) state = const {};
      }
    });
  }
}
