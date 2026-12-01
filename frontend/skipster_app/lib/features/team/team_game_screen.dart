import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';

/// Placeholder de la Fase 4 (vista de partida del Equipo): un texto por estado, sin lógica.
class TeamGameScreen extends StatelessWidget {
  const TeamGameScreen({super.key, required this.state});

  final TeamState state;

  @override
  Widget build(BuildContext context) {
    final label = switch (state.status) {
      MatchStatus.lobby => 'Lobby',
      MatchStatus.turnAudioPlayback => 'Suena una canción misteriosa',
      MatchStatus.turnGuessingTimer => 'Elige dónde colocarla',
      MatchStatus.hostGrading => 'El host califica',
      MatchStatus.bonusDecision => 'Bono de álbum',
      MatchStatus.hostBonusGrading => 'El host califica el bono',
      MatchStatus.turnSummary => 'Resumen del turno',
      MatchStatus.gameOver => 'Fin de la partida',
    };
    return Center(
      child: Text(
        '$label\n(vista del equipo: Fase 4)',
        textAlign: TextAlign.center,
      ),
    );
  }
}
