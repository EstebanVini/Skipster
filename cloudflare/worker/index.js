export default {
  async fetch(request, env) {
    // 1. Validar que la petición venga de tu servidor
    const authKey = request.headers.get("X-Worker-Key");
    if (!authKey || authKey !== env.WORKER_SECRET) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }

    // 2. Obtener y validar el ID de la playlist (?id=...)
    const url = new URL(request.url);
    const playlistId = url.searchParams.get("id");

    if (!playlistId || !/^[a-zA-Z0-9]+$/.test(playlistId)) {
      return Response.json({ error: "Invalid or missing playlist id" }, { status: 400 });
    }

    try {
      // 3. Consultar el embed público de Spotify
      const spotifyRes = await fetch(
        `https://open.spotify.com/embed/playlist/${playlistId}`,
        {
          headers: {
            "User-Agent":
              "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
          },
        }
      );

      if (!spotifyRes.ok) {
        return Response.json(
          { error: "Spotify returned an error", status: spotifyRes.status },
          { status: 502 }
        );
      }

      // 4. Extraer solo el bloque JSON __NEXT_DATA__
      let nextDataRaw = "";
      const rewriter = new HTMLRewriter().on("script#__NEXT_DATA__", {
        text(chunk) {
          nextDataRaw += chunk.text;
        },
      });

      await rewriter.transform(spotifyRes).text();

      if (!nextDataRaw) {
        return Response.json({ error: "Could not find __NEXT_DATA__" }, { status: 502 });
      }

      const nextData = JSON.parse(nextDataRaw);
      const entity = nextData?.props?.pageProps?.state?.data?.entity;

      if (!entity || !Array.isArray(entity.trackList)) {
        return Response.json({ error: "Playlist data not found or private" }, { status: 404 });
      }

      // 5. Normalizar la respuesta para tu backend
      const tracks = entity.trackList.map((track) => ({
        title: track.title,
        artist: track.subtitle,
        duration_ms: track.duration,
        uri: track.uri,
        spotify_url: track.uri
          ? `https://open.spotify.com/track/${track.uri.split(":").pop()}`
          : null,
      }));

      return Response.json({
        id: playlistId,
        name: entity.name,
        owner: entity.subtitle || entity.owner?.name || null,
        total_returned: tracks.length,
        tracks,
      });
      
    } catch (err) {
      return Response.json(
        { error: "Internal error", details: err.message },
        { status: 500 }
      );
    }
  },
};export default {
  async fetch(request, env) {
    // 1. Validar que la petición venga de tu servidor
    const authKey = request.headers.get("X-Worker-Key");
    if (!authKey || authKey !== env.WORKER_SECRET) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }

    // 2. Obtener y validar el ID de la playlist (?id=...)
    const url = new URL(request.url);
    const playlistId = url.searchParams.get("id");

    if (!playlistId || !/^[a-zA-Z0-9]+$/.test(playlistId)) {
      return Response.json({ error: "Invalid or missing playlist id" }, { status: 400 });
    }

    try {
      // 3. Consultar el embed público de Spotify
      const spotifyRes = await fetch(
        `https://open.spotify.com/embed/playlist/${playlistId}`,
        {
          headers: {
            "User-Agent":
              "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
          },
        }
      );

      if (!spotifyRes.ok) {
        return Response.json(
          { error: "Spotify returned an error", status: spotifyRes.status },
          { status: 502 }
        );
      }

      // 4. Extraer solo el bloque JSON __NEXT_DATA__
      let nextDataRaw = "";
      const rewriter = new HTMLRewriter().on("script#__NEXT_DATA__", {
        text(chunk) {
          nextDataRaw += chunk.text;
        },
      });

      await rewriter.transform(spotifyRes).text();

      if (!nextDataRaw) {
        return Response.json({ error: "Could not find __NEXT_DATA__" }, { status: 502 });
      }

      const nextData = JSON.parse(nextDataRaw);
      const entity = nextData?.props?.pageProps?.state?.data?.entity;

      if (!entity || !Array.isArray(entity.trackList)) {
        return Response.json({ error: "Playlist data not found or private" }, { status: 404 });
      }

      // 5. Normalizar la respuesta para tu backend
      const tracks = entity.trackList.map((track) => ({
        title: track.title,
        artist: track.subtitle,
        duration_ms: track.duration,
        uri: track.uri,
        spotify_url: track.uri
          ? `https://open.spotify.com/track/${track.uri.split(":").pop()}`
          : null,
      }));

      return Response.json({
        id: playlistId,
        name: entity.name,
        owner: entity.subtitle || entity.owner?.name || null,
        total_returned: tracks.length,
        tracks,
      });
      
    } catch (err) {
      return Response.json(
        { error: "Internal error", details: err.message },
        { status: 500 }
      );
    }
  },
};