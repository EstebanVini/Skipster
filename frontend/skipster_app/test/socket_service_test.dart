import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skipster_app/core/app_exception.dart';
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
  test('tras reconectar re-emite room:join_team con el token guardado', () async {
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
    expect(t.emitted.single.data, {'roomCode': _code, 'reconnectToken': _token});

    // Corte de red y reconexión automática de socket.io.
    t.serverDisconnect();
    await expectLater(
      service.send('lobby:toggle_ready', {'isReady': true}),
      throwsA(isA<AppException>()),
      reason: 'sin join aceptado no se emiten acciones',
    );
    t.serverConnect();
    await pumpEventQueue();

    expect(t.emitted.map((e) => e.event), ['room:join_team', 'room:join_team']);
    expect(t.emitted.last.data, {'roomCode': _code, 'reconnectToken': _token});

    await service.send('lobby:toggle_ready', {'isReady': true});
    expect(t.emitted.last.event, 'lobby:toggle_ready');
    expect(t.emitted.last.data, {'roomCode': _code, 'isReady': true});
    service.dispose();
  });

  test('el host re-emite room:join_host con hostToken', () async {
    final store = await _store(
      session: const Session(role: SessionRole.host, roomCode: _code, token: _token),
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
      session: const Session(role: SessionRole.team, roomCode: _code, token: _token),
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
      session: const Session(role: SessionRole.team, roomCode: _code, token: _token),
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

  test('KICKED borra la sesión; SESSION_REPLACED la conserva y no re-une', () async {
    final store = await _store(
      session: const Session(role: SessionRole.team, roomCode: _code, token: _token),
    );
    final t = FakeTransport();
    final service = _service(t, store, SessionRole.team)..connect();
    t.serverConnect();
    await pumpEventQueue();

    t.serverEmit('room:error', {'code': 'SESSION_REPLACED', 'message': 'otra pestaña'});
    await pumpEventQueue();
    expect(store.read(SessionRole.team, _code), isNotNull);
    t.serverConnect(); // aunque el transporte reconecte, no se re-une
    await pumpEventQueue();
    expect(t.emitted.where((e) => e.event == 'room:join_team'), hasLength(1));

    t.serverEmit('room:error', {'code': 'KICKED', 'message': 'fuera'});
    await pumpEventQueue();
    expect(store.read(SessionRole.team, _code), isNull);
    service.dispose();
  });

  test('joinNewTeam guarda la sesión con teamId y token', () async {
    final store = await _store();
    final t = FakeTransport()
      ..acks['room:join_team'] = {'ok': true, 'teamId': 't9', 'reconnectToken': _token};
    final service = _service(t, store, SessionRole.team)..connect();
    await service.joinNewTeam('Los Rápidos');
    expect(t.emitted.single.data, {'roomCode': _code, 'teamName': 'Los Rápidos'});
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
}
