import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';

/// Marcador de todos los equipos: puntaje y cartas hacia la meta; resalta al equipo en turno.
class Scoreboard extends StatelessWidget {
  const Scoreboard({
    super.key,
    required this.teams,
    required this.targetCards,
    this.activeTeamId,
    this.myTeamId,
  });

  final List<TeamInfo> teams;
  final int targetCards;
  final String? activeTeamId;
  final String? myTeamId;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (final t in teams)
          Container(
            key: Key('score-${t.teamId}'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: t.teamId == activeTeamId
                  ? scheme.primaryContainer
                  : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: t.teamId == myTeamId
                  ? Border.all(color: scheme.secondary, width: 2)
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.teamId == myTeamId ? '${t.name} (tú)' : t.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${t.score} pts',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  '${t.timeline.length}/$targetCards cartas',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
