import 'package:flutter/material.dart';

/// Escala de espaciados sobre retícula de 8 px.
class MswSpacing {
  const MswSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  static const double minTouchTarget = 48;
  static const EdgeInsets pagePadding = EdgeInsets.symmetric(horizontal: md);
}

/// Radios estándar del sistema de diseño.
class MswRadius {
  const MswRadius._();

  static const double sm = 10;
  static const double md = 14;
  static const double lg = 16;
  static const double sheet = 24;
}

/// Tokens semánticos de color para modo claro y oscuro de Music Sunday Worship.
@immutable
class MswThemeTokens extends ThemeExtension<MswThemeTokens> {
  const MswThemeTokens({
    required this.background,
    required this.surface,
    required this.border,
    required this.action,
    required this.onAction,
    required this.chord,
    required this.subtleText,
    required this.destructive,
    required this.accentSoftBackground,
    required this.accentSoftForeground,
  });

  final Color background;
  final Color surface;
  final Color border;
  final Color action;
  final Color onAction;
  final Color chord;
  final Color subtleText;
  final Color destructive;
  final Color accentSoftBackground;
  final Color accentSoftForeground;

  static const light = MswThemeTokens(
    background: Color(0xFFF8F9FA),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFDCE2EB),
    action: Color(0xFF4F7DF3),
    onAction: Color(0xFF0D0F12),
    chord: Color(0xFF875000),
    subtleText: Color(0xFF475467),
    destructive: Color(0xFFB42318),
    accentSoftBackground: Color(0xFFEAF0FE),
    accentSoftForeground: Color(0xFF1E4AD1),
  );

  static const dark = MswThemeTokens(
    background: Color(0xFF0D0F12),
    surface: Color(0xFF161A22),
    border: Color(0xFF262C36),
    action: Color(0xFF4F7DF3),
    onAction: Color(0xFF0D0F12),
    chord: Color(0xFFF59E0B),
    subtleText: Color(0xFF9CA7B8),
    destructive: Color(0xFFF87171),
    accentSoftBackground: Color(0xFF1E2942),
    accentSoftForeground: Color(0xFF9DB8FF),
  );

  @override
  MswThemeTokens copyWith({
    Color? background,
    Color? surface,
    Color? border,
    Color? action,
    Color? onAction,
    Color? chord,
    Color? subtleText,
    Color? destructive,
    Color? accentSoftBackground,
    Color? accentSoftForeground,
  }) => MswThemeTokens(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    border: border ?? this.border,
    action: action ?? this.action,
    onAction: onAction ?? this.onAction,
    chord: chord ?? this.chord,
    subtleText: subtleText ?? this.subtleText,
    destructive: destructive ?? this.destructive,
    accentSoftBackground: accentSoftBackground ?? this.accentSoftBackground,
    accentSoftForeground: accentSoftForeground ?? this.accentSoftForeground,
  );

  @override
  MswThemeTokens lerp(ThemeExtension<MswThemeTokens>? other, double t) {
    if (other is! MswThemeTokens) return this;
    return MswThemeTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      border: Color.lerp(border, other.border, t)!,
      action: Color.lerp(action, other.action, t)!,
      onAction: Color.lerp(onAction, other.onAction, t)!,
      chord: Color.lerp(chord, other.chord, t)!,
      subtleText: Color.lerp(subtleText, other.subtleText, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      accentSoftBackground: Color.lerp(
        accentSoftBackground,
        other.accentSoftBackground,
        t,
      )!,
      accentSoftForeground: Color.lerp(
        accentSoftForeground,
        other.accentSoftForeground,
        t,
      )!,
    );
  }
}

/// Tema claro y oscuro de Music Sunday Worship con fuente Inter offline,
/// tokens de alto contraste y área táctil mínima de 48×48.
class AppTheme {
  const AppTheme._();

  static const String fontFamily = 'Inter';

  static MswThemeTokens tokensOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MswThemeTokens>() ??
        (theme.brightness == Brightness.dark
            ? MswThemeTokens.dark
            : MswThemeTokens.light);
  }

  /// Estilo tipográfico monoespaciado exclusivo para acordes y tempo.
  static TextStyle monoStyle(
    BuildContext context, {
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double? height,
  }) => TextStyle(
    fontFamily: 'monospace',
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color ?? Theme.of(context).colorScheme.onSurface,
    height: height,
  );

  static TextStyle chordStyle(
    BuildContext context, {
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    double? height,
  }) => monoStyle(
    context,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: tokensOf(context).chord,
    height: height,
  );

  static TextTheme _buildTextTheme(Color primaryText, Color secondaryText) =>
      TextTheme(
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          height: 1.18,
          color: primaryText,
        ),
        headlineSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          height: 1.2,
          color: primaryText,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          height: 1.25,
          color: primaryText,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: primaryText,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.3,
          color: primaryText,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: primaryText,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: primaryText,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w400,
          height: 1.4,
          color: secondaryText,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: primaryText,
        ),
        labelMedium: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: secondaryText,
        ),
        labelSmall: TextStyle(
          fontFamily: fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
          color: secondaryText,
        ),
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ColorScheme scheme,
    required MswThemeTokens tokens,
    required Color primaryText,
  }) {
    final baseTextTheme = _buildTextTheme(primaryText, tokens.subtleText);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MswRadius.lg),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.background,
      textTheme: baseTextTheme,
      extensions: [tokens],
      dividerTheme: DividerThemeData(color: tokens.border, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.background,
        foregroundColor: primaryText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: baseTextTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MswRadius.lg),
          side: BorderSide(color: tokens.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: tokens.action,
          foregroundColor: tokens.onAction,
          minimumSize: const Size(MswSpacing.minTouchTarget, 52),
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.sm,
          ),
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: tokens.surface,
          foregroundColor: primaryText,
          minimumSize: const Size(MswSpacing.minTouchTarget, 52),
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.sm,
          ),
          side: BorderSide(color: tokens.border),
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.surface,
          foregroundColor: primaryText,
          elevation: 0,
          minimumSize: const Size(MswSpacing.minTouchTarget, 48),
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.md,
            vertical: MswSpacing.sm,
          ),
          shape: shape,
          side: BorderSide(color: tokens.border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: tokens.accentSoftForeground,
          minimumSize: const Size(
            MswSpacing.minTouchTarget,
            MswSpacing.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: MswSpacing.sm,
            vertical: MswSpacing.xs,
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
            MswSpacing.minTouchTarget,
            MswSpacing.minTouchTarget,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: MswSpacing.md,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: tokens.subtleText),
        labelStyle: TextStyle(color: tokens.subtleText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MswRadius.md),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MswRadius.md),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MswRadius.md),
          borderSide: BorderSide(color: tokens.action, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MswRadius.md),
          borderSide: BorderSide(color: tokens.destructive),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MswRadius.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: tokens.border),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surface,
        selectedColor: tokens.accentSoftBackground,
        side: BorderSide(color: tokens.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MswRadius.sm),
        ),
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: primaryText,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: brightness == Brightness.dark
            ? const Color(0xFF222834)
            : const Color(0xFF101828),
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Color(0xFFF8F9FA),
        ),
      ),
    );
  }

  static ThemeData light() {
    const tokens = MswThemeTokens.light;
    const primaryText = Color(0xFF101828);
    final baseScheme = ColorScheme.fromSeed(
      seedColor: tokens.action,
      brightness: Brightness.light,
    );
    final scheme = baseScheme.copyWith(
      primary: tokens.action,
      onPrimary: tokens.onAction,
      primaryContainer: tokens.accentSoftBackground,
      onPrimaryContainer: tokens.accentSoftForeground,
      surface: tokens.background,
      surfaceContainerLowest: tokens.surface,
      surfaceContainerLow: tokens.surface,
      surfaceContainer: const Color(0xFFF1F3F6),
      surfaceContainerHigh: const Color(0xFFE8ECF2),
      surfaceContainerHighest: const Color(0xFFDFE5EE),
      onSurface: primaryText,
      onSurfaceVariant: tokens.subtleText,
      outline: tokens.subtleText,
      outlineVariant: tokens.border,
      error: tokens.destructive,
      onError: Colors.white,
    );
    return _buildTheme(
      brightness: Brightness.light,
      scheme: scheme,
      tokens: tokens,
      primaryText: primaryText,
    );
  }

  static ThemeData dark() {
    const tokens = MswThemeTokens.dark;
    const primaryText = Color(0xFFF3F5F9);
    final baseScheme = ColorScheme.fromSeed(
      seedColor: tokens.action,
      brightness: Brightness.dark,
    );
    final scheme = baseScheme.copyWith(
      primary: tokens.action,
      onPrimary: tokens.onAction,
      primaryContainer: tokens.accentSoftBackground,
      onPrimaryContainer: tokens.accentSoftForeground,
      surface: tokens.background,
      surfaceContainerLowest: const Color(0xFF090B0E),
      surfaceContainerLow: tokens.surface,
      surfaceContainer: const Color(0xFF1C212B),
      surfaceContainerHigh: const Color(0xFF222834),
      surfaceContainerHighest: const Color(0xFF2A3140),
      onSurface: primaryText,
      onSurfaceVariant: tokens.subtleText,
      outline: const Color(0xFF7D889B),
      outlineVariant: tokens.border,
      error: tokens.destructive,
      onError: const Color(0xFF0D0F12),
    );
    return _buildTheme(
      brightness: Brightness.dark,
      scheme: scheme,
      tokens: tokens,
      primaryText: primaryText,
    );
  }

  /// Colores de banners/alertas con contraste garantizado en claro y oscuro.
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

  /// Colores de chips/etiquetas con contraste garantizado en claro y oscuro.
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
