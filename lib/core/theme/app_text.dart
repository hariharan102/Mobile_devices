import 'package:flutter/painting.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// The three text styles of SketchQuest, all set in Nunito.
///
/// There is deliberately no fourth style: to add emphasis, change the color
/// or pick another of these tokens, never the size.
abstract final class AppText {
  /// Screen titles, big numbers and overlay headlines.
  static TextStyle get display => GoogleFonts.nunito(
    fontSize: 28,
    fontWeight: FontWeight.w800,
    height: 1.2,
    letterSpacing: -0.5,
    color: AppColors.ink,
  );

  /// Buttons, list items, descriptions and everything normal.
  static TextStyle get body => GoogleFonts.nunito(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.5,
    color: AppColors.ink,
  );

  /// Labels, hints, HUD labels and secondary info.
  static TextStyle get caption => GoogleFonts.nunito(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: AppColors.inkSoft,
  );
}
