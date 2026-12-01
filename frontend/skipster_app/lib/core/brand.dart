import 'package:material_ui/material_ui.dart';

/// Tokens de marca de Skipster (Manual de Identidad Visual). Modo oscuro nativo.
///
/// Regla de proporción: 75-80% de cada pantalla en negro/gris; el neón se reserva
/// para acciones críticas (SKIP, línea de tiempo activa, barras de progreso) con borde de 2px.
abstract final class Brand {
  // Neones.
  static const neonYellow = Color(
    0xFFFFEA00,
  ); // acciones, aciertos, botón principal
  static const punkMagenta = Color(
    0xFFFF007F,
  ); // acento, bordes activos, barra de reproducción
  static const electricCyan = Color(
    0xFF00E5FF,
  ); // acento secundario, acciones especiales

  // Base.
  static const asphalt = Color(0xFF121214); // negro asfalto
  static const white = Color(0xFFFFFFFF);

  // Jerarquía de superficies.
  static const canvas = Color(0xFF0E0E10); // fondo principal (+ grano 3-5%)
  static const surface = Color(0xFF1A1A1E); // tarjetas, modales, menús
  static const border = Color(0xFF2C2C32); // contornos de 1px
  static const interactive = Color(
    0xFF242429,
  ); // secundarios, filas seleccionadas, pressed

  // Texto.
  static const textPrimary = white;
  static const textSecondary = Color(0xFFA0A0AB); // artistas, años, metadatos
  static const textDisabled = Color(
    0xFF63636E,
  ); // etiquetas inactivas, posiciones

  // Semánticos (derivados de la paleta; sin verdes/rojos fuera de marca).
  static const success = neonYellow;
  static const error = Color(
    0xFFFF4D6D,
  ); // magenta más rojizo, legible sobre #1A1A1E

  // Familias tipográficas (assets locales en assets/fonts).
  static const fontHeading =
      'Montserrat'; // Black/ExtraBold, mayúsculas compactas
  static const fontBody = 'Inter';

  // Bordes.
  static const borderWidth = 1.0; // estructural
  static const neonBorderWidth = 2.0; // acciones críticas

  // Espaciado (escala de 4).
  static const space4 = 4.0;
  static const space8 = 8.0;
  static const space12 = 12.0;
  static const space16 = 16.0;
  static const space24 = 24.0;
  static const space32 = 32.0;
  static const space48 = 48.0;

  // Radios.
  static const radiusS = 8.0;
  static const radiusM = 12.0;
  static const radiusL = 16.0;

  /// Resplandor neón para acciones críticas. Usar con moderación.
  static List<BoxShadow> glow(Color color, {double strength = 0.35}) => [
    BoxShadow(
      color: color.withValues(alpha: strength),
      blurRadius: 16,
      spreadRadius: 0,
    ),
  ];

  /// Decoración de contenedor neón: fondo elevado + borde de 2px.
  static BoxDecoration neonBox(
    Color color, {
    double radius = radiusM,
    bool glowing = false,
  }) => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: color, width: neonBorderWidth),
    boxShadow: glowing ? glow(color) : null,
  );
}
