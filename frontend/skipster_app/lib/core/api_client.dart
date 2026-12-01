import 'package:dio/dio.dart';

import '../models/models.dart';
import 'app_exception.dart';
import 'config.dart';

/// Cliente REST. Traduce `{ error: { code, message } }` a [AppException].
class ApiClient {
  ApiClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiUrl,
              connectTimeout: const Duration(seconds: 10),
              // La importación puede tardar si la playlist no está en caché.
              receiveTimeout: const Duration(seconds: 60),
            ),
          );

  final Dio _dio;

  Future<CreatedRoom> createRoom([RoomSettings? settings]) => _request(
    () => _dio.post<Object?>(
      '/api/rooms',
      data: settings == null ? null : {'settings': settings.toJson()},
    ),
    CreatedRoom.fromJson,
  );

  Future<RoomInfo> getRoom(String roomCode) => _request(
    () => _dio.get<Object?>('/api/rooms/$roomCode'),
    RoomInfo.fromJson,
  );

  Future<List<RegisteredPlayer>> searchPlayers(String q) => _request(
    () => _dio.get<Object?>('/api/players', queryParameters: {'q': q}),
    (json) => switch (json) {
      List<Object?>() =>
        json.map(RegisteredPlayer.fromJson).toList(growable: false),
      _ => throw FormatException('Invalid players list', json),
    },
  );

  Future<PlaylistSummary> importPlaylist(String url) => _request(
    () => _dio.post<Object?>('/api/playlists/import', data: {'url': url}),
    PlaylistSummary.fromJson,
  );

  Future<T> _request<T>(
    Future<Response<Object?>> Function() call,
    T Function(Object?) parse,
  ) async {
    try {
      return parse((await call()).data);
    } on DioException catch (e) {
      throw _translate(e);
    } on FormatException {
      throw const AppException(
        'BAD_RESPONSE',
        'Respuesta inesperada del servidor',
      );
    }
  }

  AppException _translate(DioException e) {
    if (e.response?.data case {
      'error': {'code': String code, 'message': String message},
    }) {
      return AppException(code, message);
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => const AppException(
        'TIMEOUT',
        'El servidor tardó demasiado en responder',
      ),
      DioExceptionType.connectionError => const AppException(
        'NETWORK',
        'No se pudo conectar con el servidor',
      ),
      _ => AppException(
        'HTTP_${e.response?.statusCode ?? 'ERROR'}',
        'Error inesperado del servidor',
      ),
    };
  }
}
