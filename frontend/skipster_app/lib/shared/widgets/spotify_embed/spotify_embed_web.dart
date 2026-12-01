import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'spotify_embed_url.dart';

final _registered = <String>{};

/// Reproductor embebido de Spotify (Flutter Web): un `<iframe>` dentro de un `HtmlElementView`.
class SpotifyEmbedPlayer extends StatelessWidget {
  const SpotifyEmbedPlayer({
    super.key,
    required this.spotifyId,
    this.height = 152,
  });

  final String spotifyId;
  final double height;

  @override
  Widget build(BuildContext context) {
    final uri = spotifyEmbedUri(spotifyId);
    if (uri == null) {
      return SizedBox(
        height: height,
        child: const Center(child: Text('Canción no reproducible')),
      );
    }
    final viewType = 'spotify-embed-${uri.pathSegments.last}';
    if (_registered.add(viewType)) {
      ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
        final frame =
            web.document.createElement('iframe') as web.HTMLIFrameElement
              ..src = uri.toString()
              ..allow = spotifyEmbedAllow;
        frame.style
          ..border = 'none'
          ..width = '100%'
          ..height = '100%';
        return frame;
      });
    }
    return SizedBox(
      height: height,
      child: HtmlElementView(viewType: viewType),
    );
  }
}
