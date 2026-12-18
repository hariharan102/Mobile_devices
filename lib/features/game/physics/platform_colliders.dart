import 'dart:math' as math;
import 'dart:ui';

import '../../../models/level.dart';
import '../game_config.dart';

/// Something the player collides with.
///
/// Platforms are one-way, as in most platformers: the player jumps up
/// through them from below and lands on top, and walks through their ends.
/// Drawn boxes are solid from every side.
class Collider {
  const Collider(this.rect, {this.oneWay = false});

  final Rect rect;

  /// Only the top surface stops the player (a platform line).
  final bool oneWay;
}

/// Turns platform lines (and drawn boxes) into axis-aligned collision boxes.
///
/// Flat and steep lines become one box covering the stroke. Sloped lines are
/// sampled into a chain of small overlapping boxes that approximate the
/// stroke, so drawn platforms at any angle are solid.
abstract final class PlatformColliders {
  static List<Collider> forPlatform(Platform p) => [
    for (final r in rectsForPlatform(p)) Collider(r, oneWay: true),
  ];

  /// The boxes covering a platform stroke.
  static List<Rect> rectsForPlatform(Platform p) {
    final half = p.thickness / 2;
    final dx = p.x2 - p.x1;
    final dy = p.y2 - p.y1;

    if (dx.abs() <= p.thickness || dy.abs() <= p.thickness) {
      return [
        Rect.fromLTRB(
          math.min(p.x1, p.x2) - half,
          math.min(p.y1, p.y2) - half,
          math.max(p.x1, p.x2) + half,
          math.max(p.y1, p.y2) + half,
        ),
      ];
    }

    final length = math.sqrt(dx * dx + dy * dy);
    final samples = (length / GameConfig.slopeSampleStep).ceil();
    final stepX = dx.abs() / samples;
    return [
      for (var i = 0; i <= samples; i++)
        Rect.fromCenter(
          center: Offset(p.x1 + dx * i / samples, p.y1 + dy * i / samples),
          width: stepX + p.thickness,
          height: p.thickness,
        ),
    ];
  }

  /// Everything the player collides with in [level]: platform strokes
  /// (one-way) and drawn boxes (solid).
  static List<Collider> forLevel(Level level) => [
    for (final p in level.platforms) ...forPlatform(p),
    for (final b in level.boxes)
      Collider(Rect.fromLTRB(b.left, b.top, b.right, b.bottom)),
  ];
}
