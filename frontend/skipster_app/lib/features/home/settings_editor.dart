import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';

/// Ajustes de sala al crearla (el tiempo por turno también se edita en el lobby del host).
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
        StepperRow(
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
        StepperRow(
          label: 'Segundos por turno',
          value: s.turnTimerSeconds,
          min: 10,
          max: 300,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(turnTimerSeconds: v)),
        ),
        StepperRow(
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
        StepperRow(
          label: 'Puntos: acierto (Sí)',
          value: s.pointsExact,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsExact: v)),
        ),
        StepperRow(
          label: 'Puntos: Parcial',
          value: s.pointsPartial,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsPartial: v)),
        ),
        StepperRow(
          label: 'Penalización por Skip',
          value: s.pointsSkipPenalty,
          min: -1000,
          max: 0,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsSkipPenalty: v)),
        ),
        StepperRow(
          label: 'Puntos: bono acertado',
          value: s.pointsBonusWin,
          min: 0,
          max: 1000,
          step: 5,
          onChanged: (v) => onChanged(s.copyWith(pointsBonusWin: v)),
        ),
        StepperRow(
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

class StepperRow extends StatelessWidget {
  const StepperRow({
    super.key,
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
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          tooltip: 'Menos',
          color: Brand.punkMagenta,
          onPressed: value > min
              ? () => onChanged(math.max(value - step, min))
              : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: Brand.canvas,
            borderRadius: BorderRadius.circular(Brand.radiusS),
            border: Border.all(color: Brand.border),
          ),
          // El número "salta" al cambiar.
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Text(
              '$value',
              key: ValueKey(value),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: Brand.neonYellow,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Más',
          color: Brand.electricCyan,
          onPressed: value < max
              ? () => onChanged(math.min(value + step, max))
              : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
