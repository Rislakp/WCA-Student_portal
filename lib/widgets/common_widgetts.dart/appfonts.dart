import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:student_frontend/core/theme/app_colors.dart';
import 'package:student_frontend/responsive/extensions.dart';

/// Font helper styles referencing the central Medical Blue palette.
class AppFonts {
  AppFonts._();

  // Large
  static TextStyle largeBold = GoogleFonts.inter(
    fontSize: 56,
    fontWeight: FontWeight.w800,
    color: AppColors.primaryDark,
    letterSpacing: -1,
  );

  static TextStyle largeSemiBold = GoogleFonts.inter(
    fontSize: 48,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static TextStyle largeMedium = GoogleFonts.inter(
    fontSize: 19,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  // Responsive large helpers
  static TextStyle responsiveHeroTitle(BuildContext context) {
    final double size = context.responsiveValue(
      mobile: context.isSmallMobile ? 28.0 : 34.0,
      tablet: 44.0,
      desktop: 56.0,
    );
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: FontWeight.w800,
      color: AppColors.primaryDark,
      letterSpacing: -0.5,
      height: 1.12,
    );
  }

  static TextStyle responsiveHeroSubtitle(BuildContext context) {
    final double size = context.responsiveValue(
      mobile: context.isSmallMobile ? 26.0 : 30.0,
      tablet: 38.0,
      desktop: 48.0,
    );
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
      height: 1.15,
    );
  }

  static TextStyle responsiveBody(BuildContext context) {
    final double size = context.responsiveValue(
      mobile: 14.0,
      tablet: 16.0,
      desktop: 18.0,
    );
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: FontWeight.w500,
      color: AppColors.textSecondary,
      height: 1.5,
    );
  }

  // Medium
  static TextStyle mediumBold = GoogleFonts.inter(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static TextStyle mediumSemiBold = GoogleFonts.inter(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static TextStyle mediumMedium = GoogleFonts.inter(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  // Small
  static TextStyle smallBold = GoogleFonts.inter(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  static TextStyle smallSemiBold = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static TextStyle smallMedium = GoogleFonts.inter(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  // Extra Small
  static TextStyle extraSmall = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textMuted,
  );
}