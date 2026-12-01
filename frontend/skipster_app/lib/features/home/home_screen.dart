import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_exception.dart';
import '../../core/brand.dart';
import '../../core/providers.dart';
import '../../core/router.dart';
import '../../core/session_store.dart';
import '../../models/models.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/skipster_logo.dart';
import '../../shared/widgets/vinyl_disc.dart';
import 'settings_editor.dart';
import '../../shared/widgets/motion.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _code = TextEditingController();
  var _settings = const RoomSettings();
  var _busy = false;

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
    final room = await ref.read(apiClientProvider).createRoom(_settings);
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
      body: Stack(
        children: [
          // Vinilo decorativo muy tenue (vectorial, sin imágenes pesadas).
          Positioned(
            right: -90,
            top: 120,
            child: IgnorePointer(
              child: Opacity(opacity: 0.07, child: const VinylDisc(size: 320)),
            ),
          ),
          SafeArea(child: _content(theme)),
        ],
      ),
    );
  }

  Widget _content(ThemeData theme) {
    return ResponsiveBody(
      children: [
        const SizedBox(height: 8),
        const Center(child: SlamIn(child: SkipsterLogo.full(width: 300))),
        const SizedBox(height: 8),
        Text(
          'Ordena las canciones en tu línea del tiempo',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: Brand.textSecondary,
          ),
        ),
        const SizedBox(height: 32),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('SOY EL HOST', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Ajustes de la partida'),
                  subtitle: const Text(
                    'Solo se pueden definir al crear la sala',
                  ),
                  children: [
                    SettingsEditor(
                      settings: _settings,
                      onChanged: (s) => setState(() => _settings = s),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Squash(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _create,
                    icon: const Icon(Icons.add),
                    label: const Text('CREAR PARTIDA'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('TENGO UN CÓDIGO', style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.go,
                  inputFormatters: [LengthLimitingTextInputFormatter(8)],
                  decoration: const InputDecoration(
                    labelText: 'Código de sala',
                    hintText: 'SKP-1234',
                  ),
                  onSubmitted: (_) => _busy ? null : _join(),
                ),
                const SizedBox(height: 12),
                Squash(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _join,
                    child: const Text('UNIRME COMO EQUIPO'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
