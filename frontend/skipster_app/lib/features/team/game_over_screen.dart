import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import '../../shared/widgets/game_widgets.dart';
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
          child: Icon(Icons.emoji_events, size: 72, color: Brand.neonYellow),
        ),
        const SizedBox(height: 8),
        SlamIn(
          drop: 90,
          child: Text(
            switch (winners.length) {
              0 => 'Fin de la partida',
              1 => '¡Ganó ${winners.first}!',
              _ => '¡Empate entre ${winners.join(' y ')}!',
            },
            key: const Key('winner-title'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: Brand.fontHeading,
              fontWeight: FontWeight.w900,
              fontSize: 28,
              height: 1.15,
              color: Brand.neonYellow,
            ),
          ),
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
        GameButton(
          label: 'Volver al inicio',
          filled: true,
          chevrons: true,
          onPressed: () async => onExit(),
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
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            Text(
              '${entry.team.score} pts',
              style: const TextStyle(
                color: Brand.neonYellow,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            // El podio sube desde 0 (tras el retardo de cada puesto).
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: height),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : Duration(milliseconds: 700 + delay.inMilliseconds),
              curve: Interval(
                delay.inMilliseconds / (700 + delay.inMilliseconds),
                1,
                curve: Curves.easeOutBack,
              ),
              builder: (_, h, child) => Container(
                height: h < 0 ? 0 : h,
                alignment: Alignment.center,
                clipBehavior: Clip.hardEdge,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                  boxShadow: rank == 1 ? Brand.glow(color) : null,
                ),
                child: h < 40 ? null : child,
              ),
              child: Text(
                '$rank',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Brand.asphalt,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
