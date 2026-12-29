import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui.dart';

/// Picture of the 3D car in its paint, rendered by tools/render_cars.py.
class CarArt extends StatelessWidget {
  /// Without [paintHex], shows the dark version used for cars not yet owned.
  const CarArt({super.key, this.paintHex});
  final String? paintHex;

  static String _asset(String name) => 'assets/cars/$name.webp';

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1160 / 480,
        child: Image.asset(
          _asset(paintHex?.substring(1) ?? 'locked'),
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stack) =>
              Image.asset(_asset('D7263D')),
        ),
      );
}

/// The car standing on wet asphalt: its shadow, its paint's light and its reflection.
class CarOnRoad extends StatelessWidget {
  const CarOnRoad({super.key, this.paintHex});
  final String? paintHex;

  @override
  Widget build(BuildContext context) {
    final light = paintHex == null ? Palette.steel : lightOf(paintHex!);
    return AspectRatio(
      aspectRatio: 1160 / 600,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final carHeight = w * 480 / 1160;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: w * 0.04,
              right: w * 0.04,
              top: carHeight * 0.62,
              height: carHeight * 0.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 1.6,
                    transform: _Flatten(w * 0.92, carHeight * 0.5),
                    colors: [
                      Colors.black.withValues(alpha: 0.9),
                      Color.lerp(Colors.black, light, 0.35)!
                          .withValues(alpha: 0.45),
                      light.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.55, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: carHeight * 0.80,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66FFFFFF), Color(0x00FFFFFF)],
                  stops: [0.1, 0.6],
                ).createShader(r),
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 5),
                  child: Transform.flip(
                      flipY: true, child: CarArt(paintHex: paintHex)),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: CarArt(key: ValueKey(paintHex), paintHex: paintHex),
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// Squashes a round gradient to fill a wide box.
class _Flatten extends GradientTransform {
  const _Flatten(this.width, this.height);
  final double width, height;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final sx = width / height / 3.2;
    const sy = 1 / 3.2;
    return Matrix4.identity()
      ..setEntry(0, 0, sx)
      ..setEntry(1, 1, sy)
      ..setEntry(0, 3, bounds.center.dx * (1 - sx))
      ..setEntry(1, 3, bounds.center.dy * (1 - sy));
  }
}
