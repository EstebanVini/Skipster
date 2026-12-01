import 'dart:async';

import 'package:material_ui/material_ui.dart';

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
    return Text(
      '${seconds}s',
      style: widget.style,
      key: const Key('countdown'),
    );
  }
}
