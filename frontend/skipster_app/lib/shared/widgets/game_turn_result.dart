import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import 'motion.dart';

/// Resultado de un turno (`TURN_SUMMARY`): colocación, respuesta, bono y robo.
/// Acierto: rayo y confeti; fallo: sacudida.
class GameTurnResult extends StatelessWidget {
  const GameTurnResult({
    super.key,
    required this.turn,
    required this.teams,
    required this.settings,
  });

  final TurnState turn;
  final List<TeamInfo> teams;
  final RoomSettings settings;

  String? _stealerName() {
    for (final t in teams) {
      if (t.teamId == turn.stealerTeamId) return t.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final stealer = turn.stealerTeamId == null
        ? null
        : (_stealerName() ?? 'Otro equipo');
    final lines = <(String, Color)>[
      switch (turn.timelineCorrect) {
        true => (
          'Colocación correcta: la carta entra a la línea del tiempo',
          Brand.neonYellow,
        ),
        // Con No/tiempo vencido el motor deja timelineCorrect=false pero nunca hubo colocación.
        false when turn.selectedSlotIndex == null => (
          'Sin colocación: la canción se descarta',
          Brand.punkMagenta,
        ),
        false => (
          'Colocación incorrecta: la canción se descarta',
          Brand.punkMagenta,
        ),
        null => ('Sin colocación: la canción se descarta', Brand.punkMagenta),
      },
      if (turn.timelineCorrect == true && turn.hostGrade != null)
        (
          'Respuesta: ${switch (turn.hostGrade!) {
            Grade.yes => 'Sí',
            Grade.partial => 'Parcial',
            Grade.no => 'No',
          }}',
          Brand.white,
        ),
      if (turn.hostGrade == Grade.yes)
        ('¡Ganó 1 ficha de skip!', Brand.electricCyan),
      if (turn.bonusAttempted)
        switch (turn.bonusApproved) {
          true => ('Bono de álbum acertado', Brand.neonYellow),
          false => ('Bono de álbum fallado', Brand.punkMagenta),
          null => ('Bono de álbum sin calificar', Brand.white),
        },
      if (stealer != null)
        (
          '$stealer gastó 1 ficha de skip para robar'
              '${turn.stealApproved == true ? ' y ganó 1 de vuelta' : ''}',
          Brand.electricCyan,
        ),
      if (stealer != null)
        switch ((turn.stealApproved, turn.stealTimelineCorrect)) {
          (true, true) => (
            '$stealer robó y colocó bien: +${settings.pointsStealWin} pts y se lleva la carta',
            Brand.neonYellow,
          ),
          (true, false) => (
            '$stealer robó pero colocó mal: pierde la carta y '
                '${settings.pointsStealFail} pts',
            Brand.punkMagenta,
          ),
          (true, null) => (
            '$stealer robó la canción: +${settings.pointsStealWin} pts',
            Brand.neonYellow,
          ),
          (false, _) => (
            '$stealer falló el robo: ${settings.pointsStealFail} pts',
            Brand.punkMagenta,
          ),
          _ => ('$stealer intentó robar (sin calificar)', Brand.white),
        },
    ];
    final column = Column(
      children: [
        for (var i = 0; i < lines.length; i++)
          PopIn(
            delay: PopIn.stagger(i, stepMs: 120),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                lines[i].$1,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: lines[i].$2,
                ),
              ),
            ),
          ),
      ],
    );
    final won =
        turn.timelineCorrect == true ||
        (turn.stealApproved == true && turn.stealTimelineCorrect != false);
    final animated = turn.timelineCorrect == true
        ? LightningFlash(child: column)
        : won
        ? column
        : Shake(playOnInit: true, child: column);
    if (!won) return animated;
    return Stack(
      children: [
        animated,
        const Positioned.fill(child: ConfettiBurst(count: 40)),
      ],
    );
  }
}
