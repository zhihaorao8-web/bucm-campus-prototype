import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Selectable background rendering themes for [QuietBackdrop].
enum BackdropTheme {
  diffusion,
  grainGradient,
  aurora,
  horizonGradient,
  wisteriaHaze,
  lagoon,
  peachSorbet,
  blueSky,
  moons,
  deepSea,
  emeraldNight,
  inkOrbit;

  bool supportsBrightness(bool dark) => switch (this) {
    wisteriaHaze || lagoon || peachSorbet || blueSky => !dark,
    moons || deepSea || emeraldNight || inkOrbit => dark,
    _ => true,
  };

  BackdropTheme forBrightness(bool dark) =>
      supportsBrightness(dark) ? this : diffusion;

  bool get animates => switch (this) {
    moons => false,
    _ => true,
  };

  String? get shaderAsset => switch (this) {
    BackdropTheme.diffusion => null,
    BackdropTheme.grainGradient => 'shaders/backdrop_grain_gradient.frag',
    BackdropTheme.aurora => 'shaders/backdrop_aurora.frag',
    BackdropTheme.horizonGradient => 'shaders/backdrop_horizon_gradient.frag',
    BackdropTheme.wisteriaHaze => 'shaders/backdrop_wisteria_haze.frag',
    BackdropTheme.lagoon ||
    BackdropTheme.peachSorbet => 'shaders/backdrop_watercolors.frag',
    BackdropTheme.blueSky => 'shaders/backdrop_blue_sky.frag',
    BackdropTheme.moons ||
    BackdropTheme.deepSea ||
    BackdropTheme.emeraldNight ||
    BackdropTheme.inkOrbit => 'shaders/backdrop_dark_shapes.frag',
  };

  String get label => switch (this) {
    BackdropTheme.diffusion => '柔和弥散',
    BackdropTheme.grainGradient => '流光丝绸雾',
    BackdropTheme.aurora => '极光柔幕',
    BackdropTheme.horizonGradient => '晨昏地平线',
    BackdropTheme.wisteriaHaze => '紫藤薄雾',
    BackdropTheme.lagoon => '青屿水彩',
    BackdropTheme.peachSorbet => '蜜桃水彩',
    BackdropTheme.blueSky => '蓝天云雾',
    BackdropTheme.moons => '月弧微光',
    BackdropTheme.deepSea => '深海涡流',
    BackdropTheme.emeraldNight => '翡翠极光',
    BackdropTheme.inkOrbit => '黑灰轨迹',
  };

  String get description => switch (this) {
    BackdropTheme.diffusion => '柔和四色光场弥散，经典静谧质感',
    BackdropTheme.grainGradient => '域扭曲丝绸柔雾，四页独立色带与细腻质感',
    BackdropTheme.aurora => '柔和垂幕光带，浅色薄墨、深色微光',
    BackdropTheme.horizonGradient => '弧形天际线渐变，顶栏柔光、列表区极净',
    BackdropTheme.wisteriaHaze => '浅色雾蓝、淡紫与柔粉的网格渐变',
    BackdropTheme.lagoon => '浅色青蓝颜料晕染，带柔和湿边与纸纹',
    BackdropTheme.peachSorbet => '蜜桃与奶油色交叠，缓慢渗入纸纤维',
    BackdropTheme.blueSky => '清浅蓝天与疏松云带，课表区域更明净',
    BackdropTheme.moons => '深蓝夜幕与一弯冷月，边缘泛出微光',
    BackdropTheme.deepSea => '青蓝深海漩涡，浅青微光沿外缘回旋',
    BackdropTheme.emeraldNight => '深蓝夜空中垂落青绿光帘，点缀稀疏星光',
    BackdropTheme.inkOrbit => '灰光沿锥形轨迹展开，渐隐入墨黑',
  };
}

/// Resolved base, palette stops, and shader geometry parameters for a given
/// [BackdropTheme], brightness, and continuous navigation position.
@immutable
class BackdropStyleSpec {
  const BackdropStyleSpec({
    required this.base,
    required this.colors,
    this.p0 = 0,
    this.p1 = 0,
    this.p2 = 0,
    this.p3 = 0,
    this.p4 = 0,
  });

  final Color base;
  final List<Color> colors;
  final double p0, p1, p2, p3, p4;

  static double _toLinear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

  static double _cbrt(double v) =>
      v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();

  /// Converts an sRGB [Color] to OKLab `(l, a, b)` for perceptual shader blends.
  static ({double l, double a, double b}) colorToOklab(Color c) {
    final r = _toLinear(c.r);
    final g = _toLinear(c.g);
    final b = _toLinear(c.b);
    final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return (
      l: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
      a: 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
      b: 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
    );
  }

  static const _grainLightBases = [
    Color(0xFFFAFBFD),
    Color(0xFFFCFDFF),
    Color(0xFFFDFBF7),
    Color(0xFFFAF9F6),
  ];
  static const _grainDarkBases = [
    Color(0xFF070D14),
    Color(0xFF070D14),
    Color(0xFF091313),
    Color(0xFF0B0C14),
  ];
  static const _grainLightStops = [
    [
      Color(0xFFFAFBFD),
      Color(0xFFDFF1FF),
      Color(0xFFD8F4EB),
      Color(0xFFE8E4FF),
      Color(0xFFFDE4EE),
    ],
    [
      Color(0xFFFCFDFF),
      Color(0xFFDCEBFF),
      Color(0xFFD7F2EB),
      Color(0xFFE3EEFF),
      Color(0xFFE6E3FF),
    ],
    [
      Color(0xFFFDFBF7),
      Color(0xFFD7F2E8),
      Color(0xFFDFEEFF),
      Color(0xFFE4F2EA),
      Color(0xFFF4EBDC),
    ],
    [
      Color(0xFFFAF9F6),
      Color(0xFFEAE1FF),
      Color(0xFFFCE6D6),
      Color(0xFFEFE5FF),
      Color(0xFFE0F1FF),
    ],
  ];
  static const _grainDarkStops = [
    [
      Color(0xFF070D14),
      Color(0xFF0E243B),
      Color(0xFF12313A),
      Color(0xFF1C2542),
      Color(0xFF2B2030),
    ],
    [
      Color(0xFF070D14),
      Color(0xFF0E1F3D),
      Color(0xFF102C2E),
      Color(0xFF182942),
      Color(0xFF1D1E3B),
    ],
    [
      Color(0xFF091313),
      Color(0xFF0D2926),
      Color(0xFF112638),
      Color(0xFF193330),
      Color(0xFF2A251B),
    ],
    [
      Color(0xFF0B0C14),
      Color(0xFF1E1736),
      Color(0xFF2E2019),
      Color(0xFF221C36),
      Color(0xFF0F2436),
    ],
  ];
  static const _grainParams = [
    (1.22, 0.88, 0.38, 35.0, 0.66),
    (1.38, 0.58, 0.24, -20.0, 0.58),
    (1.28, 0.74, 0.32, 60.0, 0.62),
    (1.32, 0.68, 0.30, 115.0, 0.64),
  ];

  static const _horizonLightStops = [
    [
      Color(0xFFAED6FF),
      Color(0xFFCBE5FF),
      Color(0xFFE2F2FF),
      Color(0xFFF2F8FF),
      Color(0xFFFAFBFD),
    ],
    [
      Color(0xFFB4D0FF),
      Color(0xFFCEE0FF),
      Color(0xFFE3EEFF),
      Color(0xFFF2F7FF),
      Color(0xFFFCFDFF),
    ],
    [
      Color(0xFFB2EBD9),
      Color(0xFFC9F1E4),
      Color(0xFFE2F6EF),
      Color(0xFFF2F9F6),
      Color(0xFFFDFBF7),
    ],
    [
      Color(0xFFD0C0FF),
      Color(0xFFE1D6FF),
      Color(0xFFEFE9FF),
      Color(0xFFF6F2FB),
      Color(0xFFFAF9F6),
    ],
  ];
  static const _horizonDarkStops = [
    [
      Color(0xFF04080F),
      Color(0xFF0C213B),
      Color(0xFF173D66),
      Color(0xFF1D3550),
      Color(0xFF070D14),
    ],
    [
      Color(0xFF04070E),
      Color(0xFF0D1E3D),
      Color(0xFF183868),
      Color(0xFF1A2F4B),
      Color(0xFF070D14),
    ],
    [
      Color(0xFF050B0B),
      Color(0xFF0C2624),
      Color(0xFF15443F),
      Color(0xFF163230),
      Color(0xFF091313),
    ],
    [
      Color(0xFF06070D),
      Color(0xFF181433),
      Color(0xFF2E2454),
      Color(0xFF221D3A),
      Color(0xFF0B0C14),
    ],
  ];
  static const _horizonParams = [
    (0.92, 0.92, 1.35),
    (0.65, 0.78, 1.45),
    (0.82, 0.86, 1.38),
    (0.85, 0.88, 1.40),
  ];

  static const _wisteriaLightStops = [
    Color(0xFFEAF4FC),
    Color(0xFFB28FCE),
    Color(0xFFF4B3C2),
    Color(0xFFA0D8EF),
  ];

  // Each page shifts the same mesh. The week grid uses the lightest wash.
  static const _wisteriaFields = [
    (0.00, 0.00, 0.93),
    (-0.08, 0.09, 0.69),
    (0.13, -0.08, 0.76),
    (-0.10, -0.10, 0.83),
  ];

  static const _lagoonPaper = Color(0xFFF2F8F4);
  static const _lagoonStops = [
    Color(0xFF176B87),
    Color(0xFF30A7A0),
    Color(0xFF7AC7C4),
    Color(0xFFE7CFA6),
  ];
  static const _lagoonFields = [
    (0.00, 0.00, 0.81),
    (0.10, 0.09, 0.54),
    (-0.06, -0.12, 0.67),
    (0.16, -0.16, 0.64),
  ];

  static const _peachStops = [
    Color(0xFFFF895B),
    Color(0xFFFFAA79),
    Color(0xFFFFC691),
    Color(0xFFFFDFA7),
  ];
  static const _peachFields = [
    (-0.10, 0.07, 0.82, -0.57),
    (0.10, -0.05, 0.57, -0.43),
    (0.00, -0.10, 0.64, -0.70),
    (-0.02, 0.13, 0.72, -0.32),
  ];

  static const _skyStops = [
    Color(0xFFE6F2FF),
    Color(0xFFB3D9FF),
    Color(0xFF80B3FF),
    Color(0xFF6699E6),
  ];
  static const _skyFields = [
    (0.00, 0.00, 0.86),
    (0.14, 0.12, 0.64),
    (-0.10, -0.05, 0.73),
    (0.23, -0.10, 0.70),
  ];

  // Dark shapes share page offsets and a stronger edge on Today. Dense pages
  // tone down highlights behind the text and controls.
  static const _darkFields = [
    (0.00, 0.00, 0.93),
    (0.09, 0.06, 0.65),
    (-0.06, -0.08, 0.75),
    (0.05, -0.13, 0.71),
  ];
  static const _emeraldFields = [
    (0.00, 0.00, 0.93),
    (0.06, -0.04, 0.59),
    (-0.05, 0.02, 0.71),
    (0.03, 0.07, 0.68),
  ];
  static const _moonsStops = [
    Color(0xFF111F38),
    Color(0xFF83BEF9),
    Color(0xFFF3DBB0),
  ];
  static const _deepSeaStops = [
    Color(0xFF0A1420),
    Color(0xFF14324A),
    Color(0xFF1F5D74),
    Color(0xFF3E8F94),
    Color(0xFF7FC4B2),
    Color(0xFFD8EFDD),
  ];
  static const _emeraldStops = [
    Color(0xFF132B45),
    Color(0xFF2E7A6A),
    Color(0xFF5FE896),
    Color(0xFFEDFFEB),
  ];
  static const _inkOrbitStops = [
    Color(0xFF1C1C1C),
    Color(0xFF707070),
    Color(0xFFDCDDDD),
  ];

  /// Returns the sub-style palette and shader parameters for [tab] (0..3).
  static BackdropStyleSpec forTab(BackdropTheme theme, bool dark, int tab) {
    final index = tab.clamp(0, 3);
    final effectiveTheme = theme.forBrightness(dark);
    switch (effectiveTheme) {
      case BackdropTheme.diffusion:
        return BackdropStyleSpec(
          base: dark
              ? BackdropDiffusionPalette.baseDark.first
              : BackdropDiffusionPalette.baseLight.first,
          colors: BackdropDiffusionPalette.hues(dark, index),
        );
      case BackdropTheme.grainGradient:
        final params = _grainParams[index];
        return BackdropStyleSpec(
          base: (dark ? _grainDarkBases : _grainLightBases)[index],
          colors: (dark ? _grainDarkStops : _grainLightStops)[index],
          p0: params.$1,
          p1: params.$2,
          p2: params.$3,
          p3: params.$4,
          p4: params.$5,
        );
      case BackdropTheme.aurora:
        final intensity = switch (index) {
          0 => dark ? 0.42 : 0.50,
          1 => dark ? 0.30 : 0.34,
          2 => dark ? 0.34 : 0.38,
          _ => dark ? 0.34 : 0.36,
        };
        final geometry = const [
          (0.56, 0.36, 0.88, 1.32),
          (0.68, 0.28, 0.55, 1.55),
          (0.52, 0.34, 0.70, 1.42),
          (0.62, 0.30, 0.64, 1.45),
        ][index];
        return BackdropStyleSpec(
          base: (dark ? _grainDarkBases : _grainLightBases)[index],
          colors: BackdropDiffusionPalette.hues(dark, index),
          p0: intensity,
          p1: geometry.$1,
          p2: geometry.$2,
          p3: geometry.$3,
          p4: geometry.$4,
        );
      case BackdropTheme.horizonGradient:
        final params = _horizonParams[index];
        return BackdropStyleSpec(
          base: (dark ? _grainDarkBases : _grainLightBases)[index],
          colors: (dark ? _horizonDarkStops : _horizonLightStops)[index],
          p0: params.$1,
          p1: params.$2,
          p2: params.$3,
        );
      case BackdropTheme.wisteriaHaze:
        final field = _wisteriaFields[index];
        return BackdropStyleSpec(
          base: _wisteriaLightStops.first,
          colors: _wisteriaLightStops,
          p0: field.$1,
          p1: field.$2,
          p2: field.$3,
        );
      case BackdropTheme.lagoon:
        final field = _lagoonFields[index];
        return BackdropStyleSpec(
          base: _lagoonPaper,
          colors: _lagoonStops,
          p0: field.$1,
          p1: field.$2,
          p2: field.$3,
          p4: 1,
        );
      case BackdropTheme.peachSorbet:
        final field = _peachFields[index];
        return BackdropStyleSpec(
          base: const Color(0xFFFFF8EC),
          colors: _peachStops,
          p0: field.$1,
          p1: field.$2,
          p2: field.$3,
          p3: field.$4,
          p4: .78,
        );
      case BackdropTheme.blueSky:
        final field = _skyFields[index];
        return BackdropStyleSpec(
          base: _skyStops.first,
          colors: _skyStops,
          p0: field.$1,
          p1: field.$2,
          p2: field.$3,
        );
      case BackdropTheme.moons ||
          BackdropTheme.deepSea ||
          BackdropTheme.emeraldNight ||
          BackdropTheme.inkOrbit:
        final field = (effectiveTheme == BackdropTheme.emeraldNight
            ? _emeraldFields
            : _darkFields)[index];
        final (base, colors, shape) = switch (effectiveTheme) {
          BackdropTheme.moons => (_moonsStops.first, _moonsStops, 0.0),
          BackdropTheme.deepSea => (_deepSeaStops.first, _deepSeaStops, 1.0),
          BackdropTheme.emeraldNight => (
            _emeraldStops.first,
            _emeraldStops,
            2.0,
          ),
          _ => (_inkOrbitStops.first, _inkOrbitStops, 3.0),
        };
        return BackdropStyleSpec(
          base: base,
          colors: colors,
          p0: field.$1,
          p1: field.$2,
          p2: field.$3,
          p3: shape,
        );
    }
  }

  /// Linearly interpolates between two resolved backdrop specs along [t] (`0..1`).
  static BackdropStyleSpec lerp(
    BackdropStyleSpec a,
    BackdropStyleSpec b,
    double t,
  ) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    final count = math.min(a.colors.length, b.colors.length);
    return BackdropStyleSpec(
      base: Color.lerp(a.base, b.base, t)!,
      colors: [
        for (var k = 0; k < count; k++)
          Color.lerp(a.colors[k], b.colors[k], t)!,
      ],
      p0: ui.lerpDouble(a.p0, b.p0, t)!,
      p1: ui.lerpDouble(a.p1, b.p1, t)!,
      p2: ui.lerpDouble(a.p2, b.p2, t)!,
      p3: ui.lerpDouble(a.p3, b.p3, t)!,
      p4: ui.lerpDouble(a.p4, b.p4, t)!,
    );
  }

  /// Smoothly interpolates between adjacent page sub-styles along [position]
  /// (`0.0..3.0`) for real-time cross-page backdrop transitions.
  static BackdropStyleSpec forPosition(
    BackdropTheme theme,
    bool dark,
    double position,
  ) {
    final clamped = position.clamp(0.0, 3.0);
    final i0 = clamped.floor();
    final i1 = clamped.ceil();
    final a = forTab(theme, dark, i0);
    if (i0 == i1) return a;
    return lerp(a, forTab(theme, dark, i1), clamped - i0);
  }

  /// Smoothly interpolates between adjacent page sub-styles listed in
  /// [backdropTabs] along a continuous page [position]
  /// (`0.0..backdropTabs.length - 1`).
  static BackdropStyleSpec forSlotPosition(
    BackdropTheme theme,
    bool dark,
    List<int> backdropTabs,
    double position,
  ) {
    assert(backdropTabs.isNotEmpty);
    if (backdropTabs.length == 1) {
      return forTab(theme, dark, backdropTabs.first);
    }
    final maxPos = (backdropTabs.length - 1).toDouble();
    final clamped = position.clamp(0.0, maxPos);
    final i0 = clamped.floor();
    final i1 = clamped.ceil();
    final a = forTab(theme, dark, backdropTabs[i0]);
    if (i0 == i1) return a;
    return lerp(a, forTab(theme, dark, backdropTabs[i1]), clamped - i0);
  }
}

/// Base colors for the diffusion backdrop presets.
abstract final class BackdropDiffusionPalette {
  static const baseDark = [
    Color(0xFF070D14),
    Color(0xFF091313),
    Color(0xFF0B0C14),
  ];
  static const baseLight = [
    Color(0xFFFAFBFD),
    Color(0xFFFCFDFF),
    Color(0xFFFDFBF7),
  ];
  static List<Color> hues(bool dark, int tab) {
    const todayDarkHues = [
      Color(0xFF6CCFFF),
      Color(0xFF7FE8CD),
      Color(0xFFFFD1A6),
      Color(0xFFB8BBFF),
    ];
    const todayLightHues = [
      Color(0xFF6ECBFF),
      Color(0xFF7BE3C9),
      Color(0xFFA79FFF),
      Color(0xFFFFBED1),
    ];
    // Reading pages use the same broad diffusion, with their existing palettes
    // and a fixed phase. Only Today owns continuous ambient motion.
    return dark
        ? switch (tab) {
            1 => const [
              Color(0xFF6096FD),
              Color(0xFF6ED7B4),
              Color(0xFFCADFFF),
              Color(0xFFB8BBFF),
            ],
            2 => const [
              Color(0xFF60C6A8),
              Color(0xFF72B8FF),
              Color(0xFFC2E8DB),
              Color(0xFFDCC8A2),
            ],
            3 => const [
              Color(0xFFA882F5),
              Color(0xFFF5C391),
              Color(0xFFE1CEFA),
              Color(0xFF72D0FF),
            ],
            _ => todayDarkHues,
          }
        : switch (tab) {
            1 => const [
              Color(0xFF78B0FF),
              Color(0xFF7AE0C7),
              Color(0xFFB5D6FF),
              Color(0xFFB7B3FF),
            ],
            2 => const [
              Color(0xFF6ED8BC),
              Color(0xFF7CBEFF),
              Color(0xFFA2DFCC),
              Color(0xFF8FCFFF),
            ],
            3 => const [
              Color(0xFFB398FF),
              Color(0xFFFFC59F),
              Color(0xFFE0CCFF),
              Color(0xFF82D1FF),
            ],
            _ => todayLightHues,
          };
  }
}
