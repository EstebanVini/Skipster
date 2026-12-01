import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

/// Costura mínima sobre `socket_io_client` para poder probar [SocketService] sin red.
abstract interface class SocketTransport {
  bool get isConnected;
  void onConnect(void Function() cb);
  void onDisconnect(void Function() cb);
  void on(String event, void Function(Object? data) cb);
  Future<Object?> emitWithAck(String event, Object? data);
  void connect();
  void disconnect();
  void dispose();
}

final class IoTransport implements SocketTransport {
  IoTransport(String url)
    : _socket = sio.io(
        url,
        // forceNew: cada servicio tiene su propio socket (si no, io() reutiliza el de la misma URL).
        // La reconexión automática de socket.io queda activa (backoff exponencial por defecto).
        sio.OptionBuilder()
            // Solo WebSocket: el long-polling por defecto agota el tiempo en Android (emulador).
            .setTransports(['websocket'])
            .disableAutoConnect()
            .enableForceNew()
            .build(),
      ) {
    // Sin esto los fallos de transporte (URL, TLS, cleartext) no dejan rastro.
    _socket
      ..onConnectError((Object? e) => debugPrint('socket connect_error: $e'))
      ..onError((Object? e) => debugPrint('socket error: $e'));
  }

  final sio.Socket _socket;

  @override
  bool get isConnected => _socket.connected;

  @override
  void onConnect(void Function() cb) => _socket.onConnect((_) => cb());

  @override
  void onDisconnect(void Function() cb) => _socket.onDisconnect((_) => cb());

  @override
  void on(String event, void Function(Object? data) cb) =>
      _socket.on(event, (Object? data) => cb(data));

  @override
  Future<Object?> emitWithAck(String event, Object? data) async =>
      (await _socket.emitWithAckAsync(event, data)) as Object?;

  @override
  void connect() => _socket.connect();

  @override
  void disconnect() => _socket.disconnect();

  @override
  void dispose() => _socket.dispose();
}
