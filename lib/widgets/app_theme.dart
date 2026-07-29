/// Colour and type system. Contrast targets: >=7:1 (WCAG AAA) in high
/// contrast, >=4.5:1 (AA) otherwise. Numerals ARE the content here.
library;

import 'package:flutter/material.dart';

class AppTheme {
  static const seed = Color(0xFF6A3E9C);   // deep readable violet
  static const accent = Color(0xFFB4530A);

  static ThemeData light({bool highContrast = false}) {
    final s = highContrast
        ? const ColorScheme.light(
            primary: Color(0xFF3B0C6B), onPrimary: Colors.white,
            secondary: Color(0xFF7A3400), surface: Colors.white,
            onSurface: Color(0xFF000000), outline: Color(0xFF000000),
            error: Color(0xFFB00020))
        : ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
    return _base(s, highContrast);
  }

  static ThemeData dark({bool highContrast = false}) {
    final s = highContrast
        ? const ColorScheme.dark(
            primary: Color(0xFFD8B4FF), onPrimary: Color(0xFF000000),
            secondary: Color(0xFFFFC46B), surface: Color(0xFF000000),
            onSurface: Color(0xFFFFFFFF), outline: Color(0xFFFFFFFF),
            error: Color(0xFFFF8A80))
        : ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);
    return _base(s, highContrast);
  }

  static ThemeData _base(ColorScheme s, bool hc) => ThemeData(
        useMaterial3: true,
        colorScheme: s,
        scaffoldBackgroundColor: s.surface,
        visualDensity: VisualDensity.comfortable,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(88, 60),
            textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(88, 60),
            side: BorderSide(color: s.outline, width: hc ? 2.5 : 1.5),
            textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        appBarTheme: AppBarTheme(
          centerTitle: true, backgroundColor: s.surface,
          foregroundColor: s.onSurface, elevation: 0,
          titleTextStyle: TextStyle(
              fontSize: 23, fontWeight: FontWeight.w700, color: s.onSurface),
        ),
        sliderTheme: const SliderThemeData(
            trackHeight: 8,
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 16)),
        cardTheme: CardThemeData(
          elevation: hc ? 0 : 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: hc ? BorderSide(color: s.outline, width: 2) : BorderSide.none,
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          contentTextStyle: const TextStyle(fontSize: 17),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  // Board semantics, deliberately outside the M3 scheme so they stay stable
  // across light/dark/high-contrast.
  static Color blockFill(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFF2A2A30) : const Color(0xFF3C3C46);
  static Color clueText(ColorScheme s) => const Color(0xFFF2F2F5);
  static Color givenText(ColorScheme s) => s.onSurface;
  static Color enteredText(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFFCFA8FF) : const Color(0xFF5B2D91);
  static Color wrongText(ColorScheme s) =>
      s.brightness == Brightness.dark ? const Color(0xFFFF9E9E) : const Color(0xFFC02626);
  static Color selectedFill(ColorScheme s) =>
      s.primary.withValues(alpha: s.brightness == Brightness.dark ? .38 : .24);
  static Color runFill(ColorScheme s) =>
      s.primary.withValues(alpha: s.brightness == Brightness.dark ? .14 : .085);
  static Color hintFill(ColorScheme s) => const Color(0xFF2E9B57).withValues(alpha: .40);
}
