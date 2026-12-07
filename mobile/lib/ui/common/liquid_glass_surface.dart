import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/appearance_controller.dart';
import '../../design/app_tokens.dart';
import 'visual_policy.dart';

final liquidGlassSupportedProvider = Provider<bool>(
  (ref) => ui.ImageFilter.isShaderFilterSupported,
);
final liquidGlassProgramProvider = FutureProvider<ui.FragmentProgram>(
  (ref) => ui.FragmentProgram.fromAsset(AppLiquidGlass.shaderAsset),
);

// Order matches the shader's u_rimLight.w modes.
enum LiquidGlassRimStyle { diagonal, alongTopBottom, liftedLens }

/// Matches a backdrop filter's coordinate space to a boundary image capture.
class LiquidGlassCaptureScope extends InheritedWidget {
  const LiquidGlassCaptureScope({
    super.key,
    required this.boundaryKey,
    required this.pixelRatio,
    required super.child,
  }) : assert(pixelRatio > 0);

  final GlobalKey boundaryKey;
  final double pixelRatio;

  static LiquidGlassCaptureScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassCaptureScope>();

  @override
  bool updateShouldNotify(LiquidGlassCaptureScope oldWidget) =>
      boundaryKey != oldWidget.boundaryKey ||
      pixelRatio != oldWidget.pixelRatio;
}

typedef _Optics = ({
  ui.FragmentShader shader,
  Size size,
  double radius,
  double edgeDepth,
  double refraction,
  double blur,
  double dispersion,
  double saturation,
  double gain,
  Color tint,
  double rimLineWidth,
  double rimShine,
  double rimGlowWidth,
  LiquidGlassRimStyle rimStyle,
  double zoom,
});

class _LiquidGlassFilterConfig implements ImageFilterConfig {
  const _LiquidGlassFilterConfig({
    required this.optics,
    required this.blurFilter,
    required this.viewDpr,
    required this.captureBoundaryKey,
    required this.capturePixelRatio,
    required this.resolveFilter,
  });

  final _Optics optics;
  final ui.ImageFilter blurFilter;
  final double viewDpr;
  final GlobalKey? captureBoundaryKey;
  final double? capturePixelRatio;
  final ui.ImageFilter Function(_LiquidGlassFilterConfig) resolveFilter;

  @override
  ui.ImageFilter? get filter => null;

  @override
  String get debugShortDescription => optics.blur > 0
      ? '${blurFilter.debugShortDescription} -> shader'
      : 'shader';

  @override
  ui.ImageFilter resolve(ImageFilterContext context) => resolveFilter(this);

  @override
  bool operator ==(Object other) =>
      other is _LiquidGlassFilterConfig &&
      optics == other.optics &&
      blurFilter == other.blurFilter &&
      viewDpr == other.viewDpr &&
      captureBoundaryKey == other.captureBoundaryKey &&
      capturePixelRatio == other.capturePixelRatio &&
      resolveFilter == other.resolveFilter;

  @override
  int get hashCode => Object.hash(
    optics,
    blurFilter,
    viewDpr,
    captureBoundaryKey,
    capturePixelRatio,
    resolveFilter,
  );
}

/// Bounded background optics. The foreground is painted after the filter.
/// Loading/failure uses ordinary blur, accessibility uses an opaque surface.
class LiquidGlassSurface extends ConsumerStatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.radius = AppLiquidGlass.radius,
    this.blur = AppLiquidGlass.blur,
    this.edgeDepth = AppLiquidGlass.edgeDepth,
    this.refraction = AppLiquidGlass.refraction,
    this.dispersion = 0.0,
    this.saturation = 1.0,
    this.gain = 1.0,
    this.tint = Colors.transparent,
    this.rimLineWidth = AppLiquidGlass.rimLineWidth,
    this.rimShine = 0.0,
    this.rimGlowWidth = AppLiquidGlass.rimGlowWidth,
    this.rimStyle = LiquidGlassRimStyle.diagonal,
    this.zoom = 1.0,
    this.blurKey,
  }) : assert(radius >= 0),
       assert(blur >= 0),
       assert(edgeDepth > 0),
       assert(refraction >= 0),
       assert(dispersion >= 0),
       assert(saturation >= 0),
       assert(gain >= 0),
       assert(rimLineWidth > 0),
       assert(rimShine >= 0),
       assert(rimGlowWidth > 0),
       assert(zoom > 0);
  final Widget child;
  final double radius, blur, edgeDepth, refraction;
  final double dispersion, saturation, gain;
  final Color tint;
  final double rimLineWidth, rimShine, rimGlowWidth;
  final LiquidGlassRimStyle rimStyle;
  final double zoom;
  final Key? blurKey;

  @override
  ConsumerState<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends ConsumerState<LiquidGlassSurface> {
  final GlobalKey _surfaceKey = GlobalKey();
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  ({
    _LiquidGlassFilterConfig config,
    Offset originPx,
    double dpr,
    ui.ImageFilter filter,
  })?
  _cachedFilter;
  late ui.ImageFilter _blurFilter = _createBlurFilter();
  ScrollPosition? _scrollPosition;
  bool _failed = false;

  ui.ImageFilter _createBlurFilter() => ui.ImageFilter.blur(
    sigmaX: widget.blur,
    sigmaY: widget.blur,
    tileMode: ui.TileMode.clamp,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _scrollPosition)) return;
    _scrollPosition?.removeListener(_onScrollChanged);
    _scrollPosition = position;
    position?.addListener(_onScrollChanged);
  }

  void _onScrollChanged() {
    void markFilter(RenderObject object) {
      if (object is RenderBackdropFilter) {
        object.markNeedsPaint();
        return;
      }
      object.visitChildren(markFilter);
    }

    _surfaceKey.currentContext?.findRenderObject()?.visitChildren(markFilter);
  }

  @override
  void didUpdateWidget(covariant LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.blur != oldWidget.blur) {
      _blurFilter = _createBlurFilter();
    }
  }

  ImageFilterConfig _filterConfig(
    BuildContext context,
    ui.FragmentShader shader,
    Size size,
  ) {
    final capture = LiquidGlassCaptureScope.maybeOf(context);
    return _LiquidGlassFilterConfig(
      optics: (
        shader: shader,
        size: size,
        radius: widget.radius,
        edgeDepth: widget.edgeDepth,
        refraction: widget.refraction,
        blur: widget.blur,
        dispersion: widget.dispersion,
        saturation: widget.saturation,
        gain: widget.gain,
        tint: widget.tint,
        rimLineWidth: widget.rimLineWidth,
        rimShine: widget.rimShine,
        rimGlowWidth: widget.rimGlowWidth,
        rimStyle: widget.rimStyle,
        zoom: widget.zoom,
      ),
      blurFilter: _blurFilter,
      viewDpr:
          View.maybeOf(context)?.devicePixelRatio ??
          MediaQuery.devicePixelRatioOf(context),
      captureBoundaryKey: capture?.boundaryKey,
      capturePixelRatio: capture?.pixelRatio,
      resolveFilter: _resolveFilter,
    );
  }

  ui.ImageFilter _resolveFilter(_LiquidGlassFilterConfig config) {
    if (_failed) return config.blurFilter;
    final box = _surfaceKey.currentContext?.findRenderObject() as RenderBox?;
    final boundaryKey = config.captureBoundaryKey;
    final boundary = boundaryKey?.currentContext?.findRenderObject();
    final dpr = config.capturePixelRatio ?? config.viewDpr;
    final originLogical =
        box != null &&
            box.attached &&
            (boundaryKey == null || (boundary?.attached ?? false))
        ? box.localToGlobal(Offset.zero, ancestor: boundary)
        : Offset.zero;
    final originPx = originLogical * dpr;
    final cached = _cachedFilter;
    if (cached != null &&
        cached.config == config &&
        cached.originPx == originPx &&
        cached.dpr == dpr) {
      return cached.filter;
    }

    final optics = config.optics;
    try {
      optics.shader
        ..setFloat(2, optics.size.width)
        ..setFloat(3, optics.size.height)
        ..setFloat(4, optics.radius)
        ..setFloat(5, optics.edgeDepth)
        ..setFloat(6, optics.refraction)
        ..setFloat(7, optics.dispersion)
        ..setFloat(8, optics.saturation)
        ..setFloat(9, optics.gain)
        ..setFloat(10, optics.tint.r)
        ..setFloat(11, optics.tint.g)
        ..setFloat(12, optics.tint.b)
        ..setFloat(13, optics.tint.a)
        ..setFloat(14, optics.rimLineWidth)
        ..setFloat(15, optics.rimShine)
        ..setFloat(16, optics.rimGlowWidth)
        ..setFloat(17, optics.rimStyle.index.toDouble())
        ..setFloat(18, optics.zoom)
        ..setFloat(19, originPx.dx)
        ..setFloat(20, originPx.dy)
        ..setFloat(21, dpr);
      final shaderFilter = ui.ImageFilter.shader(optics.shader);
      final filter = optics.blur > 0
          ? ui.ImageFilter.compose(
              outer: shaderFilter,
              inner: config.blurFilter,
            )
          : shaderFilter;
      _cachedFilter = (
        config: config,
        originPx: originPx,
        dpr: dpr,
        filter: filter,
      );
      return filter;
    } on Error catch (error) {
      if (error is! UnsupportedError && error is! StateError) rethrow;
      _cachedFilter = null;
      _failed = true;
      return config.blurFilter;
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_onScrollChanged);
    _cachedFilter = null;
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final policy = AppVisualPolicy.of(
      context,
      ref.watch(currentAppearanceProvider),
    );
    final supported = ref.watch(liquidGlassSupportedProvider);
    final program = policy.liquidGlass && supported
        ? ref.watch(liquidGlassProgramProvider).asData?.value
        : null;
    if (_program != program) {
      _cachedFilter = null;
      _shader?.dispose();
      _program = program;
      _shader = program?.fragmentShader();
      _failed = false;
    }
    return BackdropTransitionBuilder(
      builder: (context, suspended) {
        final enableBackdrop = policy.translucent && !suspended;
        return ClipRRect(
          key: _surfaceKey,
          borderRadius: BorderRadius.circular(widget.radius),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final shader = enableBackdrop ? _shader : null;
              final size = constraints.biggest;
              final filterConfig =
                  shader != null &&
                      !_failed &&
                      constraints.hasBoundedWidth &&
                      constraints.hasBoundedHeight &&
                      size.shortestSide > 0
                  ? _filterConfig(context, shader, size)
                  : ImageFilterConfig(_blurFilter);
              return BackdropFilter(
                key: widget.blurKey,
                enabled: enableBackdrop,
                filterConfig: filterConfig,
                child: ColoredBox(
                  color: policy.opaque
                      ? Theme.of(context).colorScheme.surfaceContainer
                      : Colors.transparent,
                  child: widget.child,
                ),
              );
            },
          ),
        );
      },
    );
  }
}
