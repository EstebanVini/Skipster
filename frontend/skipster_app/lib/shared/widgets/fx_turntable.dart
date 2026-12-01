import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'fx_waveform.dart';
import 'motion.dart';
import 'vinyl_disc.dart';

/// Hero de Home: tornamesa con vinilo girando, brazo que baja al disco y ondas
/// magenta/cian a los lados. Decorativo (sin semántica).
class FxTurntable extends StatelessWidget {
  const FxTurntable({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wave = c.maxWidth < 420 ? 52.0 : 80.0;
        final disc = math.min(210.0, c.maxWidth - 2 * wave - 16);
        return ExcludeSemantics(
          child: SizedBox(
            height: disc + 28,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FxWaveform(
                  color: Brand.punkMagenta,
                  width: wave,
                  height: disc * 0.7,
                  loudestOnRight: true,
                ),
                const SizedBox(width: 8),
                _Deck(size: disc),
                const SizedBox(width: 8),
                FxWaveform(
                  color: Brand.electricCyan,
                  width: wave,
                  height: disc * 0.7,
                  phase: 0.5,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Deck extends StatefulWidget {
  const _Deck({required this.size});

  final double size;

  @override
  State<_Deck> createState() => _DeckState();
}

class _DeckState extends State<_Deck> with SingleTickerProviderStateMixin {
  late final AnimationController _arm = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _arm.value = 1;
    } else {
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _arm.forward();
      });
    }
  }

  @override
  void dispose() {
    _arm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Brand.punkMagenta.withValues(alpha: 0.25),
                    blurRadius: 28,
                    offset: const Offset(-6, 4),
                  ),
                  BoxShadow(
                    color: Brand.electricCyan.withValues(alpha: 0.25),
                    blurRadius: 28,
                    offset: const Offset(6, 4),
                  ),
                ],
              ),
              child: VinylDisc(
                size: s,
                spinning: true,
                period: const Duration(milliseconds: 2600),
                labelColor: Brand.neonYellow,
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _arm,
              builder: (_, _) => CustomPaint(
                painter: _ArmPainter(Curves.easeOutBack.transform(_arm.value)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArmPainter extends CustomPainter {
  const _ArmPainter(this.t);

  /// 0 = brazo levantado (fuera del disco), 1 = apoyado.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final pivot = Offset(s * 1.02, s * 0.06);
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate((1 - t) * -0.55);
    final tip = Offset(-s * 0.42, s * 0.62);
    final elbow = Offset(-s * 0.1, s * 0.5);
    final arm = Paint()
      ..color = Brand.textSecondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(elbow.dx, elbow.dy)
      ..lineTo(tip.dx, tip.dy);
    canvas.drawPath(path, arm);
    canvas.drawCircle(
      Offset.zero,
      s * 0.07,
      Paint()..color = Brand.interactive,
    );
    canvas.drawCircle(
      Offset.zero,
      s * 0.07,
      Paint()
        ..color = Brand.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(tip, s * 0.03, Paint()..color = Brand.neonYellow);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArmPainter old) => old.t != t;
}
