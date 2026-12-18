import 'package:flutter/widgets.dart';

/// Layout helpers for portrait and landscape.
///
/// Screens keep one widget tree per orientation where the layout really
/// differs (a column on a tall screen, side by side on a wide one), and
/// otherwise just adapt sizes and column counts.
extension Responsive on BuildContext {
  /// Wider than tall: a phone turned sideways, or a tablet in landscape.
  bool get isLandscape {
    final size = MediaQuery.sizeOf(this);
    return size.width > size.height;
  }

  /// A short screen (a phone in landscape) where vertical space is scarce,
  /// so panels go side by side and gaps get smaller.
  bool get isShort => MediaQuery.sizeOf(this).height < Breakpoints.shortHeight;
}

abstract final class Breakpoints {
  /// Screens less tall than this use the compact, side-by-side layouts.
  static const double shortHeight = 500;

  /// Grid columns for level cards in a space [width] wide.
  static int levelColumns(double width) {
    if (width >= 900) return 4;
    if (width >= 600) return 3;
    return 2;
  }
}
