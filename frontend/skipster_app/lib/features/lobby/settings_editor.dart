import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import '../../models/models.dart';
import '../../shared/widgets/motion.dart' show reduceMotion;

/// Editor completo de ajustes del lobby del host, en secciones plegables (móvil).
/// El estado visible sale de [settings] (lo que manda el servidor); cada cambio se
/// aplica de inmediato en local (para taps rápidos) y se envía como parcial con [onChange].
class SettingsEditor extends StatefulWidget {
  const SettingsEditor({
    super.key,
    required this.settings,
    required this.onChange,
  });

  final RoomSettings settings;
  final Future<void> Function(Map<String, Object> partial) onChange;

  @override
  State<SettingsEditor> createState() => _SettingsEditorState();
}

class _SettingsEditorState extends State<SettingsEditor> {
  late RoomSettings _s = widget.settings;

  @override
  void didUpdateWidget(SettingsEditor old) {
    super.didUpdateWidget(old);
    // El servidor manda: solo se pisa lo local cuando sus ajustes cambian.
    if (!mapEquals(old.settings.toJson(), widget.settings.toJson())) {
      _s = widget.settings;
    }
  }

  void _apply(RoomSettings next, Map<String, Object> partial) {
    setState(() => _s = next);
    widget.onChange(partial);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final trivia = s.gameMode == GameMode.trivia;
    final showPoints = s.winCondition != WinCondition.cards;
    final showCards = s.winCondition != WinCondition.points;

    Widget pts(
      String label,
      int value,
      int min,
      int max,
      RoomSettings Function(int) copy,
      String key,
    ) => StepperRow(
      label: label,
      value: value,
      min: min,
      max: max,
      step: 5,
      onChanged: (v) => _apply(copy(v), {key: v}),
    );

    return Column(
      children: [
        // Siempre visibles (fuera de las secciones plegadas): cambian cómo se juega la primera vez.
        SwitchListTile(
          key: const Key('guidedTour'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.school, color: Brand.neonYellow),
          title: const Text('Recorrido guiado'),
          subtitle: const Text(
            'En la primera ronda explica a todos qué hacer en cada paso.',
          ),
          value: s.guidedTour,
          onChanged: (v) =>
              _apply(s.copyWith(guidedTour: v), {'guidedTour': v}),
        ),
        SwitchListTile(
          key: const Key('passHost'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.phone_android, color: Brand.neonYellow),
          title: const Text('Pasar el host'),
          subtitle: const Text(
            'Sin host fijo: el celular del host pasa entre equipos y oculta la siguiente canción hasta que lo recibe alguien.',
          ),
          value: s.passHost,
          onChanged: (v) => _apply(s.copyWith(passHost: v), {'passHost': v}),
        ),
        const SizedBox(height: 8),
        _Section(
          title: 'Modo de juego',
          icon: Icons.sports_esports,
          children: [
            _Choice<GameMode>(
              label: 'Modo de juego',
              value: s.gameMode,
              options: const {
                GameMode.classic: 'Clásico',
                GameMode.trivia: 'Trivia',
              },
              onChanged: (v) =>
                  _apply(s.copyWith(gameMode: v), {'gameMode': v.wire}),
            ),
            if (trivia)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Trivia: sin turnos fijos, el primero en pulsar el botón rojo responde.',
                  style: TextStyle(color: Brand.textSecondary, fontSize: 12),
                ),
              ),
            const SizedBox(height: 12),
            _Choice<DeckMode>(
              label: 'Modo de mazo',
              value: trivia ? DeckMode.mixed : s.deckMode,
              options: const {
                DeckMode.mixed: 'Mezcladas',
                DeckMode.own: 'Propias',
                DeckMode.inverted: 'Invertidas',
              },
              onChanged: trivia
                  ? null
                  : (v) =>
                        _apply(s.copyWith(deckMode: v), {'deckMode': v.wire}),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                trivia ? 'En Trivia el mazo siempre es Mezcladas.' : 'Propias: solo canciones de tu equipo. Invertidas: solo de otros equipos.',
                style: const TextStyle(
                  color: Brand.textSecondary,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _Choice<WinCondition>(
              label: 'Condición de victoria',
              value: s.winCondition,
              options: const {
                WinCondition.both: 'Ambos',
                WinCondition.points: 'Solo puntos',
                WinCondition.cards: 'Solo cartas',
              },
              onChanged: (v) =>
                  _apply(s.copyWith(winCondition: v), {'winCondition': v.wire}),
            ),
          ],
        ),
        _Section(
          title: 'Objetivos y tiempo',
          icon: Icons.flag,
          children: [
            if (showPoints)
              StepperRow(
                label: 'Objetivo de puntos',
                value: s.targetPoints,
                min: 50,
                max: 100000,
                step: 50,
                onChanged: (v) =>
                    _apply(s.copyWith(targetPoints: v), {'targetPoints': v}),
              ),
            if (showCards)
              StepperRow(
                label: 'Objetivo de cartas',
                value: s.targetTimelineLength,
                min: 2,
                max: 50,
                onChanged: (v) {
                  final initial = math.min(s.initialCards, v - 1);
                  _apply(
                    s.copyWith(targetTimelineLength: v, initialCards: initial),
                    {
                      'targetTimelineLength': v,
                      if (initial != s.initialCards) 'initialCards': initial,
                    },
                  );
                },
              ),
            StepperRow(
              label: 'Segundos por turno',
              value: s.turnTimerSeconds,
              min: 10,
              max: 300,
              step: 5,
              onChanged: (v) => _apply(s.copyWith(turnTimerSeconds: v), {
                'turnTimerSeconds': v,
              }),
            ),
            StepperRow(
              label: 'Segundos para decidir el bono',
              value: s.bonusDecisionSeconds,
              min: 3,
              max: 60,
              onChanged: (v) => _apply(s.copyWith(bonusDecisionSeconds: v), {
                'bonusDecisionSeconds': v,
              }),
            ),
            StepperRow(
              label: 'Cartas iniciales',
              value: s.initialCards,
              min: 0,
              max: math.min(3, s.targetTimelineLength - 1),
              onChanged: (v) =>
                  _apply(s.copyWith(initialCards: v), {'initialCards': v}),
            ),
          ],
        ),
        _Section(
          title: 'Puntos',
          icon: Icons.stars,
          children: [
            pts(
              'Puntos: acierto (Sí)',
              s.pointsExact,
              0,
              1000,
              (v) => s.copyWith(pointsExact: v),
              'pointsExact',
            ),
            pts(
              'Puntos: Parcial',
              s.pointsPartial,
              0,
              1000,
              (v) => s.copyWith(pointsPartial: v),
              'pointsPartial',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bono de álbum con "Parcial"'),
              value: s.bonusOnPartial,
              onChanged: (v) =>
                  _apply(s.copyWith(bonusOnPartial: v), {'bonusOnPartial': v}),
            ),
            pts(
              'Penalización por Skip',
              s.pointsSkipPenalty,
              -1000,
              0,
              (v) => s.copyWith(pointsSkipPenalty: v),
              'pointsSkipPenalty',
            ),
            pts(
              'Puntos: bono acertado',
              s.pointsBonusWin,
              0,
              1000,
              (v) => s.copyWith(pointsBonusWin: v),
              'pointsBonusWin',
            ),
            pts(
              'Puntos: bono fallado',
              s.pointsBonusFail,
              -1000,
              0,
              (v) => s.copyWith(pointsBonusFail: v),
              'pointsBonusFail',
            ),
            pts(
              'Robo: puntos al ganar',
              s.pointsStealWin,
              0,
              1000,
              (v) => s.copyWith(pointsStealWin: v),
              'pointsStealWin',
            ),
            pts(
              'Robo: puntos al perder',
              s.pointsStealFail,
              -1000,
              0,
              (v) => s.copyWith(pointsStealFail: v),
              'pointsStealFail',
            ),
            if (trivia)
              pts(
                'Trivia: puntos al fallar',
                s.pointsTriviaFail,
                -1000,
                0,
                (v) => s.copyWith(pointsTriviaFail: v),
                'pointsTriviaFail',
              ),
          ],
        ),
      ],
    );
  }
}

/// Sección plegable con el estilo de tarjeta neón (cerrada por defecto).
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(color: Brand.border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          // Recuerda si el host la abrió aunque la lista del lobby se reconstruya (p. ej. entra un equipo).
          key: PageStorageKey('settings:$title'),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(icon, color: Brand.neonYellow),
          title: Text(title),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

/// Selector de opciones excluyentes con nombre accesible [label]. `onChanged == null` lo deshabilita.
class _Choice<T extends Enum> extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Semantics(
          container: true,
          label: label,
          value: options[value],
          enabled: onChanged != null,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in options.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: e.key == value,
                  onSelected: onChanged == null
                      ? null
                      : (_) => onChanged!(e.key),
                ),
            ],
          ),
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
        // El valor lleva el nombre del ajuste (p. ej. "Objetivo de puntos" = 1000).
        Semantics(
          label: label,
          value: '$value',
          excludeSemantics: true,
          child: Container(
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: Brand.canvas,
              borderRadius: BorderRadius.circular(Brand.radiusS),
              border: Border.all(color: Brand.border),
            ),
            // El número "salta" al cambiar.
            child: AnimatedSwitcher(
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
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
