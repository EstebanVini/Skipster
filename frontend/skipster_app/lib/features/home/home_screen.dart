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
import '../../shared/widgets/fx_ambient.dart';
import '../../shared/widgets/fx_turntable.dart';
import '../../shared/widgets/neon_button.dart';
import '../../shared/widgets/neon_plate.dart';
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
      body: FxAmbient(child: SafeArea(child: _content(theme))),
    );
  }

  Widget _content(ThemeData theme) {
    return ResponsiveBody(
      children: [
        const SizedBox(height: 8),
        const Center(child: SlamIn(child: SkipsterLogo.full(width: 280))),
        const SizedBox(height: 4),
        FxEnter(
          index: 2,
          child: Text(
            'Ordena las canciones en tu línea del tiempo',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: Brand.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const FxEnter(index: 3, child: FxTurntable()),
        const SizedBox(height: 20),
        FxEnter(
          index: 4,
          dx: -0.15,
          child: Container(
            decoration: BoxDecoration(
              color: Brand.surface,
              borderRadius: BorderRadius.circular(Brand.radiusM),
              border: Border.all(color: Brand.border),
            ),
            child: Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: const Icon(Icons.tune, color: Brand.neonYellow),
                title: const Text('Ajustes de la partida'),
                subtitle: const Text('Solo se pueden definir al crear la sala'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  SettingsEditor(
                    settings: _settings,
                    onChanged: (s) => setState(() => _settings = s),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FxEnter(
          index: 5,
          dx: -0.15,
          child: NeonButton(
            label: 'CREAR PARTIDA',
            subtitle: 'Soy el host',
            color: Brand.neonYellow,
            pulse: true,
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
