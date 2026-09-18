import 'package:flutter/material.dart';

/// Centralized color palette for White Coat Academy.
/// Brand Palette: #BD851E (Gold / Primary) and #5F0515 (Deep Red / Accent)
/// against a clean white background with high contrast typography.
class AppColors {
  AppColors._();

  // ---------------------------------------------------------------------------
  // Primary Deep Red Palette (#711322)
  // ---------------------------------------------------------------------------
  static const Color primary = Color(0xFF711322);
  static const Color primaryDark = Color(0xFF5A0F1B);
  static const Color primaryLight = Color(0xFFFAEBED);
  static const Color primaryHover = Color(0xFF8B172A);
  static const Color primaryBorder = Color(0xFFDCAAB1);

  // ---------------------------------------------------------------------------
  // Secondary Deep Blue Palette (#17222F)
  // ---------------------------------------------------------------------------
  static const Color accent = Color(0xFF17222F);
  static const Color accentDark = Color(0xFF0F1720);
  static const Color accentLight = Color(0xFFE2E8F0);
  static const Color accentHover = Color(0xFF1F2E40);
  static const Color accentBorder = Color(0xFFCBD5E1);

  // ---------------------------------------------------------------------------
  // Secondary & Dark Tone Palette
  // ---------------------------------------------------------------------------
  static const Color secondary = Color(0xFF17222F);
  static const Color secondaryLight = Color(0xFFE2E8F0);
  static const Color navy = Color(0xFF17222F);

  // ---------------------------------------------------------------------------
  // Backgrounds & Surfaces (WCA Cream / Off-White)
  // ---------------------------------------------------------------------------
  /// Clean white background used across the portal screens.
  static const Color background = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF); // White cards
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color drawerBackground = Color(0xFFFFFFFF);
  static const Color scaffoldBg = Color(0xFFFFFFFF);

  // ---------------------------------------------------------------------------
  // Typography Colors (High Contrast Against White)
  // ---------------------------------------------------------------------------
  static const Color textPrimary = Color(0xFF0F172A); // Slate 900 / Deep Charcoal
  static const Color textSecondary = Color(0xFF334155); // Slate 700 / Slate 600
  static const Color textMuted = Color(0xFF64748B); // Slate 500
  static const Color textLight = Color(0xFF94A3B8); // Slate 400
  static const Color textOnPrimary = Color(0xFFFFFFFF); // White text on Gold
  static const Color textOnAccent = Color(0xFFFFFFFF); // White text on Deep Red

  // ---------------------------------------------------------------------------
  // Borders, Lines & Dividers
  // ---------------------------------------------------------------------------
  static const Color border = Color(0xFFE2E8F0); // Subtle Slate border
  static const Color borderLight = Color(0xFFF1F5F9);
  static const Color divider = Color(0xFFF1F5F9);

  // ---------------------------------------------------------------------------
  // Semantic Status Colors
  // ---------------------------------------------------------------------------
  static const Color success = Color(0xFF10B981);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF15803D);

  static const Color warning = Color(0xFFBD851E);
  static const Color warningBg = Color(0xFFFDF7EB);
  static const Color warningText = Color(0xFF8D6211);

  static const Color danger = Color(0xFF5F0515);
  static const Color dangerBg = Color(0xFFFAEBED);
  static const Color dangerText = Color(0xFF5F0515);

  static const Color info = Color(0xFFBD851E);
  static const Color infoBg = Color(0xFFFDF7EB);

  // Status mapping aliases
  static const Color publishedBg = Color(0xFFFDF7EB);
  static const Color publishedText = Color(0xFF8D6211);
  static const Color draftBg = Color(0xFFFAEBED);
  static const Color draftText = Color(0xFF5F0515);
  static const Color archivedBg = Color(0xFFF1F5F9);
  static const Color archivedText = Color(0xFF475569);

  // Portal aliases
  static const Color adminBlue = accent;
  static const Color adminBlueHover = accentHover;
  static const Color adminBlueLight = accentLight;
  static const Color adminBlueBorder = accentBorder;

  // ---------------------------------------------------------------------------
  // WCA Brand Colour Aliases (matches Login Screen palette)
  // ---------------------------------------------------------------------------
  /// Deep maroon / burgundy – used on the Login button and primary CTAs.
  static const Color wcaMaroon = Color(0xFF800020);
  /// Warm gold – used on accents, Forgot Password link, sub-labels.
  static const Color wcaGold = Color(0xFFC89422);
  /// Deep navy – used on headings and primary text.
  static const Color wcaNavy = Color(0xFF162236);
  /// Warm cream – the portal's page background colour.
  static const Color wcaCream = Color(0xFFFAF7F2);

  // Legacy aliases redirected to primary Gold / Accent
  static const Color primaryGreen = primary;

  // ---------------------------------------------------------------------------
  // Radius & Shadows
  // ---------------------------------------------------------------------------
  static const double borderRadius = 12.0;
  static const double cardRadius = 16.0;

  static final List<BoxShadow> softShadow = [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static final List<BoxShadow> hoverShadow = [
    BoxShadow(
      color: const Color(0xFFBD851E).withValues(alpha: 0.14),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
}
