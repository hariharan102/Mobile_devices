import 'dart:math' as math;
import 'dart:ui';

import '../../models/level.dart';
import '../game/game_config.dart';
import '../game/physics/platform_colliders.dart';
import 'drawing_detector.dart';
import 'level_parts.dart';

/// Thrown when a drawing is missing something every level needs.
class LevelBuildException implements Exception {
  const LevelBuildException(this.message);

  /// A short, friendly sentence telling the player what to draw.
  final String message;

  @override
  String toString() => message;
}

/// Turns the shapes found on a drawing into a [Level] in the same format as
/// the bundled level files, so the game cannot tell a scan from a built-in
/// level.
///
/// The drawing is scaled so its content spans [targetWidth] world units
/// (the same size as the built-in levels), which makes the player's jump
/// about a sixth of the drawing's width.
abstract final class LevelBuilder {
  /// World width the drawn content is scaled to.
  static const double targetWidth = 1600;

  /// Tallest the drawn content may become, in world units.
  static const double maxContentHeight = 900;

  /// Empty world kept left and right of the drawing.
  static const double sideMargin = 80;

  /// Empty world kept above the drawing, so jumps from the top fit.
  static const double topMargin = 220;

  /// World below the lowest mark before falling fails the level.
  static const double bottomMargin = 160;

  static const double platformThickness = 14;
  static const double coinRadius = 16;
  static const double minSpikeHeight = 24;

  /// Spikes and boxes drawn at most this far above a platform (world units)
  /// are moved down to stand on it. Players are told to leave a small gap
  /// so the symbols do not merge with the line.
  static const double snapDistance = 70;
  static const double maxSpikeHeight = 60;

  /// Most platforms (long lines) one drawing, or one part of it, may have.
  static const int maxPlatforms = 5;

  static const PlayerTuning tuning = PlayerTuning(
    jumpHeight: 180,
    jumpDistance: 260,
    speed: 220,
  );

  static Level build(
    DetectionResult result, {
    required String id,
    required String name,
  }) {
    validate(result);
    // A drawing in parts (split by dividers) becomes one long level.
    final parts = LevelParts.of(result);
    List<DetectedShape> of(ShapeKind k) =>
        parts.joined.where((s) => s.kind == k).toList();

    final lines = of(ShapeKind.line);
    final starts = of(ShapeKind.triangle);
    final goals = of(ShapeKind.cross);

    final used = [
      ...lines,
      starts.first,
      goals.first,
      ...of(ShapeKind.circle),
      ...of(ShapeKind.zigzag),
      ...of(ShapeKind.square),
    ];
    var content = used.first.bounds;
    for (final s in used.skip(1)) {
      content = content.expandToInclude(s.bounds);
    }
    final scale = math.min(
      targetWidth / math.max(1, parts.referenceWidth),
      maxContentHeight / math.max(1, content.height),
    );
    Offset toWorld(Offset p) => Offset(
      sideMargin + (p.dx - content.left) * scale,
      topMargin + (p.dy - content.top) * scale,
    );
    Rect rectToWorld(Rect r) =>
        Rect.fromPoints(toWorld(r.topLeft), toWorld(r.bottomRight));

    final world = WorldSize(
      width: content.width * scale + sideMargin * 2,
      height: content.height * scale + topMargin + bottomMargin,
    );

    final platforms = [
      for (final l in lines)
        () {
          final a = toWorld(l.start);
          final b = toWorld(l.end);
          // Left to right reads better in the level file.
          final (p, q) = a.dx <= b.dx ? (a, b) : (b, a);
          return Platform(
            x1: _round(p.dx),
            y1: _round(p.dy),
            x2: _round(q.dx),
            y2: _round(q.dy),
            thickness: platformThickness,
          );
        }(),
    ];
    final boxes = [
      for (final s in of(ShapeKind.square))
        () {
          final r = rectToWorld(s.bounds);
          final bottom = _groundBelow(platforms, r.center.dx, r.bottom);
          return Box(
            x: _round(r.center.dx),
            y: _round(bottom - r.height / 2),
            width: _round(r.width),
            height: _round(r.height),
          );
        }(),
    ];
    final spikes = [
      for (final s in of(ShapeKind.zigzag))
        () {
          final r = rectToWorld(s.bounds);
          final height = r.height.clamp(minSpikeHeight, maxSpikeHeight);
          // The base sits on the platform below; the teeth point up from it.
          final bottom = _groundBelow(platforms, r.center.dx, r.bottom);
          return Spike(
            x: _round(r.center.dx),
            y: _round(bottom - height / 2),
            width: _round(r.width),
            height: _round(height),
          );
        }(),
    ];
    final coins = [
      for (final s in of(ShapeKind.circle))
        () {
          final c = toWorld(s.center);
          return Coin(x: _round(c.dx), y: _round(c.dy), radius: coinRadius);
        }(),
    ];

    final goal = toWorld(goals.first.center);
    final startPoint = _freeStart(toWorld(starts.first.center), [
      ...platforms.expand(PlatformColliders.rectsForPlatform),
      for (final b in boxes) Rect.fromLTRB(b.left, b.top, b.right, b.bottom),
    ]);

    return Level(
      id: id,
      name: name,
      world: world,
      player: tuning,
      start: StartPoint(x: _round(startPoint.dx), y: _round(startPoint.dy)),
      goal: Goal(x: _round(goal.dx), y: _round(goal.dy)),
      platforms: platforms,
      coins: coins,
      spikes: spikes,
      boxes: boxes,
    );
  }

  /// Checks the rules every drawn level must follow, and throws a
  /// [LevelBuildException] telling the player what to fix for the first
  /// one broken:
  ///
  /// * exactly one start (triangle) and exactly one goal (X);
  /// * one to [maxPlatforms] platforms, counting only long lines (short
  ///   strokes are not platforms, see [DetectionResult.shortLines]); in a
  ///   drawing split by dividers, in every part.
  static void validate(DetectionResult result) {
    final starts = result.count(ShapeKind.triangle);
    final goals = result.count(ShapeKind.cross);
    final platforms = result.count(ShapeKind.line);
    if (starts == 0) {
      throw const LevelBuildException(
        'No start found. Draw a closed triangle where your hero begins.',
      );
    }
    if (starts > 1) {
      throw LevelBuildException(
        'Found $starts starts. Draw exactly one triangle, where your hero '
        'begins.',
      );
    }
    if (goals == 0) {
      throw const LevelBuildException(
        'No goal found. Draw a big X where the level ends.',
      );
    }
    if (goals > 1) {
      throw LevelBuildException(
        'Found $goals goals. Draw exactly one X, where the level ends.',
      );
    }
    if (platforms == 0) {
      throw LevelBuildException(
        result.shortLines.isEmpty
            ? 'No platforms found. Draw long straight lines to walk on.'
            : 'Your lines are too short to be platforms. Draw longer lines '
                  'to walk on.',
      );
    }
    final parts = LevelParts.of(result).parts;
    if (parts.length == 1) {
      if (platforms > maxPlatforms) {
        throw LevelBuildException(
          'Found $platforms platforms. A level can have at most '
          '$maxPlatforms long lines.',
        );
      }
      return;
    }
    for (final (i, part) in parts.indexed) {
      final count = part.where((s) => s.kind == ShapeKind.line).length;
      if (count == 0) {
        throw LevelBuildException(
          'Part ${i + 1} has no platforms. Draw long lines to walk on '
          '${i == 0 ? 'above' : 'below'} the line across the page.',
        );
      }
      if (count > maxPlatforms) {
        throw LevelBuildException(
          'Part ${i + 1} has $count platforms. Each part can have at most '
          '$maxPlatforms long lines.',
        );
      }
    }
  }

  /// The top surface of the platform right under ([x], [bottom]) if it is
  /// within [snapDistance], otherwise [bottom] unchanged.
  static double _groundBelow(
    List<Platform> platforms,
    double x,
    double bottom,
  ) {
    var best = bottom;
    var bestGap = double.infinity;
    for (final p in platforms) {
      if (x < p.x1 || x > p.x2 || p.x2 == p.x1) continue;
      final y = p.y1 + (p.y2 - p.y1) * (x - p.x1) / (p.x2 - p.x1);
      final top = y - p.thickness / 2;
      final gap = top - bottom;
      if (gap >= -p.thickness && gap <= snapDistance && gap < bestGap) {
        bestGap = gap;
        best = top;
      }
    }
    return best;
  }

  /// Moves the start up until the player does not overlap anything solid,
  /// in case the triangle was drawn touching a line.
  static Offset _freeStart(Offset start, List<Rect> solids) {
    var center = start;
    for (var i = 0; i < 40; i++) {
      final body = Rect.fromCenter(
        center: center,
        width: GameConfig.playerSize,
        height: GameConfig.playerSize,
      );
      final hit = solids.where((s) => s.overlaps(body)).toList();
      if (hit.isEmpty) return center;
      final top = hit.map((s) => s.top).reduce(math.min);
      center = Offset(center.dx, top - GameConfig.playerSize / 2 - 1);
    }
    return center;
  }

  static double _round(double v) => (v * 10).roundToDouble() / 10;
}
