import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';

/// `true` si el usuario pidió reducir movimiento (MediaQuery.disableAnimations).
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Squash & stretch al presionar: se aplasta (0.92) y rebota elástico al soltar.
/// Usa [Listener] para no competir con los gestos del botón hijo.
class Squash extends StatefulWidget {
  const Squash({super.key, required this.child});

  final Widget child;

  @override
  State<Squash> createState() => _SquashState();
}

class _SquashState extends State<Squash> with SingleTickerProviderStateMixin {
  // Sin límites: el rebote elástico sobrepasa 0 (= estiramiento).
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _down() {
    if (reduceMotion(context)) return;
    _c.animateTo(
      1,
      duration: const Duration(milliseconds: 70),
      curve: Curves.easeOut,
    );
  }

  void _up() {
    if (reduceMotion(context)) return;
    _c.animateTo(
      0,
      duration: const Duration(milliseconds: 450),
      curve: Curves.elasticOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _down(),
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final v = _c.value;
          // Aplasta en Y (0.92) y ensancha en X al comprimir; al revés al estirar.
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(1 + 0.04 * v, 1 - 0.08 * v, 1),
            child: child,
          );
        },
      ),
    );
  }
}

/// Sacudida horizontal amortiguada. Se dispara al cambiar [trigger], al montar
/// ([playOnInit]) o cada [every] (vibración periódica leve, p. ej. ¡SKIP!).
class Shake extends StatefulWidget {
  const Shake({
    super.key,
    required this.child,
    this.trigger = 0,
    this.playOnInit = false,
    this.every,
    this.amplitude = 8,
    this.duration = const Duration(milliseconds: 500),
  });

  final Widget child;
  final int trigger;
  final bool playOnInit;
  final Duration? every;
  final double amplitude;
  final Duration duration;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.playOnInit) _play(); // MediaQuery solo es legible aquí
  }

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _play();
    if (old.every != widget.every) _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    final every = widget.every;
    _timer = every == null ? null : Timer.periodic(every, (_) => _play());
  }

  void _play() {
    if (!mounted || reduceMotion(context)) return;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final t = _c.value;
        final dx = math.sin(t * math.pi * 8) * widget.amplitude * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Entrada con rebote (escala elástica + fundido), con [delay] para escalonar listas.
class PopIn extends StatefulWidget {
  const PopIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.alignment = Alignment.center,
    this.curve = Curves.elasticOut,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;
  final Duration delay;
  final Alignment alignment;
  final Curve curve;

  /// Retardo escalonado por posición (tope para listas largas).
  static Duration stagger(int index, {int stepMs = 70, int maxSteps = 8}) =>
      Duration(milliseconds: math.min(index, maxSteps) * stepMs);

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  static const _body = Duration(milliseconds: 600);
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _body + widget.delay,
  );
  late final Animation<double> _scale = CurvedAnimation(
    parent: _c,
    curve: Interval(_start, 1, curve: widget.curve),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _c,
    curve: Interval(_start, _start + (1 - _start) * 0.3, curve: Curves.easeOut),
  );

  double get _start =>
      widget.delay.inMilliseconds / (_body + widget.delay).inMilliseconds;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.enabled || reduceMotion(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: AnimatedBuilder(
        animation: _scale,
        child: widget.child,
        builder: (_, child) => Transform.scale(
          // Arranca en 0.5 (no 0) para que el hijo siga siendo tocable.
          scale: 0.5 + 0.5 * _scale.value,
          alignment: widget.alignment,
          child: child,
        ),
      ),
    );
  }
}

/// "Sello": la carta cae con escala 1.3 -> 1 y una leve rotación al colocarse.
class Stamp extends StatefulWidget {
  const Stamp({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<Stamp> createState() => _StampState();
}

class _StampState extends State<Stamp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutBack,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.enabled || reduceMotion(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (_, child) {
        final t = _curve.value;
        return Transform.rotate(
          angle: -0.12 * (1 - t),
          child: Transform.scale(scale: 1.3 - 0.3 * t, child: child),
        );
      },
    );
  }
}

/// Entrada "slam": cae desde arriba con rebote y termina con un micro-shake.
class SlamIn extends StatefulWidget {
  const SlamIn({super.key, required this.child, this.drop = 140});

  final Widget child;
  final double drop;

  @override
  State<SlamIn> createState() => _SlamInState();
}

class _SlamInState extends State<SlamIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final t = _c.value;
        const fall = 0.65;
        final fallT = Curves.bounceOut.transform((t / fall).clamp(0.0, 1.0));
        final shakeT = ((t - fall) / (1 - fall)).clamp(0.0, 1.0);
        final dx = math.sin(shakeT * math.pi * 6) * 4 * (1 - shakeT);
        return Opacity(
          opacity: (t / 0.1).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(dx, -widget.drop * (1 - fallT)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Destello de rayo amarillo neón detrás de [child] (acierto de año). Una sola vez.
class LightningFlash extends StatefulWidget {
  const LightningFlash({super.key, required this.child});

  final Widget child;

  @override
  State<LightningFlash> createState() => _LightningFlashState();
}

class _LightningFlashState extends State<LightningFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!reduceMotion(context)) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: LightningPainter(_c)),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// Dibuja rayos en zigzag que parpadean (dos destellos rápidos) y se desvanecen.
class LightningPainter extends CustomPainter {
  LightningPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  /// Intensidad: doble parpadeo seguido de desvanecimiento.
  static double intensity(double t) {
    if (t <= 0 || t >= 1) return 0;
    if (t < 0.12) return t / 0.12;
    if (t < 0.22) return 0.3;
    if (t < 0.34) return 1;
    return math.pow(1 - (t - 0.34) / 0.66, 2).toDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final a = intensity(progress.value);
    if (a <= 0) return;
    final h = math.max(size.height, 110) * 1.1;
    final w = h * 0.45;
    final c = size.center(Offset.zero);
    void bolt(double dx, double scale) {
      final o = Offset(c.dx + dx, c.dy);
      Offset p(double x, double y) =>
          Offset(o.dx + x * w * scale, o.dy + y * h * scale);
      final path = Path()
        ..moveTo(p(0.15, -0.5).dx, p(0.15, -0.5).dy)
        ..lineTo(p(-0.45, 0.05).dx, p(-0.45, 0.05).dy)
        ..lineTo(p(-0.05, 0.05).dx, p(-0.05, 0.05).dy)
        ..lineTo(p(-0.2, 0.5).dx, p(-0.2, 0.5).dy)
        ..lineTo(p(0.45, -0.1).dx, p(0.45, -0.1).dy)
        ..lineTo(p(0.05, -0.1).dx, p(0.05, -0.1).dy)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = Brand.neonYellow.withValues(alpha: 0.55 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
      canvas.drawPath(
        path,
        Paint()..color = Brand.neonYellow.withValues(alpha: a),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = Brand.neonBorderWidth
          ..strokeJoin = StrokeJoin.miter
          ..color = Brand.white.withValues(alpha: a),
      );
    }

    bolt(0, 1);
    bolt(-size.width * 0.32, 0.6);
    bolt(size.width * 0.32, 0.6);
  }

  @override
  bool shouldRepaint(LightningPainter old) => old.progress != progress;
}

/// Confeti/chispas simples que caen una sola vez (podio). No intercepta toques.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, this.count = 60});

  final int count;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!reduceMotion(context)) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: ConfettiPainter(_c, widget.count),
        ),
      ),
    );
  }
}

class ConfettiPainter extends CustomPainter {
  ConfettiPainter(this.progress, int count)
    : _seeds = List.generate(count, (i) {
        final r = math.Random(i * 31 + 5);
        return (
          x: r.nextDouble(),
          delay: r.nextDouble() * 0.35,
          speed: 0.6 + r.nextDouble() * 0.4,
          spin: r.nextDouble() * 6,
          size: 4 + r.nextDouble() * 6,
          sway: r.nextDouble() * 24 + 6,
          color: _palette[r.nextInt(_palette.length)],
        );
      }),
      super(repaint: progress);

  static const _palette = [
    Brand.neonYellow,
    Brand.punkMagenta,
    Brand.electricCyan,
    Brand.white,
  ];

  final Animation<double> progress;
  final List<
    ({
      double x,
      double delay,
      double speed,
      double spin,
      double size,
      double sway,
      Color color,
    })
  >
  _seeds;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    for (final s in _seeds) {
      final local = ((t - s.delay) / (1 - s.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final y =
          -20 + (size.height + 40) * Curves.easeIn.transform(local) * s.speed;
      final x = s.x * size.width + math.sin(local * 9 + s.spin) * s.sway;
      final fade = local > 0.8 ? (1 - local) / 0.2 : 1.0;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(s.spin + local * 10);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: s.size,
          height: s.size * 0.5,
        ),
        Paint()..color = s.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ConfettiPainter old) => old.progress != progress;
}
