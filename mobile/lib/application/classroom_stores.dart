import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/classroom_library.dart';
import '../data/classroom_playback_progress.dart';

final classroomLibraryProvider = Provider<ClassroomLibrary>(
  (ref) => ClassroomLibrary.shared,
);

final classroomProgressStoreProvider = Provider<ClassroomPlaybackProgressStore>(
  (ref) => ClassroomPlaybackProgressStore.shared,
);
