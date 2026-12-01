/// Carta de la línea del tiempo (siempre revelada). Durante el bono el backend
/// vacía `spotifyId` y anula álbum/portada de la carta activa.
final class TimelineCard {
  const TimelineCard({
    required this.spotifyId,
    required this.title,
    required this.artist,
    required this.album,
    required this.releaseYear,
    required this.coverUrl,
  });

  final String spotifyId;
  final String title;
  final String artist;
  final String? album;
  final int releaseYear;
  final String? coverUrl;

  factory TimelineCard.fromJson(Object? json) => switch (json) {
    {
      'spotifyId': String spotifyId,
      'title': String title,
      'artist': String artist,
      'album': String? album,
      'releaseYear': int releaseYear,
      'coverUrl': String? coverUrl,
    } =>
      TimelineCard(
        spotifyId: spotifyId,
        title: title,
        artist: artist,
        album: album,
        releaseYear: releaseYear,
        coverUrl: coverUrl,
      ),
    _ => throw FormatException('Invalid timeline card', json),
  };
}

/// Canción del turno. Es lo único que la UI de equipo puede leer de la canción
/// en curso, y el backend solo la envía en `TURN_SUMMARY`/`GAME_OVER`.
final class TrackInfo {
  const TrackInfo({
    required this.spotifyId,
    required this.title,
    required this.artist,
    required this.album,
    required this.releaseYear,
    required this.coverUrl,
    required this.sourcePlaylistOwner,
  });

  final String spotifyId;
  final String title;
  final String artist;
  final String? album;
  final int releaseYear;
  final String? coverUrl;
  final String? sourcePlaylistOwner;

  factory TrackInfo.fromJson(Object? json) => switch (json) {
    {
      'spotifyId': String spotifyId,
      'title': String title,
      'artist': String artist,
      'album': String? album,
      'releaseYear': int releaseYear,
      'coverUrl': String? coverUrl,
      'sourcePlaylistOwner': String? sourcePlaylistOwner,
    } =>
      TrackInfo(
        spotifyId: spotifyId,
        title: title,
        artist: artist,
        album: album,
        releaseYear: releaseYear,
        coverUrl: coverUrl,
        sourcePlaylistOwner: sourcePlaylistOwner,
      ),
    _ => throw FormatException('Invalid track', json),
  };
}
