import 'dart:async';

import 'package:skipster_app/core/socket_transport.dart';

/// Transporte en memoria: registra emisiones y responde acks configurables.
class FakeTransport implements SocketTransport {
  final emitted = <({String event, Object? data})>[];
  final _handlers = <String, void Function(Object?)>{};
  void Function()? _onConnect;
  void Function()? _onDisconnect;
  var connectCalls = 0;
  var _connected = false;

  /// Emisiones hechas sin conexión: socket.io las deja en buffer y las enviaría al reconectar.
  final buffered = <({String event, Object? data})>[];
  var disposed = false;

  /// Respuesta por evento; por defecto `{ok: true}`.
  final acks = <String, Object?>{};

  @override
  bool get isConnected => _connected;

  @override
  void onConnect(void Function() cb) => _onConnect = cb;

  @override
  void onDisconnect(void Function() cb) => _onDisconnect = cb;

  @override
  void on(String event, void Function(Object? data) cb) =>
      _handlers[event] = cb;

  @override
  Future<Object?> emitWithAck(String event, Object? data) async {
    if (!_connected) {
      buffered.add((event: event, data: data));
      return Completer<Object?>().future; // nunca responde
    }
    emitted.add((event: event, data: data));
    return acks[event] ?? {'ok': true};
  }

  @override
  void connect() => connectCalls++;

  @override
  void disconnect() {
    if (!_connected) return;
    _connected = false;
    _onDisconnect?.call();
  }

  @override
  void dispose() => disposed = true;

  // --- simulación del servidor ---
  void serverConnect() {
    _connected = true;
    _onConnect?.call();
  }

  void serverDisconnect() {
    _connected = false;
    _onDisconnect?.call();
  }

  void serverEmit(String event, Object? data) => _handlers[event]?.call(data);
}
