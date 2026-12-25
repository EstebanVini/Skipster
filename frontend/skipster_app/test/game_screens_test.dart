import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skipster_app/core/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/features/host/host_game_screen.dart';
import 'package:skipster_app/features/team/game_over_screen.dart';
import 'package:skipster_app/features/team/team_game_screen.dart';
import 'package:skipster_app/models/models.dart';
import 'package:skipster_app/shared/widgets/game_widgets.dart';

import 'fixtures.dart';

/// Embed falso: tocarlo simula que la canción terminó.
Widget _embed(String id, VoidCallback onEnded) =>
    TextButton(onPressed: onEnded, child: Text('EMBED $id'));

/// t1 con una ficha de skip.
Map<String, Object?> _teamsWithSkip() => {
  'teams': [team(skips: 1), team(id: 't2', ready: false)],
};

/// Estado con turno de t1 (activo). `me` decide quién ve la pantalla de equipo.
Map<String, Object?> _json(
  String role,
  String status, {
  Map<String, Object?> turnOverrides = const {},
  Object? track,
  String me = 't1',
  Map<String, Object?> extra = const {},
}) => {
  ...base(
    role,
    status: status,
    currentTurn: {
      ...turn(track: track),
      ...turnOverrides,
    },
  ),
  if (role == 'team') 'myTeamId': me,
  ...extra,
};

Future<List<String>> _pumpTeam(
  WidgetTester tester,
  String status, {
  String me = 't1',
  Map<String, Object?> turnOverrides = const {},
  Object? track,
  Map<String, Object?> extra = const {},
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(500, 2400);
  addTearDown(tester.view.reset);
  final sent = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TeamGameScreen(
          state: TeamState.fromJson(
            _json(
              'team',
              status,
              me: me,
              turnOverrides: turnOverrides,
              track: track,
              extra: extra,
            ),
          ),
          send: (e, [d = const {}]) async => sent.add('$e ${jsonEncode(d)}'),
          onExit: () {},
        ),
      ),
    ),
  );
  return sent;
}

Future<List<String>> _pumpHost(
  WidgetTester tester,
  String status, {
  Map<String, Object?> turnOverrides = const {},
  Map<String, Object?> extra = const {},
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(900, 2400);
  addTearDown(tester.view.reset);
  final sent = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: HostGameScreen(
          state: HostState.fromJson(
            _json(
              'host',
              status,
              track: track(),
              turnOverrides: turnOverrides,
              extra: extra,
            ),
          ),
          send: (e, [d = const {}]) async => sent.add('$e ${jsonEncode(d)}'),
          onExit: () {},
          embedBuilder: _embed,
        ),
      ),
    ),
  );
  return sent;
}

bool _enabled(WidgetTester tester, String label) {
  final b = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );
  return tester.widget<ButtonStyleButton>(b.first).onPressed != null;
}

/// Equipos con puntaje/fichas dados (t1 activo, t2 el resto).
Map<String, Object?> _scores({
  int t1 = 0,
  int t2 = 0,
  int skips1 = 0,
  int skips2 = 0,
}) => {
  'teams': [
    {...team(), 'score': t1, 'skips': skips1},
    {...team(id: 't2'), 'score': t2, 'skips': skips2},
  ],
};

Map<String, Object?> _trivia() => {
  'settings': {...settings(), 'gameMode': 'TRIVIA'},
};

void main() {
  group('trivia, robo y skips', () {
    testWidgets(
      'trivia sin activo: botón ¡RESPONDER! emite team:buzz y se deshabilita',
      (tester) async {
        final sent = await _pumpTeam(
          tester,
          'TURN_AUDIO_PLAYBACK',
          me: 't2',
          turnOverrides: {'activeTeamId': null},
          extra: _trivia(),
        );
        expect(
          find.text('Ronda trivia: ¡el primero en pulsar!'),
          findsOneWidget,
        );
        expect(find.text('Turno de …'), findsNothing);
        await tester.tap(find.text('¡RESPONDER!'));
        await tester.pump();
        expect(sent, ['team:buzz {}']);
        expect(_enabled(tester, '¡RESPONDER!'), isFalse);
      },
    );

    testWidgets('trivia con turno ya tomado: sin botón rojo', (tester) async {
      await _pumpTeam(
        tester,
        'TURN_GUESSING_TIMER',
        me: 't2',
        extra: _trivia(),
      );
      expect(find.text('¡RESPONDER!'), findsNothing);
    });

    testWidgets('TRIVIA_BUZZ: el equipo sigue viendo el botón', (tester) async {
      await _pumpTeam(
        tester,
        'TRIVIA_BUZZ',
        turnOverrides: {'activeTeamId': null, 'timerEndsAt': null},
        extra: _trivia(),
      );
      expect(find.text('¡RESPONDER!'), findsOneWidget);
    });

    testWidgets(
      'robo sin fichas: deshabilitado con aviso (los puntos no cuentan)',
      (tester) async {
        final sent = await _pumpTeam(
          tester,
          'STEAL_WINDOW',
          me: 't2',
          extra: _scores(t2: 500),
        );
        expect(
          find.text('Necesitas una ficha de skip para robar'),
          findsOneWidget,
        );
        expect(_enabled(tester, '¡ROBAR! (−1 ficha)'), isFalse);
        expect(sent, isEmpty);
      },
    );

    testWidgets('STEAL_PLACEMENT: el ladrón coloca con select_slot', (
      tester,
    ) async {
      final sent = await _pumpTeam(
        tester,
        'STEAL_PLACEMENT',
        me: 't2',
        turnOverrides: {'stealerTeamId': 't2', 'timerEndsAt': null},
      );
      expect(
        find.text('Coloca la carta robada en tu línea del tiempo'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('card-0')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.byKey(const Key('after-0')));
      await tester.pump(const Duration(seconds: 2));
      expect(sent, ['team:select_slot {"slotIndex":1}']);
    });

    testWidgets('STEAL_PLACEMENT: el resto ve quién coloca', (tester) async {
      await _pumpTeam(
        tester,
        'STEAL_PLACEMENT',
        turnOverrides: {'stealerTeamId': 't2', 'timerEndsAt': null},
      );
      expect(
        find.text('Team t2 está colocando la carta robada…'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('card-0')), findsOneWidget);
      await tester.tap(find.byKey(const Key('card-0')));
      await tester.pump();
      expect(find.text('Antes'), findsNothing);
    });

    testWidgets('con ficha: Skip gratis y fichas visibles', (tester) async {
      final sent = await _pumpTeam(
        tester,
        'TURN_AUDIO_PLAYBACK',
        extra: _scores(skips1: 2),
      );
      expect(find.text('Skip (usa 1 ficha)'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Fichas de skip: 2, usadas 0'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('skip')));
      await tester.pump();
      expect(sent, ['team:use_skip {}']);
    });

    testWidgets('resumen: robo rechazado / aprobado bien / aprobado mal', (
      tester,
    ) async {
      Future<void> check(Map<String, Object?> o, String text) async {
        await _pumpTeam(
          tester,
          'TURN_SUMMARY',
          turnOverrides: {'stealerTeamId': 't2', ...o},
        );
        await tester.pump(const Duration(seconds: 2));
        expect(find.textContaining(text), findsOneWidget);
      }

      await check({'stealApproved': false}, 'falló el robo: -25');
      await check({
        'stealApproved': true,
        'stealTimelineCorrect': true,
      }, 'robó y colocó bien: +50 pts y se lleva la carta');
      await check({
        'stealApproved': true,
        'stealTimelineCorrect': false,
      }, 'robó pero colocó mal: pierde la carta');
    });

    testWidgets('resumen con Sí avisa de la ficha ganada', (tester) async {
      await _pumpTeam(
        tester,
        'TURN_SUMMARY',
        turnOverrides: {'hostGrade': 'YES', 'timelineCorrect': true},
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('¡Ganó 1 ficha de skip!'), findsOneWidget);
    });

    testWidgets('host: cierra el modal al buzz sin embed_closed', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 2400);
      addTearDown(tester.view.reset);
      final sent = <String>[];
      Future<void> pump(String status, Map<String, Object?> o) =>
          tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: HostGameScreen(
                  state: HostState.fromJson(
                    _json(
                      'host',
                      status,
                      track: track(),
                      turnOverrides: o,
                      extra: _trivia(),
                    ),
                  ),
                  send: (e, [d = const {}]) async =>
                      sent.add('$e ${jsonEncode(d)}'),
                  onExit: () {},
                  embedBuilder: _embed,
                ),
              ),
            ),
          );
      await pump('TURN_AUDIO_PLAYBACK', {'activeTeamId': null});
      expect(find.text('Ronda trivia: ¡el primero en pulsar!'), findsOneWidget);
      await tester.tap(find.text('Reproducir canción'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('EMBED abc'), findsOneWidget);
      await pump('TURN_GUESSING_TIMER', {'activeTeamId': 't2'});
      for (var k = 0; k < 4; k++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('EMBED abc'), findsNothing);
      expect(sent, isEmpty);
    });

    testWidgets('host TRIVIA_BUZZ: Nadie responde · siguiente turno', (
      tester,
    ) async {
      final sent = await _pumpHost(
        tester,
        'TRIVIA_BUZZ',
        turnOverrides: {'activeTeamId': null, 'timerEndsAt': null},
        extra: _trivia(),
      );
      await tester.tap(find.text('Nadie responde · siguiente turno'));
      await tester.pump();
      expect(sent, ['host:next_turn {}']);
    });

    testWidgets('host STEAL_PLACEMENT: ve quién coloca', (tester) async {
      await _pumpHost(
        tester,
        'STEAL_PLACEMENT',
        turnOverrides: {'stealerTeamId': 't2', 'timerEndsAt': null},
      );
      expect(
        find.text('Team t2 está colocando la carta robada…'),
        findsOneWidget,
      );
    });
  });

  group('equipo activo', () {
    testWidgets(
      'AUDIO_PLAYBACK: sin fichas no hay Skip (no se paga con puntos); sin slots',
      (tester) async {
        final sent = await _pumpTeam(tester, 'TURN_AUDIO_PLAYBACK');
        expect(find.text('Es tu turno'), findsOneWidget);
        expect(_enabled(tester, 'Skip (sin fichas)'), isFalse);
        expect(find.text('Antes'), findsNothing);
        await tester.tap(find.byKey(const Key('skip')));
        await tester.pump();
        expect(sent, isEmpty);
      },
    );

    testWidgets('AUDIO_PLAYBACK: con ficha el Skip emite team:use_skip', (
      tester,
    ) async {
      final sent = await _pumpTeam(
        tester,
        'TURN_AUDIO_PLAYBACK',
        extra: _teamsWithSkip(),
      );
      expect(_enabled(tester, 'Skip (usa 1 ficha)'), isTrue);
      await tester.tap(find.byKey(const Key('skip')));
      await tester.pump();
      expect(sent, ['team:use_skip {}']);
    });

    testWidgets('skipUsed deshabilita el Skip', (tester) async {
      await _pumpTeam(
        tester,
        'TURN_GUESSING_TIMER',
        turnOverrides: {'skipUsed': true},
      );
      expect(find.text('Skip usado'), findsOneWidget);
      expect(_enabled(tester, 'Skip usado'), isFalse);
    });

    testWidgets('GUESSING: adivina de palabra; línea no interactiva', (
      tester,
    ) async {
      await _pumpTeam(tester, 'TURN_GUESSING_TIMER');
      expect(find.byKey(const Key('countdown')), findsOneWidget);
      expect(find.textContaining('de palabra'), findsOneWidget);
      await tester.tap(find.byKey(const Key('card-0')));
      await tester.pump();
      expect(find.text('Antes'), findsNothing);
      expect(find.byKey(const Key('skip')), findsOneWidget);
    });

    testWidgets('TEAM_PLACEMENT: tarjeta -> flechas emiten team:select_slot', (
      tester,
    ) async {
      final sent = await _pumpTeam(
        tester,
        'TEAM_PLACEMENT',
        turnOverrides: {'timerEndsAt': null},
      );
      expect(
        find.text('Elige dónde va en tu línea del tiempo'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('skip')), findsNothing);
      await tester.tap(find.byKey(const Key('card-0')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.byKey(const Key('after-0')));
      await tester.pump(
        const Duration(seconds: 2),
      ); // la selección espera la animación
      expect(sent, ['team:select_slot {"slotIndex":1}']);
    });

    testWidgets('BONUS_DECISION: Adivinar Álbum / Pasar', (tester) async {
      final sent = await _pumpTeam(tester, 'BONUS_DECISION');
      await tester.tap(find.text('Adivinar Álbum'));
      await tester.pump();
      await tester.tap(find.text('Pasar'));
      await tester.pump();
      expect(sent, [
        'team:bonus_decision {"attemptBonus":true}',
        'team:bonus_decision {"attemptBonus":false}',
      ]);
      expect(find.byKey(const Key('skip')), findsNothing);
    });

    testWidgets('BONUS_DECISION: no marca un hueco (la carta ya se insertó)', (
      tester,
    ) async {
      await _pumpTeam(
        tester,
        'BONUS_DECISION',
        turnOverrides: {'selectedSlotIndex': 1},
      );
      expect(find.textContaining('Elegido'), findsNothing);
    });

    testWidgets('TURN_SUMMARY: muestra la canción revelada y espera al host', (
      tester,
    ) async {
      await _pumpTeam(
        tester,
        'TURN_SUMMARY',
        track: track(),
        turnOverrides: {'timelineCorrect': true, 'hostGrade': 'YES'},
      );
      expect(find.text('Song'), findsWidgets);
      expect(find.text('Respuesta: Sí'), findsOneWidget);
      expect(find.textContaining('Esperando al host'), findsOneWidget);
    });
  });

  group('robo (equipo)', () {
    testWidgets('STEAL_WINDOW activo: sin botón de robo, ve que falló', (
      tester,
    ) async {
      await _pumpTeam(tester, 'STEAL_WINDOW');
      expect(
        find.text('Fallaste. Otros equipos pueden robar…'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('steal')), findsNothing);
      expect(find.textContaining('Álbum:'), findsNothing);
    });

    testWidgets('STEAL_WINDOW inactivo con ficha: ¡ROBAR! emite team:steal', (
      tester,
    ) async {
      final sent = await _pumpTeam(
        tester,
        'STEAL_WINDOW',
        me: 't2',
        extra: _scores(skips2: 1),
      );
      expect(find.text('¡ROBAR! (−1 ficha)'), findsOneWidget);
      expect(find.text('Robo: 30s'), findsOneWidget);
      expect(find.textContaining('+50 si aciertas'), findsOneWidget);
      expect(find.textContaining('-25 si fallas'), findsOneWidget);
      await tester.tap(find.byKey(const Key('steal')));
      await tester.pump();
      expect(sent, ['team:steal {}']);
    });

    testWidgets('HOST_STEAL_GRADING: ladrón y resto ven mensajes distintos', (
      tester,
    ) async {
      await _pumpTeam(
        tester,
        'HOST_STEAL_GRADING',
        me: 't2',
        turnOverrides: {'stealerTeamId': 't2'},
      );
      expect(find.text('Dile al host el título y el artista'), findsOneWidget);
      expect(find.byKey(const Key('steal')), findsNothing);
    });

    testWidgets('HOST_STEAL_GRADING: los demás ven quién roba', (tester) async {
      await _pumpTeam(
        tester,
        'HOST_STEAL_GRADING',
        turnOverrides: {'stealerTeamId': 't2'},
      );
      expect(find.text('Team t2 está robando…'), findsOneWidget);
      expect(find.text('Dile al host el título y el artista'), findsNothing);
    });

    testWidgets('TURN_SUMMARY con robo aprobado muestra quién y puntos', (
      tester,
    ) async {
      await _pumpTeam(
        tester,
        'TURN_SUMMARY',
        track: track(),
        turnOverrides: {
          'hostGrade': 'NO',
          'stealerTeamId': 't2',
          'stealApproved': true,
        },
      );
      expect(find.text('Team t2 robó la canción: +50 pts'), findsOneWidget);
      expect(find.textContaining('Sin colocación'), findsOneWidget);
    });

    testWidgets('TURN_SUMMARY con robo fallado', (tester) async {
      await _pumpTeam(
        tester,
        'TURN_SUMMARY',
        track: track(),
        turnOverrides: {'stealerTeamId': 't2', 'stealApproved': false},
      );
      expect(find.text('Team t2 falló el robo: -25 pts'), findsOneWidget);
    });

    testWidgets('sin desbordes a 360 px en estados clave', (tester) async {
      for (final st in [
        'TURN_GUESSING_TIMER',
        'STEAL_WINDOW',
        'TURN_SUMMARY',
      ]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 2400);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TeamGameScreen(
                state: TeamState.fromJson(
                  _json('team', st, me: 't2', track: track()),
                ),
                send: (e, [d = const {}]) async {},
                onExit: () {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 800));
        expect(tester.takeException(), isNull, reason: st);
      }
    });
  });

  group('equipo inactivo', () {
    for (final status in [
      'TURN_AUDIO_PLAYBACK',
      'TURN_GUESSING_TIMER',
      'BONUS_DECISION',
    ]) {
      testWidgets('$status: sin controles; ve de quién es el turno', (
        tester,
      ) async {
        await _pumpTeam(tester, status, me: 't2');
        expect(find.text('Turno de Team t1'), findsOneWidget);
        expect(find.byKey(const Key('skip')), findsNothing);
        expect(find.text('Antes'), findsNothing);
        expect(find.text('Adivinar Álbum'), findsNothing);
        expect(find.text('Pasar'), findsNothing);
      });
    }

    testWidgets('TEAM_PLACEMENT: ve su propia línea y no puede colocar', (
      tester,
    ) async {
      await _pumpTeam(
        tester,
        'TEAM_PLACEMENT',
        me: 't2',
        turnOverrides: {'timerEndsAt': null},
      );
      expect(find.text('Turno de Team t1'), findsWidgets);
      expect(find.text('Tu línea del tiempo'), findsOneWidget);
      expect(find.textContaining('Línea del tiempo de'), findsNothing);
      await tester.tap(find.byKey(const Key('card-0')));
      await tester.pump();
      expect(find.text('Antes'), findsNothing);
    });

    testWidgets('inactivo ve SU línea (no la del activo)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(500, 2400);
      addTearDown(tester.view.reset);
      final j = _json('team', 'TURN_AUDIO_PLAYBACK', me: 't2');
      (j['teams']! as List<Object?>)[1] = {
        ...team(id: 't2'),
        'timeline': [card(id: 'x', year: 1977)],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeamGameScreen(
              state: TeamState.fromJson(j),
              send: (e, [d = const {}]) async {},
              onExit: () {},
            ),
          ),
        ),
      );
      expect(find.text('1977'), findsOneWidget);
      expect(find.text('1999'), findsNothing);
    });

    testWidgets('línea vacía al inicio: sin cartas', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(500, 2400);
      addTearDown(tester.view.reset);
      final j = _json('team', 'TURN_AUDIO_PLAYBACK');
      (j['teams']! as List<Object?>)[0] = {...team(), 'timeline': <Object?>[]};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeamGameScreen(
              state: TeamState.fromJson(j),
              send: (e, [d = const {}]) async {},
              onExit: () {},
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('card-0')), findsNothing);
    });

    testWidgets('GUESSING: ve el contador', (tester) async {
      await _pumpTeam(tester, 'TURN_GUESSING_TIMER', me: 't2');
      expect(find.byKey(const Key('countdown')), findsOneWidget);
    });
  });

  group('host', () {
    testWidgets(
      'AUDIO_PLAYBACK: datos completos; modal con embed; cerrar emite embed_closed',
      (tester) async {
        final sent = await _pumpHost(tester, 'TURN_AUDIO_PLAYBACK');
        for (final t in ['Álbum: Album', 'Año: 1999', 'Playlist de: Ana']) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        expect(find.byKey(const Key('score-t1')), findsOneWidget);
        expect(find.byKey(const Key('score-t2')), findsOneWidget);
        await tester.tap(find.text('Reproducir canción'));
        // El vinilo gira sin parar en este estado: no se puede usar pumpAndSettle.
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('EMBED abc'), findsOneWidget);
        // Sin botón hasta que termina la canción.
        expect(find.byKey(const Key('close-embed')), findsNothing);
        await tester.tap(find.text('EMBED abc'));
        await tester.pump();
        expect(sent, isEmpty);
        expect(find.text('Iniciar cuenta regresiva'), findsOneWidget);
        await tester.tap(find.byKey(const Key('close-embed')));
        await tester.pump(const Duration(seconds: 1));
        expect(sent, ['host:embed_closed {}']);
      },
    );

    testWidgets(
      'Playlists en partida: quitar una emite host:update_team con el equipo',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 2400);
        addTearDown(tester.view.reset);
        final sent = <String>[];
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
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
            child: MaterialApp(
              home: Scaffold(
                body: HostGameScreen(
                  state: HostState.fromJson(
                    _json('host', 'TURN_GUESSING_TIMER', track: track()),
                  ),
                  send: (e, [d = const {}]) async =>
                      sent.add('$e ${jsonEncode(d)}'),
                  onExit: () {},
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('edit-playlists')));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Canciones en la cola: 40'), findsOneWidget);
        await tester.tap(find.byTooltip('Quitar playlist').first);
        await tester.pump();
        expect(sent, [
          'host:update_team {"teamId":"t1","players":[{"name":"Ana","playlistIds":[]}]}',
        ]);
      },
    );

    testWidgets(
      'AUDIO_PLAYBACK: si el embed no avisa, el botón sale a los 60 s',
      (tester) async {
        await _pumpHost(tester, 'TURN_AUDIO_PLAYBACK');
        await tester.tap(find.text('Reproducir canción'));
        await tester.pump(); // abre el modal (arranca el respaldo)
        await tester.pump(const Duration(seconds: 59));
        expect(find.byKey(const Key('close-embed')), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(const Key('close-embed')), findsOneWidget);
        expect(find.textContaining('No detectamos el final'), findsOneWidget);
      },
    );

    testWidgets(
      'AUDIO_PLAYBACK: un Skip con el modal abierto lo cierra sin arrancar el timer',
      (tester) async {
        final sent = <String>[];
        Future<void> pump(String id) => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HostGameScreen(
                state: HostState.fromJson(
                  _json(
                    'host',
                    'TURN_AUDIO_PLAYBACK',
                    track: {...track(), 'spotifyId': id},
                  ),
                ),
                send: (e, [d = const {}]) async =>
                    sent.add('$e ${jsonEncode(d)}'),
                onExit: () {},
                embedBuilder: _embed,
              ),
            ),
          ),
        );
        await pump('abc');
        await tester.tap(find.text('Reproducir canción'));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('EMBED abc'), findsOneWidget);
        await pump('xyz');
        for (var k = 0; k < 4; k++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(find.text('EMBED abc'), findsNothing);
        expect(find.text('Reproducir canción'), findsOneWidget);
        expect(sent, isEmpty);
      },
    );

    testWidgets(
      'GUESSING: Sí/Parcial/No habilitados y emiten host:grade_turn',
      (tester) async {
        final sent = await _pumpHost(tester, 'TURN_GUESSING_TIMER');
        expect(find.byKey(const Key('countdown')), findsOneWidget);
        expect(_enabled(tester, 'Sí'), isTrue);
        for (final l in ['Sí', 'Parcial', 'No']) {
          await tester.tap(find.text(l));
          await tester.pump();
        }
        expect(sent, [
          'host:grade_turn {"grade":"YES"}',
          'host:grade_turn {"grade":"PARTIAL"}',
          'host:grade_turn {"grade":"NO"}',
        ]);
      },
    );

    testWidgets('GUESSING: al vencer el tiempo quedan deshabilitados', (
      tester,
    ) async {
      await _pumpHost(
        tester,
        'TURN_GUESSING_TIMER',
        turnOverrides: {'timerEndsAt': 1700000000000},
      );
      for (final l in ['Sí', 'Parcial', 'No']) {
        expect(_enabled(tester, l), isFalse, reason: l);
      }
    });

    testWidgets('TEAM_PLACEMENT: el host espera; ve la línea del activo', (
      tester,
    ) async {
      await _pumpHost(
        tester,
        'TEAM_PLACEMENT',
        turnOverrides: {'timerEndsAt': null},
      );
      expect(find.text('El equipo está colocando la canción…'), findsOneWidget);
      expect(find.text('Sí'), findsNothing);
      expect(find.text('Línea del tiempo de Team t1'), findsOneWidget);
    });

    testWidgets('STEAL_WINDOW: ve la canción; Nadie roba emite next_turn', (
      tester,
    ) async {
      final sent = await _pumpHost(tester, 'STEAL_WINDOW');
      expect(find.text('Álbum: Album'), findsOneWidget);
      await tester.tap(find.text('Nadie roba · siguiente turno'));
      await tester.pump();
      expect(sent, ['host:next_turn {}']);
    });

    testWidgets('HOST_STEAL_GRADING: ve al ladrón y Aprobar/Rechazar', (
      tester,
    ) async {
      final sent = await _pumpHost(
        tester,
        'HOST_STEAL_GRADING',
        turnOverrides: {'stealerTeamId': 't2'},
      );
      expect(find.textContaining('Team t2 roba'), findsOneWidget);
      expect(find.text('Álbum: Album'), findsOneWidget);
      await tester.tap(find.text('Aprobar'));
      await tester.pump();
      await tester.tap(find.text('Rechazar'));
      await tester.pump();
      expect(sent, [
        'host:grade_steal {"approved":true}',
        'host:grade_steal {"approved":false}',
      ]);
    });

    testWidgets('HOST_BONUS_GRADING: álbum visible y Aprobar/Rechazar', (
      tester,
    ) async {
      final sent = await _pumpHost(tester, 'HOST_BONUS_GRADING');
      expect(find.text('Álbum: Album'), findsOneWidget);
      await tester.tap(find.text('Aprobar'));
      await tester.pump();
      await tester.tap(find.text('Rechazar'));
      await tester.pump();
      expect(sent, [
        'host:grade_bonus {"approved":true}',
        'host:grade_bonus {"approved":false}',
      ]);
    });

    testWidgets('TURN_SUMMARY: No/tiempo vencido dice "Sin colocación"', (
      tester,
    ) async {
      await _pumpHost(
        tester,
        'TURN_SUMMARY',
        turnOverrides: {
          'timelineCorrect': false,
          'selectedSlotIndex': null,
          'timerEndsAt': null,
        },
      );
      expect(find.textContaining('Sin colocación'), findsOneWidget);
      expect(find.textContaining('incorrecta'), findsNothing);
    });

    testWidgets('TURN_SUMMARY: resultado y Siguiente turno', (tester) async {
      final sent = await _pumpHost(
        tester,
        'TURN_SUMMARY',
        turnOverrides: {
          'timelineCorrect': false,
          'selectedSlotIndex': 0,
          'timerEndsAt': null,
        },
      );
      expect(find.textContaining('incorrecta'), findsOneWidget);
      await tester.tap(find.text('Siguiente turno'));
      await tester.pump();
      expect(sent, ['host:next_turn {}']);
    });

    testWidgets('GAME_OVER: podio', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HostGameScreen(
              state: HostState.fromJson({
                ...base('host', status: 'GAME_OVER'),
                'winnerTeamIds': ['t2'],
              }),
              send: (e, [d = const {}]) async {},
              onExit: () {},
            ),
          ),
        ),
      );
      expect(find.text('¡Ganó Team t2!'), findsOneWidget);
    });
  });

  group('game over', () {
    TeamInfo t(String id, int score) =>
        TeamInfo.fromJson({...team(id: id), 'score': score});

    testWidgets('empate de ganadores', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GameOverScreen(
              teams: [t('a', 100), t('b', 100), t('c', 50)],
              winnerTeamIds: const ['a', 'b'],
              myTeamId: 'c',
              onExit: () {},
            ),
          ),
        ),
      );
      expect(find.text('¡Empate entre Team a y Team b!'), findsOneWidget);
      expect(find.text('Team c (tú)'), findsOneWidget);
    });

    test('rankTeams comparte lugar en empates', () {
      final r = rankTeams([
        t('a', 10),
        t('b', 30),
        t('c', 30),
        t('d', 5),
      ], const []);
      expect(r.map((e) => (e.team.teamId, e.rank)), [
        ('b', 1),
        ('c', 1),
        ('a', 3),
        ('d', 4),
      ]);
    });
  });

  group('recorrido guiado y pasar el host', () {
    // Los pasos vistos se recuerdan por sala: cada test usa su propio roomCode.
    Map<String, Object?> tour(String room, {bool pass = false}) => {
      'roomCode': room,
      'settings': {...settings(), 'guidedTour': true, 'passHost': pass},
    };

    testWidgets(
      'host 1.ª ronda: timer pausado muestra el paso y «Entendido» lo arranca',
      (tester) async {
        final sent = await _pumpHost(
          tester,
          'TURN_GUESSING_TIMER',
          turnOverrides: {'timerEndsAt': null},
          extra: tour('SKP-0001'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('guide-bubble')), findsOneWidget);
        expect(find.textContaining('empiezan a correr'), findsOneWidget);
        await tester.tap(find.byKey(const Key('guide-ok')));
        await tester.pump();
        expect(find.byKey(const Key('guide-bubble')), findsNothing);
        expect(sent, ['host:start_timer {}']);
      },
    );

    testWidgets(
      '2.º turno pausado de la 1.ª ronda vuelve a mostrar el paso; botón de respaldo',
      (tester) async {
        await _pumpHost(
          tester,
          'TURN_GUESSING_TIMER',
          turnOverrides: {'timerEndsAt': null},
          extra: tour('SKP-0005'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const Key('guide-ok')));
        await tester.pump();
        // Turno 2 sobre la misma pantalla (mismo State): el paso reaparece.
        final sent = await _pumpHost(
          tester,
          'TURN_GUESSING_TIMER',
          turnOverrides: {'timerEndsAt': null, 'turnNumber': 2},
          extra: tour('SKP-0005'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('guide-bubble')), findsOneWidget);
        await tester.tap(find.byKey(const Key('start-timer')));
        await tester.pump();
        expect(sent, ['host:start_timer {}']);
      },
    );

    testWidgets('fuera de la primera ronda o sin recorrido no hay paso', (
      tester,
    ) async {
      await _pumpHost(
        tester,
        'TURN_AUDIO_PLAYBACK',
        turnOverrides: {'turnNumber': 3},
        extra: tour('SKP-0002'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('guide-bubble')), findsNothing);
      await _pumpHost(tester, 'TURN_AUDIO_PLAYBACK');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('guide-bubble')), findsNothing);
    });

    testWidgets(
      'equipo: el paso resalta Skip y el botón sigue tocable a través del hueco',
      (tester) async {
        final sent = await _pumpTeam(
          tester,
          'TURN_AUDIO_PLAYBACK',
          extra: {...tour('SKP-0003'), ..._teamsWithSkip()},
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('¡Es tu turno!'), findsOneWidget);
        await tester.tap(find.byKey(const Key('skip')));
        await tester.pump();
        expect(sent, ['team:use_skip {}']);
      },
    );

    testWidgets(
      'colocar: la guía sale en la 2.ª ronda (la 1.ª carta se coloca sola) y no en la 3.ª',
      (tester) async {
        // 2 equipos: turno 3 = 2.ª ronda.
        await _pumpTeam(
          tester,
          'TEAM_PLACEMENT',
          turnOverrides: {'turnNumber': 3},
          extra: tour('SKP-0006'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.textContaining('elige «Antes» o «Después»'),
          findsOneWidget,
        );
        await _pumpHost(
          tester,
          'TEAM_PLACEMENT',
          turnOverrides: {'turnNumber': 4},
          extra: tour('SKP-0006'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.textContaining('coloca la canción por año'),
          findsOneWidget,
        );
        await _pumpTeam(
          tester,
          'TEAM_PLACEMENT',
          turnOverrides: {'turnNumber': 5},
          extra: tour('SKP-0007'),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('guide-bubble')), findsNothing);
      },
    );

    testWidgets('pasar el host: tapa la canción hasta «Ya tengo el celular»', (
      tester,
    ) async {
      await _pumpHost(
        tester,
        'TURN_AUDIO_PLAYBACK',
        extra: tour('SKP-0004', pass: true),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pasa el celular del host'), findsOneWidget);
      expect(find.textContaining('NO sea de Team t1'), findsOneWidget);
      expect(find.byType(GameCassette), findsNothing);
      expect(find.text('Reproducir canción'), findsNothing);
      expect(find.textContaining('Modo «Pasar el host»'), findsOneWidget);
      await tester.tap(find.byKey(const Key('guide-ok')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pass-ready')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(GameCassette), findsOneWidget);
      expect(find.text('Reproducir canción'), findsOneWidget);
    });
  });
}
