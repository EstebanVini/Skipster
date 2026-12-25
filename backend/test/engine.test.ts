import assert from "node:assert/strict";
import { test } from "node:test";
import { STEAL_WINDOW_MS, apply, isSlotCorrect, nextTeamName, spreadDeck } from "../src/modules/game/engine.js";
import type { Match } from "../src/modules/game/contract.js";
import { lobby, must, owned, started, track } from "./helpers.js";

const card = (y: number) => ({ ...track(String(y), y) });

test("isSlotCorrect: bordes ±∞ e igualdad con cartas adyacentes", () => {
  const tl = [card(1990), card(2000)];
  assert.equal(isSlotCorrect(tl, 0, 1800), true); // antes de la primera
  assert.equal(isSlotCorrect(tl, 0, 1995), false);
  assert.equal(isSlotCorrect(tl, 1, 1995), true); // entre
  assert.equal(isSlotCorrect(tl, 2, 2024), true); // después de la última
  assert.equal(isSlotCorrect(tl, 2, 1999), false);
  // Mismo año que la carta adyacente: ambos lados valen.
  assert.equal(isSlotCorrect(tl, 0, 1990), true);
  assert.equal(isSlotCorrect(tl, 1, 1990), true);
  assert.equal(isSlotCorrect(tl, 1, 2000), true);
  assert.equal(isSlotCorrect(tl, 2, 2000), true);
  assert.equal(isSlotCorrect(tl, 3, 2000), false); // fuera de rango
  assert.equal(isSlotCorrect([], 0, 1500), true);
});

test("lobby: no inicia sin 2 equipos listos, nombres únicos, ready exige playlist", () => {
  let m = lobby();
  m = must(m, { type: "JOIN_TEAM", teamId: "A", name: "Rojo", reconnectToken: "t", socketId: null });
  const dup = apply(m, { type: "JOIN_TEAM", teamId: "B", name: "rojo", reconnectToken: "t2", socketId: null }, new Date());
  assert.equal(dup.ok || dup.code, "NAME_TAKEN");
  const noPl = apply(m, { type: "TOGGLE_READY", teamId: "A", isReady: true }, new Date());
  assert.equal(noPl.ok || noPl.code, "NO_PLAYLISTS");
  const start = apply(m, { type: "START", deck: [{ ...track("x", 2000), ownerTeamIds: [] }] }, new Date());
  assert.equal(start.ok || start.code, "NOT_ENOUGH_TEAMS");
});

test("KICK_TEAM solo en LOBBY; settings rechaza initialCards >= targetTimelineLength", async () => {
  let m = lobby();
  m = must(m, { type: "JOIN_TEAM", teamId: "A", name: "Rojo", reconnectToken: "t", socketId: "s" });
  assert.equal(must(m, { type: "KICK_TEAM", teamId: "A" }).teams.length, 0);
  const inGame = apply(started([], track("song", 1995)), { type: "KICK_TEAM", teamId: "A" }, new Date());
  assert.equal(inGame.ok || inGame.code, "INVALID_STATE");
  const { settingsSchema } = await import("../src/modules/game/contract.js");
  assert.equal(settingsSchema.safeParse({ initialCards: 3, targetTimelineLength: 2 }).success, false);
  assert.equal(settingsSchema.safeParse({ initialCards: 1, targetTimelineLength: 2 }).success, true);
});

test("START reparte carta inicial y abre turno 1 del primer equipo", () => {
  const m = started([], track("song", 1995));
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.deepEqual(m.teams.map((t) => t.timeline.map((c) => c.releaseYear)), [[2000], [1990]]);
  assert.equal(m.currentTurn?.activeTeamIndex, 0);
  assert.equal(m.currentTurn?.track?.spotifyId, "song");
  assert.deepEqual(m.deck.usedTrackIds, ["initA", "initB", "song"]);
});

test("turno completo: acierto + Sí → bono aprobado mantiene carta y suma", () => {
  let m = started([track("next", 1980)], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(1_000));
  assert.equal(m.status, "TURN_GUESSING_TIMER");
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 31_000);
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  assert.equal(m.status, "TEAM_PLACEMENT");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.status, "BONUS_DECISION");
  assert.equal(m.teams[0]!.score, 100);
  assert.deepEqual(m.teams[0]!.timeline.map((c) => c.releaseYear), [1995, 2000]);
  m = must(m, { type: "BONUS_DECISION", teamId: "A", attempt: true });
  m = must(m, { type: "GRADE_BONUS", approved: false });
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.teams[0]!.score, 75); // 100 - 25
  assert.equal(m.teams[0]!.timeline.length, 2); // el bono fallido no quita la carta
  m = must(m, { type: "NEXT_TURN" });
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
  assert.equal(m.currentTurn?.turnNumber, 2);
  assert.equal(m.currentTurn?.track?.spotifyId, "next");
});

test("puntuación: Parcial +50 sin bono; colocación incorrecta 0, sin carta y abre robo", () => {
  {
    let m = started([], track("song", 2010));
    m = must(m, { type: "EMBED_CLOSED" });
    m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
    m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 });
    assert.equal(m.status, "TURN_SUMMARY");
    assert.equal(m.teams[0]!.score, 50);
    assert.equal(m.teams[0]!.timeline.length, 2);
  }
  let m = started([], track("song", 2010));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 }); // 2010 antes de 2000: incorrecto
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.currentTurn?.timelineCorrect, false);
  assert.equal(m.teams[0]!.score, 0);
  assert.equal(m.teams[0]!.timeline.length, 1);
});

test("bonusOnPartial habilita el bono con Parcial", () => {
  let m = started([], track("song", 2010), { bonusOnPartial: true });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 });
  assert.equal(m.status, "BONUS_DECISION");
});

test("bono: cuenta atrás de bonusDecisionSeconds; al vencer pasa solo y una decisión tardía no cuenta", () => {
  const toBonus = () => {
    let m = started([], track("song", 2010), { bonusDecisionSeconds: 10 });
    m = must(m, { type: "EMBED_CLOSED" });
    m = must(m, { type: "GRADE_TURN", grade: "YES" });
    return must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 }, new Date(5_000));
  };
  let m = toBonus();
  assert.equal(m.status, "BONUS_DECISION");
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 15_000);
  const early = apply(m, { type: "BONUS_EXPIRED" }, new Date(10_000));
  assert.equal(early.ok || early.code, "TIMER_NOT_EXPIRED");
  m = must(m, { type: "BONUS_EXPIRED" }, new Date(15_000));
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.currentTurn?.bonusAttempted, false);
  assert.equal(m.currentTurn?.timerEndsAt, null);
  assert.equal(m.teams[0]!.score, 100);

  // A tiempo: intenta el bono y se detiene el timer.
  m = must(toBonus(), { type: "BONUS_DECISION", teamId: "A", attempt: true }, new Date(14_000));
  assert.equal(m.status, "HOST_BONUS_GRADING");
  assert.equal(m.currentTurn?.timerEndsAt, null);

  // Tarde (antes de que corra BONUS_EXPIRED): cuenta como pasar.
  m = must(toBonus(), { type: "BONUS_DECISION", teamId: "A", attempt: true }, new Date(15_000));
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.currentTurn?.bonusAttempted, false);
});

test("skip: gasta ficha, cambia canción, máximo 1 por turno, solo el equipo activo", () => {
  let m = started([track("b", 1970), track("a", 1960)], track("song", 1995));
  m.teams[0]!.skips = 2;
  const other = apply(m, { type: "USE_SKIP", teamId: "B" }, new Date());
  assert.equal(other.ok || other.code, "NOT_YOUR_TURN");
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "USE_SKIP", teamId: "A" });
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  assert.equal(m.currentTurn?.track?.spotifyId, "a");
  assert.deepEqual([m.teams[0]!.skips, m.teams[0]!.score], [1, 0]);
  const again = apply(m, { type: "USE_SKIP", teamId: "A" }, new Date());
  assert.equal(again.ok || again.code, "SKIP_USED");
});

test("skip con mazo vacío falla sin cobrar", () => {
  const m = started([], track("song", 1995));
  m.teams[0]!.skips = 1;
  const r = apply(m, { type: "USE_SKIP", teamId: "A" }, new Date());
  assert.equal(r.ok || r.code, "DECK_EMPTY");
});

test("timer: expiración prematura se ignora; al vencer pasa a STEAL_WINDOW con hostGrade NO", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  const early = apply(m, { type: "TIMER_EXPIRED" }, new Date(10_000));
  assert.equal(early.ok || early.code, "TIMER_NOT_EXPIRED");
  m = must(m, { type: "TIMER_EXPIRED" }, new Date(30_000));
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.currentTurn?.hostGrade, "NO");
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 30_000 + STEAL_WINDOW_MS);
  const late = apply(m, { type: "GRADE_TURN", grade: "YES" }, new Date(30_001));
  assert.equal(late.ok || late.code, "INVALID_STATE");
  const place = apply(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 }, new Date(30_001));
  assert.equal(place.ok || place.code, "INVALID_STATE");
  assert.equal(m.teams[0]!.timeline.length, 1);
  assert.equal(m.teams[0]!.score, 0);
});

test("grade antes de expirar detiene el timer; una expiración tardía falla", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" }, new Date(5_000));
  assert.equal(m.status, "TEAM_PLACEMENT");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  assert.equal(m.currentTurn?.hostGrade, "PARTIAL");
  const r = apply(m, { type: "TIMER_EXPIRED" }, new Date(30_000));
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("select_slot solo en TEAM_PLACEMENT y solo el equipo activo", () => {
  let m = started([], track("song", 1995));
  for (const state of [m, (m = must(m, { type: "EMBED_CLOSED" }))]) {
    const r = apply(state, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 }, new Date());
    assert.equal(r.ok || r.code, "INVALID_STATE");
  }
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  const other = apply(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 0 }, new Date());
  assert.equal(other.ok || other.code, "NOT_YOUR_TURN");
  const bad = apply(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 2 }, new Date());
  assert.equal(bad.ok || bad.code, "INVALID_SLOT");
});

test("línea vacía (initialCards 0): al calificar la carta se coloca sola en el hueco 0 y persiste entre turnos", () => {
  let m = started([track("next", 1980)], track("song", 1995), { initialCards: 0 });
  assert.deepEqual(m.teams.map((t) => t.timeline.length), [0, 0]);
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  assert.equal(m.status, "BONUS_DECISION"); // sin pasar por TEAM_PLACEMENT
  assert.equal(m.currentTurn?.selectedSlotIndex, 0);
  assert.equal(m.currentTurn?.timelineCorrect, true);
  assert.equal(m.teams[0]!.score, 100);
  m = must(m, { type: "BONUS_DECISION", teamId: "A", attempt: false });
  m = must(m, { type: "NEXT_TURN" }); // turno de B
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  assert.equal(m.status, "TURN_SUMMARY");
  assert.deepEqual(m.teams.map((t) => t.timeline.map((c) => c.releaseYear)), [[1995], [1980]]);
});

test("línea vacía: con cartas la colocación sigue siendo manual; un robo aprobado con línea vacía se coloca solo", () => {
  let m = started([track("next", 1980)], track("song", 1995), { initialCards: 0 });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  m.teams[1]!.skips = 1;
  m = must(m, { type: "STEAL", teamId: "B" });
  m = must(m, { type: "GRADE_STEAL", approved: true });
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.currentTurn?.stealTimelineCorrect, true);
  assert.deepEqual(m.teams[1]!.timeline.map((c) => c.releaseYear), [1995]);
  assert.equal(m.teams[1]!.score, 50);
  let n = started([], track("song", 1995)); // initialCards 1: hay que elegir hueco
  n = must(n, { type: "EMBED_CLOSED" });
  n = must(n, { type: "GRADE_TURN", grade: "YES" });
  assert.equal(n.status, "TEAM_PLACEMENT");
});

test("UPDATE_SETTINGS fusiona un parcial, valida el resultado y solo vale en LOBBY", () => {
  const m = must(lobby({ pointsExact: 120 }), { type: "UPDATE_SETTINGS", settings: { turnTimerSeconds: 90, gameMode: "TRIVIA" } });
  assert.equal(m.settings.turnTimerSeconds, 90);
  assert.equal(m.settings.gameMode, "TRIVIA");
  assert.equal(m.settings.pointsExact, 120); // lo no enviado se conserva
  for (const bad of [{ turnTimerSeconds: 5 }, { deckMode: "X" }, { initialCards: 3, targetTimelineLength: 2 }, { targetPoints: 10 }]) {
    const r = apply(lobby(), { type: "UPDATE_SETTINGS", settings: bad }, new Date());
    assert.equal(r.ok || r.code, "INVALID_INPUT", JSON.stringify(bad));
  }
  const r = apply(started([], track("song", 1995)), { type: "UPDATE_SETTINGS", settings: { turnTimerSeconds: 90 } }, new Date());
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("initialCards vale 0 por defecto", () => {
  assert.equal(lobby().settings.initialCards, 0);
});

test("acciones fuera de estado son rechazadas sin mutar", () => {
  const m = started([], track("song", 1995));
  for (const a of [{ type: "NEXT_TURN" }, { type: "GRADE_TURN", grade: "YES" }, { type: "GRADE_BONUS", approved: true }] as const) {
    const r = apply(m, a, new Date());
    assert.equal(r.ok || r.code, "INVALID_STATE");
  }
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
});

test("victoria al alcanzar targetTimelineLength; mazo agotado termina por puntaje", () => {
  let m = started([track("x", 1950)], track("song", 1995), { targetTimelineLength: 2, winCondition: "CARDS" });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.status, "GAME_OVER"); // en cuanto coloca, sin esperar al siguiente turno
  assert.deepEqual(m.winnerTeamIds, ["A"]);

  let n = started([], track("song", 1995));
  n = must(n, { type: "EMBED_CLOSED" });
  n = must(n, { type: "GRADE_TURN", grade: "PARTIAL" });
  n = must(n, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  n = must(n, { type: "NEXT_TURN" });
  assert.equal(n.status, "GAME_OVER");
  assert.deepEqual(n.winnerTeamIds, ["A"]);
});

test("mazo agotado con empate → varios ganadores", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 }); // 1995 después de 2000: incorrecto, 0 pts
  m = must(m, { type: "NEXT_TURN" }); // STEAL_WINDOW: nadie roba
  assert.equal(m.status, "GAME_OVER");
  assert.deepEqual(m.winnerTeamIds, ["A", "B"]);
});

test("apply no muta el estado de entrada", () => {
  const m = started([], track("song", 1995));
  const snapshot = structuredClone(m);
  must(m, { type: "EMBED_CLOSED" });
  assert.deepEqual(m, snapshot);
});

test("calificar tras vencer el tiempo (antes de TIMER_EXPIRED) cuenta como NO", () => {
  let m = started([], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "YES" }, new Date(31_000));
  assert.equal(m.currentTurn?.hostGrade, "NO");
  assert.equal(m.status, "STEAL_WINDOW");
});

test("TEAM_PLACEMENT: el host solo puede saltar el turno si el equipo activo está desconectado", () => {
  let m = started([track("next", 2001)], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "YES" }, new Date(1_000));
  m = must(m, { type: "SET_TEAM_SOCKET", teamId: "A", socketId: "s1" });
  const blocked = apply(m, { type: "NEXT_TURN" }, new Date(2_000));
  assert.equal(blocked.ok || blocked.code, "INVALID_STATE");
  m = must(m, { type: "SET_TEAM_SOCKET", teamId: "A", socketId: null });
  m = must(m, { type: "NEXT_TURN" }, new Date(3_000));
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
});

/** Turno de A que falla: el host marca NO. */
const stealWindow = (settings: Partial<Match["settings"]> = {}) => {
  let m = started([track("next", 2001)], track("song", 1995), settings);
  m.teams[1]!.skips = 1; // B tiene 1 ficha para robar
  m = must(m, { type: "EMBED_CLOSED" });
  return must(m, { type: "GRADE_TURN", grade: "NO" });
};

test("NO del host: sin colocación, sin carta, 0 puntos y se abre el robo", () => {
  const m = stealWindow();
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.currentTurn?.timelineCorrect, false);
  assert.equal(m.currentTurn?.stealerTeamId, null);
  assert.equal(m.currentTurn?.stealApproved, null);
  assert.equal(m.teams[0]!.timeline.length, 1);
  assert.equal(m.teams[0]!.score, 0);
});

test("colocación incorrecta con Sí → STEAL_WINDOW sin carta ni puntos", () => {
  let m = started([], track("song", 2010));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.status, "STEAL_WINDOW");
  assert.equal(m.teams[0]!.timeline.length, 1);
  assert.equal(m.teams[0]!.score, 0);
});

test("robo rechazado resta pointsStealFail y cierra el turno; la línea no cambia", () => {
  let m = stealWindow();
  m = must(m, { type: "STEAL", teamId: "B" });
  assert.equal(m.status, "HOST_STEAL_GRADING");
  assert.equal(m.currentTurn?.stealerTeamId, "B");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  m = must(m, { type: "GRADE_STEAL", approved: false });
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.currentTurn?.stealApproved, false);
  assert.equal(m.teams[1]!.score, -25);
  assert.equal(m.teams[1]!.skips, 0);
  assert.deepEqual(m.teams.map((t) => t.timeline.length), [1, 1]);
});

test("robo aprobado → STEAL_PLACEMENT: ficha de skip; colocación correcta mete la carta ordenada y suma", () => {
  let m = stealWindow(); // canción 1995; B tiene [1990]
  m = must(m, { type: "STEAL", teamId: "B" });
  m = must(m, { type: "GRADE_STEAL", approved: true });
  assert.equal(m.status, "STEAL_PLACEMENT");
  assert.equal(m.teams[1]!.skips, 1);
  assert.equal(apply(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 }, new Date()).ok, false);
  assert.equal((apply(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 }, new Date()) as { code: string }).code, "NOT_YOUR_TURN");
  const far = apply(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 5 }, new Date());
  assert.equal(far.ok || far.code, "INVALID_SLOT");
  m = must(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 1 });
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.currentTurn?.stealSlotIndex, 1);
  assert.equal(m.currentTurn?.stealTimelineCorrect, true);
  assert.deepEqual(m.teams[1]!.timeline.map((c) => c.releaseYear), [1990, 1995]);
  assert.equal(m.teams[1]!.score, 50);
  assert.equal(m.teams[0]!.timeline.length, 1);
});

test("robo aprobado con colocación incorrecta: pierde la carta y suma pointsStealFail", () => {
  let m = stealWindow();
  m = must(m, { type: "STEAL", teamId: "B" });
  m = must(m, { type: "GRADE_STEAL", approved: true });
  m = must(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 0 }); // 1995 antes de 1990: incorrecto
  assert.equal(m.status, "TURN_SUMMARY");
  assert.equal(m.currentTurn?.stealTimelineCorrect, false);
  assert.equal(m.teams[1]!.score, -25);
  assert.equal(m.teams[1]!.timeline.length, 1);
});

test("STEAL_PLACEMENT: salida de emergencia solo si el ladrón está desconectado", () => {
  let m = stealWindow();
  m = must(m, { type: "STEAL", teamId: "B" });
  m = must(m, { type: "GRADE_STEAL", approved: true });
  m = must(m, { type: "SET_TEAM_SOCKET", teamId: "B", socketId: "s" });
  assert.equal((apply(m, { type: "NEXT_TURN" }, new Date()) as { code: string }).code, "INVALID_STATE");
  m = must(m, { type: "SET_TEAM_SOCKET", teamId: "B", socketId: null });
  m = must(m, { type: "NEXT_TURN" });
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
});

test("robar cuesta 1 ficha de skip (no puntos); NO_SKIPS sin fichas", () => {
  const broke = stealWindow();
  broke.teams[1]!.skips = 0;
  assert.equal((apply(broke, { type: "STEAL", teamId: "B" }, new Date(2_000)) as { code: string }).code, "NO_SKIPS");
  let m = stealWindow();
  m = must(m, { type: "STEAL", teamId: "B" });
  assert.deepEqual([m.teams[1]!.skips, m.teams[1]!.skipsUsed, m.teams[1]!.score], [0, 1, 0]);
  m = must(m, { type: "GRADE_STEAL", approved: false });
  assert.equal(m.teams[1]!.score, -25); // solo pointsStealFail
});

test("skip con ficha cuenta en skipsUsed; sin ficha no se puede (NO_SKIPS, sin cobrar puntos)", () => {
  let m = started([track("a", 2001), track("b", 2002), track("c", 2003)], track("song", 1995));
  const broke = apply(m, { type: "USE_SKIP", teamId: "A" }, new Date());
  assert.equal(broke.ok || broke.code, "NO_SKIPS");
  m.teams[0]!.skips = 1;
  m = must(m, { type: "USE_SKIP", teamId: "A" });
  assert.deepEqual([m.teams[0]!.skips, m.teams[0]!.skipsUsed, m.teams[0]!.score], [0, 1, 0]);
});

test("ventana de robo: timerEndsAt = now+5s; STEAL_EXPIRED avanza solo al vencer; un steal a tiempo lo limpia", () => {
  let m = started([track("next", 2001)], track("song", 1995));
  m.teams[1]!.skips = 1;
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  m = must(m, { type: "GRADE_TURN", grade: "NO" }, new Date(1_000));
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 1_000 + STEAL_WINDOW_MS);
  const early = apply(m, { type: "STEAL_EXPIRED" }, new Date(2_000));
  assert.equal(early.ok || early.code, "TIMER_NOT_EXPIRED");
  const next = must(m, { type: "STEAL_EXPIRED" }, new Date(6_000));
  assert.equal(next.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(next.currentTurn?.activeTeamIndex, 1);
  const stolen = must(must(m, { type: "STEAL", teamId: "B" }, new Date(2_000)), { type: "GRADE_STEAL", approved: false });
  assert.equal((apply(stolen, { type: "STEAL_EXPIRED" }, new Date(9_000)) as { code: string }).code, "INVALID_STATE");
});

test("skip con ficha no cuesta; YES en grade suma ficha; robo aprobado también", () => {
  let m = started([track("b", 1970), track("a", 1960)], track("song", 1995));
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  assert.equal(m.teams[0]!.skips, 1);
  let n = started([track("b", 1970), track("a", 1960)], track("song", 1995));
  n.teams[0]!.skips = 1;
  n = must(n, { type: "USE_SKIP", teamId: "A" });
  assert.equal(n.teams[0]!.skips, 0);
  assert.equal(n.teams[0]!.score, 0);
  const p = must(started([track("a", 1960)], track("song", 1995), { initialCards: 1 }), { type: "EMBED_CLOSED" });
  const partial = must(p, { type: "GRADE_TURN", grade: "PARTIAL" });
  assert.equal(partial.teams[0]!.skips, 0);
});

test("el equipo activo no puede robar y el segundo ladrón falla", () => {
  let m = stealWindow();
  const own = apply(m, { type: "STEAL", teamId: "A" }, new Date(2_000));
  assert.equal(own.ok || own.code, "CANNOT_STEAL");
  m = must(m, { type: "STEAL", teamId: "B" });
  const second = apply(m, { type: "STEAL", teamId: "B" }, new Date());
  assert.equal(second.ok || second.code, "INVALID_STATE");
  const early = apply(started([], track("s", 1990)), { type: "STEAL", teamId: "B" }, new Date());
  assert.equal(early.ok || early.code, "INVALID_STATE");
  const grade = apply(stealWindow(), { type: "GRADE_STEAL", approved: true }, new Date());
  assert.equal(grade.ok || grade.code, "INVALID_STATE");
});

test("NEXT_TURN desde STEAL_WINDOW (nadie roba) avanza; en HOST_STEAL_GRADING no", () => {
  const m = stealWindow();
  const next = must(m, { type: "NEXT_TURN" });
  assert.equal(next.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(next.currentTurn?.activeTeamIndex, 1);
  assert.equal(next.currentTurn?.stealerTeamId, null);
  const grading = must(m, { type: "STEAL", teamId: "B" });
  const r = apply(grading, { type: "NEXT_TURN" }, new Date());
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("pointsStealWin/pointsStealFail: defaults y rangos", async () => {
  const { settingsSchema } = await import("../src/modules/game/contract.js");
  const s = settingsSchema.parse({});
  assert.equal(s.pointsStealWin, 50);
  assert.equal(s.pointsStealFail, -25);
  assert.ok(!("pointsTimelineOnly" in s));
  assert.equal(settingsSchema.safeParse({ pointsStealWin: -1 }).success, false);
  assert.equal(settingsSchema.safeParse({ pointsStealFail: 1 }).success, false);
});

test("años repetidos: el hueco dentro de un tramo vale si lo es el borde previo o el posterior", () => {
  const tl = [card(2000), card(2000)];
  assert.equal(isSlotCorrect(tl, 1, 2001), true); // equivale al hueco 2
  assert.equal(isSlotCorrect(tl, 1, 1999), true); // equivale al hueco 0
  assert.equal(isSlotCorrect(tl, 1, 2000), true);
  assert.equal(isSlotCorrect(tl, 0, 2001), false);
  assert.equal(isSlotCorrect(tl, 2, 1999), false);
  const three = [card(1990), card(2000), card(2000), card(2000), card(2010)];
  assert.equal(isSlotCorrect(three, 2, 2005), true);
  assert.equal(isSlotCorrect(three, 3, 1995), true);
  assert.equal(isSlotCorrect(three, 2, 1980), false); // fuera de ambos bordes
  assert.equal(isSlotCorrect(three, 2, 2015), false);
});

test("SELECT_SLOT con años repetidos inserta ordenado, no en el índice tocado", () => {
  const years = (m: ReturnType<typeof started>) => m.teams[0]!.timeline.map((c) => c.releaseYear);
  const place = (year: number, slot: number) => {
    let m = started([], track("song", year), { initialCards: 0 });
    m.teams[0]!.timeline = [card(2000), card(2000)];
    m = must(m, { type: "EMBED_CLOSED" });
    m = must(m, { type: "GRADE_TURN", grade: "PARTIAL" });
    return must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: slot });
  };
  const a = place(2001, 1);
  assert.equal(a.currentTurn?.timelineCorrect, true);
  assert.deepEqual(years(a), [2000, 2000, 2001]);
  const b = place(1999, 1);
  assert.equal(b.currentTurn?.timelineCorrect, true);
  assert.deepEqual(years(b), [1999, 2000, 2000]);
  const c = place(2001, 0);
  assert.equal(c.currentTurn?.timelineCorrect, false);
  assert.deepEqual(years(c), [2000, 2000]);
});

test("nextTeamName: Equipo N único", () => {
  assert.equal(nextTeamName([]), "Equipo 1");
  assert.equal(nextTeamName([{ name: "Rojo" }]), "Equipo 2");
  assert.equal(nextTeamName([{ name: "equipo 2" }]), "Equipo 3");
});

test("settings nuevos: defaults y rangos", async () => {
  const { settingsSchema } = await import("../src/modules/game/contract.js");
  const s = settingsSchema.parse({});
  assert.deepEqual(
    [s.gameMode, s.deckMode, s.winCondition, s.targetPoints, s.pointsTriviaFail, s.pointsSkipPenalty],
    ["CLASSIC", "MIXED", "BOTH", 1000, -25, -75],
  );
  assert.equal(settingsSchema.safeParse({ targetPoints: 49 }).success, false);
  assert.equal(settingsSchema.safeParse({ pointsTriviaFail: 1 }).success, false);
});

test("deckMode OWN/INVERTED: el equipo activo solo recibe canciones válidas; sin ninguna → fin por puntaje", () => {
  const mine = owned(track("mine", 1980), ["A"]);
  const theirs = owned(track("theirs", 1970), ["B"]);
  // Mazo [..., theirs, mine]: pop sacaría "mine" primero en MIXED.
  const own = started([theirs, mine, owned(track("m2", 1960), ["A"])], owned(track("first", 1995), ["A"]), { deckMode: "OWN", initialCards: 0 });
  assert.equal(own.currentTurn?.track?.spotifyId, "first");
  const inv = started([mine, owned(track("t2", 1960), ["B"])], owned(track("first", 1995), ["B"]), { deckMode: "INVERTED", initialCards: 0 });
  assert.equal(inv.currentTurn?.track?.spotifyId, "first");
  // NEXT_TURN: B en OWN solo recibe "theirs".
  let m = must(own, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  m = must(m, { type: "NEXT_TURN" });
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
  assert.equal(m.currentTurn?.track?.spotifyId, "theirs");
  assert.ok(!("ownerTeamIds" in m.currentTurn!.track!));
  // A no tiene más canciones propias en el siguiente turno (m2 sí; "mine" también). Se agotan las de B → fin por puntaje.
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  m.teams[0]!.score = 10;
  m = must(m, { type: "NEXT_TURN" }); // A: "mine"
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  m = must(m, { type: "NEXT_TURN" }); // B: ya no queda ninguna suya
  assert.equal(m.status, "GAME_OVER");
  assert.deepEqual(m.winnerTeamIds, ["A"]);
});

test("START valida canciones suficientes por equipo según deckMode", () => {
  const setup = (deckMode: "OWN" | "INVERTED" | "MIXED") => {
    let m = lobby({ deckMode, initialCards: 0 });
    for (const id of ["A", "B"]) {
      m = must(m, { type: "JOIN_TEAM", teamId: id, name: id, reconnectToken: id, socketId: null });
      m = must(m, { type: "UPDATE_TEAM", teamId: id, players: [{ playerId: id, name: id, playlistIds: ["x"] }] });
      m = must(m, { type: "TOGGLE_READY", teamId: id, isReady: true });
    }
    return m;
  };
  const deck = [owned(track("a", 1990), ["A"]), owned(track("b", 1991), ["A"])];
  assert.equal((apply(setup("OWN"), { type: "START", deck }, new Date()) as { code: string }).code, "NOT_ENOUGH_TRACKS");
  assert.equal(apply(setup("INVERTED"), { type: "START", deck }, new Date()).ok, false); // A no tiene canciones ajenas
  assert.equal(apply(setup("MIXED"), { type: "START", deck }, new Date()).ok, true);
  assert.equal(apply(setup("OWN"), { type: "START", deck: [...deck, owned(track("c", 1992), ["B"])] }, new Date()).ok, true);
});

test("winCondition: BOTH exige cartas y puntos; POINTS/CARDS uno; varios → más puntos; empate → varios", () => {
  const base = (settings: Partial<Match["settings"]>, a: [number, number], b: [number, number]) => {
    let m = started([track("x", 1960)], track("song", 1995), { initialCards: 0, targetTimelineLength: 2, targetPoints: 100, ...settings });
    m.teams[0]!.timeline = Array.from({ length: a[0] }, (_, i) => card(1900 + i));
    m.teams[0]!.score = a[1];
    m.teams[1]!.timeline = Array.from({ length: b[0] }, (_, i) => card(1900 + i));
    m.teams[1]!.score = b[1];
    return must(m, { type: "EMBED_CLOSED" }); // cualquier acción revisa la victoria
  };
  assert.equal(base({ winCondition: "BOTH" }, [2, 50], [1, 500]).status, "TURN_GUESSING_TIMER");
  assert.deepEqual(base({ winCondition: "BOTH" }, [2, 100], [1, 500]).winnerTeamIds, ["A"]);
  assert.deepEqual(base({ winCondition: "POINTS" }, [9, 99], [0, 100]).winnerTeamIds, ["B"]);
  assert.deepEqual(base({ winCondition: "CARDS" }, [2, 10], [3, 200]).winnerTeamIds, ["B"]);
  assert.deepEqual(base({ winCondition: "CARDS" }, [2, 10], [2, 10]).winnerTeamIds, ["A", "B"]);
});

// ---- Trivia ----
const trivia = (settings: Partial<Match["settings"]> = {}) =>
  started([track("next", 2001)], track("song", 1995), { gameMode: "TRIVIA", ...settings });

test("Trivia: sin turno asignado (activeTeamIndex -1); buzz en AUDIO arranca el timer del primero", () => {
  let m = trivia();
  assert.equal(m.currentTurn?.activeTeamIndex, -1);
  assert.equal((apply(m, { type: "USE_SKIP", teamId: "A" }, new Date()) as { code: string }).code, "INVALID_STATE");
  assert.equal((apply(m, { type: "BUZZ", teamId: "Z" }, new Date()) as { code: string }).code, "TEAM_NOT_FOUND");
  m = must(m, { type: "BUZZ", teamId: "B" }, new Date(1_000));
  assert.equal(m.status, "TURN_GUESSING_TIMER");
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 31_000);
  assert.equal((apply(m, { type: "BUZZ", teamId: "A" }, new Date()) as { code: string }).code, "INVALID_STATE");
});

test("Trivia: EMBED_CLOSED sin turno → TRIVIA_BUZZ; buzz allí toma el turno; en Clásico BUZZ no existe", () => {
  let m = must(trivia(), { type: "EMBED_CLOSED" });
  assert.equal(m.status, "TRIVIA_BUZZ");
  m = must(m, { type: "BUZZ", teamId: "A" });
  assert.equal(m.status, "TURN_GUESSING_TIMER");
  assert.equal(m.currentTurn?.activeTeamIndex, 0);
  const classic = apply(started([], track("song", 1995)), { type: "BUZZ", teamId: "A" }, new Date());
  assert.equal(classic.ok || classic.code, "INVALID_STATE");
});

test("Trivia: nadie pulsa → NEXT_TURN en TRIVIA_BUZZ pasa al siguiente turno, otra vez sin dueño", () => {
  let m = must(trivia(), { type: "EMBED_CLOSED" });
  m = must(m, { type: "NEXT_TURN" });
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(m.currentTurn?.activeTeamIndex, -1);
  assert.equal(m.currentTurn?.turnNumber, 2);
  assert.equal(m.currentTurn?.track?.spotifyId, "next");
});

test("Trivia: fallar (NO, timer, colocación) cuesta pointsTriviaFail y abre robo; Clásico no penaliza", () => {
  const buzzed = () => must(trivia(), { type: "BUZZ", teamId: "A" }, new Date(0));
  const no = must(buzzed(), { type: "GRADE_TURN", grade: "NO" }, new Date(1_000));
  assert.equal(no.teams[0]!.score, -25);
  assert.equal(no.status, "STEAL_WINDOW");
  const timeout = must(buzzed(), { type: "TIMER_EXPIRED" }, new Date(30_000));
  assert.equal(timeout.teams[0]!.score, -25);
  let wrong = must(trivia(), { type: "BUZZ", teamId: "A" });
  wrong = must(wrong, { type: "GRADE_TURN", grade: "YES" });
  wrong = must(wrong, { type: "SELECT_SLOT", teamId: "A", slotIndex: 1 }); // 1995 después de 2000: incorrecto
  assert.equal(wrong.teams[0]!.score, -25);
  assert.equal(wrong.status, "STEAL_WINDOW");
  const classic = must(must(started([], track("song", 1995)), { type: "EMBED_CLOSED" }), { type: "GRADE_TURN", grade: "NO" });
  assert.equal(classic.teams[0]!.score, 0);
});

test("Trivia: el skip conserva el turno del que pulsó", () => {
  let m = must(trivia(), { type: "BUZZ", teamId: "B" });
  m.teams[1]!.skips = 1;
  m = must(m, { type: "USE_SKIP", teamId: "B" });
  assert.equal(m.status, "TURN_AUDIO_PLAYBACK");
  assert.equal(m.currentTurn?.activeTeamIndex, 1);
  assert.equal(m.teams[1]!.score, 0);
  assert.equal(m.currentTurn?.track?.spotifyId, "next");
  assert.equal((apply(m, { type: "BUZZ", teamId: "A" }, new Date()) as { code: string }).code, "INVALID_STATE");
  m = must(m, { type: "EMBED_CLOSED" });
  assert.equal(m.status, "TURN_GUESSING_TIMER"); // vuelve a correr su timer
});

test("Trivia: robo desde el turno del que falló; deckMode se ignora (MIXED)", () => {
  const t = started([owned(track("n", 2001), ["B"])], owned(track("song", 1995), ["B"]), {
    gameMode: "TRIVIA", deckMode: "OWN",
  });
  t.teams[1]!.skips = 1;
  assert.equal(t.currentTurn?.track?.spotifyId, "song");
  let m = must(t, { type: "BUZZ", teamId: "A" }); // A no es dueño pero igual juega la canción
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  assert.equal((apply(m, { type: "STEAL", teamId: "A" }, new Date(2_000)) as { code: string }).code, "CANNOT_STEAL");
  m = must(m, { type: "STEAL", teamId: "B" });
  assert.equal(m.status, "HOST_STEAL_GRADING");
});

test("un robo que llega tras vencer la ventana ya no cuenta", () => {
  const m = stealWindow(); // ventana abierta en t=1000, vence en 6000
  const late = apply(m, { type: "STEAL", teamId: "B" }, new Date(6_000));
  assert.equal(late.ok || late.code, "INVALID_STATE");
});

test("robo con ficha permitido aunque el equipo esté en negativo", () => {
  const m = stealWindow();
  m.teams[1]!.score = -75;
  const r = apply(m, { type: "STEAL", teamId: "B" }, new Date(2_000));
  assert.equal(r.ok, true);
});

test("recorrido guiado: 1.ª ronda con timer pausado hasta START_TIMER; desde la 2.ª corre solo", () => {
  let m = started([track("b", 2001), track("c", 2002), track("d", 2003)], track("a", 1995), { guidedTour: true });
  m = must(m, { type: "EMBED_CLOSED" }, new Date(0));
  assert.equal(m.status, "TURN_GUESSING_TIMER");
  assert.equal(m.currentTurn?.timerEndsAt, null);
  assert.equal((apply(m, { type: "TIMER_EXPIRED" }, new Date(99_000)) as { code: string }).code, "INVALID_STATE");
  const graded = must(m, { type: "GRADE_TURN", grade: "YES" }, new Date(99_000)); // pausado: calificar vale
  assert.equal(graded.currentTurn?.hostGrade, "YES");
  m = must(m, { type: "START_TIMER" }, new Date(1_000));
  assert.equal(m.currentTurn?.timerEndsAt?.getTime(), 1_000 + m.settings.turnTimerSeconds * 1000);
  const again = must(m, { type: "START_TIMER" }, new Date(5_000)); // idempotente
  assert.equal(again.currentTurn?.timerEndsAt?.getTime(), m.currentTurn?.timerEndsAt?.getTime());
  // Turnos 1 y 2 (2 equipos) pausados; el 3 ya no.
  m = must(m, { type: "GRADE_TURN", grade: "NO" }, new Date(2_000));
  m = must(m, { type: "NEXT_TURN" }, new Date(3_000));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(3_000));
  assert.equal(m.currentTurn?.turnNumber, 2);
  assert.equal(m.currentTurn?.timerEndsAt, null);
  m = must(m, { type: "GRADE_TURN", grade: "NO" }, new Date(4_000));
  m = must(m, { type: "NEXT_TURN" }, new Date(5_000));
  m = must(m, { type: "EMBED_CLOSED" }, new Date(5_000));
  assert.equal(m.currentTurn?.turnNumber, 3);
  assert.ok(m.currentTurn?.timerEndsAt);
});

test("START_TIMER fuera de TURN_GUESSING_TIMER es INVALID_STATE", () => {
  const m = started([], track("a", 1995));
  assert.equal((apply(m, { type: "START_TIMER" }, new Date()) as { code: string }).code, "INVALID_STATE");
});

test("victoria por puntos a mitad de turno: termina al colocar, sin abrir el bono", () => {
  let m = started([track("x", 1960)], track("song", 1995), { winCondition: "POINTS", targetPoints: 100 });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "YES" });
  m = must(m, { type: "SELECT_SLOT", teamId: "A", slotIndex: 0 });
  assert.equal(m.status, "GAME_OVER");
  assert.deepEqual(m.winnerTeamIds, ["A"]);
  assert.equal(m.currentTurn?.timerEndsAt, null); // sin timer del bono pendiente
  assert.equal(apply(m, { type: "BONUS_DECISION", teamId: "A", attempt: true }, new Date()).ok, false);
});

test("victoria por robo: el ladrón que llega al objetivo gana en ese momento", () => {
  let m = started([track("x", 1960)], track("song", 1995), { winCondition: "POINTS", targetPoints: 50 });
  m = must(m, { type: "EMBED_CLOSED" });
  m = must(m, { type: "GRADE_TURN", grade: "NO" });
  m.teams[1]!.skips = 1;
  m = must(m, { type: "STEAL", teamId: "B" });
  m = must(m, { type: "GRADE_STEAL", approved: true });
  m = must(m, { type: "SELECT_SLOT", teamId: "B", slotIndex: 1 /* B tiene 1990 */ });
  assert.equal(m.status, "GAME_OVER");
  assert.deepEqual(m.winnerTeamIds, ["B"]);
});

test("UPDATE_SETTINGS: Trivia pone el objetivo en 500 y Clásico en 1000, salvo que el parcial lo traiga", () => {
  let m = must(lobby(), { type: "UPDATE_SETTINGS", settings: { gameMode: "TRIVIA" } });
  assert.equal(m.settings.targetPoints, 500);
  m = must(m, { type: "UPDATE_SETTINGS", settings: { targetPoints: 700 } });
  assert.equal(m.settings.targetPoints, 700); // sin cambio de modo se respeta
  m = must(m, { type: "UPDATE_SETTINGS", settings: { gameMode: "CLASSIC" } });
  assert.equal(m.settings.targetPoints, 1000);
  m = must(m, { type: "UPDATE_SETTINGS", settings: { gameMode: "TRIVIA", targetPoints: 300 } });
  assert.equal(m.settings.targetPoints, 300);
});

test("RENAME_TEAM: solo en LOBBY y sin chocar con otro equipo (mayúsculas no importan)", () => {
  let m = lobby();
  for (const id of ["A", "B"]) m = must(m, { type: "JOIN_TEAM", teamId: id, name: `Team ${id}`, reconnectToken: `tok-${id}`, socketId: null });
  m = must(m, { type: "RENAME_TEAM", teamId: "A", name: "Los Rockeros" });
  assert.equal(m.teams[0]!.name, "Los Rockeros");
  m = must(m, { type: "RENAME_TEAM", teamId: "A", name: "los rockeros" }); // el propio nombre no choca
  assert.equal((apply(m, { type: "RENAME_TEAM", teamId: "B", name: "LOS ROCKEROS" }, new Date()) as { code: string }).code, "NAME_TAKEN");
  assert.equal((apply(m, { type: "RENAME_TEAM", teamId: "Z", name: "X" }, new Date()) as { code: string }).code, "TEAM_NOT_FOUND");
  const r = apply(started([], track("song", 1995)), { type: "RENAME_TEAM", teamId: "A", name: "X" }, new Date());
  assert.equal(r.ok || r.code, "INVALID_STATE");
});

test("spreadDeck: nunca 3 seguidas con una playlist o persona en común, salvo que no quede otra", () => {
  const deck = [
    ...Array.from({ length: 8 }, (_, i) => ({ id: `a${i}`, g: ["pl:a", "who:ana"] })),
    ...Array.from({ length: 2 }, (_, i) => ({ id: `b${i}`, g: ["pl:b", "who:ana"] })), // misma persona, otra playlist
    ...Array.from({ length: 4 }, (_, i) => ({ id: `c${i}`, g: ["pl:c", "who:beto"] })),
  ];
  const out = spreadDeck(deck, (t) => t.g);
  assert.equal(out.length, deck.length);
  assert.deepEqual(new Set(out.map((t) => t.id)).size, deck.length);
  const who = out.map((t) => t.g[1]);
  // 10 de ana y 4 de beto: ana,ana,beto ×4 + ana,ana cabe sin 3 seguidas.
  for (let i = 2; i < who.length; i++) assert.ok(!(who[i] === who[i - 1] && who[i] === who[i - 2]), `3 seguidas en ${i}: ${who.join()}`);
  const two = spreadDeck([{ g: ["pl:a"] }, { g: ["pl:a"] }, { g: ["pl:a"] }, { g: ["pl:b"] }, { g: ["pl:b"] }, { g: ["pl:b"] }], (t) => t.g);
  const pl = two.map((t) => t.g[0]);
  for (let i = 2; i < pl.length; i++) assert.ok(!(pl[i] === pl[i - 1] && pl[i] === pl[i - 2]), pl.join());
  // Una sola playlist: no hay otra opción y salen todas.
  assert.equal(spreadDeck([{ g: ["pl:a"] }, { g: ["pl:a"] }, { g: ["pl:a"] }], (t) => t.g).length, 3);
});

test("nombres: se quitan caracteres invisibles/de control y espacios repetidos antes de validar", async () => {
  const { payloads } = await import("../src/modules/game/contract.js");
  const parse = (teamName: string) => payloads["lobby:rename_team"].safeParse({ roomCode: "SKP-1234", teamName });
  const ok = parse("  Equipo\u200B   1\u202E ");
  assert.equal(ok.success && ok.data.teamName, "Equipo 1");
  assert.equal(parse("\u200B\u2060 ").success, false);
  assert.equal(parse("x".repeat(41)).success, false);
});

test("UPDATE_PLAYLISTS: en partida cambia jugadores y rearma el mazo sin las ya jugadas; nunca en LOBBY ni vacío", () => {
  const m = started([track("old", 1980)], track("song", 1995));
  const players = [{ playerId: "p", name: "Ana", playlistIds: ["pl2"] }];
  const deck = ["song", "initA", "new1", "new2"].map((id) => ({ ...track(id, 2000), ownerTeamIds: ["A"] }));
  const r = must(m, { type: "UPDATE_PLAYLISTS", teamId: "A", players, deck });
  assert.deepEqual(r.deck.remaining.map((d) => d.spotifyId), ["new1", "new2"]);
  assert.deepEqual(r.teams[0]!.players, players);
  assert.equal(r.currentTurn?.track?.spotifyId, "song"); // la canción del turno no cambia
  const empty = apply(m, { type: "UPDATE_PLAYLISTS", teamId: "A", players: [], deck: deck.slice(0, 2) }, new Date());
  assert.equal(empty.ok || empty.code, "NOT_ENOUGH_TRACKS");
  const own = structuredClone(m);
  own.settings.deckMode = "OWN";
  const starve = apply(own, { type: "UPDATE_PLAYLISTS", teamId: "B", players: [], deck }, new Date());
  assert.equal(starve.ok || starve.code, "NOT_ENOUGH_TRACKS"); // B se queda sin canciones propias
  const inLobby = apply(lobby(), { type: "UPDATE_PLAYLISTS", teamId: "A", players, deck }, new Date());
  assert.equal(inLobby.ok || inLobby.code, "INVALID_STATE");
});
