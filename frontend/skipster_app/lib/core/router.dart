import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../features/lobby/host_lobby_screen.dart';
import '../features/lobby/join_screen.dart';
import '../features/lobby/team_lobby_screen.dart';
import '../shared/widgets/motion.dart';
import 'session_store.dart';

/// Página con transición de "pop" elástico (slide + scale, ~350ms).
/// Con reducción de movimiento se muestra sin transición.
Page<void> popPage(GoRouterState st, Widget child) =>
    CustomTransitionPage<void>(
      key: st.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: const Duration(milliseconds: 250),
      transitionsBuilder: (context, animation, _, child) {
        if (reduceMotion(context)) return child;
        final pop = CurvedAnimation(
          parent: animation,
          curve: Curves.elasticOut,
          reverseCurve: Curves.easeIn,
        );
        final slide = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.12),
              end: Offset.zero,
            ).animate(slide),
            child: ScaleTransition(
              scale: Tween(begin: 0.88, end: 1.0).animate(pop),
              child: child,
            ),
          ),
        );
      },
    );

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
      GoRoute(
        path: '/',
        pageBuilder: (_, st) => popPage(st, const HomeScreen()),
      ),
      GoRoute(
        path: '/host/:roomCode',
        redirect: (_, st) => guard(
          st,
          'host',
          (c) => store.read(SessionRole.host, c) == null ? '/' : null,
        ),
        pageBuilder: (_, st) => popPage(
          st,
          HostLobbyScreen(roomCode: st.pathParameters['roomCode']!),
        ),
      ),
      GoRoute(
        path: '/join/:roomCode',
        redirect: (_, st) => guard(
          st,
          'join',
          (c) => store.read(SessionRole.team, c) == null ? null : '/play/$c',
        ),
        pageBuilder: (_, st) =>
            popPage(st, JoinScreen(roomCode: st.pathParameters['roomCode']!)),
      ),
      GoRoute(
        path: '/play/:roomCode',
        redirect: (_, st) => guard(
          st,
          'play',
          (c) => store.read(SessionRole.team, c) == null ? '/join/$c' : null,
        ),
        pageBuilder: (_, st) => popPage(
          st,
          TeamLobbyScreen(roomCode: st.pathParameters['roomCode']!),
        ),
      ),
    ],
    errorBuilder: (_, _) => const HomeScreen(),
  );
}
