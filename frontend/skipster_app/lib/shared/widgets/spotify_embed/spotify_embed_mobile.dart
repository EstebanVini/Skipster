import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'spotify_embed_url.dart';

/// Reproductor embebido de Spotify (Android/iOS): WebView con la misma URL del embed.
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
  WebViewController? _controller;

  @override
  void initState() {
    super.initState();
    final uri = spotifyEmbedUri(widget.spotifyId);
    if (uri != null) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        // Solo Spotify: un enlace dentro del embed no debe llevar el WebView a otro origen.
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (r) =>
                Uri.tryParse(r.url)?.host.endsWith('spotify.com') ?? false
                ? NavigationDecision.navigate
                : NavigationDecision.prevent,
          ),
        )
        ..loadRequest(uri);
    }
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
