import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session_store.dart';
import '../../shared/snack.dart';
import '../../core/brand.dart';
import '../../shared/widgets/fx_ambient.dart';
import '../../shared/widgets/neon_button.dart';
import '../../shared/widgets/neon_plate.dart';
import '../../shared/widgets/responsive_body.dart';
import '../../shared/widgets/vinyl_disc.dart';
import '../../shared/widgets/skipster_app_bar.dart';
import '../../shared/widgets/splash_screen.dart';

/// `/join/:roomCode`: el equipo elige nombre y entra a la sala.
class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, required this.roomCode});

  final String roomCode;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  final _name = TextEditingController();
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showMessage(context, 'Escribe el nombre de tu equipo');
      return;
    }
    setState(() => _busy = true);
    final ok = await guarded(
      context,
      () => ref
          .read(socketServiceProvider((SessionRole.team, widget.roomCode)))
          .joinNewTeam(name),
    );
    if (!mounted) return;
    if (ok) {
      context.go('/play/${widget.roomCode}');
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(roomInfoProvider(widget.roomCode));
    final theme = Theme.of(context);
    return Scaffold(
      appBar: skipsterAppBar('Sala ${widget.roomCode}'),
      body: FxAmbient(
        child: SafeArea(
          child: ResponsiveBody(
            children: [
              const SizedBox(height: 16),
              switch (room) {
                AsyncData(:final value) when !value.joinable => _Message(
                  text: 'La partida ya comenzó y no admite más equipos.',
                  onHome: () => context.go('/'),
                ),
                AsyncData() => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FxEnter(
                      child: Center(
                        child: VinylDisc(
                          size: 96,
                          spinning: true,
                          labelColor: Brand.neonYellow,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FxEnter(
                      index: 1,
                      child: Text(
                        'Nombre de tu equipo',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FxEnter(
                      index: 2,
                      dx: -0.1,
                      child: TextField(
                        controller: _name,
                        maxLength: 40,
                        autofocus: true,
                        textAlign: TextAlign.center,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.go,
                        style: theme.textTheme.titleLarge,
                        decoration: const InputDecoration(
                          labelText: 'Equipo',
                          prefixIcon: Icon(Icons.groups_outlined),
                        ),
                        onSubmitted: (_) => _busy ? null : _join(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FxEnter(
                      index: 3,
                      dx: 0.1,
                      child: NeonButton(
                        label: 'Unirme',
                        color: Brand.punkMagenta,
                        busy: _busy,
                        onPressed: _busy ? null : _join,
                      ),
                    ),
                  ],
                ),
                AsyncError(:final error) => _Message(
                  text: error.toString(),
                  onHome: () => context.go('/'),
                ),
                _ => const SplashScreen(message: 'Buscando la sala…'),
              },
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.onHome});

  final String text;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(text, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: onHome,
          child: const Text('Volver al inicio'),
        ),
      ],
    );
  }
}
