import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// A pill of clear glass that magnifies the text below it, like the loupe of
/// iOS 26.
///
/// The refraction needs a shader, which only Impeller supports. Without it, the
/// loupe magnifies and has the same shape and light, but does not bend the text
/// at its edge.
@internal
class GlassLoupe extends StatelessWidget {
  const GlassLoupe({
    required this.animation,
    required this.focusBelowCenter,
    super.key,
  });

  /// Shows the loupe from 0 to 1.
  final Animation<double> animation;

  /// How far below the center of the loupe the text to magnify is.
  final double focusBelowCenter;

  static const size = Size(104, 50);
  static const magnification = 1.25;

  static ui.FragmentProgram? _program;
  static bool _loadStarted = false;

  /// Loads the shader, so that the first loupe has it.
  static void preload() {
    if (_loadStarted || !ui.ImageFilter.isShaderFilterSupported) return;
    _loadStarted = true;
    unawaited(_load());
  }

  static Future<void> _load() async {
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'packages/flutter_quill/shaders/glass_loupe.frag',
      );
    } catch (error, stackTrace) {
      // The loupe still works without the shader.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'flutter_quill',
          context: ErrorDescription('while loading the shader of the loupe'),
        ),
      );
    }
  }

  static const _shape = StadiumBorder();

  @override
  Widget build(BuildContext context) {
    final value = animation.value;
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final program = _program;
    return Transform.translate(
      // It rises from the line.
      offset: Offset(0, (1 - value) * focusBelowCenter / 2),
      child: Stack(
        children: [
          if (program == null)
            RawMagnifier(
              size: size,
              focalPointOffset: Offset(0, focusBelowCenter * (1 + value) / 2),
              magnificationScale: magnification,
              decoration: MagnifierDecoration(opacity: value, shape: _shape),
            )
          else
            ClipPath.shape(
              shape: _shape,
              child: _GlassBackdrop(
                program: program,
                pixelRatio: MediaQuery.devicePixelRatioOf(context),
                focusBelowCenter: focusBelowCenter * (1 + value) / 2,
                opacity: value,
                dark: dark,
                child: SizedBox.fromSize(size: size),
              ),
            ),
          Opacity(
            opacity: value,
            child: CustomPaint(
              size: size,
              painter: _GlassPainter(dark: dark, drawLight: program == null),
            ),
          ),
        ],
      ),
    );
  }
}

/// Filters what is behind it with the shader of the loupe.
class _GlassBackdrop extends SingleChildRenderObjectWidget {
  const _GlassBackdrop({
    required this.program,
    required this.pixelRatio,
    required this.focusBelowCenter,
    required this.opacity,
    required this.dark,
    super.child,
  });

  final ui.FragmentProgram program;
  final double pixelRatio;
  final double focusBelowCenter;
  final double opacity;
  final bool dark;

  @override
  _RenderGlassBackdrop createRenderObject(BuildContext context) =>
      _RenderGlassBackdrop(this);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGlassBackdrop renderObject,
  ) => renderObject.widget = this;
}

class _RenderGlassBackdrop extends RenderProxyBox {
  _RenderGlassBackdrop(this._widget);

  _GlassBackdrop _widget;
  set widget(_GlassBackdrop value) {
    _widget = value;
    markNeedsPaint();
  }

  late final ui.FragmentShader _shader = _widget.program.fragmentShader();

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final ratio = _widget.pixelRatio;
    // The loupe lags a little behind the finger, so ask where it is now.
    final center = localToGlobal(size.center(Offset.zero));
    // The engine sets the first two values.
    final values = [
      center.dx * ratio,
      center.dy * ratio,
      size.width / 2 * ratio,
      size.height / 2 * ratio,
      center.dx * ratio,
      (center.dy + _widget.focusBelowCenter) * ratio,
      ratio,
      GlassLoupe.magnification,
      _widget.opacity,
      if (_widget.dark) 1.0 else 0.0,
    ];
    for (final (index, value) in values.indexed) {
      _shader.setFloat(index + 2, value);
    }
    final backdrop = (layer as BackdropFilterLayer?) ?? BackdropFilterLayer();
    layer = backdrop..filter = ui.ImageFilter.shader(_shader);
    context.pushLayer(backdrop, super.paint, offset);
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }
}

/// Paints the shadow of the loupe, and its light if there is no shader.
class _GlassPainter extends CustomPainter {
  const _GlassPainter({required this.dark, required this.drawLight});

  final bool dark;
  final bool drawLight;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final pill = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    // The shadow must not darken the glass.
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(40))
      ..addRRect(pill);
    canvas
      ..save()
      ..clipPath(outside)
      ..drawRRect(
        pill.shift(const Offset(0, 3)),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, dark ? 0.5 : 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..restore()
      // Keeps the edge visible on a plain page.
      ..drawRRect(
        pill.inflate(0.25),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5
          ..color = dark ? const Color(0x40FFFFFF) : const Color(0x26000000),
      );
    if (!drawLight) return;
    canvas.drawRRect(
      pill.deflate(0.75),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.fromRGBO(255, 255, 255, dark ? 0.5 : 0.9),
            const Color(0x33FFFFFF),
            Color.fromRGBO(255, 255, 255, dark ? 0.4 : 0.8),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassPainter oldDelegate) =>
      dark != oldDelegate.dark || drawLight != oldDelegate.drawLight;
}
