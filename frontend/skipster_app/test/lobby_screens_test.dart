import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skipster_app/core/api_client.dart';
import 'package:skipster_app/core/providers.dart';
import 'package:skipster_app/core/session_store.dart';
import 'package:skipster_app/models/models.dart';
import 'package:skipster_app/features/lobby/host_lobby_screen.dart';
import 'package:skipster_app/features/lobby/team_lobby_screen.dart';

import 'fake_transport.dart';
import 'fixtures.dart';

class _FakeApi extends ApiClient {
  _FakeApi(this.owner);
  final String? owner;
  final urls = <String>[];

  @override
  Future<PlaylistSummary> importPlaylist(String url) async {
    urls.add(url);
    return PlaylistSummary(
      id: 'newpl',
      name: 'Nueva',
      owner: owner,
      totalTracks: 10,
      playableTracks: 8,
    );
  }
}

Future<FakeTransport> _pump(
  WidgetTester tester,
  Widget screen,
  Session session, {
  ApiClient? api,
}) async {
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
        if (api != null) apiClientProvider.overrideWithValue(api),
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
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/room',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('HOME')),
            ),
            GoRoute(path: '/room', builder: (_, _) => screen),
          ],
        ),
      ),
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
      base('host', status: 'TURN_GUESSING_TIMER', currentTurn: turn()),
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

  testWidgets('host: stepper de tiempo emite host:update_settings (+5 / -5)', (
    tester,
  ) async {
    final t = await _pump(
      tester,
      const HostLobbyScreen(roomCode: 'SKP-1234'),
      hostSession,
    );
    t.serverConnect();
    await tester.pump();
    t.serverEmit('room:state_host', base('host'));
    await tester.pump();

    final row = find.ancestor(
      of: find.text('Segundos por turno'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: row.first, matching: find.text('30')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: row.first, matching: find.byTooltip('Más')),
    );
    await tester.pump();
    expect(t.emitted.last.event, 'host:update_settings');
    expect(t.emitted.last.data, {
      'roomCode': 'SKP-1234',
      'turnTimerSeconds': 35,
    });
    // El valor mostrado es el del servidor: sigue en 30 hasta que llegue el estado.
    expect(
      find.descendant(of: row.first, matching: find.text('30')),
      findsOneWidget,
    );

    final s = base('host');
    (s['settings']! as Map<String, Object?>)['turnTimerSeconds'] = 35;
    t.serverEmit('room:state_host', s);
    await tester.pump();
    expect(
      find.descendant(of: row.first, matching: find.text('35')),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(of: row.first, matching: find.byTooltip('Menos')),
    );
    await tester.pump();
    expect(t.emitted.last.data, {
      'roomCode': 'SKP-1234',
      'turnTimerSeconds': 30,
    });
  });

  testWidgets('host: Cancelar sala pide confirmación, emite y vuelve a Home', (
    tester,
  ) async {
    final t = await _pump(
      tester,
      const HostLobbyScreen(roomCode: 'SKP-1234'),
      hostSession,
    );
    t.serverConnect();
    await tester.pump();
    t.serverEmit('room:state_host', base('host'));
    await tester.pump();

    // Hay animaciones en bucle (ondas, latido): no se usa pumpAndSettle.
    await tester.tap(find.text('Cancelar sala'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¿Cancelar la sala?'), findsOneWidget);

    // "Volver" no emite nada.
    await tester.tap(find.text('Volver'));
    await tester.pump(const Duration(seconds: 1));
    expect(t.emitted.where((e) => e.event == 'host:cancel_room'), isEmpty);

    await tester.tap(find.text('Cancelar sala'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancelar sala'),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(t.emitted.last.event, 'host:cancel_room');
    expect(t.emitted.last.data, {'roomCode': 'SKP-1234'});
    expect(find.text('HOME'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(SessionStore(prefs).read(SessionRole.host, 'SKP-1234'), isNull);
  });

  testWidgets('equipo: ROOM_CANCELLED vuelve a Home con aviso', (tester) async {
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
    t.serverEmit('room:state_team', base('team')..['myTeamId'] = 't2');
    await tester.pump();
    t.serverEmit('room:error', {'code': 'ROOM_CANCELLED', 'message': 'x'});
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('El host canceló la sala'), findsOneWidget);
  });

  testWidgets(
    'equipo: agregar jugador desde playlist usa el owner y el nombre es editable',
    (tester) async {
      const session = Session(
        role: SessionRole.team,
        roomCode: 'SKP-1234',
        token: '11111111-1111-4111-8111-111111111111',
        teamId: 't2',
      );
      final api = _FakeApi('Marta');
      final t = await _pump(
        tester,
        const TeamLobbyScreen(roomCode: 'SKP-1234'),
        session,
        api: api,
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

      await tester.enterText(
        find.widgetWithText(TextField, 'Link de la playlist del nuevo jugador'),
        'https://open.spotify.com/playlist/newpl',
      );
      await tester.tap(find.text('Agregar'));
      await tester.pump();
      await tester.pump();
      expect(api.urls, ['https://open.spotify.com/playlist/newpl']);
      expect(t.emitted.last.event, 'lobby:update_team');
      expect(t.emitted.last.data, {
        'roomCode': 'SKP-1234',
        'players': [
          {
            'name': 'Ana',
            'playlistIds': ['37i9dQZF1DXcBWIGoYBM5M'],
          },
          {
            'name': 'Marta',
            'playlistIds': ['newpl'],
          },
        ],
      });
      expect(find.text('8 de 10 canciones válidas'), findsWidgets);

      // El servidor refleja el jugador; renombrar emite otro update_team.
      final st = base('team')
        ..['myTeamId'] = 't2'
        ..['teams'] = [
          team(),
          {
            ...team(id: 't2', ready: false),
            'players': [
              {
                'playerId': 'p1',
                'name': 'Ana',
                'playlistIds': ['37i9dQZF1DXcBWIGoYBM5M'],
              },
              {
                'playerId': 'p2',
                'name': 'Marta',
                'playlistIds': ['newpl'],
              },
            ],
          },
        ];
      t.serverEmit('room:state_team', st);
      await tester.pump();
      final field = find.widgetWithText(TextField, 'Marta');
      expect(field, findsOneWidget);
      await tester.enterText(field, 'Martita');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump();
      expect(t.emitted.last.event, 'lobby:update_team');
      expect((t.emitted.last.data! as Map)['players'], [
        {
          'name': 'Ana',
          'playlistIds': ['37i9dQZF1DXcBWIGoYBM5M'],
        },
        {
          'name': 'Martita',
          'playlistIds': ['newpl'],
        },
      ]);
    },
  );

  testWidgets('equipo: owner vacío usa "Jugador N"', (tester) async {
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
      api: _FakeApi(null),
    );
    t.serverConnect();
    await tester.pump();
    t.serverEmit('room:state_team', base('team')..['myTeamId'] = 't2');
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'Link de la playlist del nuevo jugador'),
      'https://open.spotify.com/playlist/newpl',
    );
    await tester.tap(find.text('Agregar'));
    await tester.pump();
    await tester.pump();
    final players = (t.emitted.last.data! as Map)['players']! as List;
    expect((players.last as Map)['name'], 'Jugador 2');
  });
}
