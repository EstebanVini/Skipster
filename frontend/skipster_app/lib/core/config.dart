import 'package:flutter/foundation.dart';

/// Configuración en tiempo de compilación. Nunca contiene secretos:
/// el frontend solo conoce la URL pública del backend.
abstract final class AppConfig {
  /// `flutter run --dart-define=API_URL=https://api.ejemplo.com`
  static const apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://localhost:3001',
  );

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
