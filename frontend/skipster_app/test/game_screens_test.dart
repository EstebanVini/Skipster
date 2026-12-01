import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/features/host/host_game_screen.dart';
import 'package:skipster_app/features/team/game_over_screen.dart';
import 'package:skipster_app/features/team/team_game_screen.dart';
import 'package:skipster_app/models/models.dart';

import 'fixtures.dart';

/// Estado con turno de t1 (activo). `me` decide quién ve la pantalla de equipo.
Map<String, Object?> _json(
  String role,
  String status, {
  Map<String, Object?> turnOverrides = const {},
  Object? track,
  String me = 't1',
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
};

Future<List<String>> _pumpTeam(
  WidgetTester tester,
  String status, {
  String me = 't1',
  Map<String, Object?> turnOverrides = const {},
  Object? track,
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
            _json('host', status, track: track(), turnOverrides: turnOverrides),
          ),
          send: (e, [d = const {}]) async => sent.add('$e ${jsonEncode(d)}'),
          onExit: () {},
          embedBuilder: (id) => Text('EMBED $id'),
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

void main() {
  group('equipo activo', () {
    testWidgets('AUDIO_PLAYBACK: Skip con penalización; sin slots', (
      tester,
    ) async {
      final sent = await _pumpTeam(tester, 'TURN_AUDIO_PLAYBACK');
      expect(find.text('Es tu turno'), findsOneWidget);
      expect(_enabled(tester, 'Hacer Skip (-25 pts)'), isTrue);
      expect(find.text('+ Colocar aquí'), findsNothing);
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

    testWidgets('GUESSING: slots interactivos emiten team:select_slot', (
      tester,
    ) async {
      final sent = await _pumpTeam(tester, 'TURN_GUESSING_TIMER');
      expect(find.byKey(const Key('countdown')), findsOneWidget);
      expect(
        find.text('+ Colocar aquí'),
        findsNWidgets(2),
      ); // 1 carta -> 2 huecos
      await tester.tap(find.byKey(const Key('slot-1')));
      await tester.pump();
      expect(sent, ['team:select_slot {"slotIndex":1}']);
    });

    testWidgets('HOST_GRADING: ni slots ni Skip; marca el hueco elegido', (
      tester,
    ) async {
      await _pumpTeam(
        tester,
        'HOST_GRADING',
        turnOverrides: {'selectedSlotIndex': 0, 'timerEndsAt': null},
      );
      expect(find.text('+ Colocar aquí'), findsNothing);
      expect(find.byKey(const Key('skip')), findsNothing);
      expect(find.textContaining('Elegido: Antes de 1999'), findsOneWidget);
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
        expect(find.text('+ Colocar aquí'), findsNothing);
        expect(find.text('Adivinar Álbum'), findsNothing);
        expect(find.text('Pasar'), findsNothing);
      });
    }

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
        expect(sent, isEmpty);
        await tester.tap(find.byKey(const Key('close-embed')));
        await tester.pump(const Duration(seconds: 1));
        expect(sent, ['host:embed_closed {}']);
      },
    );

    testWidgets('GUESSING: contador; calificar deshabilitado', (tester) async {
      await _pumpHost(tester, 'TURN_GUESSING_TIMER');
      expect(find.byKey(const Key('countdown')), findsOneWidget);
      expect(_enabled(tester, 'Sí'), isFalse);
    });

    testWidgets('HOST_GRADING: Sí/Parcial/No emiten host:grade_turn', (
      tester,
    ) async {
      final sent = await _pumpHost(
        tester,
        'HOST_GRADING',
        turnOverrides: {'timerEndsAt': null, 'selectedSlotIndex': 1},
      );
      for (final l in ['Sí', 'Parcial', 'No']) {
        await tester.tap(find.text(l));
        await tester.pump();
      }
      expect(sent, [
        'host:grade_turn {"grade":"YES"}',
        'host:grade_turn {"grade":"PARTIAL"}',
        'host:grade_turn {"grade":"NO"}',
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

    testWidgets('TURN_SUMMARY: resultado y Siguiente turno', (tester) async {
      final sent = await _pumpHost(
        tester,
        'TURN_SUMMARY',
        turnOverrides: {'timelineCorrect': false, 'timerEndsAt': null},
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
}
