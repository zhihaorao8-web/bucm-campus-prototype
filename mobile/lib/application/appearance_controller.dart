import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/appearance_repository.dart';
import '../data/serial_task_queue.dart';

export '../data/appearance_repository.dart'
    show
        AppearanceSettings,
        PinnedDockFeature,
        AppearanceRepository,
        FileAppearanceRepository;

final appearanceRepositoryProvider = Provider<AppearanceRepository>(
  (ref) => FileAppearanceRepository(),
);
final appearanceProvider =
    AsyncNotifierProvider<AppearanceController, AppearanceSettings>(
      AppearanceController.new,
    );
final currentAppearanceProvider = Provider<AppearanceSettings>(
  (ref) =>
      ref.watch(appearanceProvider).asData?.value ?? const AppearanceSettings(),
);

class AppearanceController extends AsyncNotifier<AppearanceSettings> {
  final _changes = SerialTaskQueue();
  @override
  Future<AppearanceSettings> build() =>
      ref.watch(appearanceRepositoryProvider).load();
  Future<void> change(AppearanceSettings Function(AppearanceSettings) change) =>
      _changes.run(() async {
        final previous = state.requireValue;
        final value = change(previous);
        await ref.read(appearanceRepositoryProvider).save(value);
        state = AsyncData(value);
      });
}
