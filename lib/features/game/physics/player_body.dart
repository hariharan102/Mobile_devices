import 'dart:math' as math;
import 'dart:ui';

import '../game_config.dart';
import 'jump_physics.dart';
import 'platform_colliders.dart';

/// The player's physical state and movement rules, independent of
/// rendering: gravity, a single fixed jump, and box collision that handles
/// landing on top, hitting the underside and being blocked from the sides.
/// One-way colliders (platforms) only stop a fall onto their top.
class PlayerBody {
  PlayerBody({
    required this.physics,
    required Offset start,
    required this.worldWidth,
  }) : rect = Rect.fromCenter(
         center: start,
         width: GameConfig.playerSize,
         height: GameConfig.playerSize,
       );

  final JumpPhysics physics;

  /// Horizontal world limit; the player cannot leave [0, worldWidth].
  final double worldWidth;

  /// Current bounds in world units.
  Rect rect;

  double velocityX = 0;
  double velocityY = 0;
  bool grounded = false;

  /// Last horizontal direction moved: -1 left, 1 right.
  double facing = 1;

  double _jumpBuffer = 0;

  /// An independent copy of this body, used by the playtester to try
  /// different moves from the same state.
  PlayerBody copy() =>
      PlayerBody(physics: physics, start: rect.center, worldWidth: worldWidth)
        ..rect = rect
        ..velocityX = velocityX
        ..velocityY = velocityY
        ..grounded = grounded
        ..facing = facing
        .._jumpBuffer = _jumpBuffer;

  /// Asks for a jump. It happens now if grounded, or on landing if that
  /// comes within the jump buffer time.
  void requestJump() => _jumpBuffer = GameConfig.jumpBufferTime;

  /// Advances the simulation by [dt] seconds. [direction] is -1, 0 or 1.
  void step(double dt, int direction, List<Collider> colliders) {
    velocityX = direction * physics.runSpeed;
    if (direction != 0) facing = direction.toDouble();
    _moveHorizontally(dt, colliders);

    if (_jumpBuffer > 0 && grounded) {
      velocityY = -physics.jumpVelocity;
      _jumpBuffer = 0;
    }
    _jumpBuffer = math.max(0, _jumpBuffer - dt);
    _moveVertically(dt, colliders);
  }

  void _moveHorizontally(double dt, List<Collider> colliders) {
    if (velocityX == 0) return;
    rect = rect.shift(Offset(velocityX * dt, 0));

    for (final collider in colliders) {
      final c = collider.rect;
      if (!_overlaps(rect, c)) continue;
      final ledge = rect.bottom - c.top;
      if (grounded && ledge <= GameConfig.stepUpHeight) {
        // Up a small step, or the next piece of a sloped platform.
        rect = rect.shift(Offset(0, -ledge));
      } else if (collider.oneWay) {
        // Platforms do not block from the side.
        continue;
      } else if (velocityX > 0) {
        rect = rect.shift(Offset(c.left - rect.right, 0));
      } else {
        rect = rect.shift(Offset(c.right - rect.left, 0));
      }
    }

    if (rect.left < 0) rect = rect.shift(Offset(-rect.left, 0));
    if (rect.right > worldWidth) {
      rect = rect.shift(Offset(worldWidth - rect.right, 0));
    }
  }

  void _moveVertically(double dt, List<Collider> colliders) {
    // Exact integration for constant acceleration, then clamp the fall speed.
    final dy = velocityY * dt + 0.5 * physics.gravity * dt * dt;
    velocityY = math.min(
      velocityY + physics.gravity * dt,
      physics.terminalFallSpeed,
    );
    final previousBottom = rect.bottom;
    rect = rect.shift(Offset(0, dy));
    grounded = false;

    for (final collider in colliders) {
      final c = collider.rect;
      if (!_overlaps(rect, c)) continue;
      // A platform only catches a player who was above its top before this
      // step and is falling; jumping up through it passes.
      if (collider.oneWay &&
          (dy <= 0 || previousBottom > c.top + GameConfig.collisionEpsilon)) {
        continue;
      }
      if (dy > 0) {
        rect = rect.shift(Offset(0, c.top - rect.bottom));
        grounded = true;
      } else {
        rect = rect.shift(Offset(0, c.bottom - rect.top));
      }
      velocityY = 0;
    }
  }

  static bool _overlaps(Rect a, Rect b) {
    const e = GameConfig.collisionEpsilon;
    return a.left < b.right - e &&
        a.right > b.left + e &&
        a.top < b.bottom - e &&
        a.bottom > b.top + e;
  }
}
