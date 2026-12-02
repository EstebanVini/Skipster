import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../snack.dart';
import 'motion.dart';

/// Botón neón grande con chevrones `»` que se deslizan (referencia de arte).
/// Es un [FilledButton] por dentro (accesible y testeable); el subtítulo queda fuera
/// de la semántica para que el nombre accesible sea solo [label].
/// [onPressed] asíncrono: se deshabilita hasta terminar y los errores salen como SnackBar.
class NeonButton extends StatefulWidget {
  const NeonButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.subtitle,
    this.color = Brand.neonYellow,
    this.icon,
    this.chevrons = true,
    this.pulse = false,
    this.animated = true,
    this.busy = false,
  });

  final String label;
  final String? subtitle;
  final Color color;
  final IconData? icon;
  final bool chevrons;

  /// Latido (escala + resplandor) para llamar a la acción cuando está disponible.
  final bool pulse;

  /// `false`: sin bucle (ni chevrones deslizantes ni latido); el diseño se conserva estático.
  final bool animated;

  /// Forzar estado ocupado desde fuera (además del propio del future).
  final bool busy;
  final Future<void> Function()? onPressed;

  @override
  State<NeonButton> createState() => _NeonButtonState();
}

class _NeonButtonState extends State<NeonButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _busy = false;

  bool get _enabled => widget.onPressed != null && !_busy && !widget.busy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(NeonButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    // Solo corre el bucle si hay algo que animar (chevrones o latido) y el botón está activo.
    final go =
        widget.animated &&
        !reduceMotion(context) &&
        widget.onPressed != null &&
        !_busy &&
        (widget.chevrons || widget.pulse);
    if (go && !_loop.isAnimating) _loop.repeat();
    if (!go && _loop.isAnimating) _loop.stop();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    _sync();
    await guarded(context, widget.onPressed!);
    if (mounted) {
      setState(() => _busy = false);
      _sync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final enabled = _enabled;
    final theme = Theme.of(context);
    final fg = enabled || widget.onPressed != null ? c : Brand.textDisabled;
    final style = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(68),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      backgroundColor: Brand.surface,
      foregroundColor: fg,
      disabledForegroundColor: widget.onPressed == null
          ? Brand.textDisabled
          : c.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Brand.radiusM),
      ),
      side: BorderSide(
        color: widget.onPressed == null ? Brand.border : c,
        width: Brand.neonBorderWidth,
      ),
    );
    final content = Row(
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(color: fg),
              ),
              if (widget.subtitle != null)
                ExcludeSemantics(
                  child: Text(
                    widget.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Brand.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_busy || widget.busy)
          const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else if (widget.chevrons)
          ExcludeSemantics(
            child: _Chevrons(controller: _loop, color: fg),
          ),
      ],
    );
    final button = FilledButton(
      onPressed: enabled ? _run : null,
      style: style,
      child: content,
    );
    final glow = AnimatedBuilder(
      animation: _loop,
      child: button,
      builder: (_, child) {
        final on = widget.onPressed != null;
        // Latido: dos golpes por ciclo.
        final beat =
            widget.animated && widget.pulse && on && !reduceMotion(context)
            ? (_loop.value < 0.5
                  ? Curves.easeOut.transform((_loop.value / 0.5).clamp(0, 1))
                  : 0.0)
            : 0.0;
        return Transform.scale(
          scale: 1 + 0.025 * beat,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Brand.radiusM),
              boxShadow: on
                  ? Brand.glow(c, strength: 0.22 + 0.25 * beat)
                  : null,
            ),
            child: child,
          ),
        );
      },
    );
    // Sin animación tampoco hay rebote al presionar.
    return widget.animated ? Squash(child: glow) : glow;
  }
}

class _Chevrons extends StatelessWidget {
  const _Chevrons({required this.controller, required this.color});

  final Animation<double> controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, _) {
        final t = reduceMotion(context) ? 0.0 : controller.value;
        return SizedBox(
          width: 40,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < 2; i++)
                Transform.translate(
                  offset: Offset(
                    -7 + i * 12 + 5 * Curves.easeInOut.transform(t),
                    0,
                  ),
                  child: Opacity(
                    opacity: i == 0 ? 0.55 + 0.45 * t : 1 - 0.3 * t,
                    child: Icon(Icons.chevron_right, color: color, size: 30),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
