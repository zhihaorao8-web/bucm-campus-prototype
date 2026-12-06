import 'dart:ui' as ui;
import 'package:flutter/material.dart';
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

typedef _ShaderFilterKey = ({
  ui.FragmentShader shader,
  Size size,
  double radius,
  double edgeDepth,
  double refraction,
  double blur,
});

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
    this.blurKey,
  }) : assert(radius >= 0),
       assert(blur >= 0),
       assert(edgeDepth > 0),
       assert(refraction >= 0);
  final Widget child;
  final double radius, blur, edgeDepth, refraction;
  final Key? blurKey;

  @override
  ConsumerState<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends ConsumerState<LiquidGlassSurface> {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  ({_ShaderFilterKey key, ui.ImageFilter filter})? _cachedFilter;
  late ui.ImageFilter _blurFilter = _createBlurFilter();
  bool _failed = false;

  ui.ImageFilter _createBlurFilter() => ui.ImageFilter.blur(
    sigmaX: widget.blur,
    sigmaY: widget.blur,
    tileMode: ui.TileMode.clamp,
  );

  @override
  void didUpdateWidget(covariant LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final blurChanged = widget.blur != oldWidget.blur;
    if (blurChanged) {
      _blurFilter = _createBlurFilter();
    }
    if (blurChanged ||
        widget.radius != oldWidget.radius ||
        widget.edgeDepth != oldWidget.edgeDepth ||
        widget.refraction != oldWidget.refraction) {
      _cachedFilter = null;
    }
  }

  ui.ImageFilter _filterFor(ui.FragmentShader shader, Size size) {
    final key = (
      shader: shader,
      size: size,
      radius: widget.radius,
      edgeDepth: widget.edgeDepth,
      refraction: widget.refraction,
      blur: widget.blur,
    );
    final cached = _cachedFilter;
    if (cached != null && cached.key == key) return cached.filter;

    try {
      shader
        ..setFloat(2, size.width)
        ..setFloat(3, size.height)
        ..setFloat(4, widget.radius)
        ..setFloat(5, widget.edgeDepth)
        ..setFloat(6, widget.refraction);
      final optics = ui.ImageFilter.shader(shader);
      final filter = widget.blur > 0
          ? ui.ImageFilter.compose(outer: optics, inner: _blurFilter)
          : optics;
      _cachedFilter = (key: key, filter: filter);
      return filter;
    } on Error catch (error) {
      if (error is! UnsupportedError && error is! StateError) rethrow;
      _cachedFilter = null;
      _failed = true;
      return _blurFilter;
    }
  }

  @override
  void dispose() {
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
          borderRadius: BorderRadius.circular(widget.radius),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final shader = enableBackdrop ? _shader : null;
              final size = constraints.biggest;
              final filter =
                  shader != null &&
                      !_failed &&
                      constraints.hasBoundedWidth &&
                      constraints.hasBoundedHeight &&
                      size.shortestSide > 0
                  ? _filterFor(shader, size)
                  : _blurFilter;
              return BackdropFilter(
                key: widget.blurKey,
                enabled: enableBackdrop,
                filter: filter,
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
