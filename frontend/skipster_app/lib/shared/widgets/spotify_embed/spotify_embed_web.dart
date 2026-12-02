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
  });

  final String spotifyId;
  final double height;

  @override
  State<SpotifyEmbedPlayer> createState() => _SpotifyEmbedPlayerState();
}

class _SpotifyEmbedPlayerState extends State<SpotifyEmbedPlayer> {
  web.HTMLIFrameElement? _frame;
  String? _viewType;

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
  }

  @override
  void didUpdateWidget(SpotifyEmbedPlayer old) {
    super.didUpdateWidget(old);
    // Skip con el modal abierto: misma instancia, otra canción.
    final uri = spotifyEmbedUri(widget.spotifyId);
    if (old.spotifyId != widget.spotifyId && uri != null) {
      _frame?.src = uri.toString();
    }
  }

  @override
  void dispose() {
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
