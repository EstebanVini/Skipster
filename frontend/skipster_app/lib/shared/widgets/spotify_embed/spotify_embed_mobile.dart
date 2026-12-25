import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'spotify_embed_url.dart';

/// Origen de la página contenedora. No es un dominio nuestro: la página no debe tener rutas relativas.
const _wrapperBase = 'https://skipster.local/';

/// El embed solo avisa del progreso (`postMessage`) a una página padre: se carga dentro de un iframe
/// y la página reenvía los mensajes de Spotify al canal `Skipster`.
String _wrapperHtml(Uri embed) =>
    '''
<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:transparent;overflow:hidden}</style></head><body>
<iframe src="$embed" allow="$spotifyEmbedAllow" style="border:0;width:100%;height:100%"></iframe>
<script>addEventListener('message',function(e){if(e.origin==='$spotifyEmbedOrigin')Skipster.postMessage(JSON.stringify(e.data));});</script>
</body></html>''';

/// Reproductor embebido de Spotify (Android/iOS): WebView con el embed dentro de una página contenedora.
class SpotifyEmbedPlayer extends StatefulWidget {
  const SpotifyEmbedPlayer({
    super.key,
    required this.spotifyId,
    this.height = 152,
    this.onEnded,
  });

  final String spotifyId;
  final double height;

  /// Se llama una vez cuando la canción llega al final (mensajes `playback_update` del embed).
  final VoidCallback? onEnded;

  @override
  State<SpotifyEmbedPlayer> createState() => _SpotifyEmbedPlayerState();
}

class _SpotifyEmbedPlayerState extends State<SpotifyEmbedPlayer> {
  WebViewController? _controller;
  bool _ended = false;

  void _onMessage(JavaScriptMessage m) {
    if (_ended || !isPlaybackEnd(m.message)) return;
    _ended = true;
    widget.onEnded?.call();
  }

  void _load(Uri? uri) {
    _ended = false;
    if (uri == null) {
      // Skip a una canción no reproducible: corta la anterior.
      _controller?.loadRequest(Uri.parse('about:blank'));
      return;
    }
    _controller?.loadHtmlString(_wrapperHtml(uri), baseUrl: _wrapperBase);
  }

  @override
  void initState() {
    super.initState();
    final uri = spotifyEmbedUri(widget.spotifyId);
    if (uri == null) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('Skipster', onMessageReceived: _onMessage)
      // Página principal: solo la contenedora (el canal `Skipster` queda ahí); el iframe, solo Spotify por https.
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final u = Uri.tryParse(r.url);
            final ok = r.isMainFrame
                ? r.url == 'about:blank' || r.url.startsWith(_wrapperBase)
                : u != null &&
                      u.scheme == 'https' &&
                      (u.host == 'spotify.com' ||
                          u.host.endsWith('.spotify.com'));
            return ok
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ),
      );
    _load(uri);
  }

  @override
  void didUpdateWidget(SpotifyEmbedPlayer old) {
    super.didUpdateWidget(old);
    if (old.spotifyId != widget.spotifyId) {
      _load(spotifyEmbedUri(widget.spotifyId));
    }
  }

  @override
  void dispose() {
    // Detiene el audio al cerrar el modal.
    _controller?.loadRequest(Uri.parse('about:blank'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return SizedBox(
      height: widget.height,
      child: controller == null
          ? const Center(child: Text('Canción no reproducible'))
          : WebViewWidget(controller: controller),
    );
  }
}
