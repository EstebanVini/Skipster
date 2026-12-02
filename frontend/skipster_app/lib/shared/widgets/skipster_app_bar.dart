import 'package:material_ui/material_ui.dart';

import 'skipster_logo.dart';

/// AppBar de marca: ícono de Skipster + título en mayúsculas.
AppBar skipsterAppBar(String title) => AppBar(
  title: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SkipsterLogo.icon(size: 32),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          title.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  ),
);
