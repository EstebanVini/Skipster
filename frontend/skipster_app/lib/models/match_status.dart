/// Estados de la partida (backend `Status`). El parseo es exhaustivo: un valor
/// desconocido lanza [FormatException] en vez de caer en un estado por defecto.
enum MatchStatus {
  lobby,
  turnAudioPlayback,
  turnGuessingTimer,
  triviaBuzz,
  teamPlacement,
  bonusDecision,
  hostBonusGrading,
  stealWindow,
  hostStealGrading,
  stealPlacement,
  turnSummary,
  gameOver;

  static MatchStatus parse(Object? value) => switch (value) {
    'LOBBY' => lobby,
    'TURN_AUDIO_PLAYBACK' => turnAudioPlayback,
    'TURN_GUESSING_TIMER' => turnGuessingTimer,
    'TRIVIA_BUZZ' => triviaBuzz,
    'STEAL_PLACEMENT' => stealPlacement,
    'TEAM_PLACEMENT' => teamPlacement,
    'BONUS_DECISION' => bonusDecision,
    'HOST_BONUS_GRADING' => hostBonusGrading,
    'STEAL_WINDOW' => stealWindow,
    'HOST_STEAL_GRADING' => hostStealGrading,
    'TURN_SUMMARY' => turnSummary,
    'GAME_OVER' => gameOver,
    _ => throw FormatException('Unknown match status', value),
  };
}

/// Calificación del host (`YES` | `PARTIAL` | `NO`).
enum Grade {
  yes,
  partial,
  no;

  static Grade parse(Object? value) => switch (value) {
    'YES' => yes,
    'PARTIAL' => partial,
    'NO' => no,
    _ => throw FormatException('Unknown grade', value),
  };

  static Grade? parseOrNull(Object? value) =>
      value == null ? null : parse(value);
}
