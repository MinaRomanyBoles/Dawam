import 'package:flutter/material.dart';

import 'aurora_tokens.dart';

ThemeData buildAuroraTheme(Locale locale) {
  final isArabic = locale.languageCode == 'ar';
  final family = isArabic ? 'IBMPlexSansArabic' : 'Inter';
  final fallback = isArabic ? const ['Inter'] : const ['IBMPlexSansArabic'];

  TextStyle style(double size, double height, FontWeight weight, Color color) {
    return TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      color: color,
    );
  }

  final textTheme = TextTheme(
    displayLarge: style(32, 40, FontWeight.w700, AuroraTokens.heading),
    headlineLarge: style(28, 36, FontWeight.w700, AuroraTokens.heading),
    headlineSmall: style(20, 28, FontWeight.w700, AuroraTokens.heading),
    titleMedium: style(18, 26, FontWeight.w600, AuroraTokens.heading),
    bodyLarge: style(16, 24, FontWeight.w400, AuroraTokens.textPrimary),
    bodyMedium: style(14, 22, FontWeight.w400, AuroraTokens.textSecondary),
    labelLarge: style(16, 24, FontWeight.w600, AuroraTokens.surface),
    labelMedium: style(14, 20, FontWeight.w600, AuroraTokens.heading),
    labelSmall: style(12, 16, FontWeight.w600, AuroraTokens.textSecondary),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: family,
    scaffoldBackgroundColor: AuroraTokens.background,
    colorScheme: const ColorScheme.light(
      primary: AuroraTokens.primary,
      onPrimary: Colors.white,
      secondary: AuroraTokens.secondary,
      surface: AuroraTokens.surface,
      error: AuroraTokens.error,
    ),
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: AuroraTokens.heading,
      titleTextStyle: textTheme.headlineSmall,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AuroraTokens.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AuroraTokens.radiusDefault),
        borderSide: const BorderSide(color: AuroraTokens.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AuroraTokens.radiusDefault),
        borderSide: const BorderSide(color: AuroraTokens.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AuroraTokens.radiusDefault),
        borderSide: const BorderSide(color: AuroraTokens.primary, width: 2),
      ),
    ),
  );
}
