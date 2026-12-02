import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';

/// Ficha completa de una canción (host siempre; equipos solo en el resumen).
class TrackDetails extends StatelessWidget {
  const TrackDetails({super.key, required this.track});

  final TrackInfo track;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = track.coverUrl;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 88,
                height: 88,
                child: cover == null
                    ? const ColoredBox(
                        color: Colors.black26,
                        child: Icon(Icons.music_note, size: 40),
                      )
                    : Image.network(
                        cover,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: Colors.black26,
                          child: Icon(Icons.album, size: 40),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(track.title, style: theme.textTheme.titleMedium),
                  Text(track.artist),
                  Text('Álbum: ${track.album ?? 'Desconocido'}'),
                  Text('Año: ${track.releaseYear}'),
                  if (track.sourcePlaylistOwner != null)
                    Text('Playlist de: ${track.sourcePlaylistOwner}'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
