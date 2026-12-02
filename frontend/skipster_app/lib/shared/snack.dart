import 'package:material_ui/material_ui.dart';

import '../core/app_exception.dart';

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

void showError(BuildContext context, Object error) {
  if (error is! AppException) debugPrint('Unexpected error: $error');
  showMessage(
    context,
    error is AppException ? error.message : 'Algo salió mal, intenta de nuevo',
  );
}

/// Ejecuta [action] y muestra cualquier error como SnackBar. Devuelve `true` si salió bien.
Future<bool> guarded(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on Object catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}
