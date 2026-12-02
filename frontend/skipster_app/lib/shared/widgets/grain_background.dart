import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';

/// Superpone un grano sutil (~4% de opacidad) sobre toda la app, sin imágenes ni
/// interceptar toques. Los puntos se generan una sola vez (semilla fija).
class GrainOverlay extends StatelessWidget {
  const GrainOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        const Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _GrainPainter()),
            ),
          ),
        ),
      ],
    );
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  static const _tile = 256.0;
  static final _points = _generate();

  static Float32List _generate() {
    final rnd = math.Random(7);
    final out = Float32List(2 * 900);
    for (var i = 0; i < out.length; i++) {
      out[i] = rnd.nextDouble() * _tile;
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Brand.white.withValues(alpha: 0.04)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.square;
    for (var y = 0.0; y < size.height; y += _tile) {
      for (var x = 0.0; x < size.width; x += _tile) {
        canvas.save();
        canvas.translate(x, y);
        canvas.drawRawPoints(ui.PointMode.points, _points, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_GrainPainter old) => false;
}
