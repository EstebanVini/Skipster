import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import '../../shared/widgets/motion.dart';

/// Etiqueta del hueco [slot] (0..cards.length) de una línea ordenada por año.
String slotLabel(List<TimelineCard> cards, int slot) {
  if (cards.isEmpty) return 'Primera carta';
  if (slot == 0) return 'Antes de ${cards.first.releaseYear}';
  if (slot == cards.length) return 'Después de ${cards.last.releaseYear}';
  return 'Entre ${cards[slot - 1].releaseYear} y ${cards[slot].releaseYear}';
}

/// El hueco elegido solo tiene sentido hasta la calificación: después la carta ya se insertó y los índices cambian.
bool slotStillPending(MatchStatus status) =>
    status == MatchStatus.teamPlacement;

/// Ancho de la tarjeta, de la celda (con aire lateral) y de cada celda de flecha.
const _tileWidth = 96.0;
const _cellWidth = 104.0;
const _tileHeight = 100.0;
const _arrowWidth = 68.0;
const _lineHeight = 16.0;
const _revealMs = 350;

/// Línea del tiempo: cartas tipo casete/tabla de skate unidas por una línea con puntos.
/// Si [interactive]: con línea vacía un botón "Colocar aquí" (hueco 0); con cartas, tocar una
/// tarjeta despliega a su izquierda "Antes" (hueco i) y a su derecha "Después" (hueco i+1),
/// solo una abierta a la vez. Las cartas entran escalonadas; una carta nueva hace "stamp" con chispas.
class TimelineView extends StatefulWidget {
  const TimelineView({
    super.key,
    required this.cards,
    required this.interactive,
    this.onSelect,
    this.selectedSlot,
  }) : assert(!interactive || onSelect != null);

  final List<TimelineCard> cards;
  final bool interactive;
  final ValueChanged<int>? onSelect;

  /// Hueco ya elegido por el equipo (se resalta aunque no sea interactivo).
  final int? selectedSlot;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  // Claves de las cartas ya mostradas: las nuevas (tras el primer build) hacen stamp.
  Set<String> _seen = {};
  bool _first = true;
  int? _open; // tarjeta con flechas desplegadas

  /// Clave estable por carta (sufijo si el mismo spotifyId se repite).
  static List<String> _keys(List<TimelineCard> cards) {
    final count = <String, int>{};
    return [
      for (final c in cards)
        '${c.spotifyId}#${count.update(c.spotifyId, (n) => n + 1, ifAbsent: () => 0)}',
    ];
  }

  void _toggle(int i) => setState(() => _open = _open == i ? null : i);

  /// [from]: tarjeta que emitió la flecha; si entre tanto se abrió otra, se descarta.
  void _pick(int slot, int from) {
    if (_open != from) return;
    setState(() => _open = null);
    widget.onSelect!(slot);
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    final keys = _keys(cards);
    final fresh = _first ? const <String>{} : keys.toSet().difference(_seen);
    final initial = _first;
    _seen = keys.toSet();
    _first = false;
    final open = widget.interactive && _open != null && _open! < cards.length
        ? _open
        : null;
    final selected = widget.selectedSlot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selected != null && !widget.interactive)
          _Chosen(index: selected, label: slotLabel(cards, selected)),
        if (cards.isEmpty && widget.interactive)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: _PulseButton(
                key: const Key('slot-0'),
                onPressed: () => widget.onSelect!(0),
              ),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++)
              KeyedSubtree(
                key: ValueKey('c${keys[i]}'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.interactive)
                      _Reveal(
                        visible: open == i,
                        fromRight: true,
                        child: _ArrowButton(
                          key: Key('before-$i'),
                          icon: Icons.arrow_back,
                          label: 'Antes',
                          onPressed: () => _pick(i, i),
                        ),
                      ),
                    Stamp(
                      enabled: fresh.contains(keys[i]),
                      child: PopIn(
                        enabled: initial,
                        delay: PopIn.stagger(i),
                        child: _CardCell(
                          burst: fresh.contains(keys[i]),
                          child: _CardTile(
                            key: Key('card-$i'),
                            card: cards[i],
                            highlighted: open == i,
                            onTap: widget.interactive ? () => _toggle(i) : null,
                          ),
                        ),
                      ),
                    ),
                    if (widget.interactive)
                      _Reveal(
                        visible: open == i,
                        fromRight: false,
                        delay: const Duration(milliseconds: 90),
                        child: _ArrowButton(
                          key: Key('after-$i'),
                          icon: Icons.arrow_forward,
                          label: 'Después',
                          onPressed: () => _pick(i + 1, i),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Aparición elástica de una flecha junto a la tarjeta: el ancho crece (las demás tarjetas
/// se reacomodan) mientras desliza y escala con rebote; al cerrar se invierte. Sin hijo en reposo.
class _Reveal extends StatefulWidget {
  const _Reveal({
    required this.visible,
    required this.fromRight,
    required this.child,
    this.delay = Duration.zero,
  });

  final bool visible;

  /// `true`: la flecha está a la izquierda de la tarjeta y entra desde la derecha (desde la tarjeta).
  final bool fromRight;
  final Duration delay;
  final Widget child;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final Duration _total =
      const Duration(milliseconds: _revealMs) + widget.delay;
  late final double _start =
      widget.delay.inMilliseconds / _total.inMilliseconds;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _total,
  );
  late final Animation<double> _pop = CurvedAnimation(
    parent: _c,
    curve: Interval(_start, 1, curve: Curves.elasticOut),
    reverseCurve: Interval(_start, 1, curve: Curves.easeInCubic),
  );
  late final Animation<double> _size = CurvedAnimation(
    parent: _c,
    curve: Interval(_start, 1, curve: Curves.easeOutCubic),
    reverseCurve: Interval(_start, 1, curve: Curves.easeInCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _sync(animate: false);
  }

  @override
  void didUpdateWidget(_Reveal old) {
    super.didUpdateWidget(old);
    if (old.visible != widget.visible) _sync(animate: true);
  }

  void _sync({required bool animate}) {
    final target = widget.visible ? 1.0 : 0.0;
    if (!animate || reduceMotion(context)) {
      _c.value = target;
    } else if (widget.visible) {
      _c.forward();
    } else {
      _c.reverse();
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
        if (_c.isDismissed) return const SizedBox.shrink();
        final size = _size.value.clamp(0.0, 1.0);
        final pop = _pop.value;
        final dx = (widget.fromRight ? 1 : -1) * 28 * (1 - pop);
        return IgnorePointer(
          ignoring: !widget.visible,
          child: Align(
            alignment: Alignment.topCenter,
            widthFactor: size,
            heightFactor: 1,
            child: Opacity(
              opacity: size,
              child: Transform.translate(
                offset: Offset(dx, 0),
                child: Transform.scale(scale: math.max(0.0, pop), child: child),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Celda de una carta: tarjeta + línea con punto debajo + chispas al entrar.
class _CardCell extends StatelessWidget {
  const _CardCell({required this.child, required this.burst});

  final Widget child;
  final bool burst;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _cellWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: child,
              ),
              Positioned.fill(child: _SparkBurst(enabled: burst)),
            ],
          ),
          const SizedBox(
            height: _lineHeight,
            width: double.infinity,
            child: CustomPaint(painter: _LinePainter(dot: true)),
          ),
        ],
      ),
    );
  }
}

/// Segmento de la línea del tiempo (continúa entre celdas) con punto de año opcional.
class _LinePainter extends CustomPainter {
  const _LinePainter({required this.dot});

  final bool dot;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = Brand.punkMagenta.withValues(alpha: 0.6)
        ..strokeWidth = 2,
    );
    if (!dot) return;
    final c = Offset(size.width / 2, y);
    canvas.drawCircle(
      c,
      7,
      Paint()
        ..color = Brand.electricCyan.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(c, 4, Paint()..color = Brand.electricCyan);
    canvas.drawCircle(c, 1.6, Paint()..color = Brand.asphalt);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.dot != dot;
}

/// Chispas que salen del centro de la carta una sola vez al entrar (al montar con [enabled]).
class _SparkBurst extends StatefulWidget {
  const _SparkBurst({required this.enabled});

  final bool enabled;

  @override
  State<_SparkBurst> createState() => _SparkBurstState();
}

class _SparkBurstState extends State<_SparkBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.enabled && !reduceMotion(context)) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _SparkPainter(_c))),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;
  static const _palette = [
    Brand.neonYellow,
    Brand.punkMagenta,
    Brand.electricCyan,
    Brand.white,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) return;
    final c = size.center(Offset.zero);
    final eased = Curves.easeOutCubic.transform(t);
    const n = 14;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + (i.isEven ? 0.2 : -0.1);
      final reach = (i.isEven ? 58 : 40) * eased;
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * reach,
        (i.isEven ? 3.0 : 2.0) * (1 - t),
        Paint()..color = _palette[i % _palette.length].withValues(alpha: 1 - t),
      );
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.progress != progress;
}

/// "Colocar aquí" con un brillo cian que pulsa (estático con reduceMotion).
class _PulseButton extends StatefulWidget {
  const _PulseButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_PulseButton> createState() => _PulseButtonState();
}

class _PulseButtonState extends State<_PulseButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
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
      _c.value = 0.5;
    } else {
      _c.repeat(reverse: true);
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
      builder: (_, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Brand.radiusL),
            boxShadow: [
              BoxShadow(
                color: Brand.electricCyan.withValues(alpha: 0.2 + 0.4 * t),
                blurRadius: 8 + 14 * t,
                spreadRadius: 1 + 2 * t,
              ),
            ],
          ),
          child: child,
        );
      },
      child: OutlinedButton(
        onPressed: widget.onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: Brand.electricCyan,
          side: const BorderSide(
            color: Brand.electricCyan,
            width: Brand.neonBorderWidth,
          ),
        ),
        child: const Text('Colocar aquí'),
      ),
    );
  }
}

class _Chosen extends StatelessWidget {
  const _Chosen({required this.index, required this.label});

  final int index;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('slot-$index'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.push_pin, size: 16),
          const SizedBox(width: 6),
          Flexible(child: Text('Elegido: $label', textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

/// Flecha neón (Antes/Después). Al tocarla destella un rayo y recién entonces emite la selección.
class _ArrowButton extends StatefulWidget {
  const _ArrowButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_ArrowButton> createState() => _ArrowButtonState();
}

class _ArrowButtonState extends State<_ArrowButton> {
  bool _fired = false;
  Timer? _timer;

  void _tap() {
    if (_fired) return;
    if (reduceMotion(context)) {
      widget.onPressed();
      return;
    }
    setState(() => _fired = true);
    _timer = Timer(const Duration(milliseconds: 280), widget.onPressed);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _arrowWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: _tileHeight, child: _stack()),
          const SizedBox(
            height: _lineHeight,
            width: double.infinity,
            child: CustomPaint(painter: _LinePainter(dot: false)),
          ),
        ],
      ),
    );
  }

  Widget _stack() {
    return SizedBox(
      width: _arrowWidth,
      height: _tileHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (_fired)
            Positioned.fill(
              child: IgnorePointer(
                child: LightningFlash(child: const SizedBox.shrink()),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 18),
            child: DecoratedBox(
              decoration: Brand.neonBox(
                Brand.electricCyan,
                radius: Brand.radiusS,
                glowing: true,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(Brand.radiusS),
                  onTap: _tap,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(widget.icon, size: 18, color: Brand.electricCyan),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.label,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Brand.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carta estilo casete/tabla de skate: borde neón fino, año grande, título y artista pequeños.
/// Abierta: se eleva con brillo cian y rebota.
class _CardTile extends StatelessWidget {
  const _CardTile({
    super.key,
    required this.card,
    required this.highlighted,
    required this.onTap,
  });

  final TimelineCard card;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return AnimatedSlide(
      offset: highlighted ? const Offset(0, -0.05) : Offset.zero,
      duration: still ? Duration.zero : const Duration(milliseconds: 250),
      curve: Curves.easeOutBack,
      child: AnimatedScale(
        scale: highlighted ? 1.06 : 1,
        duration: still ? Duration.zero : const Duration(milliseconds: 450),
        curve: Curves.elasticOut,
        child: Squash(
          child: AnimatedContainer(
            duration: still ? Duration.zero : const Duration(milliseconds: 250),
            width: _tileWidth,
            height: _tileHeight,
            decoration: BoxDecoration(
              color: Brand.surface,
              borderRadius: BorderRadius.circular(Brand.radiusM),
              border: Border.all(
                color: highlighted
                    ? Brand.electricCyan
                    : Brand.electricCyan.withValues(alpha: 0.45),
                width: highlighted ? Brand.neonBorderWidth : Brand.borderWidth,
              ),
              boxShadow: highlighted
                  ? Brand.glow(Brand.electricCyan, strength: 0.6)
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Brand.radiusM - 1),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  child: Column(
                    children: [
                      Container(
                        height: 4,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Brand.punkMagenta, Brand.electricCyan],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${card.releaseYear}',
                                  style: const TextStyle(
                                    fontFamily: Brand.fontHeading,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 24,
                                    height: 1.1,
                                    color: Brand.white,
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  card.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    height: 1.2,
                                    fontWeight: FontWeight.w600,
                                    color: Brand.white,
                                  ),
                                ),
                              ),
                              Text(
                                card.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  color: Brand.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
