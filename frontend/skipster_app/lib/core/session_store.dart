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
    this.savedAt,
  });

  final SessionRole role;
  final String roomCode;

  /// `hostToken` (host) o `reconnectToken` (equipo).
  final String token;
  final String? teamId;

  /// Cuándo se guardó (epoch ms); sesiones viejas no se ofrecen para retomar.
  final int? savedAt;

  Map<String, Object> toJson() => {
    'role': role.name,
    'roomCode': roomCode,
    'token': token,
    'teamId': ?teamId,
    'savedAt': ?savedAt,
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
            savedAt: m['savedAt'] as int?,
          ),
        _ => null,
      };
    } on FormatException {
      return null;
    } on ArgumentError {
      return null; // byName con rol desconocido
    } on TypeError {
      return null; // teamId/savedAt con tipo inesperado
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

  Future<void> save(Session s) => _prefs.setString(
    _key(s.role, s.roomCode),
    jsonEncode(
      Session(
        role: s.role,
        roomCode: s.roomCode,
        token: s.token,
        teamId: s.teamId,
        savedAt: DateTime.now().millisecondsSinceEpoch,
      ).toJson(),
    ),
  );

  /// Las salas abandonadas se borran a las 24 h en el servidor; más allá no vale la pena ofrecerlas.
  static const _maxAge = Duration(hours: 24);

  /// Sesiones guardadas recientes (para volver a una partida tras cerrar la app), la más nueva primero.
  List<Session> all() {
    final minSavedAt = DateTime.now().subtract(_maxAge).millisecondsSinceEpoch;
    final sessions = [
      for (final k in _prefs.getKeys())
        if (k.startsWith('session:'))
          if (_prefs.get(k) case final String raw)
            if (Session.tryParse(raw) case final s?)
              // Sin savedAt = guardada antes de esta versión: se ofrece igual.
              if ((s.savedAt ?? minSavedAt) >= minSavedAt) s,
    ];
    return sessions..sort((a, b) => (b.savedAt ?? 0).compareTo(a.savedAt ?? 0));
  }

  Future<void> clear(SessionRole role, String roomCode) =>
      _prefs.remove(_key(role, roomCode));
}
