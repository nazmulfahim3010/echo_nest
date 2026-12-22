import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Echo Nest color palette derived from the brand & demo design.
abstract final class EchoColors {
  // Dark palette (primary)
  static const Color darkBackground = Color(0xFF14122B);
  static const Color darkSurface = Color(0xFF242145);
  static const Color darkSurfaceElevated = Color(0xFF2E2A57);
  static const Color mint = Color(0xFF7FE0C3);
  static const Color coral = Color(0xFFFF8566);
  static const Color lavender = Color(0xFFA99BFF);
  static const Color darkTextPrimary = Color(0xFFF7F4FF);
  static const Color darkTextSecondary = Color(0xFFC9C4E6);

  // Light palette
  static const Color lightBackground = Color(0xFFF7F4FF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFEDE8FA);
  static const Color lightAccent = Color(0xFFB83A1E);
  static const Color lightTextPrimary = Color(0xFF14122B);
  static const Color lightTextSecondary = Color(0xFF534E78);

  // Semantic
  static const Color error = Color(0xFFFF6B81);
  static const Color warning = Color(0xFFFFC166);
  static const Color success = mint;
}

class EchoTheme {
  static ThemeData dark() {
    final baseTextTheme = GoogleFonts.spaceGroteskTextTheme(
      ThemeData.dark().textTheme,
    );

    const colorScheme = ColorScheme.dark(
      primary: EchoColors.mint,
      onPrimary: EchoColors.darkBackground,
      secondary: EchoColors.coral,
      onSecondary: EchoColors.darkBackground,
      tertiary: EchoColors.lavender,
      onTertiary: EchoColors.darkBackground,
      surface: EchoColors.darkSurface,
      onSurface: EchoColors.darkTextPrimary,
      onSurfaceVariant: EchoColors.darkTextSecondary,
      error: EchoColors.error,
      onError: EchoColors.darkBackground,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: EchoColors.darkBackground,
      textTheme: baseTextTheme.apply(
        bodyColor: EchoColors.darkTextPrimary,
        displayColor: EchoColors.darkTextPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: EchoColors.darkBackground,
        foregroundColor: EchoColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          color: EchoColors.darkTextPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: EchoColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: EchoColors.darkSurface,
        selectedColor: EchoColors.mint,
        labelStyle: baseTextTheme.labelLarge?.copyWith(
          color: EchoColors.darkTextPrimary,
        ),
        secondaryLabelStyle: baseTextTheme.labelLarge?.copyWith(
          color: EchoColors.darkBackground,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        side: BorderSide.none,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: EchoColors.darkBackground,
        indicatorColor: EchoColors.mint.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return baseTextTheme.labelMedium?.copyWith(
            color: selected ? EchoColors.mint : EchoColors.darkTextSecondary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? EchoColors.mint : EchoColors.darkTextSecondary,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: EchoColors.darkSurface,
        hintStyle: const TextStyle(color: EchoColors.darkTextSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: EchoColors.coral,
        foregroundColor: EchoColors.darkBackground,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: EchoColors.darkSurfaceElevated,
        contentTextStyle: baseTextTheme.bodyMedium?.copyWith(
          color: EchoColors.darkTextPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static ThemeData light() {
    final baseTextTheme = GoogleFonts.spaceGroteskTextTheme(
      ThemeData.light().textTheme,
    );

    const colorScheme = ColorScheme.light(
      primary: EchoColors.lightTextPrimary,
      onPrimary: EchoColors.lightBackground,
      secondary: EchoColors.lightAccent,
      onSecondary: EchoColors.lightBackground,
      tertiary: EchoColors.lavender,
      onTertiary: EchoColors.lightTextPrimary,
      surface: EchoColors.lightSurface,
      onSurface: EchoColors.lightTextPrimary,
      onSurfaceVariant: EchoColors.lightTextSecondary,
      error: EchoColors.error,
      onError: EchoColors.lightSurface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: EchoColors.lightBackground,
      textTheme: baseTextTheme.apply(
        bodyColor: EchoColors.lightTextPrimary,
        displayColor: EchoColors.lightTextPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: EchoColors.lightBackground,
        foregroundColor: EchoColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: baseTextTheme.titleLarge?.copyWith(
          color: EchoColors.lightTextPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: EchoColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: EchoColors.lightBackground,
        indicatorColor: EchoColors.lightAccent.withValues(alpha: 0.14),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: EchoColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}

