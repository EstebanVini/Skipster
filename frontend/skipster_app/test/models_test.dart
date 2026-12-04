import 'package:flutter_test/flutter_test.dart';
import 'package:skipster_app/models/models.dart';

import 'fixtures.dart';

void main() {
  group('MatchStatus.parse', () {
    test('parsea los 12 estados', () {
      const wire = [
        'LOBBY',
        'TURN_AUDIO_PLAYBACK',
        'TURN_GUESSING_TIMER',
        'TRIVIA_BUZZ',
        'TEAM_PLACEMENT',
        'BONUS_DECISION',
        'HOST_BONUS_GRADING',
        'STEAL_WINDOW',
        'HOST_STEAL_GRADING',
        'STEAL_PLACEMENT',
        'TURN_SUMMARY',
        'GAME_OVER',
      ];
      expect(wire.map(MatchStatus.parse), MatchStatus.values);
    });

    test('rechaza valores desconocidos o no string', () {
      expect(() => MatchStatus.parse('PAUSED'), throwsFormatException);
      expect(() => MatchStatus.parse(null), throwsFormatException);
      expect(() => MatchStatus.parse(3), throwsFormatException);
    });
  });

  group('RoomSettings', () {
    test('roundtrip y enums estrictos', () {
      final r = RoomSettings.fromJson(settings());
      expect(RoomSettings.fromJson(r.toJson()).deckMode, DeckMode.mixed);
      expect(
        r.copyWith(winCondition: WinCondition.cards).toJson()['winCondition'],
        'CARDS',
      );
      expect(
        () => RoomSettings.fromJson({...settings(), 'gameMode': 'X'}),
        throwsFormatException,
      );
    });

    test('otra versión del servidor: faltan o sobran campos', () {
      // Regresión "Invalid settings": cliente y servidor de versiones distintas.
      final r = RoomSettings.fromJson(
        {...settings(), 'pointsStealCost': 25}
          ..remove('guidedTour')
          ..remove('pointsExact'),
      );
      expect(r.guidedTour, isTrue);
      expect(r.pointsExact, const RoomSettings().pointsExact);
      expect(() => RoomSettings.fromJson(null), throwsFormatException);
    });
  });

  group('HostState', () {
    test('lobby sin turno', () {
      final s = HostState.fromJson(base('host'));
      expect(s.status, MatchStatus.lobby);
      expect(s.currentTurn, isNull);
      expect(s.teams, hasLength(2));
      expect(s.teams.first.players.single.name, 'Ana');
      expect(s.settings.turnTimerSeconds, 30);
    });

    test('turno con canción completa y timer en ms', () {
      final s = HostState.fromJson(
        base(
          'host',
          status: 'TURN_GUESSING_TIMER',
          currentTurn: turn(track: track()),
        ),
      );
      expect(s.currentTurn?.track?.sourcePlaylistOwner, 'Ana');
      expect(s.currentTurn?.timerEndsAt, 1700000030000);
      expect(s.currentTurn?.hostGrade, isNull);
    });

    test('turno con robo y ajustes de robo', () {
      final s = HostState.fromJson(
        base(
          'host',
          status: 'HOST_STEAL_GRADING',
          currentTurn: turn()
            ..['stealerTeamId'] = 't2'
            ..['stealApproved'] = true,
        ),
      );
      expect(s.status, MatchStatus.hostStealGrading);
      expect(s.currentTurn?.stealerTeamId, 't2');
      expect(s.currentTurn?.stealApproved, isTrue);
      expect(s.settings.pointsStealWin, 50);
      expect(s.settings.pointsStealFail, -25);
      expect(s.settings.gameMode, GameMode.classic);
      expect(s.settings.targetPoints, 1000);
    });

    test('rechaza un turno sin campos de robo', () {
      final t = turn()..remove('stealerTeamId');
      expect(
        () => HostState.fromJson(base('host', currentTurn: t)),
        throwsFormatException,
      );
    });

    test('rechaza un payload de equipo', () {
      final json = base('team')..['myTeamId'] = 't1';
      expect(() => HostState.fromJson(json), throwsFormatException);
    });

    test('rechaza si falta un campo o tiene tipo incorrecto', () {
      for (final key in base('host').keys) {
        final json = base('host')..remove(key);
        expect(
          () => HostState.fromJson(json),
          throwsFormatException,
          reason: key,
        );
      }
      final bad = base('host')..['deckRemaining'] = '40';
      expect(() => HostState.fromJson(bad), throwsFormatException);
    });

    test('rechaza ajustes, equipos o cartas incompletos', () {
      expect(
        () => HostState.fromJson(
          base('host')..['settings'] = {'pointsExact': 'x'},
        ),
        throwsFormatException,
      );
      final noName = team()..remove('name');
      expect(
        () => HostState.fromJson(base('host')..['teams'] = [noName]),
        throwsFormatException,
      );
      final badCard = team()..['timeline'] = [card()..remove('releaseYear')];
      expect(
        () => HostState.fromJson(base('host')..['teams'] = [badCard]),
        throwsFormatException,
      );
    });

    test('rechaza estado desconocido y grade desconocido', () {
      expect(
        () => HostState.fromJson(base('host', status: 'PAUSED')),
        throwsFormatException,
      );
      final t = turn()..['hostGrade'] = 'MAYBE';
      expect(
        () => HostState.fromJson(base('host', currentTurn: t)),
        throwsFormatException,
      );
    });
  });

  group('TeamState', () {
    Map<String, Object?> teamJson({
      String status = 'LOBBY',
      Object? currentTurn,
    }) =>
        base('team', status: status, currentTurn: currentTurn)
          ..['myTeamId'] = 't2';

    test('parsea y resuelve mi equipo', () {
      final s = TeamState.fromJson(teamJson());
      expect(s.me?.teamId, 't2');
      expect(s.me?.isReady, isFalse);
    });

    test('track null mientras se juega y presente en el resumen', () {
      final playing = TeamState.fromJson(
        teamJson(status: 'TURN_GUESSING_TIMER', currentTurn: turn()),
      );
      expect(playing.currentTurn?.track, isNull);
      final summary = TeamState.fromJson(
        teamJson(
          status: 'TURN_SUMMARY',
          currentTurn: turn(track: track()),
        ),
      );
      expect(summary.currentTurn?.track?.title, 'Song');
    });

    test('carta con datos ocultados durante el bono (spotifyId vacío)', () {
      final hidden = {
        ...card(),
        'spotifyId': '',
        'album': null,
        'coverUrl': null,
      };
      final t = team()..['timeline'] = [hidden];
      final s = TeamState.fromJson(
        teamJson(status: 'BONUS_DECISION', currentTurn: turn())
          ..['teams'] = [t],
      );
      expect(s.teams.single.timeline.single.album, isNull);
    });

    test('rechaza payload de host o sin myTeamId', () {
      expect(() => TeamState.fromJson(base('host')), throwsFormatException);
      expect(() => TeamState.fromJson(base('team')), throwsFormatException);
    });

    test('me es null si el equipo ya no existe', () {
      final s = TeamState.fromJson(teamJson()..['myTeamId'] = 'zzz');
      expect(s.me, isNull);
    });
  });

  group('modelos REST', () {
    test('PlaylistSummary con owner null', () {
      final p = PlaylistSummary.fromJson({
        'id': 'x1',
        'name': 'Mix',
        'owner': null,
        'totalTracks': 10,
        'playableTracks': 8,
      });
      expect(p.playableTracks, 8);
      expect(
        () => PlaylistSummary.fromJson({'id': 'x1'}),
        throwsFormatException,
      );
    });

    test('CreatedRoom ignora inviteUrl y exige token', () {
      final r = CreatedRoom.fromJson({
        'roomCode': 'SKP-0001',
        'hostToken': 'tok',
        'inviteUrl': 'http://x',
      });
      expect(r.roomCode, 'SKP-0001');
      expect(
        () => CreatedRoom.fromJson({'roomCode': 'SKP-0001'}),
        throwsFormatException,
      );
    });
  });
}
