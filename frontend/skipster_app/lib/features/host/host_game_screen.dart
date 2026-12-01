import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';

/// Placeholder de la Fase 4 (consola del Host): un texto por estado, sin lógica.
class HostGameScreen extends StatelessWidget {
  const HostGameScreen({super.key, required this.state});

  final HostState state;

  @override
  Widget build(BuildContext context) {
    final label = switch (state.status) {
      MatchStatus.lobby => 'Lobby',
      MatchStatus.turnAudioPlayback => 'Reproduciendo la canción',
      MatchStatus.turnGuessingTimer => 'Los equipos adivinan',
      MatchStatus.hostGrading => 'Califica la respuesta',
      MatchStatus.bonusDecision => 'El equipo decide el bono',
      MatchStatus.hostBonusGrading => 'Califica el bono',
      MatchStatus.turnSummary => 'Resumen del turno',
      MatchStatus.gameOver => 'Fin de la partida',
    };
    return Center(
      child: Text(
        '$label\n(consola del Host: Fase 4)',
        textAlign: TextAlign.center,
      ),
    );
  }
}
