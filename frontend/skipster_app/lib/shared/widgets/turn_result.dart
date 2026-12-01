import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import 'motion.dart';

/// Texto del resultado de un turno (para `TURN_SUMMARY`).
class TurnResult extends StatelessWidget {
  const TurnResult({super.key, required this.turn});

  final TurnState turn;

  @override
  Widget build(BuildContext context) {
    final lines = <String>[
      switch (turn.timelineCorrect) {
        true => 'Colocación correcta: la carta entra a la línea del tiempo',
        false => 'Colocación incorrecta: la canción se descarta',
        null => 'Sin colocación',
      },
      if (turn.timelineCorrect == true && turn.hostGrade != null)
        'Respuesta: ${switch (turn.hostGrade!) {
          Grade.yes => 'Sí',
          Grade.partial => 'Parcial',
          Grade.no => 'No',
        }}',
      if (turn.bonusAttempted)
        switch (turn.bonusApproved) {
          true => 'Bono de álbum acertado',
          false => 'Bono de álbum fallado',
          null => 'Bono de álbum sin calificar',
        },
    ];
    final column = Column(
      children: [
        for (final l in lines)
          Text(
            l,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
      ],
    );
    // Acierto: rayo neón; fallo: sacudida. Se reproduce una vez al aparecer el resumen.
    return switch (turn.timelineCorrect) {
      true => LightningFlash(child: column),
      false => Shake(playOnInit: true, child: column),
      null => column,
    };
  }
}
