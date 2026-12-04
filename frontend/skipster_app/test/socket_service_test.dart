import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skipster_app/core/app_exception.dart';
import 'package:skipster_app/core/providers.dart';
import 'package:skipster_app/core/session_store.dart';
import 'package:skipster_app/core/socket_service.dart';

import 'fake_transport.dart';

const _code = 'SKP-1234';
const _token = '11111111-1111-4111-8111-111111111111';

Future<SessionStore> _store({Session? session}) async {
  SharedPreferences.setMockInitialValues({});
  final store = SessionStore(await SharedPreferences.getInstance());
  if (session != null) await store.save(session);
  return store;
}

SocketService _service(FakeTransport t, SessionStore store, SessionRole role) =>
    SocketService(
      transport: t,
      store: store,
      role: role,
      roomCode: _code,
      ackTimeout: const Duration(milliseconds: 200),
      retryDelay: const Duration(milliseconds: 20),
    );

void main() {
  test(
    'tras reconectar re-emite room:join_team con el token guardado',
    () async {
      final store = await _store(
        session: const Session(
          role: SessionRole.team,
          roomCode: _code,
          token: _token,
          teamId: 't1',
        ),
      );
      final t = FakeTransport();
      final service = _service(t, store, SessionRole.team)..connect();

      t.serverConnect();
      await pumpEventQueue();
      expect(t.emitted, hasLength(1));
      expect(t.emitted.single.event, 'room:join_team');
      expect(t.emitted.single.data, {
        'roomCode': _code,
        'reconnectToken': _token,
      });

      // Corte de red y reconexión automática de socket.io.
      t.serverDisconnect();
      await expectLater(
        service.send('lobby:toggle_ready', {'isReady': true}),
        throwsA(isA<AppException>()),
        reason: 'sin join aceptado no se emiten acciones',
      );
      t.serverConnect();
      await pumpEventQueue();

      expect(t.emitted.map((e) => e.event), [
        'room:join_team',
        'room:join_team',
      ]);
      expect(t.emitted.last.data, {
        'roomCode': _code,
        'reconnectToken': _token,
      });

      await service.send('lobby:toggle_ready', {'isReady': true});
      expect(t.emitted.last.event, 'lobby:toggle_ready');
      expect(t.emitted.last.data, {'roomCode': _code, 'isReady': true});
      service.dispose();
    },
  );

  test('steal y gradeSteal emiten los eventos del contrato', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.host,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.host)..connect();
    t.serverConnect();
    await pumpEventQueue();
    await service.steal();
    expect(t.emitted.last.event, 'team:steal');
    expect(t.emitted.last.data, {'roomCode': _code});
    await service.gradeSteal(true);
    expect(t.emitted.last.event, 'host:grade_steal');
    expect(t.emitted.last.data, {'roomCode': _code, 'approved': true});
    service.dispose();
  });

  test('el host re-emite room:join_host con hostToken', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.host,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.host)..connect();
    t
      ..serverConnect()
      ..serverDisconnect()
      ..serverConnect();
    await pumpEventQueue();
    expect(t.emitted.map((e) => e.event), ['room:join_host', 'room:join_host']);
    expect(t.emitted.last.data, {'roomCode': _code, 'hostToken': _token});
    service.dispose();
  });

  test('INVALID_TOKEN borra la sesión y avisa que termina', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport()
      ..acks['room:join_team'] = {
        'ok': false,
        'code': 'INVALID_TOKEN',
        'message': 'Tu sesión ya no es válida; únete de nuevo',
      };
    final service = _service(t, store, SessionRole.team)..connect();
    final notice = service.notices.first;
    t.serverConnect();
    final n = await notice;
    expect(n.code, 'INVALID_TOKEN');
    expect(n.endsSession, isTrue);
    expect(store.read(SessionRole.team, _code), isNull);
    service.dispose();
  });

  test('un fallo transitorio de join se reintenta', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport()
      ..acks['room:join_team'] = {
        'ok': false,
        'code': 'RATE_LIMITED',
        'message': 'Demasiadas acciones',
      };
    final service = _service(t, store, SessionRole.team)..connect();
    t.serverConnect();
    await pumpEventQueue();
    t.acks['room:join_team'] = {'ok': true};
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(t.emitted.length, greaterThanOrEqualTo(2));
    expect(service.joined.value, isTrue);
    service.dispose();
  });

  test(
    'KICKED borra la sesión; SESSION_REPLACED la conserva y no re-une',
    () async {
      final store = await _store(
        session: const Session(
          role: SessionRole.team,
          roomCode: _code,
          token: _token,
        ),
      );
      final t = FakeTransport();
      final service = _service(t, store, SessionRole.team)..connect();
      t.serverConnect();
      await pumpEventQueue();

      t.serverEmit('room:error', {
        'code': 'SESSION_REPLACED',
        'message': 'otra pestaña',
      });
      await pumpEventQueue();
      expect(store.read(SessionRole.team, _code), isNotNull);
      t.serverConnect(); // aunque el transporte reconecte, no se re-une
      await pumpEventQueue();
      expect(t.emitted.where((e) => e.event == 'room:join_team'), hasLength(1));

      t.serverEmit('room:error', {'code': 'KICKED', 'message': 'fuera'});
      await pumpEventQueue();
      expect(store.read(SessionRole.team, _code), isNull);
      service.dispose();
    },
  );

  test('joinNewTeam guarda la sesión con teamId y token', () async {
    final store = await _store();
    final t = FakeTransport()
      ..acks['room:join_team'] = {
        'ok': true,
        'teamId': 't9',
        'reconnectToken': _token,
      };
    final service = _service(t, store, SessionRole.team)..connect();
    t.serverConnect();
    await service.joinNewTeam('Los Rápidos');
    expect(t.emitted.single.data, {
      'roomCode': _code,
      'teamName': 'Los Rápidos',
    });
    final s = store.read(SessionRole.team, _code);
    expect(s?.token, _token);
    expect(s?.teamId, 't9');
    service.dispose();
  });

  test('joinNewTeam traduce el ack de error a AppException', () async {
    final store = await _store();
    final t = FakeTransport()
      ..acks['room:join_team'] = {
        'ok': false,
        'code': 'NAME_TAKEN',
        'message': 'Ya existe un equipo con ese nombre',
      };
    final service = _service(t, store, SessionRole.team);
    t.serverConnect();
    await expectLater(
      service.joinNewTeam('X'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'NAME_TAKEN')),
    );
    expect(store.read(SessionRole.team, _code), isNull);
    service.dispose();
  });

  test('un estado inválido emite aviso y no rompe el servicio', () async {
    final store = await _store();
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.host);
    final notice = service.notices.first;
    t.serverEmit('room:state_host', {'role': 'host'});
    expect((await notice).code, 'BAD_STATE');
    expect(service.state.value, isNull);
    service.dispose();
  });

  test(
    'joinNewTeam sin conexión da TIMEOUT y no deja un emit en buffer',
    () async {
      final store = await _store();
      final t = FakeTransport();
      final service = _service(t, store, SessionRole.team);
      await expectLater(
        service.joinNewTeam('X'),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'TIMEOUT')),
      );
      t.serverConnect();
      await pumpEventQueue();
      expect(t.buffered, isEmpty);
      expect(t.emitted, isEmpty);
      service.dispose();
    },
  );

  test('joinNewTeam espera a que el transporte conecte', () async {
    final store = await _store();
    final t = FakeTransport()
      ..acks['room:join_team'] = {
        'ok': true,
        'teamId': 't1',
        'reconnectToken': _token,
      };
    final service = _service(t, store, SessionRole.team);
    final join = service.joinNewTeam('X');
    await pumpEventQueue();
    t.serverConnect();
    await join;
    expect(t.emitted.single.event, 'room:join_team');
    service.dispose();
  });

  test('ciclo KICKED -> nuevo servicio permite joinNewTeam', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final transports = <FakeTransport>[];
    final container = ProviderContainer(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        socketTransportFactoryProvider.overrideWithValue(() {
          final t = FakeTransport()
            ..acks['room:join_team'] = {
              'ok': true,
              'teamId': 't2',
              'reconnectToken': _token,
            };
          transports.add(t);
          return t;
        }),
      ],
    );
    addTearDown(container.dispose);
    const key = (SessionRole.team, _code);
    final first = container.read(socketServiceProvider(key));
    transports.single.serverConnect();
    await pumpEventQueue();
    transports.single.serverEmit('room:error', {
      'code': 'KICKED',
      'message': 'fuera',
    });
    await pumpEventQueue();
    expect(store.read(SessionRole.team, _code), isNull);

    container.invalidate(
      socketServiceProvider(key),
    ); // lo que hace RoomScaffold
    final second = container.read(socketServiceProvider(key));
    expect(second, isNot(same(first)));
    transports.last.serverConnect();
    await second.joinNewTeam('Nuevo');
    expect(store.read(SessionRole.team, _code)?.teamId, 't2');
  });

  test('INVALID_INPUT es fatal y termina la sesión', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport()
      ..acks['room:join_team'] = {
        'ok': false,
        'code': 'INVALID_INPUT',
        'message': 'x',
      };
    final service = _service(t, store, SessionRole.team)..connect();
    final notice = service.notices.first;
    t.serverConnect();
    expect((await notice).endsSession, isTrue);
    expect(store.read(SessionRole.team, _code), isNull);
    service.dispose();
  });

  test('Session.tryParse rechaza tokens que no son UUID', () {
    expect(
      Session.tryParse('{"role":"team","roomCode":"$_code","token":"tok"}'),
      isNull,
    );
    expect(
      Session.tryParse('{"role":"team","roomCode":"$_code","token":"$_token"}'),
      isNotNull,
    );
  });

  test('un error inesperado en _join emite aviso y reintenta', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = _ThrowingOnce();
    final service = _service(t, store, SessionRole.team)..connect();
    final notice = service.notices.first;
    t.serverConnect();
    expect((await notice).code, 'JOIN_FAILED');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(service.joined.value, isTrue);
    service.dispose();
  });

  test('avisos repetidos llegan como instancias distintas', () async {
    final store = await _store();
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.host);
    final got = <SocketNotice>[];
    service.notices.listen(got.add);
    t
      ..serverEmit('room:error', {'code': 'X', 'message': 'm'})
      ..serverEmit('room:error', {'code': 'X', 'message': 'm'});
    await pumpEventQueue();
    expect(got, hasLength(2));
    expect(identical(got[0], got[1]), isFalse);
    service.dispose();
  });

  test('SESSION_REPLACED marca replaced y resume() vuelve a unir', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.team)..connect();
    t.serverConnect();
    await pumpEventQueue();
    t.serverEmit('room:error', {'code': 'SESSION_REPLACED', 'message': 'otra'});
    t.serverDisconnect();
    expect(service.replaced.value, isTrue);
    service.resume();
    expect(service.replaced.value, isFalse);
    expect(t.connectCalls, 2);
    t.serverConnect();
    await pumpEventQueue();
    expect(service.joined.value, isTrue);
    service.dispose();
  });

  test(
    'updateTurnTimer y cancelRoom emiten con roomCode y propagan errores',
    () async {
      final store = await _store(
        session: const Session(
          role: SessionRole.host,
          roomCode: _code,
          token: _token,
        ),
      );
      final t = FakeTransport();
      final service = _service(t, store, SessionRole.host)..connect();
      t.serverConnect();
      await pumpEventQueue();

      await service.updateTurnTimer(45);
      expect(t.emitted.last.event, 'host:update_settings');
      expect(t.emitted.last.data, {
        'roomCode': _code,
        'settings': {'turnTimerSeconds': 45},
      });

      t.acks['host:cancel_room'] = {
        'ok': false,
        'code': 'INVALID_STATE',
        'message': 'Solo en el lobby',
      };
      await expectLater(service.cancelRoom(), throwsA(isA<AppException>()));
      t.acks.remove('host:cancel_room');
      await service.cancelRoom();
      expect(t.emitted.last.event, 'host:cancel_room');
      expect(t.emitted.last.data, {'roomCode': _code});
      service.dispose();
    },
  );

  test('ROOM_CANCELLED termina la sesión, borra el store y avisa', () async {
    final store = await _store(
      session: const Session(
        role: SessionRole.team,
        roomCode: _code,
        token: _token,
      ),
    );
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.team)..connect();
    t.serverConnect();
    await pumpEventQueue();
    final notice = service.notices.first;
    t.serverEmit('room:error', {
      'code': 'ROOM_CANCELLED',
      'message': 'El host canceló la sala',
    });
    final n = await notice;
    expect(n.code, 'ROOM_CANCELLED');
    expect(n.endsSession, isTrue);
    expect(n.message, 'El host canceló la sala');
    expect(store.read(SessionRole.team, _code), isNull);
    service.dispose();
  });
}

class _ThrowingOnce extends FakeTransport {
  var _thrown = false;

  @override
  Future<Object?> emitWithAck(String event, Object? data) {
    if (!_thrown) {
      _thrown = true;
      throw StateError('boom');
    }
    return super.emitWithAck(event, data);
  }
}
