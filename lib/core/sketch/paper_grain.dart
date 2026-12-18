import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';

/// A very subtle paper grain (tiny ink specks at 4% opacity) drawn over the
/// paper background. Seeded, so it never flickers between frames.
class PaperGrain extends StatelessWidget {
  const PaperGrain({super.key});

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _GrainPainter())),
    );
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  /// Opacity of the grain specks (the design system allows at most 4%).
  static const double opacity = 0.04;

  /// Number of specks per 10,000 square points.
  static const double density = 6;

  static const int seed = 7;
  static const double maxSpeckRadius = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    final paint = Paint()..color = AppColors.ink.withValues(alpha: opacity);
    final count = (size.width * size.height / 10000 * density).round();
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        random.nextDouble() * maxSpeckRadius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter oldDelegate) => false;
}
