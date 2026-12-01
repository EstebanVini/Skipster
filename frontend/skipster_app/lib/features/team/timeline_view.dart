import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';

/// Ancho a partir del cual la línea del tiempo es horizontal.
const timelineWideBreakpoint = 640.0;

/// Etiqueta del hueco [slot] (0..cards.length) de una línea ordenada por año.
String slotLabel(List<TimelineCard> cards, int slot) {
  if (cards.isEmpty) return 'Primera carta';
  if (slot == 0) return 'Antes de ${cards.first.releaseYear}';
  if (slot == cards.length) return 'Después de ${cards.last.releaseYear}';
  return 'Entre ${cards[slot - 1].releaseYear} y ${cards[slot].releaseYear}';
}

/// El hueco elegido solo tiene sentido hasta la calificación: después la carta ya se insertó y los índices cambian.
bool slotStillPending(MatchStatus status) =>
    status == MatchStatus.turnGuessingTimer || status == MatchStatus.hostGrading;

/// Línea del tiempo: horizontal en ancho, vertical en angosto. Cada hueco es un botón
/// "+ Colocar aquí" que llama [onSelect] con su índice, solo si [interactive].
class TimelineView extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final items = <Widget>[
      for (var i = 0; i <= cards.length; i++) ...[
        _Slot(
          index: i,
          label: slotLabel(cards, i),
          interactive: interactive,
          selected: selectedSlot == i,
          onSelect: onSelect,
        ),
        if (i < cards.length) _CardTile(card: cards[i]),
      ],
    ];
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= timelineWideBreakpoint) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [for (final w in items) SizedBox(width: 150, child: w)],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: items,
        );
      },
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.index,
    required this.label,
    required this.interactive,
    required this.selected,
    required this.onSelect,
  });

  final int index;
  final String label;
  final bool interactive;
  final bool selected;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!interactive) {
      if (!selected) return const SizedBox(height: 8, width: 8);
      return Container(
        key: Key('slot-$index'),
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.push_pin, size: 16),
            const SizedBox(width: 6),
            Flexible(child: Text('Elegido: $label', textAlign: TextAlign.center)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: OutlinedButton(
        key: Key('slot-$index'),
        onPressed: () => onSelect!(index),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('+ Colocar aquí'),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({required this.card});

  final TimelineCard card;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Text(
              '${card.releaseYear}',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              card.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            Text(
              card.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
