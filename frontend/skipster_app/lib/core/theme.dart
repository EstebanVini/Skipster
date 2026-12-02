import 'package:material_ui/material_ui.dart';

import 'brand.dart';

/// Tema Material 3 oscuro de Skipster (ver [Brand]).
ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Brand.neonYellow,
    onPrimary: Brand.asphalt,
    secondary: Brand.punkMagenta,
    onSecondary: Brand.white,
    tertiary: Brand.electricCyan,
    onTertiary: Brand.asphalt,
    error: Brand.error,
    onError: Brand.asphalt,
    surface: Brand.canvas,
    onSurface: Brand.textPrimary,
    onSurfaceVariant: Brand.textSecondary,
    surfaceContainerLowest: Brand.canvas,
    surfaceContainerLow: Brand.surface,
    surfaceContainer: Brand.surface,
    surfaceContainerHigh: Brand.interactive,
    surfaceContainerHighest: Brand.interactive,
    outline: Brand.textDisabled,
    outlineVariant: Brand.border,
    errorContainer: Color(0xFF3A1620),
    onErrorContainer: Color(0xFFFFB3C0),
  );

  final textTheme = _textTheme();
  final roundedM = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Brand.radiusM),
  );
  const neonBorder = BorderSide(
    color: Brand.neonYellow,
    width: Brand.neonBorderWidth,
  );
  final buttonText = textTheme.labelLarge;
  const minSize = Size.fromHeight(52);

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Brand.canvas,
    canvasColor: Brand.canvas,
    fontFamily: Brand.fontBody,
    textTheme: textTheme,
    dividerColor: Brand.border,
    dividerTheme: const DividerThemeData(
      color: Brand.border,
      thickness: Brand.borderWidth,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Brand.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: textTheme.titleLarge,
      iconTheme: const IconThemeData(color: Brand.textPrimary),
      shape: const Border(
        bottom: BorderSide(color: Brand.border, width: Brand.borderWidth),
      ),
    ),
    cardTheme: CardThemeData(
      color: Brand.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Brand.radiusL),
        side: const BorderSide(color: Brand.border, width: Brand.borderWidth),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Brand.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Brand.radiusL),
        side: const BorderSide(color: Brand.border),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Brand.surface,
      surfaceTintColor: Colors.transparent,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Brand.textSecondary,
      subtitleTextStyle: TextStyle(
        color: Brand.textSecondary,
        fontFamily: Brand.fontBody,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Brand.interactive,
      labelStyle: const TextStyle(color: Brand.textSecondary),
      hintStyle: const TextStyle(color: Brand.textDisabled),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Brand.radiusM),
        borderSide: const BorderSide(color: Brand.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Brand.radiusM),
        borderSide: const BorderSide(color: Brand.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Brand.radiusM),
        borderSide: const BorderSide(
          color: Brand.punkMagenta,
          width: Brand.neonBorderWidth,
        ),
      ),
    ),
    // Botones = contenedor #1A1A1E con borde neón de 2px.
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            minimumSize: minSize,
            backgroundColor: Brand.surface,
            foregroundColor: Brand.neonYellow,
            disabledBackgroundColor: Brand.surface,
            disabledForegroundColor: Brand.textDisabled,
            textStyle: buttonText,
            shape: roundedM,
            side: neonBorder,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled)
                  ? const BorderSide(
                      color: Brand.border,
                      width: Brand.neonBorderWidth,
                    )
                  : neonBorder,
            ),
            overlayColor: WidgetStatePropertyAll(
              Brand.neonYellow.withValues(alpha: 0.12),
            ),
          ),
    ),
    // Secundario (tonal): borde cian.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: minSize,
            backgroundColor: Brand.surface,
            foregroundColor: Brand.electricCyan,
            disabledForegroundColor: Brand.textDisabled,
            textStyle: buttonText,
            shape: roundedM,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (s) => BorderSide(
                color: s.contains(WidgetState.disabled)
                    ? Brand.border
                    : Brand.electricCyan,
                width: Brand.neonBorderWidth,
              ),
            ),
            overlayColor: WidgetStatePropertyAll(
              Brand.electricCyan.withValues(alpha: 0.12),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Brand.electricCyan,
        textStyle: buttonText,
        shape: roundedM,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: Brand.textPrimary),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Brand.asphalt
            : Brand.textSecondary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Brand.neonYellow
            : Brand.interactive,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? Brand.neonYellow : Brand.border,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Brand.neonYellow
            : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Brand.asphalt),
      side: const BorderSide(color: Brand.textSecondary, width: 2),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Brand.neonYellow,
      inactiveTrackColor: Brand.interactive,
      thumbColor: Brand.neonYellow,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Brand.punkMagenta,
      linearTrackColor: Brand.interactive,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: Brand.surface,
        foregroundColor: Brand.textSecondary,
        selectedBackgroundColor: Brand.interactive,
        selectedForegroundColor: Brand.neonYellow,
        side: const BorderSide(color: Brand.border),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Brand.interactive,
      side: const BorderSide(color: Brand.border),
      labelStyle: textTheme.labelMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Brand.interactive,
      contentTextStyle: textTheme.bodyMedium,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Brand.radiusM),
        side: const BorderSide(
          color: Brand.punkMagenta,
          width: Brand.neonBorderWidth,
        ),
      ),
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
      iconColor: Brand.neonYellow,
      collapsedIconColor: Brand.textSecondary,
    ),
  );
}

/// Encabezados: Montserrat Black en mayúsculas compactas; cuerpo: Inter.
TextTheme _textTheme() {
  TextStyle heading(double size, {FontWeight weight = FontWeight.w900}) =>
      TextStyle(
        fontFamily: Brand.fontHeading,
        fontSize: size,
        fontWeight: weight,
        color: Brand.textPrimary,
        height: 1.1,
        letterSpacing: 0.4,
      );
  TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
  }) => TextStyle(
    fontFamily: Brand.fontBody,
    fontSize: size,
    fontWeight: weight,
    color: color ?? Brand.textPrimary,
    height: 1.4,
  );
  return TextTheme(
    displayLarge: heading(48),
    displayMedium: heading(40),
    displaySmall: heading(32),
    headlineLarge: heading(28),
    headlineMedium: heading(24),
    headlineSmall: heading(20),
    titleLarge: heading(18, weight: FontWeight.w800),
    titleMedium: body(16, weight: FontWeight.w500),
    titleSmall: body(14, weight: FontWeight.w500),
    bodyLarge: body(16),
    bodyMedium: body(14),
    bodySmall: body(12, color: Brand.textSecondary),
    labelLarge: heading(
      14,
      weight: FontWeight.w800,
    ).copyWith(letterSpacing: 0.8),
    labelMedium: body(12, weight: FontWeight.w500),
    labelSmall: body(11, weight: FontWeight.w500, color: Brand.textSecondary),
  );
}
