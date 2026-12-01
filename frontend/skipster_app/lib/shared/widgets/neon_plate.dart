import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'motion.dart';

/// Placa neón con título y valor grande (código de sala).
class NeonPlate extends StatelessWidget {
  const NeonPlate({
    super.key,
    required this.caption,
    required this.value,
    this.color = Brand.neonYellow,
  });

  final String caption;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopIn(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: Brand.neonBox(color, radius: Brand.radiusL, glowing: true),
        child: Column(
          children: [
            Text(
              caption.toUpperCase(),
              style: theme.textTheme.labelLarge?.copyWith(
                color: Brand.textSecondary,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: theme.textTheme.displayMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                  shadows: [Shadow(color: color, blurRadius: 14)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta neón pequeña (ajustes, estados).
class NeonTag extends StatelessWidget {
  const NeonTag(this.text, {super.key, this.color = Brand.electricCyan});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Brand.radiusS),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}

/// Entrada escalonada: desliza desde abajo y aparece (respeta reduceMotion).
class FxEnter extends StatelessWidget {
  const FxEnter({super.key, required this.child, this.index = 0, this.dx = 0});

  final Widget child;
  final int index;

  /// Desplazamiento horizontal inicial relativo (p. ej. -0.1 entra desde la izquierda).
  final double dx;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    final delay = PopIn.stagger(index, stepMs: 80).inMilliseconds;
    const body = 450;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: body + delay),
      curve: Interval(delay / (body + delay), 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, v, child) => Opacity(
        opacity: v.clamp(0, 1),
        child: FractionalTranslation(
          translation: Offset(dx * (1 - v), 0.25 * (1 - v)),
          child: child,
        ),
      ),
    );
  }
}

/// Pulso continuo (escala) para insignias de estado. Se detiene con reduceMotion.
class FxPulse extends StatefulWidget {
  const FxPulse({super.key, required this.child, this.active = true});

  final Widget child;
  final bool active;

  @override
  State<FxPulse> createState() => _FxPulseState();
}

class _FxPulseState extends State<FxPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(FxPulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final go = widget.active && !reduceMotion(context);
    if (go && !_c.isAnimating) _c.repeat(reverse: true);
    if (!go && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => Transform.scale(
      scale: 1 + 0.08 * Curves.easeInOut.transform(_c.value),
      child: child,
    ),
  );
}

/// Insignia de estado listo/pendiente: al pasar a listo el check rebota y la insignia pulsa.
class NeonReadyBadge extends StatelessWidget {
  const NeonReadyBadge({
    super.key,
    required this.ready,
    this.readyLabel = 'Listo',
    this.pendingLabel = 'Pendiente',
  });

  final bool ready;
  final String readyLabel;
  final String pendingLabel;

  @override
  Widget build(BuildContext context) {
    final color = ready ? Brand.neonYellow : Brand.textSecondary;
    return FxPulse(
      active: ready,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: ready ? 0.14 : 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.8)),
          boxShadow: ready ? Brand.glow(color, strength: 0.25) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              key: ValueKey(ready),
              tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
              duration: const Duration(milliseconds: 600),
              curve: Curves.elasticOut,
              builder: (_, v, child) =>
                  Transform.scale(scale: v.clamp(0, 1.4), child: child),
              child: Icon(
                ready ? Icons.check_circle : Icons.hourglass_empty,
                size: 16,
                color: color,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              ready ? readyLabel : pendingLabel,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Avatar circular con la inicial; el borde indica conexión.
class NeonAvatar extends StatelessWidget {
  const NeonAvatar({
    super.key,
    required this.name,
    this.color = Brand.electricCyan,
    this.size = 44,
  });

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color, width: 2),
        ),
        child: Text(
          initial,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: color),
        ),
      ),
    );
  }
}
