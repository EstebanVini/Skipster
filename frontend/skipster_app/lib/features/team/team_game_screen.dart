import 'package:material_ui/material_ui.dart';

import '../../core/socket_service.dart';
import '../../models/models.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/async_button.dart';
import '../../shared/widgets/countdown.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/scoreboard.dart';
import '../../shared/widgets/track_details.dart';
import '../../shared/widgets/turn_result.dart';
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
    final isMine = turn != null && turn.activeTeamId == s.myTeamId;
    final theme = Theme.of(context);
    final who = isMine ? 'Es tu turno' : 'Turno de ${active?.name ?? '…'}';

    final canSkip =
        isMine &&
        (s.status == MatchStatus.turnAudioPlayback ||
            s.status == MatchStatus.turnGuessingTimer);
    final penalty = s.settings.pointsSkipPenalty;

    final Widget body = switch (s.status) {
      MatchStatus.lobby => const SizedBox.shrink(),
      MatchStatus.turnAudioPlayback => Text(
        isMine
            ? 'El host reproduce la canción misteriosa. Escucha con atención.'
            : 'El host reproduce la canción de ${active?.name ?? 'otro equipo'}.',
        textAlign: TextAlign.center,
      ),
      MatchStatus.turnGuessingTimer => Column(
        children: [
          if (turn?.timerEndsAt != null)
            Countdown(
              endsAt: turn!.timerEndsAt!,
              serverNow: s.serverNow,
              style: theme.textTheme.displayMedium,
            ),
          Text(
            isMine
                ? 'Adivina la canción y elige dónde va en tu línea del tiempo.'
                : '${active?.name ?? 'Otro equipo'} está adivinando…',
            textAlign: TextAlign.center,
          ),
        ],
      ),
      MatchStatus.hostGrading => const Text(
        'El host está calificando la respuesta…',
        textAlign: TextAlign.center,
      ),
      MatchStatus.bonusDecision =>
        isMine
            ? Column(
                children: [
                  Text(
                    '¡Bono! Adivina el álbum: +${s.settings.pointsBonusWin} si aciertas, '
                    '${s.settings.pointsBonusFail} si fallas. Conservas la carta.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  AsyncButton(
                    label: 'Adivinar Álbum',
                    icon: Icons.album,
                    onPressed: () =>
                        send('team:bonus_decision', {'attemptBonus': true}),
                  ),
                  const SizedBox(height: 8),
                  AsyncButton(
                    label: 'Pasar',
                    outlined: true,
                    onPressed: () =>
                        send('team:bonus_decision', {'attemptBonus': false}),
                  ),
                ],
              )
            : Text(
                '${active?.name ?? 'El equipo'} decide si intenta adivinar el álbum…',
                textAlign: TextAlign.center,
              ),
      MatchStatus.hostBonusGrading => Text(
        isMine
            ? 'El host califica tu respuesta del álbum…'
            : '${active?.name ?? 'El equipo'} intentó adivinar el álbum; el host califica…',
        textAlign: TextAlign.center,
      ),
      MatchStatus.turnSummary => Column(
        children: [
          if (turn?.track case final track?) TrackDetails(track: track),
          if (turn != null) TurnResult(turn: turn),
          const SizedBox(height: 8),
          const Text('Esperando al host para el siguiente turno…'),
        ],
      ),
      MatchStatus.gameOver => const SizedBox.shrink(),
    };

    return ResponsiveBody(
      maxWidth: 900,
      children: [
        Scoreboard(
          teams: s.teams,
          targetCards: s.settings.targetTimelineLength,
          activeTeamId: turn?.activeTeamId,
          myTeamId: s.myTeamId,
        ),
        const SizedBox(height: 16),
        Text(
          who,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        body,
        if (canSkip) ...[
          const SizedBox(height: 12),
          AsyncButton(
            key: const Key('skip'),
            label: turn.skipUsed ? 'Skip usado' : 'Hacer Skip ($penalty pts)',
            icon: Icons.skip_next,
            outlined: true,
            wiggle: true,
            onPressed: turn.skipUsed ? null : () => send('team:use_skip'),
          ),
        ],
        if (active != null) ...[
          const SizedBox(height: 16),
          Text(
            isMine
                ? 'Tu línea del tiempo'
                : 'Línea del tiempo de ${active.name}',
            style: theme.textTheme.titleSmall,
          ),
          TimelineView(
            key: ValueKey(active.teamId),
            cards: active.timeline,
            interactive: isMine && s.status == MatchStatus.turnGuessingTimer,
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
