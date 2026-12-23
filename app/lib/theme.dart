import 'package:flutter/material.dart';

/// Yoin visual identity: moonlight, sakura and lingering echoes.
class YoinColors {
  // Dark palette
  static const background = Color(0xFF0B0B16);
  static const surface = Color(0xFF151426);
  static const surfaceHigh = Color(0xFF211D38);

  // Brand palette
  static const primary = Color(0xFF9274E8);
  static const primaryLight = Color(0xFFC4A8FF);
  static const sakura = Color(0xFFE9A9D0);
  static const moonlight = Color(0xFFE8DDFB);

  // Status colors
  static const success = Color(0xFF73D9B6);
  static const recording = Color(0xFFE77C9B);
  static const warning = Color(0xFFE9BD78);

  // Dark text
  static const text = Color(0xFFF4EFFB);
  static const textSecondary = Color(0xFFA49BB8);
  static const border = Color(0xFF302944);

  // Light palette
  static const lightBackground = Color(0xFFF7F3FA);
  static const lightSurface = Color(0xFFFFFCFF);
  static const lightSurfaceHigh = Color(0xFFF0EAF7);
  static const lightText = Color(0xFF292238);
  static const lightTextSecondary = Color(0xFF797087);
  static const lightBorder = Color(0xFFE8DDED);

  static const lightPrimary = Color(0xFF7658C8);
  static const lightSakura = Color(0xFFCA83B2);
}

ThemeData buildDarkTheme() {
  const scheme = ColorScheme.dark(
    primary: YoinColors.primary,
    onPrimary: Colors.white,
    secondary: YoinColors.sakura,
    onSecondary: Color(0xFF24182B),
    surface: YoinColors.surface,
    onSurface: YoinColors.text,
    error: YoinColors.recording,
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: YoinColors.background,
    fontFamily: 'Vazirmatn',
    dividerColor: YoinColors.border,
    appBarTheme: const AppBarTheme(
      backgroundColor: YoinColors.background,
      foregroundColor: YoinColors.text,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: YoinColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: YoinColors.border),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: YoinColors.background,
      selectedIconTheme: IconThemeData(color: YoinColors.primaryLight),
      unselectedIconTheme: IconThemeData(color: YoinColors.textSecondary),
      selectedLabelTextStyle: TextStyle(color: YoinColors.primaryLight),
      unselectedLabelTextStyle: TextStyle(color: YoinColors.textSecondary),
      indicatorColor: YoinColors.surfaceHigh,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: YoinColors.surface,
      indicatorColor: YoinColors.surfaceHigh,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontFamily: 'Vazirmatn'),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: YoinColors.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoinColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoinColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide:
            const BorderSide(color: YoinColors.primaryLight, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: YoinColors.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    ),
    textTheme: const TextTheme(
      titleLarge: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: YoinColors.text,
      ),
      titleMedium: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: YoinColors.text,
      ),
      bodyMedium: TextStyle(
        fontSize: 15,
        color: YoinColors.text,
        height: 1.7,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        color: YoinColors.textSecondary,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        color: YoinColors.textSecondary,
      ),
    ),
  );
}

ThemeData buildLightTheme() {
  const scheme = ColorScheme.light(
    primary: YoinColors.lightPrimary,
    onPrimary: Colors.white,
    secondary: YoinColors.lightSakura,
    onSecondary: Colors.white,
    surface: YoinColors.lightSurface,
    onSurface: YoinColors.lightText,
    error: Color(0xFFD93668),
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: YoinColors.lightBackground,
    fontFamily: 'Vazirmatn',
    dividerColor: YoinColors.lightBorder,
    appBarTheme: const AppBarTheme(
      backgroundColor: YoinColors.lightBackground,
      foregroundColor: YoinColors.lightText,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: YoinColors.lightSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: YoinColors.lightBorder),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: YoinColors.lightBackground,
      selectedIconTheme: IconThemeData(color: YoinColors.lightPrimary),
      unselectedIconTheme: IconThemeData(
        color: YoinColors.lightTextSecondary,
      ),
      selectedLabelTextStyle: TextStyle(
        color: YoinColors.lightPrimary,
      ),
      unselectedLabelTextStyle: TextStyle(
        color: YoinColors.lightTextSecondary,
      ),
      indicatorColor: YoinColors.lightSurfaceHigh,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: YoinColors.lightSurface,
      indicatorColor: YoinColors.lightSurfaceHigh,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontFamily: 'Vazirmatn'),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: YoinColors.lightSurfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoinColors.lightBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoinColors.lightBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: YoinColors.lightPrimary,
          width: 1.5,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: YoinColors.lightPrimary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    ),
    textTheme: const TextTheme(
      titleLarge: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: YoinColors.lightText,
      ),
      titleMedium: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: YoinColors.lightText,
      ),
      bodyMedium: TextStyle(
        fontSize: 15,
        color: YoinColors.lightText,
        height: 1.7,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        color: YoinColors.lightTextSecondary,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        color: YoinColors.lightTextSecondary,
      ),
    ),
  );
}
