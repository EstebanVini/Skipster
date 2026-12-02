import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import '../snack.dart';
import 'motion.dart';
import 'vinyl_disc.dart';
import 'waveform_bars.dart';

/// Pulso continuo: escala leve y resplandor neón que respira. Quieto con [active] falso o reduceMotion.
class PulseGlow extends StatefulWidget {
  const PulseGlow({
    super.key,
    required this.child,
    required this.color,
    this.active = true,
    this.period = const Duration(milliseconds: 1100),
    this.scale = 0.03,
    this.radius = Brand.radiusM,
  });

  final Widget child;
  final Color color;
  final bool active;
  final Duration period;
  final double scale;
  final double radius;

  @override
  State<PulseGlow> createState() => _PulseGlowState();
}

class _PulseGlowState extends State<PulseGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PulseGlow old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !reduceMotion(context);
    if (run && !_c.isAnimating) _c.repeat(reverse: true);
    if (!run && _c.isAnimating) {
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
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Transform.scale(
          scale: 1 + widget.scale * t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: widget.active
                  ? [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.15 + 0.35 * t),
                        blurRadius: 8 + 16 * t,
                      ),
                    ]
                  : null,
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// Botón neón de partida: borde de 2 px, texto grande y chevrones opcionales.
/// Ejecuta [onPressed] como `AsyncButton` (deshabilitado hasta el ack, errores en SnackBar).
class GameButton extends StatefulWidget {
  const GameButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = Brand.neonYellow,
    this.icon,
    this.filled = false,
    this.chevrons = false,
    this.height = 56,
    this.wiggle = false,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final Color color;
  final IconData? icon;
  final bool filled;
  final bool chevrons;
  final double height;

  /// Vibración periódica leve para llamar la atención (¡SKIP!).
  final bool wiggle;

  @override
  State<GameButton> createState() => _GameButtonState();
}

class _GameButtonState extends State<GameButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    await guarded(context, widget.onPressed!);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onPressed == null || _busy ? null : _run;
    final content = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 22),
            const SizedBox(width: 8),
          ],
          Text(widget.label, textAlign: TextAlign.center),
          if (widget.chevrons) ...[
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_double_arrow_right, size: 22),
          ],
        ],
      ),
    );
    const textStyle = TextStyle(
      fontFamily: Brand.fontHeading,
      fontWeight: FontWeight.w800,
      fontSize: 18,
      letterSpacing: 0.5,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Brand.radiusM),
    );
    final size = Size.fromHeight(widget.height);
    final side = WidgetStateProperty.resolveWith(
      (states) => BorderSide(
        color: states.contains(WidgetState.disabled)
            ? Brand.border
            : widget.color,
        width: Brand.neonBorderWidth,
      ),
    );
    final button = widget.filled
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: widget.color,
              foregroundColor: Brand.asphalt,
              disabledBackgroundColor: Brand.interactive,
              disabledForegroundColor: Brand.textDisabled,
              minimumSize: size,
              shape: shape,
              textStyle: textStyle,
            ).copyWith(side: side),
            child: content,
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              backgroundColor: Brand.surface,
              foregroundColor: widget.color,
              disabledForegroundColor: Brand.textDisabled,
              minimumSize: size,
              shape: shape,
              textStyle: textStyle,
            ).copyWith(side: side),
            child: content,
          );
    return Squash(
      child: widget.wiggle && widget.onPressed != null
          ? Shake(
              every: const Duration(seconds: 4),
              amplitude: 3,
              duration: const Duration(milliseconds: 450),
              child: button,
            )
          : button,
    );
  }
}

/// Transición entre estados de la partida: fundido con deslizamiento corto.
/// El hijo debe llevar una `Key` distinta por estado.
class GameSwitcher extends StatelessWidget {
  const GameSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(a),
          child: c,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      child: child,
    );
  }
}

/// Texto grande de estado (montserrat, centrado).
class GameMessage extends StatelessWidget {
  const GameMessage(this.text, {super.key, this.color = Brand.white});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontFamily: Brand.fontBody,
      fontSize: 18,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: color,
    ),
  );
}

/// Título de escena en mayúsculas compactas.
class GameTitle extends StatelessWidget {
  const GameTitle(this.text, {super.key, this.color = Brand.neonYellow});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontFamily: Brand.fontHeading,
      fontWeight: FontWeight.w900,
      fontSize: 22,
      letterSpacing: 0.5,
      color: color,
    ),
  );
}

/// Tornamesa: vinilo grande con ondas cian (izq.) y magenta (der.).
class GameTurntable extends StatelessWidget {
  const GameTurntable({super.key, required this.playing, this.size = 120});

  final bool playing;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        WaveformBars(
          color: Brand.electricCyan,
          active: playing,
          width: 64,
          height: size * 0.5,
        ),
        const SizedBox(width: 12),
        VinylDisc(size: size, spinning: playing),
        const SizedBox(width: 12),
        WaveformBars(
          color: Brand.punkMagenta,
          active: playing,
          width: 64,
          height: size * 0.5,
          phase: 1.6,
        ),
      ],
    );
  }
}

/// Ficha de canción tipo casete: portada, título, artista y metadatos.
class GameCassette extends StatelessWidget {
  const GameCassette({super.key, required this.track});

  final TrackInfo track;

  @override
  Widget build(BuildContext context) {
    final cover = track.coverUrl;
    const placeholder = ColoredBox(
      color: Brand.interactive,
      child: Icon(Icons.music_note, size: 36, color: Brand.textDisabled),
    );
    Text meta(String t) => Text(
      t,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Brand.textSecondary, fontSize: 14),
    );
    return Container(
      decoration: Brand.neonBox(Brand.electricCyan),
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(Brand.radiusS),
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: cover == null
                      ? placeholder
                      : Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => placeholder,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: Brand.fontHeading,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: Brand.white,
                      ),
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        color: Brand.neonYellow,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    meta('Álbum: ${track.album ?? 'Desconocido'}'),
                    meta('Año: ${track.releaseYear}'),
                    if (track.sourcePlaylistOwner != null)
                      meta('Playlist de: ${track.sourcePlaylistOwner}'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Carretes del casete.
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Spool(),
              SizedBox(width: 8),
              SizedBox(
                width: 64,
                height: 2,
                child: ColoredBox(color: Brand.border),
              ),
              SizedBox(width: 8),
              _Spool(),
            ],
          ),
        ],
      ),
    );
  }
}

class _Spool extends StatelessWidget {
  const _Spool();

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Brand.textDisabled, width: 2),
    ),
  );
}
