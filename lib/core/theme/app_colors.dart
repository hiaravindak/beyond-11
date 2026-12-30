import 'package:material_ui/material_ui.dart';

/// Refined BEYOND 11 Cricket Club color palette.
///
/// Primary Midnight Navy (#101D32), Championship Gold (#C6A15B),
/// Warm Ivory (#F4F1E8), and Slate Navy (#26364B).
abstract final class AppColors {
  // Brand Primaries
  static const Color navyPrimary = Color(0xFF101D32);
  static const Color navyDeep = Color(0xFF0A1322);
  static const Color navySurface = Color(0xFF26364B);
  static const Color navyElevated = Color(0xFF2F425B);

  static const Color goldPrimary = Color(0xFFC6A15B);
  static const Color goldBright = Color(0xFFD9B97A);
  static const Color goldMuted = Color(0xFF9B7B3E);
  static const Color warmIvory = Color(0xFFF4F1E8);

  // Neutrals — Light Theme (Warm Ivory editorial canvas)
  static const Color lightBackground = warmIvory;
  static const Color lightSurface = Color(0xFFFAF8F3);
  static const Color lightSurfaceVariant = Color(0xFFEBE6DA);
  static const Color lightBorder = Color(0xFFDAD4C5);
  static const Color lightTextPrimary = Color(0xFF101D32);
  static const Color lightTextSecondary = Color(0xFF4B586E);

  // Neutrals — Dark Theme (Midnight & Slate Navy)
  static const Color darkBackground = navyDeep;
  static const Color darkSurface = navyPrimary;
  static const Color darkSurfaceVariant = navySurface;
  static const Color darkBorder = Color(0xFF334761);
  static const Color darkTextPrimary = Color(0xFFF8F6F0);
  static const Color darkTextSecondary = Color(0xFFA8B6C8);

  // Semantic Status Colors
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color error = Color(0xFFDC2626);
  static const Color info = Color(0xFF2563EB);
}
