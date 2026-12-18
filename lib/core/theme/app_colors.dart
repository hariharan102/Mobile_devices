import 'package:flutter/painting.dart';

/// The complete SketchQuest color palette.
///
/// These are the only colors allowed in the app. Never use raw hex values
/// anywhere else in the codebase.
abstract final class AppColors {
  /// App background, the "paper" surface.
  static const Color paper = Color(0xFFFBF6EC);

  /// Cards, sheets and overlays.
  static const Color card = Color(0xFFFFFFFF);

  /// Primary text, marker lines and platforms.
  static const Color ink = Color(0xFF1C1B1A);

  /// Secondary text, captions and disabled text.
  static const Color inkSoft = Color(0xFF6F6A63);

  /// Borders and dividers.
  static const Color line = Color(0xFFE4DBCB);

  /// Primary buttons, active state and the player character.
  static const Color primary = Color(0xFF2F6FED);

  /// Coins, score and highlights.
  static const Color coin = Color(0xFFF2A93B);

  /// Errors, the failed state and (later) impossible level markers.
  static const Color danger = Color(0xFFD9453D);

  /// Start symbol (triangle) in scan results.
  static const Color start = Color(0xFF2E9E5B);

  /// Goal symbol (X) in scan results.
  static const Color goal = Color(0xFF8E44AD);

  /// Box symbol (square) in scan results.
  static const Color box = Color(0xFF9A6324);
}
