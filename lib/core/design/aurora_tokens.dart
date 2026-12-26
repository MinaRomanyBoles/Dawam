import 'package:flutter/material.dart';

abstract final class AuroraTokens {
  static const Color primary = Color(0xFF4D50D9);
  static const Color primaryLight = Color(0xFF8589FF);
  static const Color primarySoft = Color(0xFFE3E5FF);
  static const Color primaryContainer = Color(0xFFE1E0FF);
  static const Color primaryEnd = Color(0xFF6650C4);
  static const Color secondary = Color(0xFF53596F);
  static const Color secondaryContainer = Color(0xFFE0EBFF);
  static const Color background = Color(0xFFF3F5FF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceLow = Color(0xFFF8F9FF);
  static const Color heading = Color(0xFF101322);
  static const Color textPrimary = Color(0xFF181B2D);
  static const Color textSecondary = Color(0xFF53596F);
  static const Color textTertiary = Color(0xFF686F85);
  static const Color outline = Color(0xFF8C92A8);
  static const Color outlineVariant = Color(0xFFDCE0F3);
  static const Color borderControl = Color(0xFF686F85);
  static const Color success = Color(0xFF16815B);
  static const Color successContainer = Color(0xFFDCFCE7);
  static const Color onSuccess = Color(0xFF106747);
  static const Color warning = Color(0xFF925A0C);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFC53E54);
  static const Color errorContainer = Color(0xFFFFE4E6);
  static const Color onError = Color(0xFFAC3046);
  static const Color shadow = Color(0xFF505896);
  static const Color orbPeriwinkle = Color(0xFFE0EBFF);
  static const Color orbLavender = Color(0xFFECE5FF);

  static const double pageMargin = 20;
  static const double gutterXs = 8;
  static const double gutterSm = 12;
  static const double gutterMd = 16;
  static const double section = 24;
  static const double safeBottom = 32;

  static const double radiusSm = 12;
  static const double radiusDefault = 16;
  static const double radiusButton = 18;
  static const double radiusLg = 24;
  static const double radiusNav = 32;

  static const double buttonHeight = 54;
  static const double fieldHeight = 56;
  static const double touchMin = 48;
  static const double navHeight = 80;

  static const LinearGradient actionGradient = LinearGradient(
    colors: [primary, primaryEnd],
  );
}
