enum GameMode {
  classic('CLASSIC'),
  trivia('TRIVIA');

  const GameMode(this.wire);
  final String wire;

  static GameMode parse(Object? v) => values.firstWhere(
    (e) => e.wire == v,
    orElse: () => throw FormatException('Unknown game mode', v),
  );
}

enum DeckMode {
  mixed('MIXED'),
  own('OWN'),
  inverted('INVERTED');

  const DeckMode(this.wire);
  final String wire;

  static DeckMode parse(Object? v) => values.firstWhere(
    (e) => e.wire == v,
    orElse: () => throw FormatException('Unknown deck mode', v),
  );
}

enum WinCondition {
  both('BOTH'),
  points('POINTS'),
  cards('CARDS');

  const WinCondition(this.wire);
  final String wire;

  static WinCondition parse(Object? v) => values.firstWhere(
    (e) => e.wire == v,
    orElse: () => throw FormatException('Unknown win condition', v),
  );
}

/// Ajustes de sala (backend `settingsSchema`). Todos obligatorios al parsear.
final class RoomSettings {
  const RoomSettings({
    this.gameMode = GameMode.classic,
    this.deckMode = DeckMode.mixed,
    this.winCondition = WinCondition.both,
    this.targetPoints = 1000,
    this.pointsStealCost = 25,
    this.pointsTriviaFail = -25,
    this.targetTimelineLength = 10,
    this.turnTimerSeconds = 30,
    this.bonusDecisionSeconds = 10,
    this.initialCards = 0,
    this.bonusOnPartial = false,
    this.pointsExact = 100,
    this.pointsPartial = 50,
    this.pointsSkipPenalty = -75,
    this.pointsBonusWin = 50,
    this.pointsBonusFail = -25,
    this.pointsStealWin = 50,
    this.pointsStealFail = -25,
  });

  final GameMode gameMode;
  final DeckMode deckMode;
  final WinCondition winCondition;
  final int targetPoints;
  final int pointsStealCost;
  final int pointsTriviaFail;
  final int targetTimelineLength;
  final int turnTimerSeconds;

  /// Segundos para decidir si se intenta el bono de álbum.
  final int bonusDecisionSeconds;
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
      'gameMode': Object? gameMode,
      'deckMode': Object? deckMode,
      'winCondition': Object? winCondition,
      'targetPoints': int targetPoints,
      'pointsStealCost': int pointsStealCost,
      'pointsTriviaFail': int pointsTriviaFail,
      'targetTimelineLength': int targetTimelineLength,
      'turnTimerSeconds': int turnTimerSeconds,
      'bonusDecisionSeconds': int bonusDecisionSeconds,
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
        gameMode: GameMode.parse(gameMode),
        deckMode: DeckMode.parse(deckMode),
        winCondition: WinCondition.parse(winCondition),
        targetPoints: targetPoints,
        pointsStealCost: pointsStealCost,
        pointsTriviaFail: pointsTriviaFail,
        targetTimelineLength: targetTimelineLength,
        turnTimerSeconds: turnTimerSeconds,
        bonusDecisionSeconds: bonusDecisionSeconds,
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
    'gameMode': gameMode.wire,
    'deckMode': deckMode.wire,
    'winCondition': winCondition.wire,
    'targetPoints': targetPoints,
    'pointsStealCost': pointsStealCost,
    'pointsTriviaFail': pointsTriviaFail,
    'targetTimelineLength': targetTimelineLength,
    'turnTimerSeconds': turnTimerSeconds,
    'bonusDecisionSeconds': bonusDecisionSeconds,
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
    GameMode? gameMode,
    DeckMode? deckMode,
    WinCondition? winCondition,
    int? targetPoints,
    int? pointsStealCost,
    int? pointsTriviaFail,
    int? targetTimelineLength,
    int? turnTimerSeconds,
    int? bonusDecisionSeconds,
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
    gameMode: gameMode ?? this.gameMode,
    deckMode: deckMode ?? this.deckMode,
    winCondition: winCondition ?? this.winCondition,
    targetPoints: targetPoints ?? this.targetPoints,
    pointsStealCost: pointsStealCost ?? this.pointsStealCost,
    pointsTriviaFail: pointsTriviaFail ?? this.pointsTriviaFail,
    targetTimelineLength: targetTimelineLength ?? this.targetTimelineLength,
    turnTimerSeconds: turnTimerSeconds ?? this.turnTimerSeconds,
    bonusDecisionSeconds: bonusDecisionSeconds ?? this.bonusDecisionSeconds,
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
