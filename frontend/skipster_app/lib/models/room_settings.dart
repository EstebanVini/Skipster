/// Ajustes de sala (backend `settingsSchema`). Todos obligatorios al parsear.
final class RoomSettings {
  const RoomSettings({
    this.targetTimelineLength = 10,
    this.turnTimerSeconds = 30,
    this.initialCards = 0,
    this.bonusOnPartial = false,
    this.pointsExact = 100,
    this.pointsPartial = 50,
    this.pointsSkipPenalty = -25,
    this.pointsBonusWin = 50,
    this.pointsBonusFail = -25,
    this.pointsStealWin = 50,
    this.pointsStealFail = -25,
  });

  final int targetTimelineLength;
  final int turnTimerSeconds;
  final int initialCards;
  final bool bonusOnPartial;
  final int pointsExact;
  final int pointsPartial;
  final int pointsSkipPenalty;
  final int pointsBonusWin;
  final int pointsBonusFail;
  final int pointsStealWin;
  final int pointsStealFail;

  factory RoomSettings.fromJson(Object? json) => switch (json) {
    {
      'targetTimelineLength': int targetTimelineLength,
      'turnTimerSeconds': int turnTimerSeconds,
      'initialCards': int initialCards,
      'bonusOnPartial': bool bonusOnPartial,
      'pointsExact': int pointsExact,
      'pointsPartial': int pointsPartial,
      'pointsSkipPenalty': int pointsSkipPenalty,
      'pointsBonusWin': int pointsBonusWin,
      'pointsBonusFail': int pointsBonusFail,
      'pointsStealWin': int pointsStealWin,
      'pointsStealFail': int pointsStealFail,
    } =>
      RoomSettings(
        targetTimelineLength: targetTimelineLength,
        turnTimerSeconds: turnTimerSeconds,
        initialCards: initialCards,
        bonusOnPartial: bonusOnPartial,
        pointsExact: pointsExact,
        pointsPartial: pointsPartial,
        pointsSkipPenalty: pointsSkipPenalty,
        pointsBonusWin: pointsBonusWin,
        pointsBonusFail: pointsBonusFail,
        pointsStealWin: pointsStealWin,
        pointsStealFail: pointsStealFail,
      ),
    _ => throw FormatException('Invalid settings', json),
  };

  Map<String, Object> toJson() => {
    'targetTimelineLength': targetTimelineLength,
    'turnTimerSeconds': turnTimerSeconds,
    'initialCards': initialCards,
    'bonusOnPartial': bonusOnPartial,
    'pointsExact': pointsExact,
    'pointsPartial': pointsPartial,
    'pointsSkipPenalty': pointsSkipPenalty,
    'pointsBonusWin': pointsBonusWin,
    'pointsBonusFail': pointsBonusFail,
    'pointsStealWin': pointsStealWin,
    'pointsStealFail': pointsStealFail,
  };

  RoomSettings copyWith({
    int? targetTimelineLength,
    int? turnTimerSeconds,
    int? initialCards,
    bool? bonusOnPartial,
    int? pointsExact,
    int? pointsPartial,
    int? pointsSkipPenalty,
    int? pointsBonusWin,
    int? pointsBonusFail,
    int? pointsStealWin,
    int? pointsStealFail,
  }) => RoomSettings(
    targetTimelineLength: targetTimelineLength ?? this.targetTimelineLength,
    turnTimerSeconds: turnTimerSeconds ?? this.turnTimerSeconds,
    initialCards: initialCards ?? this.initialCards,
    bonusOnPartial: bonusOnPartial ?? this.bonusOnPartial,
    pointsExact: pointsExact ?? this.pointsExact,
    pointsPartial: pointsPartial ?? this.pointsPartial,
    pointsSkipPenalty: pointsSkipPenalty ?? this.pointsSkipPenalty,
    pointsBonusWin: pointsBonusWin ?? this.pointsBonusWin,
    pointsBonusFail: pointsBonusFail ?? this.pointsBonusFail,
    pointsStealWin: pointsStealWin ?? this.pointsStealWin,
    pointsStealFail: pointsStealFail ?? this.pointsStealFail,
  );
}
