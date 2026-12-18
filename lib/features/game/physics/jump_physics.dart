import '../../../models/level.dart';
import '../game_config.dart';

/// Gravity, jump impulse and terminal speed derived from a level's
/// [PlayerTuning], so the jump arc matches the level's stated limits.
///
/// A jump lasts `T = jumpDistance / speed` seconds. Solving for a parabola
/// whose peak is `jumpHeight` gives `gravity = 8h / T^2` and
/// `jumpVelocity = 4h / T`.
class JumpPhysics {
  const JumpPhysics._({
    required this.gravity,
    required this.jumpVelocity,
    required this.terminalFallSpeed,
    required this.runSpeed,
  });

  factory JumpPhysics.fromTuning(PlayerTuning tuning) {
    final airTime = tuning.jumpDistance / tuning.speed;
    final jumpVelocity = 4 * tuning.jumpHeight / airTime;
    return JumpPhysics._(
      gravity: 8 * tuning.jumpHeight / (airTime * airTime),
      jumpVelocity: jumpVelocity,
      terminalFallSpeed: jumpVelocity * GameConfig.terminalFallMultiplier,
      runSpeed: tuning.speed,
    );
  }

  /// Downward acceleration, in world units per second squared.
  final double gravity;

  /// Upward speed applied once when a jump starts.
  final double jumpVelocity;

  /// Fastest allowed fall speed.
  final double terminalFallSpeed;

  /// Horizontal run speed.
  final double runSpeed;
}
