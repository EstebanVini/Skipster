/// Respuesta de `POST /api/rooms`. `inviteUrl` se ignora: el link se arma con el origen actual.
final class CreatedRoom {
  const CreatedRoom({required this.roomCode, required this.hostToken});

  final String roomCode;
  final String hostToken;

  factory CreatedRoom.fromJson(Object? json) => switch (json) {
    {'roomCode': String roomCode, 'hostToken': String hostToken} => CreatedRoom(
      roomCode: roomCode,
      hostToken: hostToken,
    ),
    _ => throw FormatException('Invalid created room', json),
  };
}

/// Respuesta de `GET /api/rooms/:roomCode`.
final class RoomInfo {
  const RoomInfo({required this.roomCode, required this.joinable});

  final String roomCode;
  final bool joinable;

  factory RoomInfo.fromJson(Object? json) => switch (json) {
    {'roomCode': String roomCode, 'joinable': bool joinable} => RoomInfo(
      roomCode: roomCode,
      joinable: joinable,
    ),
    _ => throw FormatException('Invalid room info', json),
  };
}

/// Respuesta de `POST /api/playlists/import`.
final class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.owner,
    required this.totalTracks,
    required this.playableTracks,
  });

  final String id;
  final String name;
  final String? owner;
  final int totalTracks;
  final int playableTracks;

  factory PlaylistSummary.fromJson(Object? json) => switch (json) {
    {
      'id': String id,
      'name': String name,
      'owner': String? owner,
      'totalTracks': int totalTracks,
      'playableTracks': int playableTracks,
    } =>
      PlaylistSummary(
        id: id,
        name: name,
        owner: owner,
        totalTracks: totalTracks,
        playableTracks: playableTracks,
      ),
    _ => throw FormatException('Invalid playlist summary', json),
  };
}
