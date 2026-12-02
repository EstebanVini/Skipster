import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session_store.dart';
import '../../models/models.dart';
import '../snack.dart';
import 'fx_ambient.dart';
import 'skipster_app_bar.dart';
import 'splash_screen.dart';
import '../../core/brand.dart';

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
        // El servicio quedó desconectado y detenido: se descarta para que /join (o Home)
        // cree uno nuevo. Se invalida tras navegar y con el container, que sobrevive al widget.
        final container = ProviderScope.containerOf(context);
        context.go(
          role == SessionRole.host || notice.code == 'ROOM_CANCELLED'
              ? '/'
              : '/join/$code',
        );
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => container.invalidate(socketServiceProvider(roomKey)),
        );
      }
    });
    final connected = ref.watch(joinedProvider(roomKey)).value ?? false;
    final state = ref.watch(roomStateProvider(roomKey));

    if (ref.watch(replacedProvider(roomKey)).value ?? false) {
      return Scaffold(
        appBar: skipsterAppBar(title),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Esta sesión se abrió en otra pestaña o dispositivo.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: ref.read(socketServiceProvider(roomKey)).resume,
                  child: const Text('Retomar aquí'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Salir'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: skipsterAppBar(title),
      body: FxAmbient(
        child: SafeArea(
          child: Column(
            children: [
              if (!connected && state.hasValue)
                Container(
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.errorContainer,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Conectando con la sala…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      fontFamily: Brand.fontBody,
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
                  _ => SplashScreen(
                    message: connected
                        ? 'Cargando sala…'
                        : 'Conectando con la sala…',
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
