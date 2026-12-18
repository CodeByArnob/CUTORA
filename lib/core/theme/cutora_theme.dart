import 'package:flutter/material.dart';

class CutoraTheme {
  CutoraTheme._();

  // iOS 27-inspired luminous blue accents
  static const Color accentLight = Color(0xFF007AFF);
  static const Color accentDark = Color(0xFF0A84FF);

  // Light Mode (Primary) — crisp daylight studio palette with high-contrast ink
  static const Color lightBg = Color(0xFFF2F5FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFE7ECF4);
  static const Color lightInk = Color(0xFF0D1117);
  static const Color lightInkSecondary = Color(0xFF3D4654);
  static const Color lightBorder = Color(0xFFD0D8E4);

  // Dark Mode — deep obsidian glass palette
  static const Color darkBg = Color(0xFF0B0D12);
  static const Color darkSurface = Color(0xFF151821);
  static const Color darkSurfaceHigh = Color(0xFF1E222E);
  static const Color darkInk = Color(0xFFF4F6FA);
  static const Color darkInkSecondary = Color(0xFFB4BDCB);
  static const Color darkBorder = Color(0xFF2B3140);

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: accentLight,
      onPrimary: Colors.white,
      secondary: Color(0xFF005EC4),
      onSecondary: Colors.white,
      surface: lightSurface,
      onSurface: lightInk,
      onSurfaceVariant: lightInkSecondary,
      surfaceContainerHighest: lightSurfaceHigh,
      outline: lightBorder,
      error: Color(0xFFD92D3E),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: lightBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: lightInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: lightInk,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: lightSurface.withValues(alpha: 0.85),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accentLight,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: lightInk,
          backgroundColor: Colors.white.withValues(alpha: 0.72),
          side: BorderSide(color: lightBorder.withValues(alpha: 0.9)),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return Colors.white;
            return lightInk;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return accentLight;
            return Colors.white.withValues(alpha: 0.75);
          }),
          side: WidgetStatePropertyAll(
            BorderSide(color: lightBorder.withValues(alpha: 0.8)),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(color: lightBorder, thickness: 1),
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: accentDark,
      onPrimary: Colors.white,
      secondary: Color(0xFF64B5FF),
      onSecondary: Colors.black,
      surface: darkSurface,
      onSurface: darkInk,
      onSurfaceVariant: darkInkSecondary,
      surfaceContainerHighest: darkSurfaceHigh,
      outline: darkBorder,
      error: Color(0xFFFF5C6C),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: darkBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: darkInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: darkInk,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface.withValues(alpha: 0.84),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.10), width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accentDark,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: darkInk,
          backgroundColor: darkSurfaceHigh.withValues(alpha: 0.72),
          side: const BorderSide(color: darkBorder),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(color: darkBorder, thickness: 1),
    );
  }
}
