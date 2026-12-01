import 'package:material_ui/material_ui.dart';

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

/// Ancho fijo de cada tarjeta: las filas del `Wrap` se adaptan solas al ancho disponible.
const _tileWidth = 96.0;

/// Línea del tiempo: tarjetas compactas en un `Wrap` (sin scroll horizontal).
/// Si [interactive]: con línea vacía un botón "Colocar aquí" (hueco 0); con cartas, tocar una
/// tarjeta despliega "Antes" (hueco i) y "Después" (hueco i+1), solo una abierta a la vez.
/// Las cartas entran escalonadas con rebote; una carta nueva hace "stamp".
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

  void _pick(int slot) {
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
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Center(
              child: OutlinedButton(
                key: const Key('slot-0'),
                onPressed: () => widget.onSelect!(0),
                child: const Text('Colocar aquí'),
              ),
            ),
          ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++)
              KeyedSubtree(
                key: ValueKey('c${keys[i]}'),
                child: Stamp(
                  enabled: fresh.contains(keys[i]),
                  child: PopIn(
                    enabled: initial,
                    delay: PopIn.stagger(i),
                    child: SizedBox(
                      width: _tileWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _CardTile(
                            key: Key('card-$i'),
                            card: cards[i],
                            highlighted: open == i,
                            onTap: widget.interactive ? () => _toggle(i) : null,
                          ),
                          if (open == i) ...[
                            _ArrowButton(
                              key: Key('before-$i'),
                              icon: Icons.arrow_back,
                              label: 'Antes',
                              onPressed: () => _pick(i),
                            ),
                            _ArrowButton(
                              key: Key('after-$i'),
                              icon: Icons.arrow_forward,
                              label: 'Después',
                              onPressed: () => _pick(i + 1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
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

class _ArrowButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 14),
        label: Text(label, style: const TextStyle(fontSize: 12)),
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
      ),
    );
  }
}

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
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      shape: highlighted
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.primary, width: 2),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            children: [
              Text(
                '${card.releaseYear}',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                card.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              Text(
                card.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
