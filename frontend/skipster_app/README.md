# Skipster · Flutter app

**English** · [Español](README.es.md)

The client of **Skipster**, a real-time multiplayer music trivia game. One codebase runs on the web (Flutter Web), Android and iOS. It only renders the state the server sends and emits player intents; every rule, timer and score lives in the backend (see the [main README](../../README.md)).

<p align="center"><img src="../../docs/readme/skipster.gif" width="300" alt="Skipster: animated home, neon lightning on timeline placement and confetti"></p>

---

## What the app does

| Screen | Route | Who | What happens there |
| :-- | :-- | :-- | :-- |
| Home | `/` | Everyone | Create a game (becomes the Host) or join with a room code (`SKP-1234`, `skp-1234` or just `1234`). Lists the games saved on this device to resume them, and removes those the server already deleted (cancelled by the Host or idle for 15 min). |
| Join | `/join/:roomCode` | Team | Pick a team name (prefilled with `Equipo N`) and enter the room. It is the link the Host shares. |
| Host lobby | `/host/:roomCode` | Host | Room code and invite link, teams and their status, kick teams, cancel the room and edit the rules in collapsible sections: game mode (Classic / Trivia), deck mode, win condition, goals, seconds per turn, guided tour and "pass the host". |
| Team lobby | `/play/:roomCode` | Team | Add players and their public Spotify playlists (or pick an already registered player with all their playlists) and mark the team as ready. |
| Host console | `/host/:roomCode` | Host | Once the game starts: plays the song with the official Spotify embed, sees the full track, runs the timer and grades answers (Yes / Partial / No), bonus and steals. |
| Team game | `/play/:roomCode` | Team | Its own timeline (pick the slot with the Before/After arrows), skip with a token, steal during the 5 s window, the red **¡RESPONDER!** button in Trivia and the final podium. Never receives the song in play. |

Routes have guards: they normalize the code and redirect based on the session saved on the device (a team that already joined goes straight to `/play`).

### Look and feel

- Native dark mode with a neon identity (magenta, cyan and yellow) and bundled Montserrat + Inter fonts, so it works offline.
- Animations: squash & stretch on buttons, elastic page transitions, a spinning turntable and ambient background on Home, a **neon lightning bolt** when placing a card, a counter that counts points up, confetti on a correct answer and a shake on a miss.
- Every animation stops when the system asks to reduce motion (`MediaQuery.disableAnimations`).
- Guided tour for the first round: steps with an arrow pointing at the control; the turn timer waits for the Host to read it.

| Host lobby | Lightning on placement | Turn summary |
| :--: | :--: | :--: |
| <img src="../../play_store/captura_1_lobby_host.png" width="220"> | <img src="../../docs/readme/rayo_flecha.png" width="220"> | <img src="../../play_store/captura_6_resumen.png" width="220"> |

---

## Project structure

```text
frontend/skipster_app/
├── lib/
│   ├── main.dart                    # Loads SharedPreferences and starts the ProviderScope
│   ├── app.dart                     # MaterialApp.router with the theme and the global grain overlay
│   ├── core/
│   │   ├── config.dart              # API_URL / PUBLIC_URL via --dart-define (no secrets)
│   │   ├── router.dart              # go_router: 4 routes, session guards and elastic transition
│   │   ├── api_client.dart          # REST (dio): rooms, playlist import, player search
│   │   ├── socket_service.dart      # Socket.IO: join/rejoin with backoff, acks, server notices
│   │   ├── socket_transport.dart    # Thin seam over socket_io_client (fake in tests)
│   │   ├── session_store.dart       # Saved session per (role, room) to reconnect after a reload
│   │   ├── providers.dart           # Riverpod providers (API, sessions, socket per room, state)
│   │   ├── app_exception.dart       # Expected error with a readable message
│   │   ├── brand.dart / theme.dart  # Brand tokens and dark Material 3 theme
│   ├── models/                      # Server state with hand-written fromJson (no build_runner)
│   │   ├── room_state.dart          # HostState / TeamState: separate types on purpose
│   │   ├── room_settings.dart       # Room settings; missing fields take their default
│   │   ├── match_status.dart        # Exhaustive enum: an unknown status is an error
│   │   ├── turn_state.dart, team_info.dart, cards.dart, api_models.dart
│   │   └── models.dart              # Barrel export
│   ├── features/
│   │   ├── home/home_screen.dart
│   │   ├── lobby/                   # join_screen, host_lobby_screen, team_lobby_screen, settings_editor
│   │   ├── host/host_game_screen.dart   # Host console: one body per MatchStatus
│   │   └── team/                    # team_game_screen, timeline_view, game_over_screen (podium)
│   └── shared/
│       ├── snack.dart               # Runs an action and shows errors as a SnackBar
│       └── widgets/
│           ├── room_scaffold.dart   # Common room frame: reconnection, server notices, leaving the room
│           ├── motion.dart          # Squash & stretch, SlamIn, LightningFlash, ConfettiBurst, reduceMotion()
│           ├── fx_ambient.dart, fx_turntable.dart, fx_waveform.dart, vinyl_disc.dart, waveform_bars.dart
│           ├── game_header.dart     # Neon scoreboard with progress toward the goal
│           ├── game_turn_result.dart, turn_result.dart, track_details.dart
│           ├── guide_overlay.dart   # Guided tour steps
│           ├── countdown.dart       # Countdown corrected for server clock skew
│           ├── neon_button.dart, neon_plate.dart, async_button.dart, skip_coins.dart, …
│           └── spotify_embed/       # Conditional import: <iframe> on web, WebView on Android/iOS
├── test/                            # Widget and unit tests (fake socket transport, fixtures)
├── assets/
│   ├── fonts/                       # Montserrat and Inter (OFL)
│   └── images/                      # Logo, icon and skip token
├── web/                             # index.html, manifest, icons and privacy.html (Play Store)
├── android/  ios/                   # Native shells; Android release signed with android/key.properties
├── analysis_options.yaml            # flutter_lints + strict-casts, strict-inference, strict-raw-types
└── pubspec.yaml
```

### Key decisions

- **The server is in charge.** The app only renders `room:state_host` / `room:state_team` and sends intents with an ack. A team's state type has no Host fields, so the team UI can't ask for them.
- **Reconnection.** `roomCode` + token are saved in `shared_preferences` (`localStorage` on web). Reloading the page or locking the phone rejoins the room automatically; a session replaced from another device stops instead of looping.
- **Strict parsing.** Models reject wrong types and unknown statuses with `FormatException` instead of silently falling back to a default.
- **No secrets.** The client only knows the backend's public URL. `SPOTIFY_WORKER_SECRET` never appears here.

---

## Running it

Requirements: Flutter with Dart ≥ 3.14 and the backend running (see the [main README](../../README.md#getting-started)).

```bash
flutter pub get
flutter run -d chrome --web-port 8080          # backend at http://localhost:3001
```

| Define | Default | Use |
| :-- | :-- | :-- |
| `API_URL` | Web release: same origin (the backend serves the SPA). Otherwise `http://localhost:3001` | Backend URL |
| `PUBLIC_URL` | Current origin on web; `API_URL` on mobile | Origin of the invite link |

### Release builds

```bash
flutter build web --release --no-web-resources-cdn
flutter build apk --release \
  --dart-define=API_URL=https://skipster.eviniegra.qzz.io \
  --dart-define=PUBLIC_URL=https://skipster.eviniegra.qzz.io
flutter build appbundle --release   # same defines; signed with android/key.properties
```

The Play Store steps are in `.claude/docs/publicar_play_store.md`.

### Tests

```bash
flutter analyze && flutter test
```

They cover models, the HTTP client, the socket service (with an in-memory fake transport), lobbies, game screens, the timeline, the countdown and the animations. The 3-browser E2E against the web build lives in `backend/test/e2e-browser/`.
