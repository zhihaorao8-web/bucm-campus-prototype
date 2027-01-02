import 'appearance_repository.dart';

/// In-memory fallback used on web targets such as `flutter widget-preview`
/// where `dart:io` is unavailable.
class FileAppearanceRepository implements AppearanceRepository {
  FileAppearanceRepository({Object? directory});

  AppearanceSettings _value = const AppearanceSettings();

  @override
  Future<AppearanceSettings> load() async => _value;

  @override
  Future<void> save(AppearanceSettings value) async {
    _value = value;
  }
}
