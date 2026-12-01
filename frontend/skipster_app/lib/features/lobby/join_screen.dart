import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session_store.dart';
import '../../shared/snack.dart';
import '../../shared/widgets/responsive_body.dart';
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
      body: SafeArea(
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
                  Text(
                    'Nombre de tu equipo',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _name,
                    maxLength: 40,
                    autofocus: true,
                    textInputAction: TextInputAction.go,
                    decoration: const InputDecoration(labelText: 'Equipo'),
                    onSubmitted: (_) => _busy ? null : _join(),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _busy ? null : _join,
                    child: const Text('Unirme'),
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
