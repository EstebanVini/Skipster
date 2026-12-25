import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'spotify_embed_url.dart';

int _instances = 0;

/// Reproductor embebido de Spotify (Flutter Web): un `<iframe>` dentro de un `HtmlElementView`.
/// Cada instancia registra su propio viewType y, al destruirse, vacía el iframe para que deje de sonar.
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
  web.HTMLIFrameElement? _frame;
  String? _viewType;
  bool _ended = false;
  late final JSFunction _listener = _onMessage.toJS;

  void _onMessage(web.MessageEvent e) {
    if (_ended || e.origin != spotifyEmbedOrigin) return;
    // Solo el iframe de esta instancia.
    final mine = (e.source as JSAny?).strictEquals(_frame?.contentWindow);
    if (!mine.toDart) return;
    if (!isPlaybackEnd(e.data.dartify())) return;
    _ended = true;
    widget.onEnded?.call();
  }

  @override
  void initState() {
    super.initState();
    final uri = spotifyEmbedUri(widget.spotifyId);
    if (uri == null) return;
    final viewType = 'spotify-embed-${_instances++}';
    final frame = web.document.createElement('iframe') as web.HTMLIFrameElement
      ..src = uri.toString()
      ..allow = spotifyEmbedAllow;
    frame.style
      ..border = 'none'
      ..width = '100%'
      ..height = '100%';
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) => frame);
    _frame = frame;
    _viewType = viewType;
    web.window.addEventListener('message', _listener);
  }

  @override
  void didUpdateWidget(SpotifyEmbedPlayer old) {
    super.didUpdateWidget(old);
    // Skip con el modal abierto: misma instancia, otra canción.
    final uri = spotifyEmbedUri(widget.spotifyId);
    if (old.spotifyId != widget.spotifyId) {
      _ended = false;
      // Id no reproducible: corta la anterior.
      _frame?.src = uri?.toString() ?? 'about:blank';
    }
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    _frame
      ?..src = 'about:blank'
      ..remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewType = _viewType;
    return SizedBox(
      height: widget.height,
      child: viewType == null
          ? const Center(child: Text('Canción no reproducible'))
          : HtmlElementView(viewType: viewType),
    );
  }
}
