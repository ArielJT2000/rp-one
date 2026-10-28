import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Tipografía expresiva (Plus Jakarta Sans + Source Serif 4).
abstract final class AppTypography {
  static TextTheme lightTextTheme() {
    final base = GoogleFonts.plusJakartaSansTextTheme();
    final display = GoogleFonts.sourceSerif4TextTheme();
    return base.copyWith(
      displayLarge: display.displayLarge?.copyWith(
        color: AppColors.brandDeep,
        fontWeight: FontWeight.w600,
      ),
      displayMedium: display.displayMedium?.copyWith(
        color: AppColors.brandDeep,
        fontWeight: FontWeight.w600,
      ),
      headlineLarge: display.headlineLarge?.copyWith(
        color: AppColors.brandDeep,
        fontWeight: FontWeight.w600,
      ),
      headlineMedium: display.headlineMedium?.copyWith(
        color: AppColors.brandDeep,
        fontWeight: FontWeight.w600,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        color: AppColors.brandDeep,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: base.titleLarge?.copyWith(
        color: AppColors.onLight,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.titleMedium?.copyWith(
        color: AppColors.onLight,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.bodyLarge?.copyWith(color: AppColors.onLight),
      bodyMedium: base.bodyMedium?.copyWith(color: AppColors.mutedTextLight),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );
  }

  static TextTheme darkTextTheme() {
    final base = GoogleFonts.plusJakartaSansTextTheme(ThemeData.dark().textTheme);
    final display = GoogleFonts.sourceSerif4TextTheme(ThemeData.dark().textTheme);
    return base.copyWith(
      displayLarge: display.displayLarge?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w600,
      ),
      displayMedium: display.displayMedium?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w600,
      ),
      headlineLarge: display.headlineLarge?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w600,
      ),
      headlineMedium: display.headlineMedium?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w600,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: base.titleLarge?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.titleMedium?.copyWith(
        color: AppColors.white,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.bodyLarge?.copyWith(color: AppColors.white),
      bodyMedium: base.bodyMedium?.copyWith(color: AppColors.mutedTextDark),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );
  }
}
