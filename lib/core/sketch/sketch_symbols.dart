import 'dart:math' as math;
import 'dart:ui';

import '../theme/app_colors.dart';

/// Draws the SketchQuest symbols (line, circle, triangle, X, zigzag, square)
/// plus the player and the bot in the hand-drawn marker style.
///
/// These functions are shared by the Flame game, the level previews and the
/// How to Draw legend, so every screen draws a symbol the same way.
abstract final class SketchSymbols {
  /// Maximum sideways wobble of a marker line, in canvas units, per unit of
  /// stroke thickness.
  static const double wobblePerThickness = 0.18;

  /// Approximate length of one wobble segment, in multiples of thickness.
  static const double wobbleSegmentPerThickness = 3.5;

  /// Coin outline width relative to the coin radius.
  static const double coinOutlineRatio = 0.14;

  /// Goal X stroke width relative to the symbol size.
  static const double goalStrokeRatio = 0.16;

  /// Start triangle stroke width relative to the symbol size.
  static const double startStrokeRatio = 0.12;

  /// Player corner radius relative to the player size.
  static const double playerCornerRatio = 0.28;

  /// Player eye radius relative to the player size.
  static const double playerEyeRatio = 0.08;

  /// Spike outline width relative to the strip height.
  static const double spikeStrokeRatio = 0.12;

  /// Box outline width relative to the box's shorter side.
  static const double boxStrokeRatio = 0.12;

  /// Opacity of the danger fill inside spike teeth and the stuck marker.
  static const double dangerFillOpacity = 0.25;

  /// A stable wobble seed for item [index] of the level called [key]. Uses
  /// FNV-1a so the value is the same on every run and every device.
  static int seedFor(String key, int index) {
    var hash = 0x811c9dc5;
    for (final unit in '$key#$index'.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  /// Builds a wobbly marker path from [a] to [b]. The wobble comes from
  /// [seed], so the same seed always produces the same path.
  static Path wobblyLinePath(Offset a, Offset b, double thickness, int seed) {
    final random = math.Random(seed);
    final delta = b - a;
    final length = delta.distance;
    final path = Path()..moveTo(a.dx, a.dy);
    if (length == 0) return path..lineTo(b.dx, b.dy);

    final segmentLength = thickness * wobbleSegmentPerThickness;
    final segments = math.max(1, (length / segmentLength).round());
    final normal = Offset(-delta.dy / length, delta.dx / length);
    final amplitude = thickness * wobblePerThickness;

    var previous = a;
    for (var i = 1; i <= segments; i++) {
      final t = i / segments;
      final isLast = i == segments;
      final jitter = isLast ? 0.0 : (random.nextDouble() * 2 - 1) * amplitude;
      final point = a + delta * t + normal * jitter;
      final control =
          Offset.lerp(previous, point, 0.5)! +
          normal * (random.nextDouble() * 2 - 1) * amplitude;
      path.quadraticBezierTo(control.dx, control.dy, point.dx, point.dy);
      previous = point;
    }
    return path;
  }

  /// Paint for a thick ink marker stroke with rounded caps.
  static Paint markerPaint(double thickness, {Color color = AppColors.ink}) =>
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

  /// Draws a platform: a thick wobbly ink line.
  static void drawPlatform(
    Canvas canvas,
    Offset a,
    Offset b,
    double thickness,
    int seed,
  ) {
    canvas.drawPath(
      wobblyLinePath(a, b, thickness, seed),
      markerPaint(thickness),
    );
  }

  /// Draws a coin: a filled coin circle with a thin ink outline.
  /// A divider in the on-screen editor: a dashed line with arrow heads,
  /// so it does not look like a platform.
  static void drawDivider(Canvas canvas, Offset a, Offset b, double thickness) {
    final paint = markerPaint(thickness, color: AppColors.inkSoft);
    final length = (b - a).distance;
    final dash = thickness * 2.5;
    final direction = (b - a) / length;
    for (var t = 0.0; t < length; t += dash * 2) {
      canvas.drawLine(
        a + direction * t,
        a + direction * (t + dash).clamp(0, length),
        paint,
      );
    }
    // A small "continues" chevron at the right end, pointing down.
    final tip = b - direction * thickness * 3;
    canvas.drawLine(tip + Offset(-thickness * 2, -thickness), tip, paint);
    canvas.drawLine(tip + Offset(thickness * 2, -thickness), tip, paint);
  }

  static void drawCoin(
    Canvas canvas,
    Offset center,
    double radius, {
    double opacity = 1,
  }) {
    final fill = Paint()..color = AppColors.coin.withValues(alpha: opacity);
    canvas.drawCircle(center, radius, fill);
    final outline = markerPaint(
      radius * coinOutlineRatio,
      color: AppColors.ink.withValues(alpha: opacity),
    );
    canvas.drawCircle(center, radius, outline);
  }

  /// Draws the goal: an ink X with rounded caps, [size] wide and tall.
  static void drawGoal(Canvas canvas, Offset center, double size) {
    final half = size / 2;
    final paint = markerPaint(size * goalStrokeRatio);
    canvas.drawLine(
      center + Offset(-half, -half),
      center + Offset(half, half),
      paint,
    );
    canvas.drawLine(
      center + Offset(half, -half),
      center + Offset(-half, half),
      paint,
    );
  }

  /// Draws the start marker: an outlined ink triangle, [size] wide.
  static void drawStart(Canvas canvas, Offset center, double size) {
    final half = size / 2;
    final path = Path()
      ..moveTo(center.dx, center.dy - half)
      ..lineTo(center.dx + half, center.dy + half)
      ..lineTo(center.dx - half, center.dy + half)
      ..close();
    canvas.drawPath(path, markerPaint(size * startStrokeRatio));
  }

  /// Draws a spike strip: ink zigzag teeth pointing up, filling [rect], with
  /// a light danger fill so the hazard reads at a glance.
  static void drawSpikes(Canvas canvas, Rect rect) {
    final teeth = math.max(1, (rect.width / rect.height).round());
    final toothWidth = rect.width / teeth;
    final path = Path()..moveTo(rect.left, rect.bottom);
    for (var i = 0; i < teeth; i++) {
      final left = rect.left + i * toothWidth;
      path
        ..lineTo(left + toothWidth / 2, rect.top)
        ..lineTo(left + toothWidth, rect.bottom);
    }
    canvas.drawPath(
      Path.from(path)..close(),
      Paint()..color = AppColors.danger.withValues(alpha: dangerFillOpacity),
    );
    canvas.drawPath(
      path,
      markerPaint(math.max(2, rect.height * spikeStrokeRatio)),
    );
  }

  /// Draws a box: a wobbly ink square outline with one diagonal brace, like
  /// a crate drawn with a marker.
  static void drawBox(Canvas canvas, Rect rect, int seed) {
    final stroke = math.max(2.0, rect.shortestSide * boxStrokeRatio);
    final inner = rect.deflate(stroke / 2);
    canvas.drawRect(inner, Paint()..color = AppColors.card);
    final corners = [
      inner.topLeft,
      inner.topRight,
      inner.bottomRight,
      inner.bottomLeft,
    ];
    for (var i = 0; i < 4; i++) {
      drawPlatform(canvas, corners[i], corners[(i + 1) % 4], stroke, seed + i);
    }
    canvas.drawLine(
      inner.topLeft,
      inner.bottomRight,
      markerPaint(stroke / 2, color: AppColors.inkSoft),
    );
  }

  /// Draws the "stuck here" marker of a broken level: a danger ring around
  /// the spot the playtester could not get past.
  static void drawStuckMarker(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = AppColors.danger.withValues(alpha: dangerFillOpacity),
    );
    canvas.drawCircle(
      center,
      radius,
      markerPaint(radius * 0.18, color: AppColors.danger),
    );
  }

  /// Draws the playtester bot: the player shape in soft ink with an antenna,
  /// so it is clear the bot, not the player, is moving.
  static void drawBot(Canvas canvas, Rect rect, {double facing = 1}) {
    final size = rect.shortestSide;
    canvas.drawLine(
      Offset(rect.center.dx, rect.top),
      Offset(rect.center.dx, rect.top - size * 0.25),
      markerPaint(size * 0.08, color: AppColors.inkSoft),
    );
    canvas.drawCircle(
      Offset(rect.center.dx, rect.top - size * 0.3),
      size * 0.09,
      Paint()..color = AppColors.coin,
    );
    _drawBody(canvas, rect, AppColors.inkSoft, facing);
  }

  /// Draws the player: a rounded primary square with two dot eyes that look
  /// in the direction given by [facing] (-1 left, 1 right).
  static void drawPlayer(Canvas canvas, Rect rect, {double facing = 1}) =>
      _drawBody(canvas, rect, AppColors.primary, facing);

  static void _drawBody(Canvas canvas, Rect rect, Color color, double facing) {
    final size = rect.shortestSide;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(size * playerCornerRatio)),
      Paint()..color = color,
    );
    final eyePaint = Paint()..color = AppColors.card;
    final eyeRadius = size * playerEyeRatio;
    final eyeY = rect.top + rect.height * 0.38;
    final lookShift = facing * size * 0.1;
    for (final dx in [-0.17, 0.17]) {
      canvas.drawCircle(
        Offset(rect.center.dx + dx * size + lookShift, eyeY),
        eyeRadius,
        eyePaint,
      );
    }
  }
}
