import 'package:material_ui/material_ui.dart';

/// Contenido centrado con ancho máximo: cómodo en móvil y no se estira en escritorio.
class ResponsiveBody extends StatelessWidget {
  const ResponsiveBody({
    super.key,
    required this.children,
    this.maxWidth = 640,
  });

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: children,
        ),
      ),
    );
  }
}
