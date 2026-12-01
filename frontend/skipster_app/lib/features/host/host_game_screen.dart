import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/socket_service.dart';
import '../../models/models.dart';
import '../../shared/widgets/async_button.dart';
import '../../shared/widgets/countdown.dart';
import '../../shared/widgets/vinyl_disc.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/scoreboard.dart';
import '../../shared/widgets/spotify_embed/spotify_embed_player.dart';
import '../../shared/widgets/track_details.dart';
import '../../shared/widgets/turn_result.dart';
import '../team/game_over_screen.dart';
import '../team/timeline_view.dart';

Widget _defaultEmbed(String spotifyId) =>
    SpotifyEmbedPlayer(spotifyId: spotifyId);

/// Consola del Host fuera del lobby: un cuerpo por [MatchStatus] y el marcador siempre visible.
class HostGameScreen extends StatefulWidget {
  const HostGameScreen({
    super.key,
    required this.state,
    required this.send,
    required this.onExit,
    this.embedBuilder = _defaultEmbed,
  });

  final HostState state;
  final SendEvent send;
  final VoidCallback onExit;

  /// Construye el reproductor del modal (inyectable: el WebView no existe en tests).
  final Widget Function(String spotifyId) embedBuilder;

  @override
  State<HostGameScreen> createState() => _HostGameScreenState();
}

class _HostGameScreenState extends State<HostGameScreen> {
  // El modal sigue el estado vivo: si el equipo usa Skip con el modal abierto, cambia la canción.
  late final _live = ValueNotifier<HostState>(widget.state);
  bool _embedOpen = false;

  @override
  void didUpdateWidget(HostGameScreen old) {
    super.didUpdateWidget(old);
    _live.value = widget.state;
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Future<void> _openEmbed() async {
    if (_embedOpen) return;
    _embedOpen = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _EmbedDialog(live: _live, embedBuilder: widget.embedBuilder),
    );
    _embedOpen = false;
    if (!mounted) return;
    // Cerrarlo es lo que arranca el temporizador autoritativo del servidor.
    if (_live.value.status == MatchStatus.turnAudioPlayback) {
      await widget.send(
        'host:embed_closed',
      ); // errores: los muestra el AsyncButton que nos llamó
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    if (s.status == MatchStatus.gameOver) {
      return GameOverScreen(
        teams: s.teams,
        winnerTeamIds: s.winnerTeamIds,
        onExit: widget.onExit,
      );
    }
    final turn = s.currentTurn;
    final team = _activeTeam(s);
    final track = turn?.track;
    final theme = Theme.of(context);

    final Widget action = switch (s.status) {
      MatchStatus.lobby => const SizedBox.shrink(),
      MatchStatus.turnAudioPlayback => AsyncButton(
        icon: Icons.play_circle,
        label: 'Reproducir canción',
        onPressed: _openEmbed,
      ),
      MatchStatus.turnGuessingTimer || MatchStatus.hostGrading => _GradeButtons(
        enabled: s.status == MatchStatus.hostGrading,
        onGrade: (g) => widget.send('host:grade_turn', {'grade': g}),
      ),
      MatchStatus.bonusDecision => const Text(
        'El equipo decide si intenta adivinar el álbum…',
        textAlign: TextAlign.center,
      ),
      MatchStatus.hostBonusGrading => Row(
        children: [
          Expanded(
            child: AsyncButton(
              label: 'Aprobar',
              icon: Icons.check,
              onPressed: () =>
                  widget.send('host:grade_bonus', {'approved': true}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AsyncButton(
              label: 'Rechazar',
              icon: Icons.close,
              outlined: true,
              onPressed: () =>
                  widget.send('host:grade_bonus', {'approved': false}),
            ),
          ),
        ],
      ),
      MatchStatus.turnSummary => Column(
        children: [
          if (turn != null) TurnResult(turn: turn),
          const SizedBox(height: 12),
          AsyncButton(
            label: 'Siguiente turno',
            icon: Icons.skip_next,
            onPressed: () => widget.send('host:next_turn'),
          ),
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
        ),
        const SizedBox(height: 16),
        if (team != null)
          Text(
            'Turno ${turn!.turnNumber}: ${team.name}',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        if (team != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            // Gira mientras suena la canción del turno (AUDIO_PLAYBACK).
            child: Center(
              child: VinylDisc(
                size: 72,
                spinning: s.status == MatchStatus.turnAudioPlayback,
              ),
            ),
          ),
        if (s.status == MatchStatus.turnGuessingTimer &&
            turn?.timerEndsAt != null)
          Center(
            child: Countdown(
              endsAt: turn!.timerEndsAt!,
              serverNow: s.serverNow,
              style: theme.textTheme.displayMedium,
            ),
          ),
        if (s.status == MatchStatus.hostGrading)
          Text(
            turn?.selectedSlotIndex == null
                ? 'Se acabó el tiempo sin elegir posición'
                : 'El equipo bloqueó su posición',
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 8),
        if (track != null) TrackDetails(track: track),
        const SizedBox(height: 12),
        action,
        if (team != null) ...[
          const SizedBox(height: 16),
          Text(
            'Línea del tiempo de ${team.name}',
            style: theme.textTheme.titleSmall,
          ),
          TimelineView(
            key: ValueKey(team.teamId),
            cards: team.timeline,
            interactive: false,
            selectedSlot: slotStillPending(s.status)
                ? turn?.selectedSlotIndex
                : null,
          ),
        ],
      ],
    );
  }
}

TeamInfo? _activeTeam(HostState s) {
  final id = s.currentTurn?.activeTeamId;
  for (final t in s.teams) {
    if (t.teamId == id) return t;
  }
  return null;
}

class _GradeButtons extends StatelessWidget {
  const _GradeButtons({required this.enabled, required this.onGrade});

  final bool enabled;
  final Future<void> Function(String grade) onGrade;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, String grade, {bool outlined = false}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AsyncButton(
              label: label,
              outlined: outlined,
              onPressed: enabled ? () => onGrade(grade) : null,
            ),
          ),
        );
    return Column(
      children: [
        const Text('¿Adivinó título y artista?'),
        const SizedBox(height: 8),
        Row(
          children: [
            button('Sí', 'YES'),
            button('Parcial', 'PARTIAL', outlined: true),
            button('No', 'NO', outlined: true),
          ],
        ),
      ],
    );
  }
}

class _EmbedDialog extends StatelessWidget {
  const _EmbedDialog({required this.live, required this.embedBuilder});

  final ValueListenable<HostState> live;
  final Widget Function(String spotifyId) embedBuilder;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reproduce la canción'),
      content: SizedBox(
        width: 420,
        child: ValueListenableBuilder<HostState>(
          valueListenable: live,
          builder: (context, s, _) {
            final id = s.currentTurn?.track?.spotifyId;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (id == null)
                  const Text('Sin canción en turno')
                else
                  embedBuilder(id),
                const SizedBox(height: 12),
                const Text(
                  'Al cerrar empieza el temporizador del equipo.',
                  textAlign: TextAlign.center,
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        FilledButton(
          key: const Key('close-embed'),
          style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar y empezar'),
        ),
      ],
    );
  }
}
