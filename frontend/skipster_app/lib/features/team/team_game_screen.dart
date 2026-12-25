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
import '../../shared/widgets/skip_coins.dart';
import 'game_over_screen.dart';
import 'timeline_view.dart';

// Objetivos de la flecha del recorrido guiado.
const _guideAction = GlobalObjectKey('guide-team-action');
const _guideSkip = GlobalObjectKey('guide-team-skip');
const _guideCoins = GlobalObjectKey('guide-team-coins');
const _guideTimeline = GlobalObjectKey('guide-team-timeline');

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
    final isMine =
        turn != null &&
        turn.activeTeamId != null &&
        turn.activeTeamId == s.myTeamId;
    final theme = Theme.of(context);
    final trivia = s.settings.gameMode == GameMode.trivia;
    // Trivia: sin equipo activo hasta que alguien pulse el botón rojo.
    final buzzOpen =
        trivia &&
        turn != null &&
        turn.activeTeamId == null &&
        (s.status == MatchStatus.turnAudioPlayback ||
            s.status == MatchStatus.triviaBuzz);
    final who = buzzOpen
        ? 'Ronda trivia: ¡el primero en pulsar!'
        : isMine
        ? 'Es tu turno'
        : 'Turno de ${active?.name ?? '…'}';
    final iAmStealer =
        turn?.stealerTeamId != null && turn?.stealerTeamId == s.myTeamId;

    final canSkip =
        isMine &&
        (s.status == MatchStatus.turnAudioPlayback ||
            s.status == MatchStatus.turnGuessingTimer);
    final skips = _teamById(s, s.myTeamId)?.skips ?? 0;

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
            buzzOpen
                ? 'Suena la canción. ¡Pulsa si la sabes!'
                : isMine
                ? 'El host reproduce la canción misteriosa. Escucha con atención.'
                : 'El host reproduce la canción de ${active?.name ?? 'otro equipo'}.',
          ),
          if (buzzOpen) ...[
            const SizedBox(height: 12),
            _BuzzButton(onBuzz: () => send('team:buzz')),
          ],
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
      MatchStatus.bonusDecision => Column(
        children: [
          // Solo unos segundos para decidir; al vencer el servidor pasa solo.
          if (turn?.timerEndsAt != null) ...[
            GameTimer(
              endsAt: turn!.timerEndsAt!,
              serverNow: s.serverNow,
              totalSeconds: s.settings.bonusDecisionSeconds,
            ),
            const SizedBox(height: 12),
          ],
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
        ],
      ),
      MatchStatus.hostBonusGrading => GameMessage(
        isMine
            ? 'El host califica tu respuesta del álbum…'
            : '${active?.name ?? 'El equipo'} intentó adivinar el álbum; el host califica…',
      ),
      MatchStatus.stealWindow => _stealWindow(s, turn, isMine),
      MatchStatus.triviaBuzz => Column(
        children: [
          const GameMessage('¡Nadie ha pulsado aún!'),
          if (buzzOpen) ...[
            const SizedBox(height: 12),
            _BuzzButton(onBuzz: () => send('team:buzz')),
          ],
        ],
      ),
      MatchStatus.stealPlacement =>
        iAmStealer
            ? const GameMessage(
                'Coloca la carta robada en tu línea del tiempo',
                color: Brand.neonYellow,
              )
            : GameMessage(
                '${stealer?.name ?? 'Otro equipo'} está colocando la carta robada…',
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

    return GuideOverlay(
      scope: '${s.roomCode}:team',
      step: _guideStep(
        s,
        isMine: isMine,
        buzzOpen: buzzOpen,
        iAmStealer: iAmStealer,
      ),
      child: ResponsiveBody(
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
          KeyedSubtree(
            key: _guideAction,
            child: GameSwitcher(
              child: KeyedSubtree(
                key: ValueKey('${s.status.name}-${turn?.stealerTeamId}'),
                child: body,
              ),
            ),
          ),
          if (mine != null) ...[
            const SizedBox(height: 8),
            Center(
              key: _guideCoins,
              child: SkipCoins(
                key: const Key('my-skips'),
                count: mine.skips,
                used: mine.skipsUsed,
                size: 40,
                showUsed: true,
              ),
            ),
          ],
          if (canSkip) ...[
            const SizedBox(height: 12),
            KeyedSubtree(
              key: _guideSkip,
              child: GameButton(
                key: const Key('skip'),
                // Solo con fichas: el skip ya no se paga con puntos.
                label: turn.skipUsed
                    ? 'Skip usado'
                    : skips > 0
                    ? 'Skip (usa 1 ficha)'
                    : 'Skip (sin fichas)',
                icon: Icons.skip_next,
                color: Brand.punkMagenta,
                wiggle: skips > 0 && !turn.skipUsed,
                onPressed: turn.skipUsed || skips < 1
                    ? null
                    : () => send('team:use_skip'),
              ),
            ),
          ],
          if (mine != null) ...[
            const SizedBox(height: 16),
            Text('Tu línea del tiempo', style: theme.textTheme.titleSmall),
            KeyedSubtree(
              key: _guideTimeline,
              child: TimelineView(
                key: ValueKey(mine.teamId),
                cards: mine.timeline,
                interactive:
                    (isMine && s.status == MatchStatus.teamPlacement) ||
                    (iAmStealer && s.status == MatchStatus.stealPlacement),
                selectedSlot: slotStillPending(s.status)
                    ? turn?.selectedSlotIndex
                    : null,
                onSelect: (i) => _select(context, i),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Paso del recorrido guiado (solo en la primera ronda).
  GuideStep? _guideStep(
    TeamState s, {
    required bool isMine,
    required bool buzzOpen,
    required bool iAmStealer,
  }) {
    final turn = s.currentTurn;
    if (!s.settings.guidedTour || turn == null) return null;
    // La primera carta se coloca sola (línea vacía): la guía de colocar sale la primera vez que toca elegir
    // hueco, en la 1.ª o 2.ª ronda.
    if (s.status == MatchStatus.teamPlacement &&
        isMine &&
        turn.turnNumber <= 2 * s.teams.length) {
      return const GuideStep(
        'place',
        'Toca una carta de tu línea del tiempo y elige «Antes» o «Después» según el año de la canción.',
        target: _guideTimeline,
      );
    }
    if (turn.turnNumber > s.teams.length) return null;
    return switch (s.status) {
      MatchStatus.turnAudioPlayback when buzzOpen => const GuideStep(
        'buzz',
        'Trivia: cuando sepas la canción pulsa ¡RESPONDER!. El primero en pulsar gana el turno.',
        target: _guideAction,
      ),
      MatchStatus.turnAudioPlayback when isMine => const GuideStep(
        'audio-mine',
        '¡Es tu turno! Escucha la canción que reproduce el host. Si no la conoces, toca Skip: '
            'gasta una ficha de skip (sin fichas no se puede saltar).',
        target: _guideSkip,
      ),
      MatchStatus.turnAudioPlayback => const GuideStep(
        'audio-other',
        'Escucha también: si el otro equipo falla podrás robarle la canción gastando una ficha de skip. '
            'Aquí ves tus fichas.',
        target: _guideCoins,
      ),
      MatchStatus.turnGuessingTimer when isMine => const GuideStep(
        'guess',
        'Di en voz alta el título y el artista. El host te califica.',
        target: _guideAction,
      ),
      MatchStatus.bonusDecision when isMine => const GuideStep(
        'bonus',
        '¡Bono! Si sabes el álbum, intenta adivinarlo por puntos extra; si no, pasa. La carta ya es tuya.',
        target: _guideAction,
      ),
      MatchStatus.stealWindow when !isMine => const GuideStep(
        'steal',
        '¡Rápido, 5 s! Si sabes título y artista, gasta 1 ficha de skip y roba la canción.',
        target: _guideAction,
      ),
      MatchStatus.stealPlacement when iAmStealer => const GuideStep(
        'steal-place',
        'Coloca la carta robada en tu línea del tiempo.',
        target: _guideTimeline,
      ),
      MatchStatus.turnSummary => GuideStep(
        'summary',
        'Ganas una ficha de skip con cada «Sí» o robo aprobado; úsalas para saltar canciones o robar.'
            '${s.settings.passHost ? ' Si te pasan el celular del host, tú reproduces y calificas el turno del otro equipo.' : ''}',
        target: _guideCoins,
      ),
      _ => null,
    };
  }

  /// Ventana de robo: cuenta atrás de 5 s para todos; robar cuesta 1 ficha de skip.
  Widget _stealWindow(TeamState s, TurnState? turn, bool isMine) {
    final affordable = (_teamById(s, s.myTeamId)?.skips ?? 0) > 0;
    final endsAt = turn?.timerEndsAt;
    return Column(
      children: [
        if (endsAt != null) ...[
          StealCountdown(endsAt: endsAt, serverNow: s.serverNow),
          const SizedBox(height: 12),
        ],
        if (isMine)
          Shake(
            playOnInit: true,
            child: const GameMessage(
              'Fallaste. Otros equipos pueden robar…',
              color: Brand.punkMagenta,
            ),
          )
        else ...[
          const GameMessage(
            '¡Nadie la adivinó! Gasta una ficha y róbala si sabes título y artista.',
          ),
          const SizedBox(height: 12),
          PulseGlow(
            color: Brand.punkMagenta,
            active: affordable,
            child: GameButton(
              key: const Key('steal'),
              label: '¡ROBAR! (−1 ficha)',
              color: Brand.punkMagenta,
              filled: true,
              chevrons: true,
              height: 72,
              onPressed: affordable ? () => send('team:steal') : null,
            ),
          ),
          const SizedBox(height: 8),
          if (!affordable)
            const Text(
              'Necesitas una ficha de skip para robar',
              key: Key('steal-unaffordable'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Brand.punkMagenta),
            ),
          Text(
            '+${s.settings.pointsStealWin} si aciertas · '
            '${s.settings.pointsStealFail} si fallas',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Brand.textSecondary),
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

/// Botón rojo de Trivia: se deshabilita al pulsar (el servidor da el turno al primero).
class _BuzzButton extends StatefulWidget {
  const _BuzzButton({required this.onBuzz});

  final Future<void> Function() onBuzz;

  @override
  State<_BuzzButton> createState() => _BuzzButtonState();
}

class _BuzzButtonState extends State<_BuzzButton> {
  bool _pressed = false;

  Future<void> _buzz() async {
    setState(() => _pressed = true);
    try {
      await widget.onBuzz();
    } catch (_) {
      // Falló el envío: se puede reintentar; el error lo muestra GameButton.
      if (mounted) setState(() => _pressed = false);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => PulseGlow(
    color: Brand.error,
    active: !_pressed,
    child: GameButton(
      key: const Key('buzz'),
      label: '¡RESPONDER!',
      icon: Icons.notifications_active,
      color: Brand.error,
      filled: true,
      height: 96,
      onPressed: _pressed ? null : _buzz,
    ),
  );
}
