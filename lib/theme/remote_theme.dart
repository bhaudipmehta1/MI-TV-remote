import 'package:flutter/material.dart';

class RemoteTheme {
  static const Color bgDark = Color(0xFF211E2B);
  static const Color bgCard = Color(0xFF2C2839);
  static const Color surfaceButton = Color(0xFF433F50);
  static const Color surfaceButtonPressed = Color(0xFF555066);
  static const Color borderMuted = Color(0xFF6B667A);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB4B0C2);
  static const Color navActiveBlue = Color(0xFF3B82F6);
  static const Color navInactive = Color(0xFF8C889A);

  // Color keys A / B / C / D border accents
  static const Color keyRed = Color(0xFFE91E63);
  static const Color keyYellow = Color(0xFFF5B700);
  static const Color keyGreen = Color(0xFF1DB954);
  static const Color keyBlue = Color(0xFF2979FF);

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [
      Color(0xFFFF6A00),
      Color(0xFFE91E63),
      Color(0xFF7B2FF7),
      Color(0xFF2196F3),
    ],
  );

  static const LinearGradient heroCardGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [
      Color(0xFFFF5F1F),
      Color(0xFFE91E63),
      Color(0xFF8E24AA),
      Color(0xFF1E88E5),
    ],
  );

  static ThemeData buildTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      useMaterial3: true,
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFFE91E63),
        secondary: navActiveBlue,
        surface: bgCard,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bgDark,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: textPrimary,
      ),
    );
  }
}
