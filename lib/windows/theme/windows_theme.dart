import 'package:flutter/material.dart';

/// Exclusive dark iOS 27-inspired Liquid Glass theme for CUTORA on Windows.
///
/// Light mode, theme switching, and all light-theme tokens are intentionally
/// absent from the Windows experience.
class WindowsTheme {
  WindowsTheme._();

  // Deep obsidian liquid-glass canvas palette
  static const Color bgDeep = Color(0xFF06080D);
  static const Color bgBase = Color(0xFF0A0D14);
  static const Color bgElevated = Color(0xFF101521);

  // Translucent glass surface fills
  static const Color glassPanel = Color(0xFF131926);
  static const Color glassCard = Color(0xFF182030);
  static const Color glassFloating = Color(0xFF1C2538);

  // Specular borders & highlights
  static const Color glassRimTop = Color(0x38FFFFFF);
  static const Color glassRimSubtle = Color(0x18FFFFFF);
  static const Color glassBorder = Color(0xFF252E42);

  // Luminous iOS 27 blue & cyan accents
  static const Color accent = Color(0xFF0A84FF);
  static const Color accentBright = Color(0xFF38BDF8);
  static const Color accentDeep = Color(0xFF1D4ED8);
  static const Color accentGlow = Color(0x4D0A84FF);

  // Semantic status colors
  static const Color success = Color(0xFF30D158);
  static const Color warning = Color(0xFFFF9F0A);
  static const Color error = Color(0xFFFF453A);

  // Typography ink hierarchy
  static const Color inkPrimary = Color(0xFFF5F7FB);
  static const Color inkSecondary = Color(0xFFAAB4C8);
  static const Color inkMuted = Color(0xFF6B778D);

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: Colors.white,
      secondary: accentBright,
      onSecondary: Color(0xFF04101D),
      surface: glassPanel,
      onSurface: inkPrimary,
      onSurfaceVariant: inkSecondary,
      surfaceContainerHighest: glassFloating,
      outline: glassBorder,
      error: error,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: bgDeep,
      fontFamily: 'Segoe UI Variable',
      fontFamilyFallback: const ['Segoe UI', 'Inter', 'sans-serif'],
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: inkPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: inkPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: inkPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        titleSmall: TextStyle(
          color: inkPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        bodyMedium: TextStyle(
          color: inkPrimary,
          fontSize: 13,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          color: inkSecondary,
          fontSize: 12,
          height: 1.35,
        ),
        labelMedium: TextStyle(
          color: inkSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        labelSmall: TextStyle(
          color: inkMuted,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      iconTheme: const IconThemeData(color: inkSecondary, size: 18),
      dividerTheme: const DividerThemeData(
        color: glassRimSubtle,
        thickness: 1,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xEE182032),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: glassRimTop, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        textStyle: const TextStyle(
          color: inkPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
        waitDuration: const Duration(milliseconds: 350),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: WidgetStateProperty.all(false),
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(999),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return Colors.white.withValues(alpha: 0.28);
          }
          return Colors.white.withValues(alpha: 0.14);
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: Colors.white.withValues(alpha: 0.12),
        thumbColor: Colors.white,
        overlayColor: accent.withValues(alpha: 0.20),
        trackHeight: 3.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: inkPrimary,
          backgroundColor: Colors.white.withValues(alpha: 0.05),
          side: const BorderSide(color: glassRimSubtle),
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: glassCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: glassRimTop, width: 1),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: glassFloating,
        contentTextStyle: const TextStyle(color: inkPrimary, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: glassRimSubtle),
        ),
      ),
    );
  }
}
