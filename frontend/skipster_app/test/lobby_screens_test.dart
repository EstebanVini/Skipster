import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skipster_app/core/api_client.dart';
import 'package:skipster_app/core/app_exception.dart';
import 'package:skipster_app/features/home/home_screen.dart';
import 'package:skipster_app/features/lobby/join_screen.dart';
import 'package:skipster_app/core/providers.dart';
import 'package:skipster_app/core/session_store.dart';
import 'package:skipster_app/core/theme.dart';
import 'package:skipster_app/models/models.dart';
import 'package:skipster_app/features/lobby/host_lobby_screen.dart';
import 'package:skipster_app/features/lobby/team_lobby_screen.dart';

import 'fake_transport.dart';
import 'fixtures.dart';

class _FakeApi extends ApiClient {
  _FakeApi(
    this.owner, {
    this.players = const [],
    this.roomFails = false,
    this.roomGone = false,
  });
  final String? owner;
  final List<RegisteredPlayer> players;
  final bool roomFails;
  final bool roomGone;
  final urls = <String>[];
  final queries = <String>[];

  @override
  Future<List<RegisteredPlayer>> searchPlayers(String q) async {
    queries.add(q);
    return players;
  }

  @override
  Future<RoomInfo> getRoom(String roomCode) async {
    if (roomFails) throw const AppException('NETWORK', 'sin red');
    if (roomGone) throw const AppException('ROOM_NOT_FOUND', 'no existe');
    return RoomInfo(
      roomCode: roomCode,
      joinable: true,
      nextTeamName: 'Equipo 3',
    );
  }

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

/// Desplaza la lista hasta [f] antes de tocarlo (las secciones abiertas empujan el contenido).
Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(f);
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
      expect(find.text('10 canciones'), findsOneWidget);
      expect(find.textContaining('válidas'), findsNothing);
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

    await _tapVisible(tester, find.text('Objetivos y tiempo'));
    await tester.pump(const Duration(milliseconds: 400));
    final row = find.ancestor(
      of: find.text('Segundos por turno'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: row.first, matching: find.text('30')),
      findsOneWidget,
    );
    await _tapVisible(
      tester,
      find.descendant(of: row.first, matching: find.byTooltip('Más')),
    );
    await tester.pump();
    expect(t.emitted.last.event, 'host:update_settings');
    expect(t.emitted.last.data, {
      'roomCode': 'SKP-1234',
      'settings': {'turnTimerSeconds': 35},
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

    await _tapVisible(
      tester,
      find.descendant(of: row.first, matching: find.byTooltip('Menos')),
    );
    await tester.pump();
    expect(t.emitted.last.data, {
      'roomCode': 'SKP-1234',
      'settings': {'turnTimerSeconds': 30},
    });
  });

  testWidgets('host: stepper del bono emite bonusDecisionSeconds', (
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
    await _tapVisible(tester, find.text('Objetivos y tiempo'));
    await tester.pump(const Duration(milliseconds: 400));
    final row = find
        .ancestor(
          of: find.text('Segundos para decidir el bono'),
          matching: find.byType(Row),
        )
        .first;
    expect(find.descendant(of: row, matching: find.text('10')), findsOneWidget);
    await _tapVisible(
      tester,
      find.descendant(of: row, matching: find.byTooltip('Más')),
    );
    await tester.pump();
    expect(t.emitted.last.data, {
      'roomCode': 'SKP-1234',
      'settings': {'bonusDecisionSeconds': 11},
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

  testWidgets(
    'host: con la partida iniciada «Cancelar partida» pide confirmación y emite',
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
        base('host', status: 'TURN_AUDIO_PLAYBACK', currentTurn: turn()),
      );
      await tester.pump();
      final cancel = find.text('Cancelar partida');
      await tester.ensureVisible(cancel);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(cancel);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('¿Cancelar la partida?'), findsOneWidget);
      await tester.tap(find.text('Volver'));
      await tester.pump(const Duration(seconds: 1));
      expect(t.emitted.where((e) => e.event == 'host:cancel_room'), isEmpty);
      await tester.tap(cancel);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancelar partida'),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(t.emitted.last.event, 'host:cancel_room');
      expect(find.text('HOME'), findsOneWidget);
    },
  );

  testWidgets('equipo: el nombre del equipo es editable en el lobby', (
    tester,
  ) async {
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
    final field = find.descendant(
      of: find.byKey(const Key('team-name')),
      matching: find.byType(TextField),
    );
    expect(
      find.descendant(of: field, matching: find.text('Team t2')),
      findsOneWidget,
    );
    await tester.enterText(field, 'Los Rockeros');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(t.emitted.last.event, 'lobby:rename_team');
    expect(t.emitted.last.data, {
      'roomCode': 'SKP-1234',
      'teamName': 'Los Rockeros',
    });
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
    t.serverEmit('room:error', {
      'code': 'ROOM_CANCELLED',
      'message': 'El host canceló la sala',
    });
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
      expect(find.textContaining('válidas'), findsNothing);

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

  testWidgets('host: editor de ajustes envía parciales y oculta objetivos', (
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

    // Las secciones de ajustes arrancan cerradas.
    expect(find.text('Objetivo de puntos'), findsNothing);
    expect(find.text('Trivia'), findsNothing);
    // Recorrido guiado y pasar el host: visibles fuera de las secciones.
    await _tapVisible(tester, find.byKey(const Key('guidedTour')));
    await tester.pump();
    expect((t.emitted.last.data! as Map)['settings'], {'guidedTour': true});
    await _tapVisible(tester, find.byKey(const Key('passHost')));
    await tester.pump();
    expect((t.emitted.last.data! as Map)['settings'], {'passHost': true});
    await _tapVisible(tester, find.text('Modo de juego'));
    await _tapVisible(tester, find.text('Objetivos y tiempo'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Objetivo de puntos'), findsOneWidget);
    expect(find.text('Objetivo de cartas'), findsOneWidget);
    await _tapVisible(tester, find.text('Trivia'));
    await tester.pump();
    expect((t.emitted.last.data! as Map)['settings'], {'gameMode': 'TRIVIA'});

    await _tapVisible(tester, find.text('Solo puntos'));
    await tester.pump();
    expect((t.emitted.last.data! as Map)['settings'], {
      'winCondition': 'POINTS',
    });
    // El servidor confirma: ahora no aplica el objetivo de cartas.
    final st = base('host');
    (st['settings']! as Map<String, Object?>)
      ..['winCondition'] = 'POINTS'
      ..['gameMode'] = 'TRIVIA';
    t.serverEmit('room:state_host', st);
    await tester.pump();
    expect(find.text('Objetivo de cartas'), findsNothing);
    expect(find.text('Objetivo de puntos'), findsOneWidget);
    expect(
      find.text('En Trivia el mazo siempre es Mezcladas.'),
      findsOneWidget,
    );

    final plus = find.descendant(
      of: find
          .ancestor(
            of: find.text('Objetivo de puntos'),
            matching: find.byType(Row),
          )
          .first,
      matching: find.byTooltip('Más'),
    );
    await _tapVisible(tester, plus);
    await tester.pump();
    expect((t.emitted.last.data! as Map)['settings'], {'targetPoints': 1050});
  });

  testWidgets('equipo: buscar jugador registrado agrega todas sus playlists', (
    tester,
  ) async {
    const session = Session(
      role: SessionRole.team,
      roomCode: 'SKP-1234',
      token: '11111111-1111-4111-8111-111111111111',
      teamId: 't2',
    );
    final api = _FakeApi(
      null,
      players: const [
        RegisteredPlayer(
          id: 'r1',
          name: 'Luis',
          playlists: [
            PlaylistRef(id: 'a1', name: 'A', trackCount: 5),
            PlaylistRef(id: 'a2', name: 'B', trackCount: 7),
          ],
        ),
      ],
    );
    final t = await _pump(
      tester,
      const TeamLobbyScreen(roomCode: 'SKP-1234'),
      session,
      api: api,
    );
    t.serverConnect();
    await tester.pump();
    t.serverEmit('room:state_team', base('team')..['myTeamId'] = 't2');
    await tester.pump();

    final field = find.widgetWithText(TextField, 'Buscar jugador registrado');
    await tester.enterText(field, 'L');
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.queries, isEmpty);
    await tester.enterText(field, 'Luc');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(api.queries, ['Luc']);
    expect(find.text('2 playlists'), findsOneWidget);

    await tester.tap(find.text('Luis'));
    await tester.pump();
    await tester.pump();
    expect((t.emitted.last.data! as Map)['players'], [
      {
        'name': 'Ana',
        'playlistIds': ['37i9dQZF1DXcBWIGoYBM5M'],
      },
      {
        'name': 'Luis',
        'playlistIds': ['a1', 'a2'],
      },
    ]);
  });

  testWidgets('unión: precarga nextTeamName y, si falla, queda vacío', (
    tester,
  ) async {
    for (final fails in [false, true]) {
      SharedPreferences.setMockInitialValues({});
      final store = SessionStore(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(store),
            apiClientProvider.overrideWithValue(
              _FakeApi(null, roomFails: fails),
            ),
          ],
          child: MaterialApp(home: JoinScreen(roomCode: 'SKP-1234$fails')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final f = tester.widget<TextField>(find.byType(TextField));
      expect(f.controller!.text, fails ? '' : 'Equipo 3');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('home: sin ajustes ni eslogan; CREAR PARTIDA sin animación', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = SessionStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(
      find.text('Ordena las canciones en tu línea del tiempo'),
      findsNothing,
    );
    expect(find.text('Ajustes de la partida'), findsNothing);
    expect(find.text('CREAR PARTIDA'), findsOneWidget);
    expect(find.text('Partida en curso'), findsNothing);
  });

  testWidgets(
    'home: quita las salas que el servidor ya borró y conserva si no hay red',
    (tester) async {
      for (final gone in [true, false]) {
        SharedPreferences.setMockInitialValues({});
        final store = SessionStore(await SharedPreferences.getInstance());
        await store.save(hostSession);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionStoreProvider.overrideWithValue(store),
              apiClientProvider.overrideWithValue(
                _FakeApi(null, roomGone: gone, roomFails: !gone),
              ),
            ],
            child: const MaterialApp(home: HomeScreen()),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(
          find.text('Partida en curso'),
          gone ? findsNothing : findsOneWidget,
        );
        expect(
          store.read(SessionRole.host, 'SKP-1234'),
          gone ? isNull : isNotNull,
        );
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('home: ofrece volver a la partida guardada y permite olvidarla', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 2400); // ancho de teléfono
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = SessionStore(await SharedPreferences.getInstance());
    await store.save(hostSession);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: '/host/:roomCode',
          builder: (_, st) => Text('host ${st.pathParameters['roomCode']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(store),
          apiClientProvider.overrideWithValue(_FakeApi(null)),
        ],
        // Con el tema real: sus botones tienen ancho mínimo infinito.
        child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Partida en curso'), findsOneWidget);
    expect(find.text('SKP-1234 · Host'), findsOneWidget);
    // Regresión: el botón aplastaba el código a una columna de una letra.
    expect(
      tester.getSize(find.text('SKP-1234 · Host')).width,
      greaterThan(100),
    );

    await tester.tap(find.text('Volver'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('host SKP-1234'), findsOneWidget);

    router.go('/');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byTooltip('Olvidar'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.widgetWithText(FilledButton, 'Olvidar'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Partida en curso'), findsNothing);
    expect(store.read(SessionRole.host, 'SKP-1234'), isNull);
  });
}
