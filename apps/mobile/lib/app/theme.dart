import 'package:material_ui/material_ui.dart';

/// Sarathi palette (design canvas "Sarathi app screens"): a warm ground, deep green
/// for Sarathi itself, marigold for the briefing, and one colour per agent.
abstract final class SarathiColors {
  static const ground = Color(0xFFF6F3EA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFECE6D6);
  static const ink = Color(0xFF17201A);
  static const muted = Color(0xFF5B6152);
  static const brand = Color(0xFF14452B);
  static const brandHalo = Color(0xFFDCE8DF);
  static const talkGround = Color(0xFF0F3321);
  static const talkSurface = Color(0xFF1C4A32);
  static const talkMuted = Color(0xFFA9C7B4);
  static const marigold = Color(0xFFF2B544);
  static const onMarigold = Color(0xFF3D2A00);
  static const up = Color(0xFF1B6B3A);
  static const warn = Color(0xFFA04A05);
  static const danger = Color(0xFF8A1C12);
}

/// One colour identity per agent, used wherever the agent shows up (Home, talk, briefing).
class AgentStyle {
  const AgentStyle(this.ink, this.tint, this.icon);
  final Color ink, tint;
  final IconData icon;

  static const mandi = AgentStyle(Color(0xFFA04A05), Color(0xFFFDF0DD), Icons.trending_up);
  static const hisaab = AgentStyle(Color(0xFF1D4E89), Color(0xFFE5EDF8), Icons.receipt_long);
  static const crop = AgentStyle(Color(0xFF2F6B2F), Color(0xFFE4F1E1), Icons.eco);
  static const sarathi = AgentStyle(SarathiColors.brand, SarathiColors.brandHalo, Icons.mic);

  static AgentStyle of(String agent) => switch (agent) {
        'mandi' => mandi,
        'hisaab' => hisaab,
        'crop' => crop,
        _ => sarathi,
      };
}

/// Large type and high contrast (NF-22): body is 18 sp, never below 16 sp.
ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: SarathiColors.brand,
    brightness: Brightness.light,
    contrastLevel: 1.0,
  ).copyWith(
    primary: SarathiColors.brand,
    onPrimary: Colors.white,
    surface: SarathiColors.surface,
    onSurface: SarathiColors.ink,
  );
  const family = 'NotoSans';
  const fallback = ['NotoSansDevanagari'];
  TextStyle s(double size, FontWeight w) => TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        fontWeight: w,
        color: SarathiColors.ink,
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: SarathiColors.ground,
    fontFamily: family,
    fontFamilyFallback: fallback,
    textTheme: TextTheme(
      displaySmall: s(34, FontWeight.w800),
      headlineMedium: s(28, FontWeight.w800),
      titleLarge: s(24, FontWeight.w700),
      titleMedium: s(20, FontWeight.w700),
      bodyLarge: s(20, FontWeight.w400),
      bodyMedium: s(18, FontWeight.w400),
      bodySmall: s(16, FontWeight.w400),
      labelLarge: s(18, FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: SarathiColors.ground,
      surfaceTintColor: Colors.transparent,
      foregroundColor: SarathiColors.ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: s(24, FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      color: SarathiColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: SarathiColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SarathiColors.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 52),
        shape: shape,
        textStyle: s(18, FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SarathiColors.ink,
        minimumSize: const Size(64, 48),
        shape: shape,
        side: const BorderSide(color: Color(0xFFD9D3C3)),
        textStyle: s(17, FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: SarathiColors.brand,
        minimumSize: const Size(48, 48),
        textStyle: s(16, FontWeight.w700),
      ),
    ),
    listTileTheme: const ListTileThemeData(iconColor: SarathiColors.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SarathiColors.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFD9D3C3)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: SarathiColors.ink,
        selectedForegroundColor: Colors.white,
        textStyle: s(16, FontWeight.w700),
      ),
    ),
  );
}
