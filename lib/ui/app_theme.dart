import 'package:flutter/material.dart';

/// Tema oscuro de Cryptobj.
class CryptobjTheme {
  CryptobjTheme._();

  static const Color primary = Color(0xFF175366);
  static const Color primaryDark = Color(0xFF0D3A47);
  static const Color surface = Color(0xFF1A2228);
  static const Color card = Color(0xFF232D35);

  static ThemeData dark() {
    final base = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      surface: surface,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: base.copyWith(
        primary: primary,
        secondary: const Color(0xFF2A8FA8),
        surface: surface,
      ),
      scaffoldBackgroundColor: const Color(0xFF12181C),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}