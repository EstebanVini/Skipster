import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'app_exception.dart';
import 'session_store.dart';
import 'socket_transport.dart';

/// Aviso no solicitado del servidor o fallo de (re)unión.
/// [endsSession] = la sesión guardada se borró y la pantalla debe salir de la sala.
final class SocketNotice {
  // Sin `const` a propósito: instancias const idénticas se canonicalizan y Riverpod
  // descartaría avisos repetidos (previous == next).
  SocketNotice(this.code, this.message, {this.endsSession = false});

  final String code;
  final String message;
  final bool endsSession;
}

sealed class Ack {
  const Ack();

  factory Ack.parse(Object? raw) {
    if (raw is Map<Object?, Object?>) {
      if (raw['ok'] == true) {
        return AckOk(
          teamId: switch (raw['teamId']) {
            final String v => v,
            _ => null,
          },
          reconnectToken: switch (raw['reconnectToken']) {
            final String v => v,
            _ => null,
          },
        );
      }
      if (raw case {'ok': false, 'code': String code, 'message': String msg}) {
        return AckError(code, msg);
      }
    }
    throw FormatException('Invalid ack', raw);
  }
}

final class AckOk extends Ack {
  const AckOk({this.teamId, this.reconnectToken});
  final String? teamId;
  final String? reconnectToken;
}

final class AckError extends Ack {
  const AckError(this.code, this.message);
  final String code;
  final String message;
}

/// Último valor + stream broadcast que lo reemite al primer oyente nuevo
/// (los providers de Riverpod pueden suscribirse después del primer evento).
class Latest<T> {
  Latest() {
    _ctrl = StreamController<T>.broadcast(
      onListen: () {
        final v = value;
        if (v != null) _ctrl.add(v);
      },
    );
  }

  late final StreamController<T> _ctrl;
  T? value;

  Stream<T> get stream => _ctrl.stream;

  void add(T v) {
    value = v;
    if (!_ctrl.isClosed) _ctrl.add(v);
  }

  Future<void> close() => _ctrl.close();
}

/// Conexión Socket.IO de una sala para un rol. Al (re)conectar vuelve a emitir el
/// join con el token guardado; las acciones solo salen cuando el join fue aceptado.
class SocketService {
  SocketService({
    required this.transport,
    required this.store,
    required this.role,
    required this.roomCode,
    this.ackTimeout = const Duration(seconds: 10),
    this.retryDelay = const Duration(seconds: 3),
  }) {
    transport
      ..onConnect(_onConnect)
      ..onDisconnect(_onDisconnect)
      ..on(
        role == SessionRole.host ? 'room:state_host' : 'room:state_team',
        _onState,
      )
      ..on('room:error', _onRoomError);
  }

  final SocketTransport transport;
  final SessionStore store;
  final SessionRole role;
  final String roomCode;
  final Duration ackTimeout;
  final Duration retryDelay;

  final state = Latest<RoomState>();

  /// `true` cuando el servidor aceptó nuestro join (no solo el transporte).
  final joined = Latest<bool>();

  /// `true` cuando otra pestaña tomó la sesión: este servicio queda en pausa hasta [resume].
  final replaced = Latest<bool>();
  final _notices = StreamController<SocketNotice>.broadcast();
  final _connects = StreamController<void>.broadcast();
  Stream<SocketNotice> get notices => _notices.stream;

  bool _joined = false;
  bool _stopped = false;
  Timer? _retry;
  var _attempts = 0;

  void connect() => transport.connect();

  void _onConnect() {
    if (!_connects.isClosed) _connects.add(null);
    unawaited(_join());
  }

  /// Retoma la sesión tras SESSION_REPLACED (la otra pestaña pasa a ser la desplazada).
  void resume() {
    _stopped = false;
    _attempts = 0;
    replaced.add(false);
    if (transport.isConnected) {
      unawaited(_join());
    } else {
      transport.connect();
    }
  }

  void _onDisconnect() {
    _setJoined(false);
  }

  void _setJoined(bool v) {
    _joined = v;
    joined.add(v);
  }

  Future<void> _join() async {
    final session = store.read(role, roomCode);
    if (session == null || _stopped) return; // equipo nuevo: lo une joinNewTeam
    final isHost = role == SessionRole.host;
    try {
      final ack = Ack.parse(
        await transport
            .emitWithAck(isHost ? 'room:join_host' : 'room:join_team', {
              'roomCode': roomCode,
              if (isHost)
                'hostToken': session.token
              else
                'reconnectToken': session.token,
            })
            .timeout(ackTimeout),
      );
      switch (ack) {
        case AckOk():
          _attempts = 0;
          _setJoined(true);
        case AckError(:final code, :final message):
          if (_isFatalJoinError(code)) {
            await _endSession(code, message);
          } else {
            _notify(SocketNotice(code, message));
            _scheduleRetry();
          }
      }
    } on TimeoutException {
      _notify(
        SocketNotice('TIMEOUT', 'El servidor no respondió, reintentando…'),
      );
      _scheduleRetry();
    } on FormatException catch (e) {
      debugPrint('Bad join ack: $e');
      _notify(
        SocketNotice('BAD_RESPONSE', 'Respuesta inesperada del servidor'),
      );
      _scheduleRetry();
    } on Object catch (e, st) {
      // _join corre con unawaited: cualquier otro fallo se perdería en silencio.
      debugPrint('Join failed: $e\n$st');
      _notify(
        SocketNotice('JOIN_FAILED', 'No se pudo unir a la sala, reintentando…'),
      );
      _scheduleRetry();
    }
  }

  static bool _isFatalJoinError(String code) => const {
    'INVALID_TOKEN',
    'UNAUTHORIZED',
    'ROOM_NOT_FOUND',
    'INVALID_INPUT',
  }.contains(code);

  void _scheduleRetry() {
    _retry?.cancel();
    // Backoff exponencial con tope (x16) para no martillear al servidor (RATE_LIMITED).
    final factor = 1 << (_attempts < 4 ? _attempts : 4);
    _attempts++;
    _retry = Timer(retryDelay * factor, () {
      if (!_stopped && !_joined) unawaited(_join());
    });
  }

  Future<void> _endSession(String code, String message) async {
    _stopped = true;
    _retry?.cancel();
    try {
      await store.clear(role, roomCode);
    } finally {
      // Aunque falle el borrado, la UI debe enterarse y el socket cerrarse.
      _notify(SocketNotice(code, message, endsSession: true));
      transport.disconnect();
    }
  }

  void _onState(Object? data) {
    try {
      state.add(
        role == SessionRole.host
            ? HostState.fromJson(data)
            : TeamState.fromJson(data),
      );
    } on FormatException catch (e) {
      debugPrint('Bad room state: $e');
      _notify(
        SocketNotice(
          'BAD_STATE',
          'Estado de sala inválido recibido del servidor',
        ),
      );
    }
  }

  void _onRoomError(Object? data) {
    final (code, message) = switch (data) {
      {'code': String code, 'message': String message} => (code, message),
      _ => ('UNKNOWN', 'Error desconocido del servidor'),
    };
    switch (code) {
      case 'KICKED':
        unawaited(_endSession(code, message));
      case 'ROOM_CANCELLED':
        unawaited(_endSession(code, message)); // host o inactividad
      case 'SESSION_REPLACED':
        // El servidor corta el socket: no re-unirse o dos pestañas se expulsarían en bucle.
        // La sesión guardada se conserva: pertenece a la otra pestaña.
        _stopped = true;
        _retry?.cancel();
        replaced.add(true);
        _notify(SocketNotice(code, message));
      default:
        _notify(SocketNotice(code, message));
    }
  }

  void _notify(SocketNotice n) {
    if (!_notices.isClosed) _notices.add(n);
  }

  /// Une un equipo nuevo por nombre y guarda la sesión. Lanza [AppException] si falla.
  Future<void> joinNewTeam([String? teamName]) async {
    assert(role == SessionRole.team);
    await _waitConnected();
    final ack = await _emit('room:join_team', {
      'roomCode': roomCode,
      'teamName': ?teamName,
    });
    final (teamId, token) = switch (ack) {
      AckOk(teamId: final String id, reconnectToken: final String t) => (id, t),
      _ => throw const AppException(
        'BAD_RESPONSE',
        'Respuesta inesperada del servidor',
      ),
    };
    await store.save(
      Session(role: role, roomCode: roomCode, token: token, teamId: teamId),
    );
    _setJoined(true);
  }

  /// Emite una acción de juego/lobby y espera su ack. Lanza [AppException] si falla.
  Future<void> send(
    String event, [
    Map<String, Object?> data = const {},
  ]) async {
    if (!_joined) {
      throw const AppException(
        'NOT_CONNECTED',
        'Sin conexión con la sala, reintentando…',
      );
    }
    await _emit(event, {'roomCode': roomCode, ...data});
  }

  /// Edita ajustes (solo host, solo en LOBBY). Acepta un parcial como Map
  /// (p. ej. `{'targetPoints': 500}`) o un [RoomSettings] completo.
  Future<void> updateSettings(Object settings) => send('host:update_settings', {
    'settings': switch (settings) {
      RoomSettings() => settings.toJson(),
      Map<String, Object>() => settings,
      _ => throw ArgumentError('settings must be RoomSettings or Map'),
    },
  });

  /// Atajo: segundos por turno.
  Future<void> updateTurnTimer(int seconds) =>
      updateSettings({'turnTimerSeconds': seconds});

  /// Elige hueco de la línea del tiempo (turno activo o ladrón en STEAL_PLACEMENT).
  Future<void> selectSlot(int slotIndex) =>
      send('team:select_slot', {'slotIndex': slotIndex});

  /// Botón rojo de Trivia (`team:buzz`).
  Future<void> buzz() => send('team:buzz');

  /// Equipo no activo intenta robar (`team:steal`); el primero en llegar gana.
  Future<void> steal() => send('team:steal');

  /// El host aprueba o rechaza el robo (`host:grade_steal`).
  Future<void> gradeSteal(bool approved) =>
      send('host:grade_steal', {'approved': approved});

  /// Cancela la sala o la partida en curso (solo host).
  Future<void> cancelRoom() => send('host:cancel_room');

  /// No emite con el transporte caído: socket.io lo dejaría en buffer y se enviaría
  /// al reconectar aunque ya hayamos dado TIMEOUT (equipo huérfano).
  Future<void> _waitConnected() async {
    if (transport.isConnected) return;
    try {
      await _connects.stream.first.timeout(ackTimeout);
    } on TimeoutException {
      throw const AppException(
        'TIMEOUT',
        'No se pudo conectar con el servidor',
      );
    }
  }

  Future<AckOk> _emit(String event, Map<String, Object?> payload) async {
    if (!transport.isConnected) {
      throw const AppException(
        'NOT_CONNECTED',
        'Sin conexión con la sala, reintentando…',
      );
    }
    try {
      final ack = Ack.parse(
        await transport.emitWithAck(event, payload).timeout(ackTimeout),
      );
      return switch (ack) {
        AckOk() => ack,
        AckError(:final code, :final message) => throw AppException(
          code,
          message,
        ),
      };
    } on TimeoutException {
      throw const AppException(
        'TIMEOUT',
        'No se pudo conectar con el servidor',
      );
    } on FormatException {
      throw const AppException(
        'BAD_RESPONSE',
        'Respuesta inesperada del servidor',
      );
    }
  }

  void dispose() {
    _stopped = true;
    _retry?.cancel();
    transport.dispose();
    unawaited(state.close());
    unawaited(joined.close());
    unawaited(replaced.close());
    unawaited(_connects.close());
    unawaited(_notices.close());
  }
}

/// Firma de [SocketService.send]; las pantallas de juego la reciben para poder probarse sin socket.
typedef SendEvent = Future<void> Function(
  String event, [
  Map<String, Object?> data,
]);
