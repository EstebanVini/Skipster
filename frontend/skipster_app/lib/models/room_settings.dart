/// Ajustes de sala (backend `settingsSchema`). Todos obligatorios al parsear.
final class RoomSettings {
  const RoomSettings({
    this.targetTimelineLength = 10,
    this.turnTimerSeconds = 30,
    this.initialCards = 1,
    this.bonusOnPartial = false,
    this.pointsExact = 100,
    this.pointsPartial = 50,
    this.pointsTimelineOnly = 25,
    this.pointsSkipPenalty = -25,
    this.pointsBonusWin = 50,
    this.pointsBonusFail = -25,
  });

  final int targetTimelineLength;
  final int turnTimerSeconds;
  final int initialCards;
  final bool bonusOnPartial;
  final int pointsExact;
  final int pointsPartial;
  final int pointsTimelineOnly;
  final int pointsSkipPenalty;
  final int pointsBonusWin;
  final int pointsBonusFail;

  factory RoomSettings.fromJson(Object? json) => switch (json) {
    {
      'targetTimelineLength': int targetTimelineLength,
      'turnTimerSeconds': int turnTimerSeconds,
      'initialCards': int initialCards,
      'bonusOnPartial': bool bonusOnPartial,
      'pointsExact': int pointsExact,
      'pointsPartial': int pointsPartial,
      'pointsTimelineOnly': int pointsTimelineOnly,
      'pointsSkipPenalty': int pointsSkipPenalty,
      'pointsBonusWin': int pointsBonusWin,
      'pointsBonusFail': int pointsBonusFail,
    } =>
      RoomSettings(
        targetTimelineLength: targetTimelineLength,
        turnTimerSeconds: turnTimerSeconds,
        initialCards: initialCards,
        bonusOnPartial: bonusOnPartial,
        pointsExact: pointsExact,
        pointsPartial: pointsPartial,
        pointsTimelineOnly: pointsTimelineOnly,
        pointsSkipPenalty: pointsSkipPenalty,
        pointsBonusWin: pointsBonusWin,
        pointsBonusFail: pointsBonusFail,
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
    'pointsTimelineOnly': pointsTimelineOnly,
    'pointsSkipPenalty': pointsSkipPenalty,
    'pointsBonusWin': pointsBonusWin,
    'pointsBonusFail': pointsBonusFail,
  };

  RoomSettings copyWith({
    int? targetTimelineLength,
    int? turnTimerSeconds,
    int? initialCards,
    bool? bonusOnPartial,
    int? pointsExact,
    int? pointsPartial,
    int? pointsTimelineOnly,
    int? pointsSkipPenalty,
    int? pointsBonusWin,
    int? pointsBonusFail,
  }) => RoomSettings(
    targetTimelineLength: targetTimelineLength ?? this.targetTimelineLength,
    turnTimerSeconds: turnTimerSeconds ?? this.turnTimerSeconds,
    initialCards: initialCards ?? this.initialCards,
    bonusOnPartial: bonusOnPartial ?? this.bonusOnPartial,
    pointsExact: pointsExact ?? this.pointsExact,
    pointsPartial: pointsPartial ?? this.pointsPartial,
    pointsTimelineOnly: pointsTimelineOnly ?? this.pointsTimelineOnly,
    pointsSkipPenalty: pointsSkipPenalty ?? this.pointsSkipPenalty,
    pointsBonusWin: pointsBonusWin ?? this.pointsBonusWin,
    pointsBonusFail: pointsBonusFail ?? this.pointsBonusFail,
  );
}
