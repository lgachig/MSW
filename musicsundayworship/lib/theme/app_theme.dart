import 'package:flutter/material.dart';

/// Accessible high-contrast light and dark themes tailored for low-light
/// worship stage environments, large system text, and one-handed operation.
class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: Colors.deepPurple,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: Colors.deepPurple,
      brightness: Brightness.dark,
    );
    // Boost surface contrast and foreground legibility for dark sanctuary/stage use.
    final scheme = baseScheme.copyWith(
      surface: const Color(0xFF101218),
      surfaceContainerLowest: const Color(0xFF0A0C10),
      surfaceContainerLow: const Color(0xFF161922),
      surfaceContainer: const Color(0xFF1C202B),
      surfaceContainerHigh: const Color(0xFF232836),
      surfaceContainerHighest: const Color(0xFF2C3242),
      onSurface: const Color(0xFFF3F4F8),
      onSurfaceVariant: const Color(0xFFC8CDD8),
      primary: const Color(0xFFBBA6FF),
      onPrimary: const Color(0xFF1A0E3D),
      primaryContainer: const Color(0xFF3A296B),
      onPrimaryContainer: const Color(0xFFEDE6FF),
      outline: const Color(0xFF7D8596),
      outlineVariant: const Color(0xFF434A59),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.surfaceContainerHigh,
        contentTextStyle: TextStyle(color: scheme.onSurface),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
        ),
      ),
    );
  }

  /// Brightness-aware toned banner/badge colors with guaranteed foreground contrast.
  static ({Color background, Color border, Color foreground}) statusTones(
    Brightness brightness,
    MaterialColor swatch,
  ) {
    if (brightness == Brightness.dark) {
      return (
        background: swatch.shade900.withValues(alpha: 0.45),
        border: swatch.shade400.withValues(alpha: 0.75),
        foreground: swatch.shade100,
      );
    }
    return (
      background: swatch.shade50,
      border: swatch.shade300,
      foreground: swatch.shade900,
    );
  }

  static ({Color background, Color foreground}) chipTones(
    Brightness brightness,
    MaterialColor swatch,
  ) {
    if (brightness == Brightness.dark) {
      return (
        background: swatch.shade900.withValues(alpha: 0.65),
        foreground: swatch.shade100,
      );
    }
    return (
      background: swatch.shade100,
      foreground: swatch.shade900,
    );
  }
}
