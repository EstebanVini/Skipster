import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/responsive_body.dart';

/// Posición por puntaje con empates: equipos con el mismo puntaje comparten lugar (1, 1, 3…).
/// Ante igual puntaje, los ganadores van primero.
List<({TeamInfo team, int rank})> rankTeams(
  List<TeamInfo> teams,
  List<String> winnerIds,
) {
  final sorted = [...teams]
    ..sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return (winnerIds.contains(b.teamId) ? 1 : 0).compareTo(
        winnerIds.contains(a.teamId) ? 1 : 0,
      );
    });
  return [
    for (var i = 0; i < sorted.length; i++)
      (
        team: sorted[i],
        rank: i > 0 && sorted[i].score == sorted[i - 1].score
            ? 1 + sorted.indexWhere((t) => t.score == sorted[i].score)
            : i + 1,
      ),
  ];
}

/// Fin de la partida: ganador(es) y podio por puntaje (soporta empates).
class GameOverScreen extends StatelessWidget {
  const GameOverScreen({
    super.key,
    required this.teams,
    required this.winnerTeamIds,
    required this.onExit,
    this.myTeamId,
  });

  final List<TeamInfo> teams;
  final List<String> winnerTeamIds;
  final String? myTeamId;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ranked = rankTeams(teams, winnerTeamIds);
    final winners = [
      for (final t in teams)
        if (winnerTeamIds.contains(t.teamId)) t.name,
    ];
    final podium = ranked.take(3).toList();
    final rest = ranked.skip(3).toList();
    // Orden visual del podio: 2.º, 1.º, 3.º.
    final order = podium.length == 3
        ? [podium[1], podium[0], podium[2]]
        : podium;
    final body = ResponsiveBody(
      children: [
        const PopIn(
          child: Icon(Icons.emoji_events, size: 64, color: Brand.neonYellow),
        ),
        Text(
          switch (winners.length) {
            0 => 'Fin de la partida',
            1 => '¡Ganó ${winners.first}!',
            _ => '¡Empate entre ${winners.join(' y ')}!',
          },
          key: const Key('winner-title'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final r in order)
              Expanded(
                child: _PodiumBar(
                  entry: r,
                  isWinner: winnerTeamIds.contains(r.team.teamId),
                  isMe: r.team.teamId == myTeamId,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final r in rest)
          ListTile(
            key: Key('rank-${r.team.teamId}'),
            leading: Text('${r.rank}.', style: theme.textTheme.titleMedium),
            title: Text(r.team.name),
            trailing: Text('${r.team.score} pts'),
          ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: onExit,
          child: const Text('Volver al inicio'),
        ),
      ],
    );
    return Stack(
      children: [
        body,
        const Positioned.fill(child: ConfettiBurst()),
      ],
    );
  }
}

class _PodiumBar extends StatelessWidget {
  const _PodiumBar({
    required this.entry,
    required this.isWinner,
    required this.isMe,
  });

  final ({TeamInfo team, int rank}) entry;
  final bool isWinner;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rank = entry.rank;
    final height = switch (rank) {
      1 => 140.0,
      2 => 100.0,
      _ => 70.0,
    };
    final color = switch (rank) {
      1 => Brand.neonYellow,
      2 => Brand.electricCyan,
      _ => Brand.punkMagenta,
    };
    // Entrada escalonada con rebote: 3.º, 2.º y por último el 1.º (el más exagerado).
    final delay = Duration(
      milliseconds: switch (rank) {
        1 => 600,
        2 => 300,
        _ => 0,
      },
    );
    return PopIn(
      delay: delay,
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isWinner)
              const Icon(Icons.emoji_events, color: Brand.neonYellow, size: 20),
            Text(
              isMe ? '${entry.team.name} (tú)' : entry.team.name,
              key: Key('podium-${entry.team.teamId}'),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text('${entry.team.score} pts'),
            const SizedBox(height: 4),
            Container(
              height: height,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
              child: Text(
                '$rank',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Brand.asphalt,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
