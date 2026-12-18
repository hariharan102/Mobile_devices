import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/sketch/sketch_symbols.dart';
import '../../models/level.dart';
import '../game/game_config.dart';

/// Draws a miniature of a [Level] (platforms, obstacles, coins, start and
/// goal) scaled to fit the available box, using the same symbol painters as
/// the game. A playtester's [stuckAt] spot is drawn as a red ring.
class LevelPreviewPainter extends CustomPainter {
  const LevelPreviewPainter(this.level, {this.stuckAt});

  final Level level;

  /// Where the playtester got stuck, or null.
  final Offset? stuckAt;

  /// Radius of the stuck marker in world units.
  static const double stuckRadius = 60;

  /// Size of the start triangle in world units.
  static const double startSize = GameConfig.playerSize;

  @override
  void paint(Canvas canvas, Size size) {
    final world = level.world;
    final scale = math.min(
      size.width / world.width,
      size.height / world.height,
    );
    final dx = (size.width - world.width * scale) / 2;
    final dy = (size.height - world.height * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    for (var i = 0; i < level.platforms.length; i++) {
      final p = level.platforms[i];
      SketchSymbols.drawPlatform(
        canvas,
        Offset(p.x1, p.y1),
        Offset(p.x2, p.y2),
        p.thickness,
        SketchSymbols.seedFor(level.id, i),
      );
    }
    for (var i = 0; i < level.boxes.length; i++) {
      final b = level.boxes[i];
      SketchSymbols.drawBox(
        canvas,
        Rect.fromLTRB(b.left, b.top, b.right, b.bottom),
        SketchSymbols.seedFor('${level.id}-box', i),
      );
    }
    for (final s in level.spikes) {
      SketchSymbols.drawSpikes(
        canvas,
        Rect.fromLTRB(s.left, s.top, s.right, s.bottom),
      );
    }
    for (final coin in level.coins) {
      SketchSymbols.drawCoin(canvas, Offset(coin.x, coin.y), coin.radius);
    }
    SketchSymbols.drawStart(
      canvas,
      Offset(level.start.x, level.start.y),
      startSize,
    );
    SketchSymbols.drawGoal(
      canvas,
      Offset(level.goal.x, level.goal.y),
      GameConfig.goalSize,
    );
    final stuck = stuckAt;
    if (stuck != null) {
      SketchSymbols.drawStuckMarker(canvas, stuck, stuckRadius);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LevelPreviewPainter oldDelegate) =>
      oldDelegate.level != level || oldDelegate.stuckAt != stuckAt;
}
