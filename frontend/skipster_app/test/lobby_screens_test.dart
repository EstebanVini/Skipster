import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skipster_app/core/providers.dart';
import 'package:skipster_app/core/session_store.dart';
import 'package:skipster_app/models/models.dart';
import 'package:skipster_app/features/lobby/host_lobby_screen.dart';
import 'package:skipster_app/features/lobby/team_lobby_screen.dart';

import 'fake_transport.dart';
import 'fixtures.dart';

Future<FakeTransport> _pump(
  WidgetTester tester,
  Widget screen,
  Session session,
) async {
  // Vista alta: ListView construye perezosamente y el botón queda al final.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 2400);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final store = SessionStore(await SharedPreferences.getInstance());
  await store.save(session);
  final transport = FakeTransport();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        socketTransportFactoryProvider.overrideWithValue(() => transport),
        playlistSummaryProvider.overrideWith(
          (ref, id) => const PlaylistSummary(
            id: 'x',
            name: 'Mix',
            owner: null,
            totalTracks: 10,
            playableTracks: 8,
          ),
        ),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  return transport;
}

void main() {
  const hostSession = Session(
    role: SessionRole.host,
    roomCode: 'SKP-1234',
    token: '11111111-1111-4111-8111-111111111111',
  );

  Finder startButton() => find.ancestor(
    of: find.text('Iniciar partida'),
    matching: find.bySubtype<FilledButton>(),
  );

  testWidgets('host: Iniciar solo se habilita con >=2 equipos y todos listos', (
    tester,
  ) async {
    final t = await _pump(
      tester,
      const HostLobbyScreen(roomCode: 'SKP-1234'),
      hostSession,
    );
    t.serverConnect();
    await tester.pump();

    // 1 equipo listo + 1 pendiente
    t.serverEmit('room:state_host', base('host'));
    await tester.pump();
    expect(tester.widget<FilledButton>(startButton()).onPressed, isNull);

    final allReady = base('host')..['teams'] = [team(), team(id: 't2')];
    t.serverEmit('room:state_host', allReady);
    await tester.pump();
    expect(tester.widget<FilledButton>(startButton()).onPressed, isNotNull);

    // Un solo equipo listo: sigue deshabilitado.
    t.serverEmit('room:state_host', base('host')..['teams'] = [team()]);
    await tester.pump();
    expect(tester.widget<FilledButton>(startButton()).onPressed, isNull);
  });

  testWidgets(
    'host: tocar Iniciar emite game:start y un error del ack sale como SnackBar',
    (tester) async {
      final t = await _pump(
        tester,
        const HostLobbyScreen(roomCode: 'SKP-1234'),
        hostSession,
      );
      t.serverConnect();
      await tester.pump();
      t.serverEmit(
        'room:state_host',
        base('host')..['teams'] = [team(), team(id: 't2')],
      );
      await tester.pump();

      t.acks['game:start'] = {
        'ok': false,
        'code': 'NOT_ENOUGH_TRACKS',
        'message': 'Se necesitan al menos 3 canciones jugables',
      };
      await tester.tap(startButton());
      await tester.pump();
      await tester.pump();
      expect(t.emitted.last.event, 'game:start');
      expect(t.emitted.last.data, {'roomCode': 'SKP-1234'});
      expect(
        find.text('Se necesitan al menos 3 canciones jugables'),
        findsOneWidget,
      );
    },
  );

  testWidgets('host: fuera de LOBBY muestra la consola del Host', (
    tester,
  ) async {
    final t = await _pump(
      tester,
      const HostLobbyScreen(roomCode: 'SKP-1234'),
      hostSession,
    );
    t.serverConnect();
    await tester.pump();
    t.serverEmit(
      'room:state_host',
      base('host', status: 'HOST_GRADING', currentTurn: turn()),
    );
    await tester.pump();
    expect(find.text('Parcial'), findsOneWidget);
    expect(startButton(), findsNothing);
  });

  testWidgets(
    'equipo: muestra jugadores y alterna Listo con lobby:toggle_ready',
    (tester) async {
      const session = Session(
        role: SessionRole.team,
        roomCode: 'SKP-1234',
        token: '11111111-1111-4111-8111-111111111111',
        teamId: 't2',
      );
      final t = await _pump(
        tester,
        const TeamLobbyScreen(roomCode: 'SKP-1234'),
        session,
      );
      t.serverConnect();
      await tester.pump();
      t.serverEmit(
        'room:state_team',
        base('team')
          ..['myTeamId'] = 't2'
          ..['teams'] = [team(), team(id: 't2', ready: false)],
      );
      await tester.pump();
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Mix'), findsOneWidget);
      expect(find.text('8 de 10 canciones válidas'), findsOneWidget);
      expect(find.text('Estoy listo'), findsOneWidget);

      await tester.tap(find.text('Estoy listo'));
      await tester.pump();
      expect(t.emitted.last.event, 'lobby:toggle_ready');
      expect(t.emitted.last.data, {'roomCode': 'SKP-1234', 'isReady': true});
    },
  );
}
