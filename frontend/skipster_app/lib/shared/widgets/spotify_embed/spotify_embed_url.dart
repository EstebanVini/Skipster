import 'dart:convert';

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

/// Origen de los mensajes `postMessage` del embed.
const spotifyEmbedOrigin = 'https://open.spotify.com';

/// `true` si el mensaje del embed (`{type: playback_update, payload: {position, duration}}`)
/// indica que la canción (el preview de 30 s o la completa) llegó al final.
bool isPlaybackEnd(Object? data) {
  if (data is String) {
    try {
      data = jsonDecode(data);
    } on FormatException {
      return false;
    }
  }
  if (data is! Map || data['type'] != 'playback_update') return false;
  final p = data['payload'];
  if (p is! Map) return false;
  final (d, pos) = (p['duration'], p['position']);
  return d is num && pos is num && d > 0 && pos >= d - 500;
}
