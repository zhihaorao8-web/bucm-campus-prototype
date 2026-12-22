import 'package:flutter/material.dart';
import 'backdrop_styles.dart';

export 'backdrop_styles.dart' hide BackdropDiffusionPalette;

/// Fixed identity and fallback colors. Widgets use ColorScheme for semantic
/// text/status colors; ambient and course palettes preserve the approved look.
abstract final class AppPalette {
  static const accentValue = 0xff145bd4;
  static const indigoValue = 0xff3f51b5, violetValue = 0xff7e57c2;
  static const tealValue = 0xff00897b,
      roseValue = 0xffc05072,
      amberValue = 0xff8f5a00;
  static const blue = Color(accentValue);
  static const primaryDark = Color(0xFF85B8FF),
      onPrimaryDark = Color(0xFF071B36);
  static const paper = Color(0xFFFAF9F6), night = Color(0xFF000000);
  static const textLight = Color(0xFF1E2022);
  static const secondaryDark = Color(0xFFB5B5B5),
      secondaryLight = Color(0xFF5C6168);
  static const outlineLight = Color(0x151C1E21);
  static const primaryContainerDark = Color(0xFF182D4D),
      primaryContainerLight = Color(0xFFEAF2FF);
  static const success = Color(0xFF257A54);
  static const librarySeatPartialLight = Color(amberValue);
  static const librarySeatAvailableDark = Color(0xFF5EE0A8);
  static const librarySeatPartialDark = Color(0xFFF6BD60);
  static const librarySeatAvailableSurfaceDark = Color(0xFF1A2E25);
  static const librarySeatAvailableSurfaceLight = Color(0xFFEFF8F3);
  static const librarySeatPartialSurfaceDark = Color(0xFF312719);
  static const librarySeatPartialSurfaceLight = Color(0xFFFAF5EE);
  static const librarySeatOccupiedSurfaceDark = Color(0xFF232830);
  static const librarySeatInactiveSurfaceDark = Color(0xFF1A1E24);
  static const ambientSurface = Color(0xFFF9FCFF);
  static const ambientBaseDark = BackdropDiffusionPalette.baseDark;
  static const ambientBaseLight = BackdropDiffusionPalette.baseLight;
  static const courseLight = [
    Color(0xFFF2F6FF),
    Color(0xFFFAF5EE),
    Color(0xFFEFF8F3),
    Color(0xFFFDF1F1),
    Color(0xFFF5F0FC),
  ];
  static const courseDark = [
    Color(0xFF1E2B43),
    Color(0xFF322D25),
    Color(0xFF21342C),
    Color(0xFF382828),
    Color(0xFF2E283C),
  ];
  static const courseInk = [
    Color(0xFF2255D6),
    Color(0xFF82551B),
    Color(0xFF257A54),
    Color(0xFFC23B3B),
    Color(0xFF6E44B8),
  ];
  static List<Color> ambientHues(bool dark, int tab) =>
      BackdropDiffusionPalette.hues(dark, tab);

  static List<Color> ambientHuesAt(bool dark, double position) =>
      BackdropStyleSpec.forPosition(
        BackdropTheme.diffusion,
        dark,
        position,
      ).colors;
}
