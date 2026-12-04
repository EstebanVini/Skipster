import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'motion.dart';

/// Un paso del recorrido guiado: texto y, opcionalmente, el widget al que apunta la flecha.
class GuideStep {
  const GuideStep(this.id, this.text, {this.target, this.onDone});

  /// Identifica el paso: cada uno se muestra una sola vez por sala y rol.
  final String id;
  final String text;

  /// Widget resaltado (se deja un hueco tocable sobre él). Usa `GlobalObjectKey('...')`.
  final GlobalKey? target;

  /// Se llama al cerrar el paso con "Entendido" o tocando fuera.
  final VoidCallback? onDone;
}

/// Capa del recorrido guiado: oscurece la pantalla, deja un hueco sobre [GuideStep.target]
/// (que sigue siendo tocable) y una flecha que rebota con el texto del paso.
class GuideOverlay extends StatefulWidget {
  const GuideOverlay({
    super.key,
    required this.scope,
    required this.step,
    required this.child,
    this.force = false,
  });

  /// Sala + rol: los pasos vistos se recuerdan por scope mientras viva la app.
  final String scope;
  final GuideStep? step;
  final Widget child;

  /// Muestra el paso aunque ya se haya visto en otra pantalla (p. ej. timer pausado tras reconectar).
  final bool force;

  @override
  State<GuideOverlay> createState() => _GuideOverlayState();
}

class _GuideOverlayState extends State<GuideOverlay>
    with SingleTickerProviderStateMixin {
  // ponytail: en memoria; se pierde al cerrar la app (entonces el recorrido se repite, aceptable).
  static final _seen = <String>{};
  final _dismissed = <String>{};
  final _stackKey = GlobalKey();
  late final _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  Timer? _tracker;
  Rect? _hole;
  String? _shownId;

  String _key(String id) => '${widget.scope}:$id';

  bool get _visible {
    final step = widget.step;
    if (step == null || _dismissed.contains(step.id)) return false;
    return widget.force || !_seen.contains(_key(step.id));
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(GuideOverlay old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Arranca/para el seguimiento del hueco según haya paso visible.
  void _sync() {
    final id = _visible ? widget.step!.id : null;
    if (id == _shownId) return;
    // El paso anterior ya se vio aunque el juego avanzara sin cerrarlo.
    if (_shownId != null) _seen.add(_key(_shownId!));
    _shownId = id;
    _tracker?.cancel();
    _hole = null;
    if (id == null) {
      _bounce.stop();
      return;
    }
    _tracker = Timer.periodic(
      const Duration(milliseconds: 150),
      (_) => _measure(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!reduceMotion(context)) unawaited(_bounce.repeat(reverse: true));
      final ctx = widget.step?.target?.currentContext;
      if (ctx != null) {
        unawaited(Scrollable.ensureVisible(ctx, alignment: 0.5));
      }
      _measure();
    });
  }

  void _measure() {
    if (!mounted) return;
    final target = widget.step?.target?.currentContext?.findRenderObject();
    final stack = _stackKey.currentContext?.findRenderObject();
    Rect? rect;
    if (target is RenderBox &&
        stack is RenderBox &&
        target.attached &&
        target.hasSize) {
      final topLeft = target.localToGlobal(Offset.zero, ancestor: stack);
      rect = (topLeft & target.size).inflate(8);
    }
    if (rect != _hole) setState(() => _hole = rect);
  }

  void _dismiss() {
    final step = widget.step;
    if (step == null) return;
    setState(() {
      _dismissed.add(step.id);
      _seen.add(_key(step.id));
    });
    _sync();
    step.onDone?.call();
  }

  @override
  void dispose() {
    _tracker?.cancel();
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    return Stack(
      key: _stackKey,
      children: [
        widget.child,
        if (_visible && step != null)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => _overlay(step, box.biggest),
            ),
          ),
      ],
    );
  }

  Widget _overlay(GuideStep step, Size size) {
    const dim = Color(0xC7000000);
    Widget shade(double l, double t, double w, double h) => Positioned(
      left: l,
      top: t,
      width: w.clamp(0, size.width),
      height: h.clamp(0, size.height),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _dismiss,
        child: const ColoredBox(color: dim),
      ),
    );
    final hole = _hole?.intersect(Offset.zero & size);
    final validHole = hole != null && hole.width > 0 && hole.height > 0;
    final below = validHole && hole.center.dy < size.height / 2;
    final arrow = AnimatedBuilder(
      animation: _bounce,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, (below ? -1 : 1) * 10 * _bounce.value),
        child: child,
      ),
      child: Icon(
        below ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
        size: 48,
        color: Brand.neonYellow,
        shadows: const [Shadow(color: Brand.neonYellow, blurRadius: 16)],
      ),
    );
    final bubble = Container(
      key: const Key('guide-bubble'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(
          color: Brand.neonYellow,
          width: Brand.neonBorderWidth,
        ),
        boxShadow: Brand.glow(Brand.neonYellow, strength: 0.3),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            step.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Brand.white,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('guide-ok'),
              onPressed: _dismiss,
              child: const Text('Entendido'),
            ),
          ),
        ],
      ),
    );
    return Stack(
      children: [
        if (validHole) ...[
          shade(0, 0, size.width, hole.top),
          shade(0, hole.bottom, size.width, size.height - hole.bottom),
          shade(0, hole.top, hole.left, hole.height),
          shade(hole.right, hole.top, size.width - hole.right, hole.height),
          // Marco neón del hueco; los toques pasan al control resaltado.
          Positioned.fromRect(
            rect: hole,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Brand.radiusM),
                  border: Border.all(color: Brand.neonYellow, width: 2),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: below ? hole.bottom + 4 : null,
            bottom: below ? null : size.height - hole.top + 4,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: below ? [arrow, bubble] : [bubble, arrow],
            ),
          ),
        ] else ...[
          shade(0, 0, size.width, size.height),
          Center(
            child: Padding(padding: const EdgeInsets.all(24), child: bubble),
          ),
        ],
      ],
    );
  }
}
