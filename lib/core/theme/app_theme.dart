import 'package:flutter/material.dart';

/// Colores de marca de tienditaMX, tomados del logotipo oficial:
/// azul marino (tiendita), rosa mexicano (MX y toldo) y la gama
/// naranja/ámbar del toldo.
abstract final class BrandColors {
  /// Azul del logotipo ("tiendita").
  static const Color navy = Color(0xFF001C7A);
  static const Color navyPrimary = Color(0xFF0B34A3);
  static const Color navyDeep = Color(0xFF06194F);
  static const Color navySoft = Color(0xFFEEF2FB);

  /// Rosa mexicano ("MX" y franjas del toldo).
  static const Color pink = Color(0xFFED0F5C);
  static const Color pinkDark = Color(0xFFC90049);

  /// Naranja/ámbar del toldo y de las palomitas del logo.
  static const Color orange = Color(0xFFF97300);
  static const Color amber = Color(0xFFFFB300);

  static const Color success = Color(0xFF15803D);
  static const Color error = Color(0xFFB3261E);
  static const Color errorContainer = Color(0xFFFDECEA);
  static const Color outline = Color(0xFFC7CEDD);
  static const Color textSecondary = Color(0xFF5B657A);

  /// Gradiente principal de botones: rosa mexicano → naranja.
  static const LinearGradient brandGradient = LinearGradient(
    colors: [pink, orange],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  /// Gradiente oscuro usado en paneles y textos sobre imagen.
  static const LinearGradient navyGradient = LinearGradient(
    colors: [Color(0x0006194F), navyDeep],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.25, 1.0],
  );
}

/// Tema global de la app. Sin fuentes descargadas: tienditaMX debe
/// funcionar sin internet, por lo que usa fuentes del sistema
/// (Segoe UI en Windows, con respaldo a Roboto/Arial).
abstract final class AppTheme {
  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: BrandColors.navyPrimary,
      secondary: BrandColors.pink,
      tertiary: BrandColors.orange,
      surface: Colors.white,
      onSurface: Color(0xFF111A33),
      error: BrandColors.error,
    );

    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Arial'],
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          color: Color(0xFF111A33),
          height: 1.15,
        ),
        titleLarge: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: Color(0xFF111A33),
        ),
        bodyMedium: TextStyle(fontSize: 15, color: Color(0xFF111A33)),
        bodySmall: TextStyle(fontSize: 13, color: BrandColors.textSecondary),
      ),
    );
  }
}
