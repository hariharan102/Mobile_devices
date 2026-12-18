import 'package:flutter/painting.dart';

/// Corner radius tokens. Every visible box in the UI uses one of these.
abstract final class AppRadius {
  /// Chips, small tags and input-like elements.
  static const double rSmall = 12;

  /// Cards and tiles.
  static const double rMedium = 20;

  /// Buttons, overlays and sheets.
  static const double rLarge = 28;

  /// Circular controls such as the on-screen game buttons.
  static const double rFull = 999;

  static const BorderRadius small = BorderRadius.all(Radius.circular(rSmall));
  static const BorderRadius medium = BorderRadius.all(Radius.circular(rMedium));
  static const BorderRadius large = BorderRadius.all(Radius.circular(rLarge));
  static const BorderRadius full = BorderRadius.all(Radius.circular(rFull));
}
