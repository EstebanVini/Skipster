import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/socket_service.dart';
import '../../models/models.dart';
import '../../shared/widgets/countdown.dart';
import '../../shared/widgets/game_header.dart';
import '../../shared/widgets/game_turn_result.dart';
import '../../shared/widgets/game_widgets.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/spotify_embed/spotify_embed_player.dart';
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
    // Fuera del build: el modal (otra ruta) escucha este notifier y no puede marcarse sucio ahora.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _live.value = widget.state;
    });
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
      builder: (_) => _EmbedDialog(
        live: _live,
        embedBuilder: widget.embedBuilder,
        // Trivia: un buzz interrumpe el audio y el modal se cierra solo.
        autoClose: (st) =>
            st.settings.gameMode == GameMode.trivia &&
            st.status != MatchStatus.turnAudioPlayback,
      ),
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

    final stealer = _teamOf(s, turn?.stealerTeamId);
    final Widget action = switch (s.status) {
      MatchStatus.lobby => const SizedBox.shrink(),
      MatchStatus.turnAudioPlayback => GameButton(
        icon: Icons.play_circle,
        label: 'Reproducir canción',
        filled: true,
        chevrons: true,
        onPressed: _openEmbed,
      ),
      MatchStatus.turnGuessingTimer => _GradeButtons(
        endsAt: turn?.timerEndsAt,
        serverNow: s.serverNow,
        onGrade: (g) => widget.send('host:grade_turn', {'grade': g}),
      ),
      MatchStatus.teamPlacement => Column(
        children: [
          const GameMessage('El equipo está colocando la canción…'),
          // Salida si el equipo activo se desconectó: el servidor solo la acepta en ese caso.
          if (team != null && !team.connected) ...[
            const SizedBox(height: 8),
            GameButton(
              label: 'Saltar turno (equipo desconectado)',
              icon: Icons.skip_next,
              color: Brand.punkMagenta,
              onPressed: () => widget.send('host:next_turn', {}),
            ),
          ],
        ],
      ),
      MatchStatus.bonusDecision => Column(
        children: [
          if (turn?.timerEndsAt != null) ...[
            GameTimer(
              endsAt: turn!.timerEndsAt!,
              serverNow: s.serverNow,
              totalSeconds: s.settings.bonusDecisionSeconds,
            ),
            const SizedBox(height: 12),
          ],
          const GameMessage('El equipo decide si intenta adivinar el álbum…'),
        ],
      ),
      MatchStatus.hostBonusGrading => _ApproveReject(
        onGrade: (ok) => widget.send('host:grade_bonus', {'approved': ok}),
      ),
      MatchStatus.stealWindow => Column(
        children: [
          if (turn?.timerEndsAt != null) ...[
            StealCountdown(endsAt: turn!.timerEndsAt!, serverNow: s.serverNow),
            const SizedBox(height: 12),
          ],
          const GameMessage('Otros equipos pueden robar los puntos…'),
          const SizedBox(height: 12),
          GameButton(
            label: 'Nadie roba · siguiente turno',
            icon: Icons.skip_next,
            color: Brand.electricCyan,
            onPressed: () => widget.send('host:next_turn'),
          ),
        ],
      ),
      MatchStatus.triviaBuzz => Column(
        children: [
          const GameMessage('Nadie responde'),
          const SizedBox(height: 12),
          GameButton(
            label: 'Nadie responde · siguiente turno',
            icon: Icons.skip_next,
            color: Brand.electricCyan,
            onPressed: () => widget.send('host:next_turn'),
          ),
        ],
      ),
      MatchStatus.stealPlacement => GameMessage(
        '${stealer?.name ?? 'Un equipo'} está colocando la carta robada…',
        color: Brand.punkMagenta,
      ),
      MatchStatus.hostStealGrading => Column(
        children: [
          GameMessage(
            '${stealer?.name ?? 'Un equipo'} roba. Debe decir título y artista.',
            color: Brand.punkMagenta,
          ),
          const SizedBox(height: 12),
          _ApproveReject(
            onGrade: (ok) => widget.send('host:grade_steal', {'approved': ok}),
          ),
        ],
      ),
      MatchStatus.turnSummary => Column(
        children: [
          if (turn != null)
            GameTurnResult(turn: turn, teams: s.teams, settings: s.settings),
          const SizedBox(height: 12),
          GameButton(
            label: 'Siguiente turno',
            icon: Icons.skip_next,
            filled: true,
            chevrons: true,
            onPressed: () => widget.send('host:next_turn'),
          ),
        ],
      ),
      MatchStatus.gameOver => const SizedBox.shrink(),
    };
    final buzzOpen =
        s.settings.gameMode == GameMode.trivia &&
        turn != null &&
        turn.activeTeamId == null &&
        (s.status == MatchStatus.turnAudioPlayback ||
            s.status == MatchStatus.triviaBuzz);
    // En robo con colocación se muestra la línea del ladrón.
    final shown = s.status == MatchStatus.stealPlacement && stealer != null
        ? stealer
        : team;
    final playing =
        s.status == MatchStatus.turnAudioPlayback ||
        s.status == MatchStatus.turnGuessingTimer;

    return ResponsiveBody(
      maxWidth: 900,
      children: [
        GameHeader(
          teams: s.teams,
          targetCards: s.settings.targetTimelineLength,
          activeTeamId: turn?.activeTeamId,
        ),
        const SizedBox(height: 16),
        if (buzzOpen) const GameTitle('Ronda trivia: ¡el primero en pulsar!'),
        if (buzzOpen)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: GameTurntable(playing: true, size: 104),
          ),
        if (team != null)
          Text(
            'Turno ${turn!.turnNumber}: ${team.name}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: Brand.fontHeading,
              fontWeight: FontWeight.w900,
              fontSize: 24,
              color: Brand.white,
            ),
          ),
        if (team != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            // Gira y suena mientras la canción está en juego.
            child: GameTurntable(playing: playing, size: 104),
          ),
        if (s.status == MatchStatus.turnGuessingTimer &&
            turn?.timerEndsAt != null) ...[
          const SizedBox(height: 12),
          GameTimer(
            endsAt: turn!.timerEndsAt!,
            serverNow: s.serverNow,
            totalSeconds: s.settings.turnTimerSeconds,
          ),
        ],
        const SizedBox(height: 12),
        if (track != null) PopIn(child: GameCassette(track: track)),
        const SizedBox(height: 12),
        GameSwitcher(
          child: KeyedSubtree(
            key: ValueKey('${s.status.name}-${turn?.stealerTeamId}'),
            child: action,
          ),
        ),
        if (shown != null) ...[
          const SizedBox(height: 16),
          Text(
            'Línea del tiempo de ${shown.name}',
            style: theme.textTheme.titleSmall,
          ),
          TimelineView(
            key: ValueKey(shown.teamId),
            cards: shown.timeline,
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

TeamInfo? _teamOf(HostState s, String? id) {
  for (final t in s.teams) {
    if (t.teamId == id) return t;
  }
  return null;
}

/// Aprobar/Rechazar (bono y robo).
class _ApproveReject extends StatelessWidget {
  const _ApproveReject({required this.onGrade});

  final Future<void> Function(bool approved) onGrade;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: GameButton(
          label: 'Aprobar',
          icon: Icons.check,
          filled: true,
          onPressed: () => onGrade(true),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: GameButton(
          label: 'Rechazar',
          icon: Icons.close,
          color: Brand.punkMagenta,
          onPressed: () => onGrade(false),
        ),
      ),
    ],
  );
}

TeamInfo? _activeTeam(HostState s) {
  final id = s.currentTurn?.activeTeamId;
  for (final t in s.teams) {
    if (t.teamId == id) return t;
  }
  return null;
}

/// Sí/Parcial/No: habilitados mientras el temporizador no llegó a 0 (reloj corregido con serverNow).
class _GradeButtons extends StatefulWidget {
  const _GradeButtons({
    required this.endsAt,
    required this.serverNow,
    required this.onGrade,
  });

  final int? endsAt;
  final int serverNow;
  final Future<void> Function(String grade) onGrade;

  @override
  State<_GradeButtons> createState() => _GradeButtonsState();
}

class _GradeButtonsState extends State<_GradeButtons> {
  Timer? _timer;
  late int _skew; // serverNow - reloj local, medido cuando llegó el estado

  @override
  void initState() {
    super.initState();
    _calibrate();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(_GradeButtons old) {
    super.didUpdateWidget(old);
    if (old.serverNow != widget.serverNow) _calibrate();
  }

  void _calibrate() =>
      _skew = widget.serverNow - DateTime.now().millisecondsSinceEpoch;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final endsAt = widget.endsAt;
    final enabled =
        endsAt == null ||
        endsAt - (DateTime.now().millisecondsSinceEpoch + _skew) > 0;
    Widget button(
      String label,
      String grade,
      Color color, {
      bool filled = false,
    }) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: GameButton(
          label: label,
          color: color,
          filled: filled,
          chevrons: true,
          height: 60,
          onPressed: enabled ? () => widget.onGrade(grade) : null,
        ),
      ),
    );
    return Column(
      children: [
        const GameMessage('¿Adivinó título y artista?'),
        const SizedBox(height: 8),
        Row(
          children: [
            button('Sí', 'YES', Brand.neonYellow, filled: true),
            button('Parcial', 'PARTIAL', Brand.electricCyan),
            button('No', 'NO', Brand.punkMagenta),
          ],
        ),
      ],
    );
  }
}

class _EmbedDialog extends StatefulWidget {
  const _EmbedDialog({
    required this.live,
    required this.embedBuilder,
    required this.autoClose,
  });

  final ValueListenable<HostState> live;
  final Widget Function(String spotifyId) embedBuilder;
  final bool Function(HostState) autoClose;

  @override
  State<_EmbedDialog> createState() => _EmbedDialogState();
}

class _EmbedDialogState extends State<_EmbedDialog> {
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.live.addListener(_check);
  }

  @override
  void dispose() {
    widget.live.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_closing || !widget.autoClose(widget.live.value)) return;
    _closing = true;
    // Fuera del frame en curso: el pop desmonta el embed (queda en about:blank).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  ValueListenable<HostState> get live => widget.live;
  Widget Function(String spotifyId) get embedBuilder => widget.embedBuilder;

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
