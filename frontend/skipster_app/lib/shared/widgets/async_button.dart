import 'package:material_ui/material_ui.dart';

import '../snack.dart';

/// Botón que ejecuta una acción asíncrona (emitir un evento) y se deshabilita hasta
/// recibir el ack; los errores salen como SnackBar. `onPressed == null` = deshabilitado.
class AsyncButton extends StatefulWidget {
  const AsyncButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;

  @override
  State<AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<AsyncButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    await guarded(context, widget.onPressed!);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onPressed == null || _busy ? null : _run;
    final label = Text(widget.label, textAlign: TextAlign.center);
    final icon = widget.icon;
    if (widget.outlined) {
      // Misma altura que los FilledButton del tema para que convivan en una fila.
      final style = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52));
      return icon == null
          ? OutlinedButton(onPressed: onTap, style: style, child: label)
          : OutlinedButton.icon(onPressed: onTap, style: style, icon: Icon(icon), label: label);
    }
    return icon == null
        ? FilledButton(onPressed: onTap, child: label)
        : FilledButton.icon(onPressed: onTap, icon: Icon(icon), label: label);
  }
}
