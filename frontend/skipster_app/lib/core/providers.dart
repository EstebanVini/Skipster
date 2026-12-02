import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import 'api_client.dart';
import 'config.dart';
import 'session_store.dart';
import 'socket_service.dart';
import 'socket_transport.dart';

/// Se sobrescribe en `main` con las prefs ya cargadas.
final sessionStoreProvider = Provider<SessionStore>(
  (ref) => throw UnimplementedError('sessionStoreProvider must be overridden'),
);

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

/// Fábrica del transporte (se sobrescribe en tests).
final socketTransportFactoryProvider = Provider<SocketTransport Function()>(
  (ref) =>
      () => IoTransport(AppConfig.apiUrl),
);

typedef RoomKey = (SessionRole role, String roomCode);

// ponytail: el servicio vive lo que la app (sin autoDispose) para que /join y /play compartan socket; liberar al salir de sala si se agregan más pantallas.
final socketServiceProvider = Provider.family<SocketService, RoomKey>((
  ref,
  key,
) {
  final service = SocketService(
    transport: ref.watch(socketTransportFactoryProvider)(),
    store: ref.watch(sessionStoreProvider),
    role: key.$1,
    roomCode: key.$2,
  )..connect();
  ref.onDispose(service.dispose);
  return service;
});

final roomStateProvider = StreamProvider.family<RoomState, RoomKey>(
  (ref, key) => ref.watch(socketServiceProvider(key)).state.stream,
);

/// `true` mientras el servidor tiene aceptado nuestro join.
final joinedProvider = StreamProvider.family<bool, RoomKey>(
  (ref, key) => ref.watch(socketServiceProvider(key)).joined.stream,
);

/// `true` si otra pestaña tomó la sesión (SESSION_REPLACED).
final replacedProvider = StreamProvider.family<bool, RoomKey>(
  (ref, key) => ref.watch(socketServiceProvider(key)).replaced.stream,
);

final noticesProvider = StreamProvider.family<SocketNotice, RoomKey>(
  (ref, key) => ref.watch(socketServiceProvider(key)).notices,
);

/// Resumen de una playlist por id (el backend responde desde caché tras la primera importación).
final playlistSummaryProvider = FutureProvider.autoDispose
    .family<PlaylistSummary, String>((ref, id) async {
      try {
        return await ref
            .watch(apiClientProvider)
            .importPlaylist('https://open.spotify.com/playlist/$id');
      } on Object catch (e) {
        debugPrint('Playlist summary $id failed: $e');
        rethrow;
      }
    });

/// Verifica que la sala exista y siga en LOBBY (pantalla de unirse).
final roomInfoProvider = FutureProvider.autoDispose.family<RoomInfo, String>(
  (ref, code) => ref.watch(apiClientProvider).getRoom(code),
);
