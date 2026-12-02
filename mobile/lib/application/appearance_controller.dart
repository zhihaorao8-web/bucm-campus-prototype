import '../data/local_files.dart';
import '../config/storage_policy.dart';
import '../design/app_palette.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PinnedDockFeature { none, library, exam, grade, fitness }

@immutable
class AppearanceSettings {
  const AppearanceSettings({
    this.mode = ThemeMode.system,
    this.monet = false,
    this.accent = AppPalette.accentValue,
    this.variant = DynamicSchemeVariant.tonalSpot,
    this.contrast = 0,
    this.blur = true,
    this.floating = true,
    this.glass = true,
    this.predictiveBack = true,
    this.swipeBack = true,
    this.swipePages = false,
    this.scale = 1,
    this.aurora = true,
    this.backdropTheme = BackdropTheme.diffusion,
    this.lightBackdropTheme,
    this.darkBackdropTheme,
    this.paperTexture = true,
    this.softCards = false,
    this.showWeekend = false,
    this.onlineQuotes = false,
    this.pinnedDockFeature = PinnedDockFeature.none,
  });
  final ThemeMode mode;
  final bool monet,
      blur,
      floating,
      glass,
      predictiveBack,
      swipeBack,
      swipePages;
  final int accent;
  final DynamicSchemeVariant variant;
  final double contrast, scale;
  final bool aurora, paperTexture, softCards, showWeekend, onlineQuotes;
  final BackdropTheme backdropTheme;
  final BackdropTheme? lightBackdropTheme, darkBackdropTheme;
  final PinnedDockFeature pinnedDockFeature;

  BackdropTheme backdropForBrightness(bool dark) =>
      ((dark ? darkBackdropTheme : lightBackdropTheme) ?? backdropTheme)
          .forBrightness(dark);

  AppearanceSettings copyWith({
    ThemeMode? mode,
    bool? monet,
    int? accent,
    DynamicSchemeVariant? variant,
    double? contrast,
    bool? blur,
    bool? floating,
    bool? glass,
    bool? predictiveBack,
    bool? swipeBack,
    bool? swipePages,
    double? scale,
    bool? aurora,
    BackdropTheme? backdropTheme,
    BackdropTheme? lightBackdropTheme,
    BackdropTheme? darkBackdropTheme,
    bool? paperTexture,
    bool? softCards,
    bool? showWeekend,
    bool? onlineQuotes,
    PinnedDockFeature? pinnedDockFeature,
  }) => AppearanceSettings(
    mode: mode ?? this.mode,
    monet: monet ?? this.monet,
    accent: accent ?? this.accent,
    variant: variant ?? this.variant,
    contrast: contrast ?? this.contrast,
    blur: blur ?? this.blur,
    floating: floating ?? this.floating,
    glass: glass ?? this.glass,
    predictiveBack: predictiveBack ?? this.predictiveBack,
    swipeBack: swipeBack ?? this.swipeBack,
    swipePages: swipePages ?? this.swipePages,
    scale: scale ?? this.scale,
    aurora: aurora ?? this.aurora,
    backdropTheme: backdropTheme ?? this.backdropTheme,
    lightBackdropTheme: lightBackdropTheme ?? this.lightBackdropTheme,
    darkBackdropTheme: darkBackdropTheme ?? this.darkBackdropTheme,
    paperTexture: paperTexture ?? this.paperTexture,
    softCards: softCards ?? this.softCards,
    showWeekend: showWeekend ?? this.showWeekend,
    onlineQuotes: onlineQuotes ?? this.onlineQuotes,
    pinnedDockFeature: pinnedDockFeature ?? this.pinnedDockFeature,
  );
  Map<String, Object> toJson() => {
    'schema': 1,
    'mode': mode.name,
    'monet': monet,
    'accent': accent,
    'variant': variant.name,
    'contrast': contrast,
    'blur': blur,
    'floating': floating,
    'glass': glass,
    'predictiveBack': predictiveBack,
    'swipeBack': swipeBack,
    'swipePages': swipePages,
    'scale': scale,
    'aurora': aurora,
    'backdropTheme': backdropTheme.name,
    if (lightBackdropTheme case final theme?) 'lightBackdropTheme': theme.name,
    if (darkBackdropTheme case final theme?) 'darkBackdropTheme': theme.name,
    'paperTexture': paperTexture,
    'softCards': softCards,
    'showWeekend': showWeekend,
    'onlineQuotes': onlineQuotes,
    if (pinnedDockFeature != PinnedDockFeature.none)
      'pinnedDockFeature': pinnedDockFeature.name,
  };
  factory AppearanceSettings.fromJson(Map<String, dynamic> json) {
    if (json['schema'] != 1) throw const FormatException('外观设置版本不支持');
    const defaults = AppearanceSettings();
    final values = {...defaults.toJson(), ...json};
    for (final name in [
      'monet',
      'blur',
      'floating',
      'glass',
      'predictiveBack',
      'swipeBack',
      'swipePages',
      'aurora',
      'paperTexture',
      'softCards',
      'showWeekend',
      'onlineQuotes',
    ]) {
      if (values[name] is! bool) throw const FormatException('外观设置格式错误');
    }
    final accent = values['accent'],
        scale = values['scale'],
        contrast = values['contrast'];
    if (accent is! int ||
        accent < 0xff000000 ||
        accent > 0xffffffff ||
        scale is! num ||
        !scale.isFinite ||
        scale < .8 ||
        scale > 1.2 ||
        contrast is! num ||
        !contrast.isFinite ||
        contrast < 0 ||
        contrast > 1) {
      throw const FormatException('外观设置超出范围');
    }
    BackdropTheme readBackdrop(Object? name) => name == 'inkRings'
        ? BackdropTheme.emeraldNight
        : BackdropTheme.values.byName(name as String);

    BackdropTheme? optionalBackdrop(String key) {
      final name = values[key];
      return name == null ? null : readBackdrop(name);
    }

    try {
      return AppearanceSettings(
        mode: ThemeMode.values.byName(values['mode'] as String),
        variant: DynamicSchemeVariant.values.byName(
          values['variant'] as String,
        ),
        monet: values['monet'] as bool,
        accent: accent,
        contrast: contrast.toDouble(),
        scale: scale.toDouble(),
        blur: values['blur'] as bool,
        floating: values['floating'] as bool,
        glass: values['glass'] as bool,
        predictiveBack: values['predictiveBack'] as bool,
        swipeBack: values['swipeBack'] as bool,
        swipePages: values['swipePages'] as bool,
        aurora: values['aurora'] as bool,
        backdropTheme: readBackdrop(values['backdropTheme']),
        lightBackdropTheme: optionalBackdrop('lightBackdropTheme'),
        darkBackdropTheme: optionalBackdrop('darkBackdropTheme'),
        paperTexture: values['paperTexture'] as bool,
        softCards: values['softCards'] as bool,
        showWeekend: values['showWeekend'] as bool,
        onlineQuotes: values['onlineQuotes'] as bool,
        pinnedDockFeature: PinnedDockFeature.values.firstWhere(
          (feature) => feature.name == json['pinnedDockFeature'],
          orElse: () => PinnedDockFeature.none,
        ),
      );
    } on Object {
      throw const FormatException('外观设置格式错误');
    }
  }
}

abstract interface class AppearanceRepository {
  Future<AppearanceSettings> load();
  Future<void> save(AppearanceSettings value);
}

class FileAppearanceRepository implements AppearanceRepository {
  FileAppearanceRepository({this.directory});
  final Directory? directory;
  Future<File> _file() =>
      applicationFile(StoragePolicy.appearanceFile, directory: directory);

  @override
  Future<AppearanceSettings> load() async {
    final file = await _file();
    if (!await file.exists()) return const AppearanceSettings();
    if (await file.length() > StoragePolicy.appearanceBytes) {
      throw const FormatException('外观设置文件过大');
    }
    return AppearanceSettings.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> save(AppearanceSettings value) async {
    final file = await _file();
    await writeAtomicText(file, jsonEncode(value.toJson()));
  }
}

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
  Future<void> _pending = Future.value();
  @override
  Future<AppearanceSettings> build() =>
      ref.watch(appearanceRepositoryProvider).load();
  Future<void> change(AppearanceSettings Function(AppearanceSettings) change) {
    final next = _pending.then((_) async {
      final previous = state.requireValue;
      final value = change(previous);
      await ref.read(appearanceRepositoryProvider).save(value);
      state = AsyncData(value);
    });
    _pending = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }
}
