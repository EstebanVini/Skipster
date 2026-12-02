/// Atributo `allow` del iframe (maestro §8.2).
const spotifyEmbedAllow =
    'autoplay; clipboard-write; encrypted-media; fullscreen; picture-in-picture';

final _idRe = RegExp(r'^[A-Za-z0-9]{1,64}$');

/// URL del embed para un id (`abc` o `spotify:track:abc`), o `null` si el id no es seguro
/// de interpolar en una URL (el id viene del servidor, pero no se confía a ciegas).
Uri? spotifyEmbedUri(String spotifyId) {
  final id = spotifyId.startsWith('spotify:track:')
      ? spotifyId.substring('spotify:track:'.length)
      : spotifyId;
  if (!_idRe.hasMatch(id)) return null;
  return Uri.https('open.spotify.com', '/embed/track/$id', {
    'utm_source': 'generator',
  });
}
