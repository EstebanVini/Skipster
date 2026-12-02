import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import 'countdown.dart';
import 'game_widgets.dart';
import 'motion.dart';

/// Cabecera de partida: un marcador neón por equipo con barra de cartas hacia la meta.
/// El equipo en turno lleva borde magenta con resplandor que pulsa.
class GameHeader extends StatelessWidget {
  const GameHeader({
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        for (var i = 0; i < teams.length; i++)
          PopIn(
            delay: PopIn.stagger(i),
            child: _TeamChip(
              team: teams[i],
              target: targetCards,
              active: teams[i].teamId == activeTeamId,
              mine: teams[i].teamId == myTeamId,
            ),
          ),
      ],
    );
  }
}

class _TeamChip extends StatelessWidget {
  const _TeamChip({
    required this.team,
    required this.target,
    required this.active,
    required this.mine,
  });

  final TeamInfo team;
  final int target;
  final bool active;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final color = active ? Brand.punkMagenta : Brand.border;
    final cards = team.timeline.length;
    final fraction = target <= 0 ? 0.0 : (cards / target).clamp(0.0, 1.0);
    final chip = Container(
      key: Key('score-${team.teamId}'),
      constraints: const BoxConstraints(minWidth: 104, maxWidth: 170),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(
          color: color,
          width: active ? Brand.neonBorderWidth : Brand.borderWidth,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            mine ? '${team.name} (tú)' : team.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: mine ? Brand.electricCyan : Brand.white,
            ),
          ),
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: team.score, end: team.score),
            duration: reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 600),
            builder: (_, v, _) => Text(
              '$v pts',
              style: const TextStyle(
                fontFamily: Brand.fontHeading,
                fontWeight: FontWeight.w900,
                fontSize: 22,
                color: Brand.neonYellow,
              ),
            ),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              color: Brand.electricCyan,
              backgroundColor: Brand.interactive,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$cards/$target cartas',
            style: const TextStyle(color: Brand.textSecondary, fontSize: 12),
          ),
          // Fichas de skip: solo si tiene.
          if (team.skips > 0)
            Text(
              'Fichas skip: ${team.skips}',
              key: Key('skips-${team.teamId}'),
              style: const TextStyle(color: Brand.electricCyan, fontSize: 12),
            ),
        ],
      ),
    );
    return PulseGlow(
      color: Brand.punkMagenta,
      active: active,
      scale: 0.015,
      period: const Duration(milliseconds: 1400),
      child: chip,
    );
  }
}

/// Temporizador del turno: barra amarilla que se vacía y pasa a magenta con latido en los últimos 5 s.
class GameTimer extends StatefulWidget {
  const GameTimer({
    super.key,
    required this.endsAt,
    required this.serverNow,
    required this.totalSeconds,
  });

  final int endsAt;
  final int serverNow;
  final int totalSeconds;

  @override
  State<GameTimer> createState() => _GameTimerState();
}

class _GameTimerState extends State<GameTimer> {
  Timer? _timer;
  late int _skew; // serverNow - reloj local, medido cuando llegó el estado

  @override
  void initState() {
    super.initState();
    _calibrate();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(GameTimer old) {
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
    final ms = widget.endsAt - (DateTime.now().millisecondsSinceEpoch + _skew);
    final total = widget.totalSeconds <= 0 ? 30 : widget.totalSeconds;
    final fraction = (ms / (total * 1000)).clamp(0.0, 1.0);
    final urgent = ms > 0 && ms <= 5000;
    final color = urgent ? Brand.punkMagenta : Brand.neonYellow;
    return PulseGlow(
      color: Brand.punkMagenta,
      active: urgent,
      scale: 0.05,
      period: const Duration(milliseconds: 500),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: Brand.neonBox(color),
        child: Row(
          children: [
            Countdown(
              endsAt: widget.endsAt,
              serverNow: widget.serverNow,
              style: TextStyle(
                fontFamily: Brand.fontHeading,
                fontWeight: FontWeight.w900,
                fontSize: 36,
                color: color,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 12,
                  color: color,
                  backgroundColor: Brand.interactive,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
