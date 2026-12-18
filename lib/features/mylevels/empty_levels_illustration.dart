import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/sketch/sketch_symbols.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_theme.dart';

/// Empty-state illustration drawn in code: a slightly tilted sheet of paper
/// with a hand-drawn level on it, framed by scan corners.
class EmptyLevelsIllustration extends StatelessWidget {
  const EmptyLevelsIllustration({super.key});

  /// Width and height of the illustration, in points.
  static const Size size = Size(240, 200);

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: size, painter: _SheetPainter()),
    );
  }
}

class _SheetPainter extends CustomPainter {
  static const double tilt = -0.06;
  static const double sheetInset = 28;
  static const double cornerLength = 26;
  static const double cornerStroke = 5;
  static const double lineThickness = 7;
  static const double symbolSize = 22;
  static const int seed = 11;

  @override
  void paint(Canvas canvas, Size size) {
    _drawScanCorners(canvas, Offset.zero & size);

    final sheet = (Offset.zero & size).deflate(sheetInset);
    canvas.save();
    canvas.translate(sheet.center.dx, sheet.center.dy);
    canvas.rotate(tilt);
    canvas.translate(-sheet.center.dx, -sheet.center.dy);

    final rrect = RRect.fromRectAndRadius(
      sheet,
      const Radius.circular(AppRadius.rSmall),
    );
    canvas.drawRRect(rrect, Paint()..color = AppColors.card);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = AppColors.ink.withValues(alpha: AppTheme.cardBorderOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppTheme.borderWidth,
    );
    _drawLevel(canvas, sheet);
    canvas.restore();
  }

  void _drawLevel(Canvas canvas, Rect sheet) {
    Offset at(double x, double y) =>
        Offset(sheet.left + sheet.width * x, sheet.top + sheet.height * y);

    SketchSymbols.drawPlatform(
      canvas,
      at(0.1, 0.78),
      at(0.45, 0.78),
      lineThickness,
      seed,
    );
    SketchSymbols.drawPlatform(
      canvas,
      at(0.58, 0.6),
      at(0.9, 0.6),
      lineThickness,
      seed + 1,
    );
    SketchSymbols.drawStart(canvas, at(0.2, 0.6), symbolSize);
    SketchSymbols.drawCoin(canvas, at(0.52, 0.4), symbolSize / 2);
    SketchSymbols.drawGoal(canvas, at(0.8, 0.38), symbolSize);
  }

  void _drawScanCorners(Canvas canvas, Rect frame) {
    final paint = SketchSymbols.markerPaint(
      cornerStroke,
      color: AppColors.primary,
    );
    final rect = frame.deflate(cornerStroke);
    for (var i = 0; i < 4; i++) {
      final corner = [
        rect.topLeft,
        rect.topRight,
        rect.bottomRight,
        rect.bottomLeft,
      ][i];
      final angle = i * math.pi / 2;
      final along = Offset(math.cos(angle), math.sin(angle)) * cornerLength;
      final across =
          Offset(math.cos(angle + math.pi / 2), math.sin(angle + math.pi / 2)) *
          cornerLength;
      final path = Path()
        ..moveTo(corner.dx + across.dx, corner.dy + across.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx + along.dx, corner.dy + along.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
