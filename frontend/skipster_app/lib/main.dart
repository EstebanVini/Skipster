import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/providers.dart';
import 'core/session_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy(); // /join/SKP-1234 en vez de /#/join/SKP-1234
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      // Sin reintentos automáticos: un 429 del backend no debe convertirse en una ráfaga.
      retry: (_, _) => null,
      overrides: [sessionStoreProvider.overrideWithValue(SessionStore(prefs))],
      child: const SkipsterApp(),
    ),
  );
}
