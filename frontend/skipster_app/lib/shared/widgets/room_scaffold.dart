import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session_store.dart';
import '../../models/models.dart';
import '../snack.dart';

/// Marco común de las pantallas de sala: título, aviso de reconexión,
/// avisos del servidor (SnackBar; expulsión/sesión inválida sale de la sala) y estado.
class RoomScaffold<T extends RoomState> extends ConsumerWidget {
  const RoomScaffold({
    super.key,
    required this.roomKey,
    required this.title,
    required this.builder,
  });

  final RoomKey roomKey;
  final String title;
  final Widget Function(BuildContext context, T state) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (role, code) = roomKey;
    ref.listen(noticesProvider(roomKey), (_, next) {
      final notice = next.value;
      if (notice == null) return;
      showMessage(context, notice.message);
      if (notice.endsSession) {
        context.go(role == SessionRole.host ? '/' : '/join/$code');
      }
    });
    final connected = ref.watch(joinedProvider(roomKey)).value ?? false;
    final state = ref.watch(roomStateProvider(roomKey));

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Column(
          children: [
            if (!connected)
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.errorContainer,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Conectando con la sala…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            Expanded(
              child: switch (state) {
                AsyncData(value: final T s) => builder(context, s),
                AsyncData() => const Center(child: Text('Estado inesperado')),
                AsyncError() => const Center(
                  child: Text('No se pudo leer el estado de la sala'),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}
