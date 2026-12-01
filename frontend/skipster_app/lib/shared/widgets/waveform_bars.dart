import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Ondas de audio animadas (barras redondeadas). Quietas si [active] es falso o hay reduceMotion.
class WaveformBars extends StatefulWidget {
  const WaveformBars({
    super.key,
    required this.color,
    this.active = true,
    this.bars = 9,
    this.width = 72,
    this.height = 56,
    this.phase = 0,
  });

  final Color color;
  final bool active;
  final int bars;
  final double width;
  final double height;

  /// Desfase en radianes: permite que dos ondas vecinas no vayan sincronizadas.
  final double phase;

  @override
  State<WaveformBars> createState() => _WaveformBarsState();
}

class _WaveformBarsState extends State<WaveformBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(WaveformBars old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !reduceMotion(context);
    if (run && !_c.isAnimating) _c.repeat();
    if (!run && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      excludeSemantics: true,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.width, widget.height),
          painter: _WavePainter(_c, widget.color, widget.bars, widget.phase),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.t, this.color, this.bars, this.phase) : super(repaint: t);

  final Animation<double> t;
  final Color color;
  final int bars;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / bars;
    final w = slot * 0.55;
    final paint = Paint()..color = color;
    for (var i = 0; i < bars; i++) {
      final envelope = 0.45 + 0.55 * math.sin(math.pi * (i + 0.5) / bars);
      final wave = math.sin(t.value * 2 * math.pi * 2 + i * 0.8 + phase).abs();
      final h = size.height * (0.15 + 0.85 * wave * envelope);
      final x = i * slot + (slot - w) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x + w / 2, size.height / 2),
            width: w,
            height: h,
          ),
          Radius.circular(w / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.color != color || old.bars != bars || old.phase != phase;
}
