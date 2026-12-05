import 'package:flutter/material.dart';

/// "Midnight lounge" palette: deep ink backgrounds, brass/gold highlights.
abstract final class AppColors {
  static const ink = Color(0xFF070B16);
  static const night = Color(0xFF0D1426);
  static const panel = Color(0xFF141D33);
  static const panelHi = Color(0xFF1C2742);
  static const stroke = Color(0xFF2A3858);
  static const gold = Color(0xFFE8B04B);
  static const goldLight = Color(0xFFF6D58C);
  static const goldDeep = Color(0xFFA8761F);
  static const teal = Color(0xFF2EC4B6);
  static const danger = Color(0xFFE5484D);
  static const success = Color(0xFF3DD68C);
  static const text = Color(0xFFF3F5FA);
  static const textDim = Color(0xFF9AA4B8);
  static const textFaint = Color(0xFF5E6A84);

  static const goldGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [goldLight, gold, goldDeep],
    stops: [0, 0.45, 1],
  );

  static Color fromHex(String? hex, [Color fallback = const Color(0xFF1F7A4D)]) {
    if (hex == null || hex.length != 7 || !hex.startsWith('#')) return fallback;
    final v = int.tryParse(hex.substring(1), radix: 16);
    return v == null ? fallback : Color(0xFF000000 | v);
  }
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.gold,
    onPrimary: Color(0xFF2A1C05),
    secondary: AppColors.teal,
    surface: AppColors.panel,
    onSurface: AppColors.text,
    error: AppColors.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  final text = base.textTheme.apply(bodyColor: AppColors.text, displayColor: AppColors.text);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.ink,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 0.6),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        side: BorderSide(color: AppColors.stroke),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.panelHi,
      contentTextStyle: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.night,
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: AppColors.stroke),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: AppColors.gold, width: 1.5),
      ),
      labelStyle: TextStyle(color: AppColors.textDim),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.goldLight,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.gold : AppColors.textDim),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.goldDeep.withValues(alpha: 0.6) : AppColors.stroke,
      ),
    ),
  );
}
