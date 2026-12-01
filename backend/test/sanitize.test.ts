import assert from "node:assert/strict";
import { test } from "node:test";
import type { Match } from "../src/modules/game/contract.js";
import { toHostView, toTeamView } from "../src/modules/game/sanitize.js";
import { must, started, track } from "./helpers.js";

const SECRET = track("secret", 1995);

/** Estados del robo: el host marca NO y B roba. */
function stealStates(): Match[] {
  let m = started([track("next", 1980)], SECRET);
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  const win = m;
  m = must(m, { type: "STEAL", teamId: "B" });
  return [win, m];
}

/** Recorre todos los estados de un turno con bono. */
function everyState(): Match[] {
  const states: Match[] = [];
  let m = started([track("next", 1980)], SECRET);
  states.push(m);
  for (const a of [
    { type: "EMBED_CLOSED" },
    { type: "GRADE_TURN", grade: "YES" },
    { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 },
    { type: "BONUS_DECISION", teamId: "A", attempt: true },
    { type: "GRADE_BONUS", approved: true },
  ] as const) {
    m = must(m, a);
    states.push(m);
  }
  return states;
}

test("la vista de equipo nunca filtra la canción activa antes de TURN_SUMMARY", () => {
  for (const m of everyState()) {
    for (const teamId of ["A", "B"]) {
      const view = toTeamView(m, teamId);
      const json = JSON.stringify(view);
      const revealed = m.status === "TURN_SUMMARY" || m.status === "GAME_OVER";
      if (!revealed) {
        assert.equal(view.currentTurn?.track, null, `${m.status}: track visible`);
        // Álbum y portada nunca antes de revelar (ni dentro de la timeline durante el bono).
        assert.ok(!json.includes(SECRET.album!), `${m.status}: álbum filtrado`);
        assert.ok(!json.includes(SECRET.coverUrl!), `${m.status}: portada filtrada`);
        // Con el id se podría abrir el track en Spotify y leer el álbum.
        assert.ok(!json.includes(`"spotifyId":"${SECRET.spotifyId}"`), `${m.status}: spotifyId filtrado`);
      }
      if (m.status === "TURN_AUDIO_PLAYBACK" || m.status === "TURN_GUESSING_TIMER" || m.status === "TEAM_PLACEMENT") {
        for (const secret of [SECRET.spotifyId, SECRET.title, SECRET.artist, `"releaseYear":${SECRET.releaseYear}`]) {
          assert.ok(!json.includes(secret), `${m.status}: ${secret} filtrado`);
        }
      }
      if (revealed) assert.equal(view.currentTurn?.track?.spotifyId, SECRET.spotifyId);
    }
  }
});

test("en el robo los equipos no ven la canción pero el host sí", () => {
  const states = stealStates();
  assert.deepEqual(states.map((m) => m.status), ["STEAL_WINDOW", "HOST_STEAL_GRADING"]);
  for (const m of states) {
    for (const teamId of ["A", "B"]) {
      const view = toTeamView(m, teamId);
      const json = JSON.stringify(view);
      assert.equal(view.currentTurn?.track, null);
      for (const secret of [SECRET.spotifyId, SECRET.title, SECRET.artist, SECRET.album!, SECRET.coverUrl!, `"releaseYear":${SECRET.releaseYear}`]) {
        assert.ok(!json.includes(secret), `${m.status}: ${secret} filtrado`);
      }
    }
    assert.deepEqual(toHostView(m).currentTurn?.track, SECRET);
  }
  assert.equal(toTeamView(states[1]!, "A").currentTurn?.stealerTeamId, "B");
});

test("ninguna vista expone tokens, socketIds ni el mazo", () => {
  for (const m of everyState()) {
    m.hostSocketId = "host-socket-id";
    m.teams[0]!.socketId = "team-socket-id";
    for (const view of [toHostView(m), toTeamView(m, "A")]) {
      const json = JSON.stringify(view);
      for (const forbidden of [m.hostToken, "tok-A", "tok-B", "host-socket-id", "team-socket-id", '"next"', "remaining"]) {
        assert.ok(!json.includes(forbidden), `${m.status}: ${forbidden} filtrado`);
      }
    }
  }
});

test("el host ve la canción completa durante el turno", () => {
  const [m] = everyState();
  assert.deepEqual(toHostView(m!).currentTurn?.track, SECRET);
});
