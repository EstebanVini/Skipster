import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/core/api_client.dart';
import 'package:skipster_app/core/app_exception.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final Object? body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

ApiClient _client(int status, Object? body) => ApiClient(
  dio: Dio(BaseOptions(baseUrl: 'http://x'))
    ..httpClientAdapter = _Adapter(status, body),
);

void main() {
  test('createRoom parsea la respuesta', () async {
    final room = await _client(201, {
      'roomCode': 'SKP-1234',
      'hostToken': 't',
      'inviteUrl': 'http://x/join/SKP-1234',
    }).createRoom();
    expect(room.roomCode, 'SKP-1234');
  });

  test('traduce { error: { code, message } } a AppException', () async {
    await expectLater(
      _client(404, {
        'error': {'code': 'ROOM_NOT_FOUND', 'message': 'La sala no existe'},
      }).getRoom('SKP-0000'),
      throwsA(
        isA<AppException>()
            .having((e) => e.code, 'code', 'ROOM_NOT_FOUND')
            .having((e) => e.toString(), 'message', 'La sala no existe'),
      ),
    );
  });

  test('errores sin formato conocido dan mensaje genérico', () async {
    await expectLater(
      _client(502, {'oops': 1}).getRoom('SKP-0000'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'HTTP_502')),
    );
  });

  test('respuesta 200 malformada es BAD_RESPONSE', () async {
    await expectLater(
      _client(200, {'unexpected': true}).importPlaylist('u'),
      throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
      ),
    );
  });
}
