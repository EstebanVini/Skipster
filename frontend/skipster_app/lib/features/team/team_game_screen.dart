import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/socket_service.dart';
import '../../models/models.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/game_header.dart';
import '../../shared/widgets/game_turn_result.dart';
import '../../shared/widgets/game_widgets.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/responsive_body.dart';
import 'game_over_screen.dart';
import 'timeline_view.dart';

/// Vista de partida del Equipo: controles solo para el equipo activo y el estado correcto.
class TeamGameScreen extends StatelessWidget {
  const TeamGameScreen({
    super.key,
    required this.state,
    required this.send,
    required this.onExit,
  });

  final TeamState state;
  final SendEvent send;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s.status == MatchStatus.gameOver) {
      return GameOverScreen(
        teams: s.teams,
        winnerTeamIds: s.winnerTeamIds,
        myTeamId: s.myTeamId,
        onExit: onExit,
      );
    }
    final turn = s.currentTurn;
    final active = turn == null ? null : _teamById(s, turn.activeTeamId);
    final mine = _teamById(s, s.myTeamId);
    final isMine = turn != null && turn.activeTeamId == s.myTeamId;
    final theme = Theme.of(context);
    final who = isMine ? 'Es tu turno' : 'Turno de ${active?.name ?? '…'}';

    final canSkip =
        isMine &&
        (s.status == MatchStatus.turnAudioPlayback ||
            s.status == MatchStatus.turnGuessingTimer);
    final penalty = s.settings.pointsSkipPenalty;

    final stealer = _teamById(s, turn?.stealerTeamId);
    final Widget body = switch (s.status) {
      MatchStatus.lobby => const SizedBox.shrink(),
      MatchStatus.turnAudioPlayback => Column(
        children: [
          const GameTitle('¿Qué canción es esta?'),
          const SizedBox(height: 12),
          const GameTurntable(playing: true),
          const SizedBox(height: 12),
          GameMessage(
            isMine
                ? 'El host reproduce la canción misteriosa. Escucha con atención.'
                : 'El host reproduce la canción de ${active?.name ?? 'otro equipo'}.',
          ),
        ],
      ),
      MatchStatus.turnGuessingTimer => Column(
        children: [
          if (turn?.timerEndsAt != null)
            GameTimer(
              endsAt: turn!.timerEndsAt!,
              serverNow: s.serverNow,
              totalSeconds: s.settings.turnTimerSeconds,
            ),
          const SizedBox(height: 12),
          const GameTurntable(playing: true, size: 96),
          const SizedBox(height: 12),
          GameMessage(
            isMine
                ? 'Adivina la canción de palabra; el host te calificará.'
                : '${active?.name ?? 'Otro equipo'} está adivinando…',
          ),
        ],
      ),
      MatchStatus.teamPlacement => GameMessage(
        isMine
            ? 'Elige dónde va en tu línea del tiempo'
            : '${active?.name ?? 'Otro equipo'} está colocando la canción…',
      ),
      MatchStatus.bonusDecision =>
        isMine
            ? Column(
                children: [
                  GameMessage(
                    '¡Bono! Adivina el álbum: +${s.settings.pointsBonusWin} si aciertas, '
                    '${s.settings.pointsBonusFail} si fallas. Conservas la carta.',
                  ),
                  const SizedBox(height: 12),
                  GameButton(
                    label: 'Adivinar Álbum',
                    icon: Icons.album,
                    color: Brand.electricCyan,
                    filled: true,
                    chevrons: true,
                    onPressed: () =>
                        send('team:bonus_decision', {'attemptBonus': true}),
                  ),
                  const SizedBox(height: 8),
                  GameButton(
                    label: 'Pasar',
                    color: Brand.textSecondary,
                    onPressed: () =>
                        send('team:bonus_decision', {'attemptBonus': false}),
                  ),
                ],
              )
            : GameMessage(
                '${active?.name ?? 'El equipo'} decide si intenta adivinar el álbum…',
              ),
      MatchStatus.hostBonusGrading => GameMessage(
        isMine
            ? 'El host califica tu respuesta del álbum…'
            : '${active?.name ?? 'El equipo'} intentó adivinar el álbum; el host califica…',
      ),
      MatchStatus.stealWindow =>
        isMine
            ? Shake(
                playOnInit: true,
                child: const GameMessage(
                  'Fallaste. Otros equipos pueden robar…',
                  color: Brand.punkMagenta,
                ),
              )
            : Column(
                children: [
                  const GameMessage(
                    '¡Nadie la adivinó! Roba los puntos si sabes título y artista.',
                  ),
                  const SizedBox(height: 12),
                  PulseGlow(
                    color: Brand.punkMagenta,
                    child: GameButton(
                      key: const Key('steal'),
                      label: '¡ROBAR PUNTOS!',
                      color: Brand.punkMagenta,
                      filled: true,
                      chevrons: true,
                      height: 72,
                      onPressed: () => send('team:steal'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '+${s.settings.pointsStealWin} si aciertas · '
                    '${s.settings.pointsStealFail} si fallas',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Brand.textSecondary),
                  ),
                ],
              ),
      MatchStatus.hostStealGrading =>
        turn?.stealerTeamId == s.myTeamId
            ? const GameMessage(
                'Dile al host el título y el artista',
                color: Brand.neonYellow,
              )
            : GameMessage('${stealer?.name ?? 'Otro equipo'} está robando…'),
      MatchStatus.turnSummary => Column(
        children: [
          if (turn?.track case final track?) GameCassette(track: track),
          const SizedBox(height: 12),
          if (turn != null)
            GameTurnResult(turn: turn, teams: s.teams, settings: s.settings),
          const SizedBox(height: 8),
          const Text(
            'Esperando al host para el siguiente turno…',
            textAlign: TextAlign.center,
            style: TextStyle(color: Brand.textSecondary),
          ),
        ],
      ),
      MatchStatus.gameOver => const SizedBox.shrink(),
    };

    return ResponsiveBody(
      maxWidth: 900,
      children: [
        GameHeader(
          teams: s.teams,
          targetCards: s.settings.targetTimelineLength,
          activeTeamId: turn?.activeTeamId,
          myTeamId: s.myTeamId,
        ),
        const SizedBox(height: 16),
        Text(
          who,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: Brand.fontHeading,
            fontWeight: FontWeight.w900,
            fontSize: 24,
            color: Brand.white,
          ),
        ),
        const SizedBox(height: 8),
        GameSwitcher(
          child: KeyedSubtree(
            key: ValueKey('${s.status.name}-${turn?.stealerTeamId}'),
            child: body,
          ),
        ),
        if (canSkip) ...[
          const SizedBox(height: 12),
          GameButton(
            key: const Key('skip'),
            label: turn.skipUsed ? 'Skip usado' : 'Hacer Skip ($penalty pts)',
            icon: Icons.skip_next,
            color: Brand.punkMagenta,
            wiggle: true,
            onPressed: turn.skipUsed ? null : () => send('team:use_skip'),
          ),
        ],
        if (mine != null) ...[
          const SizedBox(height: 16),
          Text('Tu línea del tiempo', style: theme.textTheme.titleSmall),
          TimelineView(
            key: ValueKey(mine.teamId),
            cards: mine.timeline,
            interactive: isMine && s.status == MatchStatus.teamPlacement,
            selectedSlot: slotStillPending(s.status)
                ? turn?.selectedSlotIndex
                : null,
            onSelect: (i) => _select(context, i),
          ),
        ],
      ],
    );
  }

  Future<void> _select(BuildContext context, int slot) async {
    await guarded(context, () => send('team:select_slot', {'slotIndex': slot}));
  }
}

TeamInfo? _teamById(TeamState s, String? id) {
  for (final t in s.teams) {
    if (t.teamId == id) return t;
  }
  return null;
}
