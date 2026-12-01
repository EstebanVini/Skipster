import 'package:material_ui/material_ui.dart';

/// Logo de marca. [SkipsterLogo.full] = logotipo completo (hero/splash);
/// [SkipsterLogo.icon] = ícono simplificado (AppBar, espacios pequeños; mínimo 32dp).
class SkipsterLogo extends StatelessWidget {
  const SkipsterLogo.full({super.key, this.width = 280}) : _icon = false;
  const SkipsterLogo.icon({super.key, double size = 32})
    : width = size,
      _icon = true;

  final double width;
  final bool _icon;

  static const fullAsset = 'assets/images/logo_skipster_sin_fondo.png';
  static const iconAsset = 'assets/images/icono_skipster_sin_fondo.png';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Skipster',
      image: true,
      child: Image.asset(
        _icon ? iconAsset : fullAsset,
        width: width,
        height: _icon ? width : null,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
        // Un fallo de asset no debe tumbar la pantalla: se muestra el nombre.
        errorBuilder: (_, e, _) {
          debugPrint('Logo asset failed: $e');
          return const Text('SKIPSTER');
        },
      ),
    );
  }
}
