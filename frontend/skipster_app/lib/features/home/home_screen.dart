import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_exception.dart';
import '../../core/brand.dart';
import '../../core/providers.dart';
import '../../core/router.dart';
import '../../core/session_store.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/skipster_logo.dart';
import '../../shared/widgets/fx_ambient.dart';
import '../../shared/widgets/fx_turntable.dart';
import '../../shared/widgets/neon_button.dart';
import '../../shared/widgets/neon_plate.dart';
import '../../shared/widgets/motion.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _code = TextEditingController();
  var _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_pruneGone());
  }

  /// Quita las tarjetas de salas que el servidor ya borró (canceladas por el host o por 15 min sin actividad).
  Future<void> _pruneGone() async {
    final store = ref.read(sessionStoreProvider);
    final api = ref.read(apiClientProvider);
    try {
      final gone = <String>{};
      // Solo las 5 más recientes: GET /api/rooms comparte el tope de 30/min por IP con "Unirme".
      for (final code in {for (final s in store.all().take(5)) s.roomCode}) {
        try {
          await api.getRoom(code);
        } on AppException catch (e) {
          // Sin red o rate limit: no se sabe, se conserva la tarjeta.
          if (e.code == 'ROOM_NOT_FOUND') gone.add(code);
        }
      }
      for (final s in store.all()) {
        if (gone.contains(s.roomCode)) await store.clear(s.role, s.roomCode);
      }
      if (gone.isNotEmpty && mounted) setState(() {});
    } on Object catch (e, st) {
      // Corre con unawaited: sin esto el fallo se perdería en silencio.
      debugPrint('Prune sessions failed: $e\n$st');
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    await guarded(context, action);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _create() => _run(() async {
    final room = await ref.read(apiClientProvider).createRoom();
    await ref
        .read(sessionStoreProvider)
        .save(
          Session(
            role: SessionRole.host,
            roomCode: room.roomCode,
            token: room.hostToken,
          ),
        );
    if (mounted) context.go('/host/${room.roomCode}');
  });

  /// Acepta `SKP-1234`, `skp-1234` o solo `1234`.
  String _normalizedCode() {
    final raw = _code.text.trim().toUpperCase();
    return RegExp(r'^\d{4}$').hasMatch(raw) ? 'SKP-$raw' : raw;
  }

  Future<void> _join() => _run(() async {
    final code = _normalizedCode();
    if (!roomCodeRe.hasMatch(code)) {
      throw const AppException(
        'INVALID_CODE',
        'El código debe ser como SKP-1234',
      );
    }
    // Equipo ya unido: el router lo manda a /play aunque la partida haya empezado.
    final hasSession =
        ref.read(sessionStoreProvider).read(SessionRole.team, code) != null;
    if (!hasSession) {
      final info = await ref.read(apiClientProvider).getRoom(code);
      if (!info.joinable) {
        throw const AppException('GAME_STARTED', 'La partida ya comenzó');
      }
    }
    if (mounted) context.go('/join/$code');
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: FxAmbient(child: SafeArea(child: _content(theme))),
    );
  }

  /// Vuelve a una partida guardada en este dispositivo (tras cerrar la app o el navegador).
  /// Si la sala ya no existe, el socket lo detecta, borra la sesión y regresa aquí.
  void _resume(Session s) => context.go(
    s.role == SessionRole.host ? '/host/${s.roomCode}' : '/play/${s.roomCode}',
  );

  Future<void> _forget(Session s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Olvidar la sala ${s.roomCode}?'),
        content: Text(
          s.role == SessionRole.host
              ? 'Ya no podrás controlar esa partida desde este dispositivo.'
              : 'Tu equipo ya no podrá volver a entrar desde este dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
            child: const Text('Olvidar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(sessionStoreProvider).clear(s.role, s.roomCode);
    if (mounted) setState(() {});
  }

  Widget _content(ThemeData theme) {
    final saved = ref.read(sessionStoreProvider).all();
    return ResponsiveBody(
      children: [
        const SizedBox(height: 8),
        const Center(child: SlamIn(child: SkipsterLogo.full(width: 280))),
        const SizedBox(height: 12),
        const FxEnter(index: 3, child: FxTurntable()),
        const SizedBox(height: 20),
        if (saved.isNotEmpty) ...[
          FxEnter(
            index: 4,
            child: _SavedSessions(
              sessions: saved,
              onResume: _busy ? null : _resume,
              onForget: _busy ? null : _forget,
            ),
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 12),
        FxEnter(
          index: 5,
          dx: -0.15,
          child: NeonButton(
            label: 'CREAR PARTIDA',
            subtitle: 'Soy el host',
            color: Brand.neonYellow,
            animated: false,
            onPressed: _busy ? null : _create,
          ),
        ),
        const SizedBox(height: 28),
        FxEnter(
          index: 6,
          dx: 0.15,
          child: TextField(
            controller: _code,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.go,
            inputFormatters: [LengthLimitingTextInputFormatter(8)],
            style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 3),
            decoration: const InputDecoration(
              labelText: 'Código de sala',
              hintText: 'SKP-1234',
              prefixIcon: Icon(Icons.vpn_key_outlined),
            ),
            onSubmitted: (_) => _busy ? null : _join(),
          ),
        ),
        const SizedBox(height: 12),
        FxEnter(
          index: 7,
          dx: 0.15,
          child: NeonButton(
            label: 'UNIRME COMO EQUIPO',
            subtitle: 'Tengo un código',
            color: Brand.punkMagenta,
            onPressed: _busy ? null : _join,
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Partidas guardadas en este dispositivo a las que se puede volver.
class _SavedSessions extends StatelessWidget {
  const _SavedSessions({
    required this.sessions,
    required this.onResume,
    required this.onForget,
  });

  final List<Session> sessions;
  final void Function(Session)? onResume;
  final void Function(Session)? onForget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radiusM),
        border: Border.all(
          color: Brand.electricCyan,
          width: Brand.neonBorderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            sessions.length == 1 ? 'Partida en curso' : 'Partidas en curso',
            style: theme.textTheme.titleMedium,
          ),
          for (final s in sessions)
            Row(
              children: [
                Icon(
                  s.role == SessionRole.host ? Icons.mic : Icons.groups,
                  color: Brand.neonYellow,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${s.roomCode} · '
                    '${s.role == SessionRole.host ? 'Host' : 'Equipo'}',
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
                FilledButton(
                  // El tema usa ancho mínimo infinito; en un Row aplastaba el texto.
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: onResume == null ? null : () => onResume!(s),
                  child: const Text('Volver'),
                ),
                IconButton(
                  tooltip: 'Olvidar',
                  icon: const Icon(Icons.close),
                  onPressed: onForget == null ? null : () => onForget!(s),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
