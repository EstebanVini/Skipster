import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';

/// Ajustes de sala. El backend solo los acepta al crear la sala (no hay evento para editarlos en el lobby).
class SettingsEditor extends StatelessWidget {
  const SettingsEditor({
    super.key,
    required this.settings,
    required this.onChanged,
  });

  final RoomSettings settings;
  final ValueChanged<RoomSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = settings;
    return Column(
      children: [
        _StepperRow(
          label: 'Cartas para ganar',
          value: s.targetTimelineLength,
          min: 2,
          max: 50,
          onChanged: (v) => onChanged(
            s.copyWith(
              targetTimelineLength: v,
              initialCards: math.min(s.initialCards, v - 1),
            ),
          ),
        ),
        _StepperRow(
          label: 'Segundos por turno',
          value: s.turnTimerSeconds,
          min: 10,
          max: 300,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(turnTimerSeconds: v)),
        ),
        _StepperRow(
          label: 'Cartas iniciales',
          value: s.initialCards,
          min: 0,
          max: math.min(3, s.targetTimelineLength - 1),
          onChanged: (v) => onChanged(s.copyWith(initialCards: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bono de álbum con "Parcial"'),
          value: s.bonusOnPartial,
          onChanged: (v) => onChanged(s.copyWith(bonusOnPartial: v)),
        ),
        const Divider(),
        _StepperRow(
          label: 'Puntos: acierto (Sí)',
          value: s.pointsExact,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsExact: v)),
        ),
        _StepperRow(
          label: 'Puntos: Parcial',
          value: s.pointsPartial,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsPartial: v)),
        ),
        _StepperRow(
          label: 'Puntos: solo línea del tiempo',
          value: s.pointsTimelineOnly,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsTimelineOnly: v)),
        ),
        _StepperRow(
          label: 'Penalización por Skip',
          value: s.pointsSkipPenalty,
          min: -1000,
          max: 0,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsSkipPenalty: v)),
        ),
        _StepperRow(
          label: 'Puntos: bono acertado',
          value: s.pointsBonusWin,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsBonusWin: v)),
        ),
        _StepperRow(
          label: 'Puntos: bono fallado',
          value: s.pointsBonusFail,
          min: -1000,
          max: 0,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsBonusFail: v)),
        ),
      ],
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          tooltip: 'Menos',
          onPressed: value > min
              ? () => onChanged(math.max(value - step, min))
              : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 44,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'Más',
          onPressed: value < max
              ? () => onChanged(math.min(value + step, max))
              : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
