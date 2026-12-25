import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/shared/widgets/spotify_embed/spotify_embed_url.dart';

void main() {
  test('isPlaybackEnd: solo con position al final de duration (mapa o JSON)', () {
    Map<String, Object?> upd(num pos, num dur) => {
      'type': 'playback_update',
      'payload': {'position': pos, 'duration': dur, 'isPaused': false},
    };
    expect(isPlaybackEnd(upd(29713, 29713)), isTrue);
    expect(isPlaybackEnd(upd(29300, 29713)), isTrue); // último aviso a <500 ms
    expect(isPlaybackEnd(upd(28000, 29713)), isFalse);
    expect(isPlaybackEnd(upd(0, 0)), isFalse); // aún cargando
    expect(isPlaybackEnd({'type': 'ready'}), isFalse);
    expect(
      isPlaybackEnd(
        '{"type":"playback_update","payload":{"position":30000,"duration":30000}}',
      ),
      isTrue,
    );
    expect(isPlaybackEnd('no json'), isFalse);
    expect(spotifyEmbedUri('abc"><script>'), isNull);
  });
}
