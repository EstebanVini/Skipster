import 'package:material_ui/material_ui.dart';

import '../../core/brand.dart';
import 'skipster_logo.dart';
import 'vinyl_disc.dart';
import 'motion.dart';

/// Pantalla de carga con logo y vinilo girando ("Conectando con la sala…", cargas iniciales).
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: Brand.canvas,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Brand.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SlamIn(child: SkipsterLogo.full(width: 240)),
              const SizedBox(height: Brand.space24),
              const VinylDisc(size: 64, spinning: true),
              if (message != null) ...[
                const SizedBox(height: Brand.space16),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Brand.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
