Map<String, Object?> settings() => {
  'gameMode': 'CLASSIC',
  'deckMode': 'MIXED',
  'winCondition': 'BOTH',
  'targetPoints': 1000,
  'pointsTriviaFail': -25,
  'targetTimelineLength': 10,
  'turnTimerSeconds': 30,
  'bonusDecisionSeconds': 10,
  'initialCards': 0,
  'bonusOnPartial': false,
  'pointsExact': 100,
  'pointsPartial': 50,
  'pointsSkipPenalty': -75,
  'pointsBonusWin': 50,
  'pointsBonusFail': -25,
  'pointsStealWin': 50,
  'guidedTour': false,
  'passHost': false,
  'pointsStealFail': -25,
};

Map<String, Object?> card({String id = 'abc', int year = 1999}) => {
  'spotifyId': id,
  'title': 'Song',
  'artist': 'Artist',
  'album': 'Album',
  'releaseYear': year,
  'coverUrl': null,
};

Map<String, Object?> team({
  String id = 't1',
  bool ready = true,
  int skips = 0,
}) => {
  'teamId': id,
  'name': 'Team $id',
  'connected': true,
  'isReady': ready,
  'score': 0,
  'skips': skips,
  'skipsUsed': 0,
  'players': [
    {
      'playerId': 'p1',
      'name': 'Ana',
      'playlistIds': ['37i9dQZF1DXcBWIGoYBM5M'],
    },
  ],
  'timeline': [card()],
};

Map<String, Object?> turn({Object? track}) => {
  'turnNumber': 1,
  'activeTeamId': 't1',
  'skipUsed': false,
  'selectedSlotIndex': null,
  'timerEndsAt': 1700000030000,
  'hostGrade': null,
  'timelineCorrect': null,
  'bonusAttempted': false,
  'bonusApproved': null,
  'stealerTeamId': null,
  'stealApproved': null,
  'stealSlotIndex': null,
  'stealTimelineCorrect': null,
  'track': track,
};

Map<String, Object?> base(
  String role, {
  String status = 'LOBBY',
  Object? currentTurn,
}) => {
  'role': role,
  'roomCode': 'SKP-1234',
  'status': status,
  'settings': settings(),
  'deckRemaining': 40,
  'winnerTeamIds': <String>[],
  'serverNow': 1700000000000,
  'teams': [team(), team(id: 't2', ready: false)],
  'currentTurn': currentTurn,
};

Map<String, Object?> track() => {...card(), 'sourcePlaylistOwner': 'Ana'};
