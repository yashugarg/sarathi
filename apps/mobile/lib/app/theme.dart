import 'package:material_ui/material_ui.dart';

/// Large type and high contrast (NF-22): body is 18 sp, never below 16 sp.
ThemeData buildTheme() {
  const seed = Color(0xFF1B5E20);
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.light,
    contrastLevel: 1.0,
  );
  const family = 'NotoSans';
  const fallback = ['NotoSansDevanagari'];
  TextStyle s(double size, FontWeight w) => TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        fontWeight: w,
        color: Colors.black,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    textTheme: TextTheme(
      displaySmall: s(34, FontWeight.w700),
      headlineMedium: s(28, FontWeight.w700),
      titleLarge: s(24, FontWeight.w600),
      titleMedium: s(20, FontWeight.w600),
      bodyLarge: s(20, FontWeight.w400),
      bodyMedium: s(18, FontWeight.w400),
      bodySmall: s(16, FontWeight.w400),
      labelLarge: s(18, FontWeight.w600),
    ),
  );
}
