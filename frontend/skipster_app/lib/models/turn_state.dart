import 'cards.dart';
import 'match_status.dart';

/// Turno en curso. `timerEndsAt` es epoch en ms (reloj del servidor).
final class TurnState {
  const TurnState({
    required this.turnNumber,
    required this.activeTeamId,
    required this.skipUsed,
    required this.selectedSlotIndex,
    required this.timerEndsAt,
    required this.hostGrade,
    required this.timelineCorrect,
    required this.bonusAttempted,
    required this.bonusApproved,
    required this.stealerTeamId,
    required this.stealApproved,
    required this.stealSlotIndex,
    required this.stealTimelineCorrect,
    required this.track,
  });

  final int turnNumber;

  /// `null` en Trivia hasta que alguien pulsa el botón (buzz).
  final String? activeTeamId;
  final bool skipUsed;
  final int? selectedSlotIndex;
  final int? timerEndsAt;
  final Grade? hostGrade;
  final bool? timelineCorrect;
  final bool bonusAttempted;
  final bool? bonusApproved;
  final String? stealerTeamId;
  final bool? stealApproved;
  final int? stealSlotIndex;
  final bool? stealTimelineCorrect;
  final TrackInfo? track;

  /// `null` si no hay turno (LOBBY).
  static TurnState? fromJsonOrNull(Object? json) =>
      json == null ? null : TurnState.fromJson(json);

  factory TurnState.fromJson(Object? json) => switch (json) {
    {
      'turnNumber': int turnNumber,
      'activeTeamId': String? activeTeamId,
      'skipUsed': bool skipUsed,
      'selectedSlotIndex': int? selectedSlotIndex,
      'timerEndsAt': int? timerEndsAt,
      'hostGrade': Object? hostGrade,
      'timelineCorrect': bool? timelineCorrect,
      'bonusAttempted': bool bonusAttempted,
      'bonusApproved': bool? bonusApproved,
      'stealerTeamId': String? stealerTeamId,
      'stealApproved': bool? stealApproved,
      'stealSlotIndex': int? stealSlotIndex,
      'stealTimelineCorrect': bool? stealTimelineCorrect,
      'track': Object? track,
    } =>
      TurnState(
        turnNumber: turnNumber,
        activeTeamId: activeTeamId,
        skipUsed: skipUsed,
        selectedSlotIndex: selectedSlotIndex,
        timerEndsAt: timerEndsAt,
        hostGrade: Grade.parseOrNull(hostGrade),
        timelineCorrect: timelineCorrect,
        bonusAttempted: bonusAttempted,
        bonusApproved: bonusApproved,
        stealerTeamId: stealerTeamId,
        stealApproved: stealApproved,
        stealSlotIndex: stealSlotIndex,
        stealTimelineCorrect: stealTimelineCorrect,
        track: track == null ? null : TrackInfo.fromJson(track),
      ),
    _ => throw FormatException('Invalid turn', json),
  };
}
