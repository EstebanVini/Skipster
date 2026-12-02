// Web usa HtmlElementView + <iframe>; móvil usa webview_flutter (maestro §8.2).
export 'spotify_embed_mobile.dart'
    if (dart.library.js_interop) 'spotify_embed_web.dart';
