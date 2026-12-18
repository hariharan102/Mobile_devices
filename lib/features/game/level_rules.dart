import 'dart:ui';

import '../../models/level.dart';
import 'game_config.dart';
import 'physics/platform_colliders.dart';

/// What touching the world does to the player in one frame.
enum Touch { nothing, goal, spikes, fell }

/// The static rules of a level as plain rectangles: what is solid, what
/// hurts, where the goal is and where the world ends.
///
/// The game and the playtester both use this one class, so the bot can
/// never pass a level by rules the player does not have.
class LevelRules {
  LevelRules(this.level)
    : colliders = PlatformColliders.forLevel(level),
      hazards = [for (final s in level.spikes) hazardFor(s)],
      goal = Rect.fromCenter(
        center: Offset(level.goal.x, level.goal.y),
        width: GameConfig.goalSize,
        height: GameConfig.goalSize,
      );

  final Level level;

  /// Platforms (one-way) and drawn boxes (solid).
  final List<Collider> colliders;

  /// Deadly areas of the spike strips.
  final List<Rect> hazards;

  /// Area the player has to touch to win.
  final Rect goal;

  /// The deadly part of a spike strip: the strip minus a small margin at the
  /// sides and at the tips.
  static Rect hazardFor(Spike s) => Rect.fromLTRB(
    s.left + GameConfig.spikeSideInset,
    s.top + s.height * GameConfig.spikeTipForgiveness,
    s.right - GameConfig.spikeSideInset,
    s.bottom,
  );

  /// What the player's [body] touches. The goal wins over spikes, so landing
  /// on the goal next to a spike still counts.
  Touch check(Rect body) {
    if (body.overlaps(goal)) return Touch.goal;
    for (final h in hazards) {
      if (body.overlaps(h)) return Touch.spikes;
    }
    if (body.top > level.world.height) return Touch.fell;
    return Touch.nothing;
  }
}
