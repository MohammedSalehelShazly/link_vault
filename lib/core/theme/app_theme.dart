import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color _seed = Color(0xFF2563EB);

  /// Applies IBM Plex Sans Arabic across the entire text theme and sets
  /// [TextLeadingDistribution.even] so Arabic and English glyphs sit
  /// vertically centered inside buttons, chips, dropdowns, and text fields
  /// without clipping or baseline drift.
  static TextTheme _buildBilingualTextTheme(TextTheme base) {
    final plex = GoogleFonts.ibmPlexSansArabicTextTheme(base);
    TextStyle? fix(TextStyle? style, {double? height}) {
      if (style == null) return null;
      return style.copyWith(
        height: height ?? style.height,
        leadingDistribution: TextLeadingDistribution.even,
      );
    }

    return plex.copyWith(
      displayLarge: fix(plex.displayLarge),
      displayMedium: fix(plex.displayMedium),
      displaySmall: fix(plex.displaySmall),
      headlineLarge: fix(plex.headlineLarge),
      headlineMedium: fix(plex.headlineMedium),
      headlineSmall: fix(plex.headlineSmall),
      titleLarge: fix(plex.titleLarge, height: 1.3),
      titleMedium: fix(plex.titleMedium, height: 1.3),
      titleSmall: fix(plex.titleSmall, height: 1.3),
      bodyLarge: fix(plex.bodyLarge, height: 1.4),
      bodyMedium: fix(plex.bodyMedium, height: 1.4),
      bodySmall: fix(plex.bodySmall, height: 1.35),
      labelLarge: fix(plex.labelLarge, height: 1.25),
      labelMedium: fix(plex.labelMedium, height: 1.25),
      labelSmall: fix(plex.labelSmall, height: 1.25),
    );
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.light,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
    );
    return base.copyWith(
      textTheme: _buildBilingualTextTheme(base.textTheme),
      primaryTextTheme: _buildBilingualTextTheme(base.primaryTextTheme),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF0F172A),
    );
    return base.copyWith(
      textTheme: _buildBilingualTextTheme(base.textTheme),
      primaryTextTheme: _buildBilingualTextTheme(base.primaryTextTheme),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1E293B),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
    );
  }
}
