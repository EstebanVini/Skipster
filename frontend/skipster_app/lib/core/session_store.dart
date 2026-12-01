import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum SessionRole { host, team }

/// Sesión guardada para poder recargar la página o reconectar sin perder el rol.
final class Session {
  const Session({
    required this.role,
    required this.roomCode,
    required this.token,
    this.teamId,
  });

  final SessionRole role;
  final String roomCode;

  /// `hostToken` (host) o `reconnectToken` (equipo).
  final String token;
  final String? teamId;

  Map<String, Object> toJson() => {
    'role': role.name,
    'roomCode': roomCode,
    'token': token,
    'teamId': ?teamId,
  };

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static Session? tryParse(String raw) {
    try {
      return switch (jsonDecode(raw)) {
        {
                  'role': String role,
                  'roomCode': String roomCode,
                  'token': String token,
                } &&
                final Map<String, dynamic> m
            when _uuid.hasMatch(token) =>
          Session(
            role: SessionRole.values.byName(role),
            roomCode: roomCode,
            token: token,
            teamId: m['teamId'] as String?,
          ),
        _ => null,
      };
    } on FormatException {
      return null;
    } on ArgumentError {
      return null; // byName con rol desconocido
    }
  }
}

/// Persistencia síncrona en lectura (las prefs se cargan una vez en `main`).
///
/// Una clave por (rol, sala): un host y un equipo de la misma sala pueden convivir en un navegador.
// ponytail: localStorage es compartido entre pestañas del mismo perfil, así que dos equipos en el mismo perfil se pisan; usar ventanas de incógnito o sessionStorage al escalar.
class SessionStore {
  SessionStore(this._prefs);

  final SharedPreferences _prefs;

  static String _key(SessionRole role, String roomCode) =>
      'session:${role.name}:$roomCode';

  Session? read(SessionRole role, String roomCode) {
    final raw = _prefs.getString(_key(role, roomCode));
    return raw == null ? null : Session.tryParse(raw);
  }

  Future<void> save(Session s) =>
      _prefs.setString(_key(s.role, s.roomCode), jsonEncode(s.toJson()));

  Future<void> clear(SessionRole role, String roomCode) =>
      _prefs.remove(_key(role, roomCode));
}
