import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'motion.dart';

int _systemNowMs() => DateTime.now().millisecondsSinceEpoch;

/// Cuenta regresiva local hacia [endsAt] (epoch ms del servidor). Corrige el desfase
/// de reloj con [serverNow] (hora del servidor al emitir el estado) y no depende de `timer:tick`.
class Countdown extends StatefulWidget {
  const Countdown({
    super.key,
    required this.endsAt,
    required this.serverNow,
    this.style,
    this.nowMs = _systemNowMs,
  });

  final int endsAt;
  final int serverNow;
  final TextStyle? style;

  /// Reloj local; inyectable para pruebas.
  final int Function() nowMs;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;
  late int _skew; // serverNow - reloj local, medido cuando llegó el estado

  @override
  void initState() {
    super.initState();
    _calibrate();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.serverNow != widget.serverNow) _calibrate();
  }

  void _calibrate() => _skew = widget.serverNow - widget.nowMs();

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.endsAt - (widget.nowMs() + _skew);
    final seconds = ms <= 0 ? 0 : (ms / 1000).ceil();
    final text = Text(
      '${seconds}s',
      style: (seconds > 0 && seconds <= 5)
          ? widget.style?.copyWith(color: Brand.error)
          : widget.style,
      key: const Key('countdown'),
    );
    // Últimos 10s: late (pop elástico) en cada cambio de segundo.
    if (seconds == 0 || seconds > 10 || reduceMotion(context)) return text;
    return TweenAnimationBuilder<double>(
      key: ValueKey(seconds),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      child: text,
      builder: (_, t, child) =>
          Transform.scale(scale: 1.35 - 0.35 * t, child: child),
    );
  }
}

/// Cuenta atrás de la ventana de robo: "Robo: Ns" (etiqueta semántica estable para el E2E).
class StealCountdown extends StatefulWidget {
  const StealCountdown({
    super.key,
    required this.endsAt,
    required this.serverNow,
    this.nowMs = _systemNowMs,
  });

  final int endsAt;
  final int serverNow;

  /// Reloj local; inyectable para pruebas.
  final int Function() nowMs;

  @override
  State<StealCountdown> createState() => _StealCountdownState();
}

class _StealCountdownState extends State<StealCountdown> {
  Timer? _timer;
  late int _skew;

  @override
  void initState() {
    super.initState();
    _calibrate();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(StealCountdown old) {
    super.didUpdateWidget(old);
    if (old.serverNow != widget.serverNow) _calibrate();
  }

  void _calibrate() => _skew = widget.serverNow - widget.nowMs();

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ms = widget.endsAt - (widget.nowMs() + _skew);
    final seconds = ms <= 0 ? 0 : (ms / 1000).ceil();
    final label = 'Robo: ${seconds}s';
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        key: const Key('steal-countdown'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: Brand.neonBox(
          seconds > 0 ? Brand.punkMagenta : Brand.border,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: Brand.fontHeading,
            fontWeight: FontWeight.w900,
            fontSize: 28,
            color: seconds > 0 ? Brand.punkMagenta : Brand.textDisabled,
          ),
        ),
      ),
    );
  }
}
