import 'match_status.dart';
import 'room_settings.dart';
import 'team_info.dart';
import 'turn_state.dart';

/// Campos comunes de `room:state_host` y `room:state_team`. Son tipos
/// distintos a propósito: la UI de equipo nunca puede pedir datos de host.
sealed class RoomState {
  const RoomState({
    required this.roomCode,
    required this.status,
    required this.settings,
    required this.deckRemaining,
    required this.winnerTeamIds,
    required this.serverNow,
    required this.teams,
    required this.currentTurn,
  });

  final String roomCode;
  final MatchStatus status;
  final RoomSettings settings;
  final int deckRemaining;
  final List<String> winnerTeamIds;

  /// Epoch ms del servidor al emitir el estado (para corregir el desfase del timer).
  final int serverNow;
  final List<TeamInfo> teams;
  final TurnState? currentTurn;
}

final class HostState extends RoomState {
  const HostState({
    required super.roomCode,
    required super.status,
    required super.settings,
    required super.deckRemaining,
    required super.winnerTeamIds,
    required super.serverNow,
    required super.teams,
    required super.currentTurn,
  });

  factory HostState.fromJson(Object? json) => switch (json) {
    {
      'role': 'host',
      'roomCode': String roomCode,
      'status': Object? status,
      'settings': Object? settings,
      'deckRemaining': int deckRemaining,
      'winnerTeamIds': List<Object?> winnerTeamIds,
      'serverNow': int serverNow,
      'teams': List<Object?> teams,
      'currentTurn': Object? currentTurn,
    } =>
      HostState(
        roomCode: roomCode,
        status: MatchStatus.parse(status),
        settings: RoomSettings.fromJson(settings),
        deckRemaining: deckRemaining,
        winnerTeamIds: _strings(winnerTeamIds),
        serverNow: serverNow,
        teams: teams.map(TeamInfo.fromJson).toList(growable: false),
        currentTurn: TurnState.fromJsonOrNull(currentTurn),
      ),
    _ => throw FormatException('Invalid host state', json),
  };
}

final class TeamState extends RoomState {
  const TeamState({
    required this.myTeamId,
    required super.roomCode,
    required super.status,
    required super.settings,
    required super.deckRemaining,
    required super.winnerTeamIds,
    required super.serverNow,
    required super.teams,
    required super.currentTurn,
  });

  final String myTeamId;

  /// Mi equipo; `null` si el servidor ya no lo lista (p. ej. expulsado).
  TeamInfo? get me {
    for (final t in teams) {
      if (t.teamId == myTeamId) return t;
    }
    return null;
  }

  factory TeamState.fromJson(Object? json) => switch (json) {
    {
      'role': 'team',
      'myTeamId': String myTeamId,
      'roomCode': String roomCode,
      'status': Object? status,
      'settings': Object? settings,
      'deckRemaining': int deckRemaining,
      'winnerTeamIds': List<Object?> winnerTeamIds,
      'serverNow': int serverNow,
      'teams': List<Object?> teams,
      'currentTurn': Object? currentTurn,
    } =>
      TeamState(
        myTeamId: myTeamId,
        roomCode: roomCode,
        status: MatchStatus.parse(status),
        settings: RoomSettings.fromJson(settings),
        deckRemaining: deckRemaining,
        winnerTeamIds: _strings(winnerTeamIds),
        serverNow: serverNow,
        teams: teams.map(TeamInfo.fromJson).toList(growable: false),
        currentTurn: TurnState.fromJsonOrNull(currentTurn),
      ),
    _ => throw FormatException('Invalid team state', json),
  };
}

List<String> _strings(List<Object?> raw) => [
  for (final v in raw)
    v is String ? v : throw FormatException('Expected string', v),
];
