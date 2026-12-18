import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_radius.dart';
import 'app_text.dart';

/// Builds the app-wide [ThemeData] and holds the shared decoration tokens
/// (the single soft shadow and the card border).
abstract final class AppTheme {
  /// Width of the marker-style border used on cards and outlined buttons.
  static const double borderWidth = 2;

  /// Opacity of the ink border drawn around cards.
  static const double cardBorderOpacity = 0.12;

  /// The only shadow allowed in the app.
  static final List<BoxShadow> softShadow = [
    BoxShadow(
      color: AppColors.ink.withValues(alpha: 0.08),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  /// The 2px ink border at 12% opacity used by cards.
  static final Border cardBorder = Border.all(
    color: AppColors.ink.withValues(alpha: cardBorderOpacity),
    width: borderWidth,
  );

  /// Standard card decoration: white surface, soft border, medium radius.
  static BoxDecoration cardDecoration({bool shadow = false}) => BoxDecoration(
    color: AppColors.card,
    border: cardBorder,
    borderRadius: AppRadius.medium,
    boxShadow: shadow ? softShadow : null,
  );

  /// Light-mode theme. Dark mode is out of scope for Phase 1.
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.paper,
        error: AppColors.danger,
      ),
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.paper,
      textTheme: base.textTheme.copyWith(
        displayLarge: AppText.display,
        bodyLarge: AppText.body,
        bodyMedium: AppText.body,
        bodySmall: AppText.caption,
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: AppColors.line,
    );
  }
}
