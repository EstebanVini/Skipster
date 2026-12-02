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
  const RoomInfo({
    required this.roomCode,
    required this.joinable,
    required this.nextTeamName,
  });

  final String roomCode;
  final bool joinable;

  /// Nombre sugerido para el próximo equipo (`Equipo N`).
  final String nextTeamName;

  factory RoomInfo.fromJson(Object? json) => switch (json) {
    {
      'roomCode': String roomCode,
      'joinable': bool joinable,
      'nextTeamName': String nextTeamName,
    } =>
      RoomInfo(
        roomCode: roomCode,
        joinable: joinable,
        nextTeamName: nextTeamName,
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

/// Playlist de un jugador registrado (`GET /api/players`).
final class PlaylistRef {
  const PlaylistRef({
    required this.id,
    required this.name,
    required this.trackCount,
  });

  final String id;
  final String name;
  final int trackCount;

  factory PlaylistRef.fromJson(Object? json) => switch (json) {
    {'id': String id, 'name': String name, 'trackCount': int trackCount} =>
      PlaylistRef(id: id, name: name, trackCount: trackCount),
    _ => throw FormatException('Invalid playlist ref', json),
  };
}

/// Jugador registrado devuelto por la búsqueda.
final class RegisteredPlayer {
  const RegisteredPlayer({
    required this.id,
    required this.name,
    required this.playlists,
  });

  final String id;
  final String name;
  final List<PlaylistRef> playlists;

  factory RegisteredPlayer.fromJson(Object? json) => switch (json) {
    {'id': String id, 'name': String name, 'playlists': List<Object?> pls} =>
      RegisteredPlayer(
        id: id,
        name: name,
        playlists: pls.map(PlaylistRef.fromJson).toList(growable: false),
      ),
    _ => throw FormatException('Invalid registered player', json),
  };
}
