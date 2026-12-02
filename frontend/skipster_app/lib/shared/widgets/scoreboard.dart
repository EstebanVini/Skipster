import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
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
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (final t in teams)
          _ScoreCard(
            key: Key('score-${t.teamId}'),
            team: t,
            targetCards: targetCards,
            active: t.teamId == activeTeamId,
            mine: t.teamId == myTeamId,
            theme: theme,
          ),
      ],
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    super.key,
    required this.team,
    required this.targetCards,
    required this.active,
    required this.mine,
    required this.theme,
  });

  final TeamInfo team;
  final int targetCards;
  final bool active;
  final bool mine;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final t = team;
    final accent = active
        ? Brand.neonYellow
        : (mine ? Brand.punkMagenta : Brand.border);
    final ratio = targetCards <= 0
        ? 0.0
        : (t.timeline.length / targetCards).clamp(0.0, 1.0);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      constraints: const BoxConstraints(minWidth: 104, maxWidth: 160),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(
          color: accent,
          width: active || mine ? Brand.neonBorderWidth : Brand.borderWidth,
        ),
        boxShadow: active ? Brand.glow(Brand.neonYellow, strength: 0.25) : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            mine ? '${t.name} (tú)' : t.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          // Puntaje que "salta" al cambiar.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: CurvedAnimation(parent: anim, curve: Curves.elasticOut),
              child: child,
            ),
            child: Text(
              '${t.score} pts',
              key: ValueKey(t.score),
              style: theme.textTheme.titleLarge?.copyWith(
                color: active ? Brand.neonYellow : null,
              ),
            ),
          ),
          Text(
            '${t.timeline.length}/$targetCards cartas',
            style: theme.textTheme.bodySmall,
          ),
          if (t.skips > 0)
            Text('Fichas skip: ${t.skips}', style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                color: Brand.punkMagenta,
                backgroundColor: Brand.border,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
