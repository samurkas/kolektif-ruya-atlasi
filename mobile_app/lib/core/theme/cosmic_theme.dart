import 'package:material_ui/material_ui.dart';

/// Kolektif Rüya Atlası — Kozmik Şafak / Derin Uzay Koyu Tema.
class CosmicTheme {
  CosmicTheme._();

  static const Color deepSpace = Color(0xFF060814);
  static const Color nebulaPurple = Color(0xFF161B33);
  static const Color nebulaSurface = Color(0xFF11162A);
  static const Color starGold = Color(0xFFF5C451);
  static const Color cosmicCyan = Color(0xFF4DEEEA);
  static const Color softViolet = Color(0xFF9B8CFF);
  static const Color mutedText = Color(0xFF9BA4C4);
  static const Color borderGlass = Color(0x33FFFFFF);

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: deepSpace,
      colorScheme: const ColorScheme.dark(
        primary: starGold,
        secondary: cosmicCyan,
        surface: nebulaSurface,
        onPrimary: deepSpace,
        onSecondary: deepSpace,
        onSurface: Colors.white,
      ),
      cardTheme: CardThemeData(
        color: nebulaPurple.withValues(alpha: 0.88),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderGlass),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: nebulaPurple.withValues(alpha: 0.76),
        selectedColor: starGold.withValues(alpha: 0.24),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: const BorderSide(color: borderGlass),
        labelStyle: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          color: starGold,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: starGold,
        inactiveTrackColor: Colors.white24,
        thumbColor: starGold,
        overlayColor: starGold.withValues(alpha: 0.18),
        rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 8),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: deepSpace.withValues(alpha: 0.75),
        hintStyle: const TextStyle(color: mutedText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: borderGlass),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: borderGlass),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: starGold, width: 1.4),
        ),
      ),
    );
  }
}
