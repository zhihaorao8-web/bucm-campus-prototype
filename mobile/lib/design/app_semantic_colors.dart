import 'package:flutter/material.dart';
import 'app_palette.dart';

enum AppTone { info, warning, success, danger }

@immutable
class AppToneColors {
  const AppToneColors(this.container, this.foreground, this.border, this.muted);
  factory AppToneColors._ramp((Color, Color, Color, Color) ramp) =>
      AppToneColors(ramp.$1, ramp.$2, ramp.$3, ramp.$4);

  final Color container, foreground, border, muted;

  /// Standalone status ink on the page or sheet, outside a tone container.
  Color get accent => border;

  AppToneColors lerp(AppToneColors other, double t) => AppToneColors(
    Color.lerp(container, other.container, t)!,
    Color.lerp(foreground, other.foreground, t)!,
    Color.lerp(border, other.border, t)!,
    Color.lerp(muted, other.muted, t)!,
  );
}

@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.info,
    required this.warning,
    required this.success,
    required this.danger,
  });
  factory AppSemanticColors.fromScheme(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return AppSemanticColors(
      info: AppToneColors._ramp(
        dark ? AppPalette.infoDarkRamp : AppPalette.infoLightRamp,
      ),
      warning: AppToneColors._ramp(
        dark ? AppPalette.warningDarkRamp : AppPalette.warningLightRamp,
      ),
      success: AppToneColors._ramp(
        dark ? AppPalette.successDarkRamp : AppPalette.successLightRamp,
      ),
      danger: AppToneColors._ramp(
        dark ? AppPalette.dangerDarkRamp : AppPalette.dangerLightRamp,
      ),
    );
  }
  final AppToneColors info, warning, success, danger;
  AppToneColors operator [](AppTone tone) => switch (tone) {
    AppTone.info => info,
    AppTone.warning => warning,
    AppTone.success => success,
    AppTone.danger => danger,
  };
  @override
  AppSemanticColors copyWith({
    AppToneColors? info,
    AppToneColors? warning,
    AppToneColors? success,
    AppToneColors? danger,
  }) => AppSemanticColors(
    info: info ?? this.info,
    warning: warning ?? this.warning,
    success: success ?? this.success,
    danger: danger ?? this.danger,
  );
  @override
  AppSemanticColors lerp(covariant AppSemanticColors? other, double t) =>
      other == null
      ? this
      : AppSemanticColors(
          info: info.lerp(other.info, t),
          warning: warning.lerp(other.warning, t),
          success: success.lerp(other.success, t),
          danger: danger.lerp(other.danger, t),
        );
}
