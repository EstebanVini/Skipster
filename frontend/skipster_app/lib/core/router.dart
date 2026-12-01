import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/lobby/host_lobby_screen.dart';
import '../features/lobby/join_screen.dart';
import '../features/lobby/team_lobby_screen.dart';
import 'session_store.dart';

final roomCodeRe = RegExp(r'^SKP-\d{4}$');

/// Rutas del maestro §8.1. Los redirects usan la sesión guardada (lectura síncrona).
GoRouter buildRouter(SessionStore store) {
  /// Normaliza el código (mayúsculas) y delega la regla de sesión a [check].
  String? guard(
    GoRouterState st,
    String prefix,
    String? Function(String code) check,
  ) {
    final raw = st.pathParameters['roomCode'] ?? '';
    final code = raw.toUpperCase();
    if (!roomCodeRe.hasMatch(code)) return '/';
    if (code != raw) return '/$prefix/$code';
    return check(code);
  }

  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: '/host/:roomCode',
        redirect: (_, st) => guard(
          st,
          'host',
          (c) => store.read(SessionRole.host, c) == null ? '/' : null,
        ),
        builder: (_, st) =>
            HostLobbyScreen(roomCode: st.pathParameters['roomCode']!),
      ),
      GoRoute(
        path: '/join/:roomCode',
        redirect: (_, st) => guard(
          st,
          'join',
          (c) => store.read(SessionRole.team, c) == null ? null : '/play/$c',
        ),
        builder: (_, st) =>
            JoinScreen(roomCode: st.pathParameters['roomCode']!),
      ),
      GoRoute(
        path: '/play/:roomCode',
        redirect: (_, st) => guard(
          st,
          'play',
          (c) => store.read(SessionRole.team, c) == null ? '/join/$c' : null,
        ),
        builder: (_, st) =>
            TeamLobbyScreen(roomCode: st.pathParameters['roomCode']!),
      ),
    ],
    errorBuilder: (_, _) => const HomeScreen(),
  );
}
