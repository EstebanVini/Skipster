import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Ondas de audio animadas (barras con envolvente). Decorativas: sin semántica.
/// [fadeToRight] atenúa hacia la derecha (usar en el lado izquierdo con `false`
/// para que la intensidad sea máxima junto al disco).
class FxWaveform extends StatefulWidget {
  const FxWaveform({
    super.key,
    required this.color,
    this.width = 64,
    this.height = 96,
    this.bars = 9,
    this.loudestOnRight = false,
    this.phase = 0,
  });

  final Color color;
  final double width;
  final double height;
  final int bars;

  /// `true` = barras más altas a la derecha (lado izquierdo del disco).
  final bool loudestOnRight;
  final double phase;

  @override
  State<FxWaveform> createState() => _FxWaveformState();
}

class _FxWaveformState extends State<FxWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => CustomPaint(
            size: Size(widget.width, widget.height),
            painter: _WavePainter(
              color: widget.color,
              t: _c.value,
              bars: widget.bars,
              loudestOnRight: widget.loudestOnRight,
              phase: widget.phase,
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.color,
    required this.t,
    required this.bars,
    required this.loudestOnRight,
    required this.phase,
  });

  final Color color;
  final double t;
  final int bars;
  final bool loudestOnRight;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / bars;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(2, slot * 0.48);
    final glow = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = paint.strokeWidth + 4
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final mid = size.height / 2;
    for (var i = 0; i < bars; i++) {
      final k = i / (bars - 1);
      final env = loudestOnRight ? k : 1 - k;
      final wob =
          0.5 +
          0.5 *
              math.sin((t * 2 + phase) * math.pi * 2 + i * 1.7).abs() *
              math.cos((t + i * 0.13) * math.pi * 2).abs().clamp(0.35, 1);
      final h = (0.1 + 0.9 * env * env * wob) * size.height;
      final x = slot * (i + 0.5);
      final a = Offset(x, mid - h / 2);
      final b = Offset(x, mid + h / 2);
      canvas.drawLine(a, b, glow);
      canvas.drawLine(a, b, paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.t != t || old.color != color;
}
