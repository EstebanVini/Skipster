import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../core/socket_service.dart';
import '../../models/models.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/countdown.dart';
import '../../shared/widgets/game_header.dart';
import '../../shared/widgets/game_turn_result.dart';
import '../../shared/widgets/game_widgets.dart';
import '../../shared/widgets/guide_overlay.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/spotify_embed/spotify_embed_player.dart';
import '../../shared/widgets/spotify_embed/spotify_embed_url.dart';
import '../lobby/team_lobby_screen.dart';
import '../team/game_over_screen.dart';
import '../team/timeline_view.dart';

// Objetivos de la flecha del recorrido guiado.
const _guideAction = GlobalObjectKey('guide-host-action');
const _guideTimeline = GlobalObjectKey('guide-host-timeline');
const _guidePass = GlobalObjectKey('guide-host-pass');

Widget _defaultEmbed(String spotifyId, VoidCallback onEnded) =>
    SpotifyEmbedPlayer(spotifyId: spotifyId, onEnded: onEnded);

/// Consola del Host fuera del lobby: un cuerpo por [MatchStatus] y el marcador siempre visible.
class HostGameScreen extends StatefulWidget {
  const HostGameScreen({
    super.key,
    required this.state,
    required this.send,
    required this.onExit,
    this.embedBuilder = _defaultEmbed,
    this.footer,
  });

  final HostState state;
  final SendEvent send;
  final VoidCallback onExit;

  /// Construye el reproductor del modal (inyectable: el WebView no existe en tests).
  /// Debe llamar a `onEnded` cuando termina la canción.
  final Widget Function(String spotifyId, VoidCallback onEnded) embedBuilder;

  /// Al pie de la consola (cancelar la partida).
  final Widget? footer;

  @override
  State<HostGameScreen> createState() => _HostGameScreenState();
}

class _HostGameScreenState extends State<HostGameScreen> {
  // El modal sigue el estado vivo: se cierra solo si el equipo usa Skip (o en Trivia alguien pulsa).
  late final _live = ValueNotifier<HostState>(widget.state);
  bool _embedOpen = false;

  /// Modo "pasar el host": turno cuyo celular ya recibió alguien (hasta entonces se oculta la canción).
  int? _passedTurn;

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
    final songId = _live.value.currentTurn?.track?.spotifyId;
    final start = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EmbedDialog(
        live: _live,
        embedBuilder: widget.embedBuilder,
        autoClose: (st) =>
            // Skip: cambia la canción; se vuelve a abrir con «Reproducir canción».
            st.currentTurn?.track?.spotifyId != songId ||
            // Trivia: un buzz interrumpe el audio.
            (st.settings.gameMode == GameMode.trivia &&
                st.status != MatchStatus.turnAudioPlayback),
      ),
    );
    _embedOpen = false;
    if (!mounted) return;
    // Solo «Iniciar cuenta regresiva» arranca el temporizador autoritativo del servidor (no el cierre automático).
    if (start == true && _live.value.status == MatchStatus.turnAudioPlayback) {
      await widget.send(
        'host:embed_closed',
      ); // errores: los muestra el AsyncButton que nos llamó
    }
  }

  /// Playlists de cada equipo en plena partida: el servidor rearma la cola de canciones.
  Future<void> _openPlaylists() => showDialog<void>(
    context: context,
    // Messenger propio: los errores (import, NAME_TAKEN…) se ven sobre el diálogo y no detrás de la barrera.
    builder: (context) => ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AlertDialog(
          title: const Text('Playlists de la partida'),
          content: SizedBox(
            width: 520,
            child: ValueListenableBuilder<HostState>(
              valueListenable: _live,
              builder: (context, s, _) => SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Canciones en la cola: ${s.deckRemaining}',
                      key: const Key('deck-remaining'),
                    ),
                    for (final t in s.teams) ...[
                      const SizedBox(height: 16),
                      Text(
                        t.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      TeamPlayersEditor(
                        key: ValueKey(t.teamId),
                        players: t.players,
                        latest: () =>
                            _teamOf(_live.value, t.teamId)?.players ??
                            t.players,
                        send: (players) => widget.send('host:update_team', {
                          'teamId': t.teamId,
                          'players': players,
                        }),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    ),
  );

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
    final covered =
        s.settings.passHost &&
        s.status == MatchStatus.turnAudioPlayback &&
        turn != null &&
        turn.turnNumber != _passedTurn;
    // Recorrido guiado: con el timer pausado se muestra siempre (p. ej. tras reabrir la app).
    final paused =
        s.status == MatchStatus.turnGuessingTimer && turn?.timerEndsAt == null;
    return GuideOverlay(
      scope: '${s.roomCode}:host',
      step: _guideStep(s, covered, paused),
      force: paused,
      child: covered
          ? _passCover(s, team, turn)
          : _body(s, turn, team, track, theme),
    );
  }

  /// Pantalla de "pasa el celular": tapa la siguiente canción hasta que la recibe alguien.
  Widget _passCover(HostState s, TeamInfo? team, TurnState turn) {
    return ResponsiveBody(
      maxWidth: 900,
      children: [
        GameHeader(
          teams: s.teams,
          targetCards: s.settings.targetTimelineLength,
          activeTeamId: turn.activeTeamId,
        ),
        const SizedBox(height: 32),
        const Icon(Icons.phone_android, size: 72, color: Brand.neonYellow),
        const SizedBox(height: 12),
        const GameTitle('Pasa el celular del host'),
        const SizedBox(height: 12),
        GameMessage(
          team != null
              ? 'Dáselo a alguien que NO sea de ${team.name}: no debe ver la canción.'
              : 'Dáselo a alguien que no vaya a responder esta ronda.',
        ),
        const SizedBox(height: 24),
        KeyedSubtree(
          key: _guidePass,
          child: GameButton(
            key: const Key('pass-ready'),
            label: 'Ya tengo el celular',
            icon: Icons.visibility,
            filled: true,
            chevrons: true,
            onPressed: () async =>
                setState(() => _passedTurn = turn.turnNumber),
          ),
        ),
      ],
    );
  }

  void _startTimer() =>
      unawaited(guarded(context, () => widget.send('host:start_timer')));

  GuideStep? _guideStep(HostState s, bool covered, bool paused) {
    final turn = s.currentTurn;
    if (!s.settings.guidedTour || turn == null) return null;
    // La primera carta se coloca sola (línea vacía): la guía de colocar sale cuando toca elegir, hasta la 2.ª ronda.
    if (s.status == MatchStatus.teamPlacement &&
        turn.turnNumber <= 2 * s.teams.length) {
      return const GuideStep(
        'placement',
        'El equipo coloca la canción por año en su línea del tiempo desde su celular. Aquí la ves.',
        target: _guideTimeline,
      );
    }
    if (turn.turnNumber > s.teams.length) return null;
    if (covered) {
      return const GuideStep(
        'pass',
        'Modo «Pasar el host»: no hay un host fijo. Al empezar cada turno el celular del host pasa a un jugador '
            'de otro equipo, así el que adivina no ve la canción. Quien lo reciba toca «Ya tengo el celular».',
        target: _guidePass,
      );
    }
    final trivia = s.settings.gameMode == GameMode.trivia;
    final pass = s.settings.passHost
        ? ' Luego pasa el celular a alguien que no juegue el próximo turno.'
        : '';
    return switch (s.status) {
      MatchStatus.turnAudioPlayback => GuideStep(
        'audio',
        trivia
            ? 'Eres el host: toca «Reproducir canción» para que todos la escuchen. '
                  'Los equipos pulsan ¡RESPONDER! en su celular: el primero gana el turno.'
            : 'Eres el host: toca «Reproducir canción» para que todos la escuchen. '
                  'Al terminar la canción, toca «Iniciar cuenta regresiva».',
        target: _guideAction,
      ),
      // Id por turno: cada turno pausado de la primera ronda vuelve a mostrar el paso (y a arrancar el timer).
      MatchStatus.turnGuessingTimer => GuideStep(
        'grade-${turn.turnNumber}',
        'El equipo dice en voz alta el título y el artista. Califica: Sí (ambos), Parcial (uno) o No.'
            '${paused ? ' Los ${s.settings.turnTimerSeconds} s empiezan a correr cuando toques «Entendido».' : ''}',
        target: _guideAction,
        onDone: paused ? _startTimer : null,
      ),
      MatchStatus.bonusDecision => const GuideStep(
        'bonus',
        '¡Acertó! El equipo decide si intenta adivinar el álbum por puntos extra.',
        target: _guideAction,
      ),
      MatchStatus.hostBonusGrading => const GuideStep(
        'bonusGrade',
        'El equipo dice el nombre del álbum: toca Aprobar o Rechazar.',
        target: _guideAction,
      ),
      MatchStatus.stealWindow => const GuideStep(
        'steal',
        'Falló: los otros equipos tienen 5 s para gastar una ficha de skip y robar la canción. '
            'Si nadie roba, toca «Nadie roba».',
        target: _guideAction,
      ),
      MatchStatus.triviaBuzz => const GuideStep(
        'buzz',
        'Nadie ha pulsado ¡RESPONDER! todavía. Si nadie la sabe, toca «Nadie responde».',
        target: _guideAction,
      ),
      MatchStatus.hostStealGrading => const GuideStep(
        'stealGrade',
        'Un equipo roba: debe decir título y artista. Toca Aprobar o Rechazar.',
        target: _guideAction,
      ),
      MatchStatus.stealPlacement => const GuideStep(
        'stealPlacement',
        'El ladrón coloca la carta robada en su línea del tiempo.',
        target: _guideTimeline,
      ),
      MatchStatus.turnSummary => GuideStep(
        'summary',
        'Revisa el resultado y toca «Siguiente turno».$pass',
        target: _guideAction,
      ),
      _ => null,
    };
  }

  Widget _body(
    HostState s,
    TurnState? turn,
    TeamInfo? team,
    TrackInfo? track,
    ThemeData theme,
  ) {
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
      MatchStatus.turnGuessingTimer => Column(
        children: [
          // Recorrido guiado: timer pausado; respaldo visible por si el paso se cerró sin arrancarlo.
          if (turn?.timerEndsAt == null) ...[
            GameButton(
              key: const Key('start-timer'),
              label: 'Iniciar tiempo (${s.settings.turnTimerSeconds} s)',
              icon: Icons.timer,
              color: Brand.electricCyan,
              onPressed: () => widget.send('host:start_timer'),
            ),
            const SizedBox(height: 12),
          ],
          _GradeButtons(
            endsAt: turn?.timerEndsAt,
            serverNow: s.serverNow,
            onGrade: (g) => widget.send('host:grade_turn', {'grade': g}),
          ),
        ],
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
        KeyedSubtree(
          key: _guideAction,
          child: GameSwitcher(
            child: KeyedSubtree(
              key: ValueKey('${s.status.name}-${turn?.stealerTeamId}'),
              child: action,
            ),
          ),
        ),
        if (shown != null) ...[
          const SizedBox(height: 16),
          Text(
            'Línea del tiempo de ${shown.name}',
            style: theme.textTheme.titleSmall,
          ),
          KeyedSubtree(
            key: _guideTimeline,
            child: TimelineView(
              key: ValueKey(shown.teamId),
              cards: shown.timeline,
              interactive: false,
              selectedSlot: slotStillPending(s.status)
                  ? turn?.selectedSlotIndex
                  : null,
            ),
          ),
        ],
        const SizedBox(height: 24),
        Center(
          child: TextButton.icon(
            key: const Key('edit-playlists'),
            icon: const Icon(Icons.queue_music),
            label: const Text('Playlists'),
            onPressed: _openPlaylists,
          ),
        ),
        if (widget.footer case final footer?) ...[
          const SizedBox(height: 8),
          Center(child: footer),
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
  final Widget Function(String spotifyId, VoidCallback onEnded) embedBuilder;
  final bool Function(HostState) autoClose;

  @override
  State<_EmbedDialog> createState() => _EmbedDialogState();
}

class _EmbedDialogState extends State<_EmbedDialog> {
  bool _closing = false;

  /// La canción terminó: aparece «Iniciar cuenta regresiva».
  bool _ended = false;

  /// Salió por el respaldo, no porque el embed avisara.
  bool _byFallback = false;
  late final String? _id = widget.live.value.currentTurn?.track?.spotifyId;

  // ponytail: si el embed nunca avisa del final (sin red, cambio de Spotify), el botón sale a los 60 s
  // para no dejar la partida atascada; con el preview sin tocar a tiempo puede salir antes de que termine.
  late final Timer _fallback;

  void _end() {
    if (mounted && !_ended) setState(() => _ended = true);
  }

  @override
  void initState() {
    super.initState();
    widget.live.addListener(_check);
    _fallback = Timer(const Duration(seconds: 60), () {
      if (_ended) return;
      debugPrint('[embed] sin aviso de fin de canción; respaldo de 60 s');
      _byFallback = true;
      _end();
    });
  }

  @override
  void dispose() {
    _fallback.cancel();
    widget.live.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (!widget.autoClose(widget.live.value)) return;
    // Fuera del frame en curso: el pop desmonta el embed (queda en about:blank).
    WidgetsBinding.instance.addPostFrameCallback((_) => _close(false));
  }

  /// Un solo pop: el cierre automático y el botón pueden coincidir en el mismo frame.
  void _close(bool start) {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop(start);
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    // Sin canción reproducible no hay final que esperar.
    final ready = _ended || id == null || spotifyEmbedUri(id) == null;
    return AlertDialog(
      title: const Text('Reproduce la canción'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (id == null)
              const Text('Sin canción en turno')
            else
              widget.embedBuilder(id, _end),
            const SizedBox(height: 12),
            Text(
              !ready
                  ? 'Cuando termine la canción podrás iniciar la cuenta regresiva.'
                  : _byFallback
                  ? 'No detectamos el final: inicia cuando terminen de escuchar.'
                  : 'Al iniciar empieza el temporizador del equipo.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        if (ready)
          FilledButton(
            key: const Key('close-embed'),
            style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
            onPressed: () => _close(true),
            child: const Text('Iniciar cuenta regresiva'),
          ),
      ],
    );
  }
}
