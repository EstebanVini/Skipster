import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'motion.dart';

/// Disco de vinilo dibujado en vectores (sin imágenes). Con [spinning] gira de forma continua.
class VinylDisc extends StatefulWidget {
  const VinylDisc({
    super.key,
    this.size = 96,
    this.spinning = false,
    this.period = const Duration(milliseconds: 1800),
    this.labelColor = Brand.punkMagenta,
  });

  final double size;
  final bool spinning;
  final Duration period;
  final Color labelColor;

  @override
  State<VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VinylDisc old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Gira solo si se pide y el usuario no redujo el movimiento.
  void _sync() {
    final spin = widget.spinning && !reduceMotion(context);
    if (spin && !_controller.isAnimating) _controller.repeat();
    if (!spin && _controller.isAnimating) _controller.stop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disc = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _VinylPainter(widget.labelColor),
      ),
    );
    return Semantics(
      excludeSemantics: true,
      child: RotationTransition(turns: _controller, child: disc),
    );
  }
}

class _VinylPainter extends CustomPainter {
  const _VinylPainter(this.labelColor);

  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = Brand.asphalt);
    canvas.drawCircle(
      c,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Brand.border,
    );
    // Surcos.
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Brand.surface;
    for (var gr = r * 0.4; gr < r * 0.94; gr += math.max(2.5, r * 0.06)) {
      canvas.drawCircle(c, gr, groove);
    }
    // Brillo en arco (da la sensación de giro).
    final shine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, r * 0.05)
      ..strokeCap = StrokeCap.round
      ..color = Brand.white.withValues(alpha: 0.12);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.72),
      -0.9,
      0.7,
      false,
      shine,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.72),
      2.2,
      0.7,
      false,
      shine,
    );
    // Etiqueta y eje.
    canvas.drawCircle(c, r * 0.28, Paint()..color = labelColor);
    canvas.drawCircle(c, r * 0.06, Paint()..color = Brand.canvas);
  }

  @override
  bool shouldRepaint(_VinylPainter old) => old.labelColor != labelColor;
}
