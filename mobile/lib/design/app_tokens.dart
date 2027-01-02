import 'dart:math' as math;

import 'package:flutter/material.dart' hide SpringDescription;
import 'package:flutter/physics.dart';

import 'app_palette.dart';

/// Primitive scale. Use semantic/component aliases below where the role is known.
abstract final class AppSpace {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
  static const control = md, comfortable = 20.0, compact = sm;
}

abstract final class AppLayout {
  static const minTap = 48.0;
  static const pageInset = AppSpace.xl;
  static const settingsInset = AppSpace.lg;
  static const pageTop = AppSpace.md;
  static const pageBottom = AppSpace.xxl;
  static const compactCardInset = AppSpace.lg,
      focusInset = AppSpace.comfortable;
  static double pageHorizontalInset(double width) =>
      width <= 360 ? AppSpace.lg : pageInset;
}

abstract final class AppRadius {
  static const xs = 8.0, sm = 12.0, md = 16.0, lg = 20.0, pill = 999.0;
  static const input = md, button = md, section = lg;
  static const card = 24.0, focus = 28.0, sheet = 28.0;
  static const small = sm, inset = md;
  static double concentric(double outer, double inset, {double min = xs}) {
    assert(outer >= min && min >= 0 && inset >= 0);
    return math.max(min, outer - inset);
  }
}

abstract final class AppSheetHandle {
  static const width = 36.0, height = 4.0, radius = 2.0;
}

abstract final class AppType {
  static const label = 14.0, body = 16.0, title = 17.0;
  static const section = 22.0, page = 34.0, compactPage = 30.0;
  static const focusTime = 38.0;
  static const control = 15.0, smallLabel = 12.0, caption = 11.0;
  static const secondary = 13.0, micro = 10.0, dense = 9.0;
  static const previewTime = 20.0, artisticHeader = 40.0;
}

abstract final class AppControl {
  static const radius = AppRadius.md;
  static const icon = 18.0;
  static const inset = AppSpace.lg;
  static const secondaryInset = AppSpace.md;
  static const verticalInset = AppSpace.control;
}

abstract final class AppMotion {
  static const navigation = Duration(milliseconds: 260);
  static const segment = Duration(milliseconds: 220);
  static const contentEnter = Duration(milliseconds: 180);
  static const contentExit = Duration(milliseconds: 120);
  static const routeEnter = Duration(milliseconds: 280);
  static const routeExit = Duration(milliseconds: 220);
  static const sheetEnter = Duration(milliseconds: 320);
  static const sheetExit = Duration(milliseconds: 240);
  static const popoverEnter = Duration(milliseconds: 240);
  static const popoverExit = Duration(milliseconds: 160);
  static const pressDown = Duration(milliseconds: 90);
  static const ambient = Duration(seconds: 10);
  static const ambientBoost = Duration(milliseconds: 400);
  static const ambientBoostMultiplier = 1.9;
  static const ambientChange = Duration(milliseconds: 560);
  static const ambientHandoff = Duration(milliseconds: 180);
  static const Curve ambientChangeCurve = Curves.ease;
  static const libraryFloorPress = Duration(milliseconds: 110);
  static const libraryZoneHighlight = Duration(milliseconds: 560);
  static const title = Duration(milliseconds: 1350);
  static const wave = Duration(milliseconds: 2400);
  static const shimmer = Duration(milliseconds: 1600);
  static const navigationCurve = Cubic(.22, 1, .36, 1);
  static const segmentCurve = Cubic(.22, 1, .36, 1);
  static const fluidCurve = Cubic(.22, 1, .36, 1);

  /// Critically damped smooth spring (~340ms, zero overshoot) for sheets and
  /// structural transitions where fluid deceleration matters without bounce.
  static const smoothSpring = SpringDescription(
    mass: 1,
    stiffness: 324,
    damping: 36,
  );

  /// Expansive liquid-glass glide spring (~330ms, subtle organic settle) for
  /// sliding lenses and glass capsules.
  static const fluidSpring = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 33.2,
  );

  /// Crisp yet fluid spring (~260ms) for press release, popovers and tactile
  /// micro-interactions.
  static const snappySpring = SpringDescription(
    mass: 1,
    stiffness: 529,
    damping: 40.5,
  );

  /// Direct-manipulation tracking spring (~110ms) for gesture-coupled dragging.
  static const interactiveSpring = SpringDescription(
    mass: 1,
    stiffness: 1600,
    damping: 76,
  );
}

abstract final class AppHeader {
  static const blur = 20.0;
  static const fadeDistance = 80.0;
  static const initialTint = .04;
  static const tintRange = .76;
  static const routeMenuHeight = 32.0;
  static const routeMenuMaxWidth = 156.0;
  static const routeMenuFillAlpha = .08;

  static double tint(double offset, {bool opaque = false}) => opaque
      ? 1
      : initialTint + tintRange * (offset / fadeDistance).clamp(0.0, 1.0);
}

/// Surface variants retain distinct density; they do not add per-grid blur.
abstract final class AppSurface {
  static const focusBlur = 10.0, sheetBlur = 12.0, dockBlur = 24.0;
  static const focusDark = Color(0xFF252F38);
  static const focusShadowLight = Color(0xFF75AFC2);
  static const dockDark = Color(0xFF282828);
  static const skeletonLight = Color(0x1C000000);
  static const skeletonDark = Color(0x26FFFFFF);
  static const skeletonShimmerLight = <Color>[
    Color(0x00FFFFFF),
    Color(0x60FFFFFF),
    Color(0x00FFFFFF),
  ];
  static const skeletonShimmerDark = <Color>[
    Color(0x90FFFFFF),
    Color(0xFFFFFFFF),
    Color(0x90FFFFFF),
  ];
  static const edgeVariation = .02;
  // Preserve the generated theme's container and foreground pairs.
  static bool _defaultPalette(ColorScheme colors) =>
      colors.primaryContainer ==
      (colors.brightness == Brightness.dark
          ? AppPalette.primaryContainerDark
          : AppPalette.primaryContainerLight);

  static Color cardBase(ColorScheme colors) =>
      colors.brightness == Brightness.dark && _defaultPalette(colors)
      ? focusDark
      : colors.surfaceContainer;

  static Color focusAccent(ColorScheme colors) =>
      colors.brightness == Brightness.dark && _defaultPalette(colors)
      ? const Color(0xFF5B9DFF)
      : colors.primary;

  static Color textAccent(ColorScheme colors, {bool onContainer = false}) {
    if (!_defaultPalette(colors)) {
      return onContainer ? colors.onPrimaryContainer : colors.primary;
    }
    return colors.brightness == Brightness.dark
        ? focusAccent(colors)
        : const Color(0xFF2262CF);
  }

  static List<BoxShadow> focusShadows(bool dark) => dark
      ? const [
          BoxShadow(
            color: Color(0x29000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x14697CAC),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ];

  static double listAlpha(bool dark, {bool dense = false}) =>
      dense ? (dark ? .72 : .78) : (dark ? .52 : .62);
  static double courseAlpha(bool dark) => dark ? .84 : .90;
  static double cardEdgeAlpha(bool dark, {bool dense = false}) =>
      dense ? (dark ? .08 : .40) : (dark ? .10 : .60);
  static double sheetAlpha(bool dark) => dark ? .92 : .90;
  static double dockAlpha(
    bool dark, {
    required bool glass,
    required bool opaque,
  }) => opaque
      ? 1
      : glass
      ? (dark ? .74 : .68)
      : .95;
  static List<Color> focusFill(bool dark) => [
    (dark ? focusDark : Colors.white).withValues(alpha: dark ? .30 : .46),
    (dark ? focusDark : Colors.white).withValues(alpha: dark ? .16 : .26),
  ];
}

/// Distance-adaptive motion & optical profile for the floating liquid-glass
/// dock (`span = 0, 1, 2, >=3` slots).
@immutable
class DockTransitionProfile {
  const DockTransitionProfile({
    required this.slideSpring,
    required this.liftUpSpring,
    required this.liftDownSpring,
    required this.pageDuration,
    required this.bloomHold,
    required this.liftTarget,
    required this.peakThreshold,
    required this.extraGrowX,
    required this.velocityStretchMaxX,
    required this.velocitySquashMaxY,
    required this.opticalBoost,
    required this.strongHaptic,
  });

  final SpringDescription slideSpring;
  final SpringDescription liftUpSpring;
  final SpringDescription liftDownSpring;
  final Duration pageDuration;
  final Duration bloomHold;
  final double liftTarget;
  final double peakThreshold;
  final double extraGrowX;
  final double velocityStretchMaxX;
  final double velocitySquashMaxY;
  final double opticalBoost;
  final bool strongHaptic;
}

/// Static edge optics shared by the liquid glass consumers.
abstract final class AppLiquidGlass {
  static const dockInnerInset = 6.0;
  static const shaderAsset = 'shaders/liquid_glass.frag';
  static const blur = 10.0;
  static const radius = 28.0;
  static const edgeDepth = 14.0;
  static const refraction = 5.0;
  // The dock shell blurs the backdrop; the lifted lens refracts without extra inner blur.
  static const dockLensBlur = 0.0;
  static const dockLensRadius = 32.0;
  static const segmentLensBlur = 3.0;
  static const segmentLensEdgeDepth = 8.0;
  static const segmentLensRefraction = 2.5;
  static const focusEdgeDepth = 8.0;
  static const focusRefraction = 1.5;
  static const lensBorderWidth = .85;

  static const rimLineWidth = 1.25;
  static const rimGlowWidth = 7.0;

  static const dockBlur = 11.0;
  static const dockEdgeDepth = 14.0;
  static const dockRefraction = 5.0;
  static const dockDispersion = .12;

  static double dockSaturation(bool dark) => dark ? 1.7 : 1.95;
  static double dockGain(bool dark) => dark ? 1.1 : 1.0;
  static Color dockTint(bool dark) => dark
      ? const Color.from(
          alpha: .35,
          red: 110 / 255,
          green: 110 / 255,
          blue: 110 / 255,
        )
      : const Color.from(
          alpha: .58,
          red: 252 / 255,
          green: 252 / 255,
          blue: 252 / 255,
        );
  static double dockRimShine(bool dark) => dark ? .38 : .55;

  static const liftedLensEdgeDepth = 7.0;
  static const liftedLensRefraction = 12.0;
  static const liftedLensDispersion = .16;
  static const liftedLensZoom = 1.06;
  // Total width and height added at full lift, as in Glisse's icon tab bar.
  static const liftedLensGrowX = 24.0;
  static const liftedLensGrowY = 16.0;

  static const dockSlideSpring = SpringDescription(
    mass: 1,
    stiffness: 460,
    damping: 36.5,
  );
  static const dockTapSlideSpring = SpringDescription(
    mass: 1,
    stiffness: 1150,
    damping: 58.0,
  );
  static const dockLiftSpring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 39.5,
  );
  static const dockDragSlideSpring = SpringDescription(
    mass: 1,
    stiffness: 1800,
    damping: 80.0,
  );
  static const dockDragLiftSpring = SpringDescription(
    mass: 1,
    stiffness: 520,
    damping: 39.5,
  );
  static const dockDragLiftDownSpring = SpringDescription(
    mass: 1,
    stiffness: 640,
    damping: 46.0,
  );
  static const dockTapBloomHold = Duration(milliseconds: 95);
  static const dockTapBloomPeakThreshold = 0.86;
  static const dockHoldSwitchDelay = Duration(milliseconds: 45);
  static const dockVelocityStretchReference = 12.0;
  /// Subtle press compression for the floating dock foreground, intentionally
  /// gentler than [AppPressableScale]'s default 0.975 button press.
  static const dockPressScale = 0.992;
  static const dockPressDownSpring = SpringDescription(
    mass: 1,
    stiffness: 900,
    damping: 56.0,
  );
  static const dockLiftedUnderThreshold = 0.35;
  static const dockLiftedActiveThreshold = 0.07;
  // Keep the sample origin and size stable below a quarter logical pixel.
  static const dockLensGeometryStep = .25;
  static const dockLensOpticalStep = 1 / 64;

  /// Tier 0: re-tapping the active tab — brief, subtle droplet breath in place.
  static const dockSameTabProfile = DockTransitionProfile(
    slideSpring: SpringDescription(mass: 1, stiffness: 520, damping: 40.0),
    liftUpSpring: SpringDescription(mass: 1, stiffness: 560, damping: 42.0),
    liftDownSpring: SpringDescription(mass: 1, stiffness: 460, damping: 41.5),
    pageDuration: AppMotion.navigation,
    bloomHold: Duration(milliseconds: 55),
    liftTarget: 0.72,
    peakThreshold: 0.62,
    extraGrowX: 0.0,
    velocityStretchMaxX: 0.0,
    velocitySquashMaxY: 0.0,
    opticalBoost: 0.0,
    strongHaptic: false,
  );

  /// Tier 1: adjacent tab switch (1 slot) — crisp yet fluid glass glide.
  static const dockAdjacentProfile = DockTransitionProfile(
    slideSpring: dockSlideSpring,
    liftUpSpring: dockDragLiftSpring,
    liftDownSpring: dockLiftSpring,
    pageDuration: Duration(milliseconds: 260),
    bloomHold: dockTapBloomHold,
    liftTarget: 1.0,
    peakThreshold: dockTapBloomPeakThreshold,
    extraGrowX: 0.0,
    velocityStretchMaxX: 5.0,
    velocitySquashMaxY: 1.0,
    opticalBoost: 0.0,
    strongHaptic: false,
  );

  /// Tier 2: skipping one middle tab (2 slots) — fuller droplet leap with
  /// velocity elongation and enhanced refraction as it passes the middle icon.
  static const dockLeapProfile = DockTransitionProfile(
    slideSpring: SpringDescription(mass: 1, stiffness: 330, damping: 30.0),
    liftUpSpring: SpringDescription(mass: 1, stiffness: 560, damping: 39.0),
    liftDownSpring: SpringDescription(mass: 1, stiffness: 400, damping: 38.5),
    pageDuration: Duration(milliseconds: 320),
    bloomHold: Duration(milliseconds: 125),
    liftTarget: 1.0,
    peakThreshold: 0.90,
    extraGrowX: 3.0,
    velocityStretchMaxX: 8.0,
    velocitySquashMaxY: 1.6,
    opticalBoost: 0.14,
    strongHaptic: true,
  );

  /// Tier 3: crossing the full 4-slot dock (3+ slots) — most expansive glide
  /// while keeping total settle snappy and immediately interruptible.
  static const dockCrossBarProfile = DockTransitionProfile(
    slideSpring: SpringDescription(mass: 1, stiffness: 280, damping: 27.4),
    liftUpSpring: SpringDescription(mass: 1, stiffness: 580, damping: 39.0),
    liftDownSpring: SpringDescription(mass: 1, stiffness: 380, damping: 37.5),
    pageDuration: Duration(milliseconds: 360),
    bloomHold: Duration(milliseconds: 145),
    liftTarget: 1.0,
    peakThreshold: 0.92,
    extraGrowX: 5.0,
    velocityStretchMaxX: 10.0,
    velocitySquashMaxY: 2.0,
    opticalBoost: 0.20,
    strongHaptic: true,
  );

  static DockTransitionProfile dockProfileForDistance(int slotSpan) =>
      switch (slotSpan.abs()) {
        0 => dockSameTabProfile,
        1 => dockAdjacentProfile,
        2 => dockLeapProfile,
        _ => dockCrossBarProfile,
      };

  static double liftedLensRimShine(bool dark) => dark ? .72 : .90;

  static Color dockHairline(bool dark) => dark
      ? Colors.white.withValues(alpha: .12)
      : Colors.black.withValues(alpha: .08);

  static const liftedLensTint = Color.from(
    alpha: .06,
    red: 1,
    green: 1,
    blue: 1,
  );
  static const liftedLensBorderWidth = .5;

  static Color liftedLensBorder(bool dark, double lift) => dark
      ? Colors.white.withValues(alpha: .22 * lift)
      : Colors.black.withValues(alpha: .045 * lift);

  static List<BoxShadow> liftedLensShadows(bool dark, double lift) => [
    if (!dark)
      BoxShadow(
        color: Colors.black.withValues(alpha: .045 * lift),
        blurRadius: 3,
        offset: const Offset(0, 1),
      ),
    BoxShadow(
      color: Colors.black.withValues(alpha: (dark ? .34 : .16) * lift),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  static Color dockRestingSelection(bool dark) => dark
      ? Colors.white.withValues(alpha: .16)
      : Colors.black.withValues(alpha: .115);

  static double dockHeight(TextScaler textScaler) =>
      70.0 + ((textScaler.scale(13) - 13) * 1.25).clamp(0.0, 28.0);

  static List<Color> lensFill(bool dark, Color accent) => dark
      ? [
          Colors.white.withValues(alpha: .20),
          Colors.white.withValues(alpha: .08),
          Color.lerp(Colors.white, accent, .30)!.withValues(alpha: .14),
        ]
      : [
          Colors.white.withValues(alpha: .72),
          Colors.white.withValues(alpha: .36),
          Color.lerp(Colors.white, accent, .14)!.withValues(alpha: .54),
        ];

  static Color lensBorder(bool dark) =>
      Colors.white.withValues(alpha: dark ? .26 : .94);

  static List<BoxShadow> lensShadows(bool dark, Color accent, Color outline) =>
      dark
      ? [
          BoxShadow(
            color: Colors.black.withValues(alpha: .32),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: accent.withValues(alpha: .10),
            blurRadius: 8,
            spreadRadius: -2,
          ),
        ]
      : [
          BoxShadow(
            color: outline.withValues(alpha: .07),
            blurRadius: 1.5,
            spreadRadius: .4,
          ),
          BoxShadow(
            color: Color.lerp(
              Colors.black,
              accent,
              .28,
            )!.withValues(alpha: .10),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ];
}
