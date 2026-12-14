import 'package:flutter/material.dart';

/// LAPLINK design tokens: dark graphite surfaces, one red accent taken from the app icon.
///
/// Red is the *brand* accent (selection, primary buttons, icons). It is deliberately NOT
/// used to say "healthy": status colours are separate so that a red badge always means
/// a problem and green always means OK.
class AppTheme {
  // Surfaces
  static const Color background = Color(0xFF0E0F11);
  static const Color surface = Color(0xFF17191C);
  static const Color surfaceHigh = Color(0xFF1F2226);
  static const Color border = Color(0xFF2A2D32);

  // Text
  static const Color secondary = Color(0xFF9BA1A9);

  // Brand accent (matches the launcher icon)
  static const Color primary = Color(0xFFFF3B47);
  static const Color onPrimary = Colors.white;

  // Status
  static const Color success = Color(0xFF3DDC84);
  static const Color warning = Color(0xFFFFB020);
  static const Color danger = Color(0xFFFF5A5F);

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        onPrimary: onPrimary,
        secondary: secondary,
        surface: surface,
        error: danger,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: primary.withValues(alpha: 0.18),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
            color: states.contains(WidgetState.selected) ? Colors.white : secondary,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? primary : secondary,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: border),
        ),
      ),
    );
  }
}
