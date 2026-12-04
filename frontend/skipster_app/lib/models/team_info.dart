import 'cards.dart';

final class PlayerInfo {
  const PlayerInfo({
    required this.playerId,
    required this.name,
    required this.playlistIds,
  });

  final String playerId;
  final String name;
  final List<String> playlistIds;

  factory PlayerInfo.fromJson(Object? json) => switch (json) {
    {
      'playerId': String playerId,
      'name': String name,
      'playlistIds': List<Object?> playlistIds,
    } =>
      PlayerInfo(
        playerId: playerId,
        name: name,
        playlistIds: [
          for (final id in playlistIds)
            id is String
                ? id
                : throw FormatException('Invalid playlist id', id),
        ],
      ),
    _ => throw FormatException('Invalid player', json),
  };
}

/// Equipo tal como lo ve cualquier cliente (sin tokens ni socketId).
final class TeamInfo {
  const TeamInfo({
    required this.teamId,
    required this.name,
    required this.connected,
    required this.isReady,
    required this.score,
    required this.skips,
    required this.skipsUsed,
    required this.players,
    required this.timeline,
  });

  final String teamId;
  final String name;
  final bool connected;
  final bool isReady;
  final int score;

  /// Fichas de skip (consumen en vez de pagar penalización).
  final int skips;

  /// Fichas gastadas en la partida (skip o robo).
  final int skipsUsed;
  final List<PlayerInfo> players;
  final List<TimelineCard> timeline;

  factory TeamInfo.fromJson(Object? json) => switch (json) {
    {
      'teamId': String teamId,
      'name': String name,
      'connected': bool connected,
      'isReady': bool isReady,
      'score': int score,
      'skips': int skips,
      'skipsUsed': int skipsUsed,
      'players': List<Object?> players,
      'timeline': List<Object?> timeline,
    } =>
      TeamInfo(
        teamId: teamId,
        name: name,
        connected: connected,
        isReady: isReady,
        score: score,
        skips: skips,
        skipsUsed: skipsUsed,
        players: players.map(PlayerInfo.fromJson).toList(growable: false),
        timeline: timeline.map(TimelineCard.fromJson).toList(growable: false),
      ),
    _ => throw FormatException('Invalid team', json),
  };
}
