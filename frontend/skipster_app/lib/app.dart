import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'core/router.dart';
import 'core/theme.dart';

final routerProvider = Provider<GoRouter>(
  (ref) => buildRouter(ref.watch(sessionStoreProvider)),
);

class SkipsterApp extends ConsumerWidget {
  const SkipsterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Skipster',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
