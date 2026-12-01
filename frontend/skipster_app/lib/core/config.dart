import 'package:flutter/foundation.dart';

/// Configuración en tiempo de compilación. Nunca contiene secretos:
/// el frontend solo conoce la URL pública del backend.
abstract final class AppConfig {
  static const _apiUrlEnv = String.fromEnvironment('API_URL');

  /// `flutter run --dart-define=API_URL=https://api.ejemplo.com`.
  /// Sin define: en web release usa el origen actual (el backend sirve la SPA); si no, localhost:3001.
  static final String apiUrl = resolveApiUrl(
    env: _apiUrlEnv,
    releaseWeb: kIsWeb && kReleaseMode,
    origin: kIsWeb ? Uri.base.origin : '',
  );

  // ponytail: función pura para poder probar la regla sin recompilar con dart-define.
  @visibleForTesting
  static String resolveApiUrl({
    required String env,
    required bool releaseWeb,
    required String origin,
  }) {
    if (env.isNotEmpty) return env;
    return releaseWeb ? origin : 'http://localhost:3001';
  }

  /// Origen público de la app (para el link de invitación). Vacío = origen actual en web.
  static const _publicUrl = String.fromEnvironment('PUBLIC_URL');

  // ponytail: en móvil nativo no hay origen web; se usa PUBLIC_URL o, en su defecto, API_URL (el backend sirve la SPA en prod).
  static String inviteUrl(String roomCode) {
    final base = _publicUrl.isNotEmpty
        ? _publicUrl
        : (kIsWeb ? Uri.base.origin : apiUrl);
    return '$base/join/$roomCode';
  }
}
