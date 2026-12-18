/// Every gameplay tuning value lives here, so there are no magic numbers in
/// the game code.
///
/// Gravity and jump impulse are not fixed constants: they are derived per
/// level from the level's `player` block (see `JumpPhysics`), so a jump
/// always reaches exactly `jumpHeight` and covers `jumpDistance`.
abstract final class GameConfig {
  // Player ------------------------------------------------------------------

  /// Width and height of the player square, in world units.
  static const double playerSize = 40;

  /// Terminal fall speed as a multiple of the jump take-off speed. Must stay
  /// above 1 so a jump lands with the same speed it took off with.
  static const double terminalFallMultiplier = 1.5;

  /// How long a jump press is remembered before landing, in seconds.
  static const double jumpBufferTime = 0.1;

  /// Largest ledge (in world units) the player steps up automatically while
  /// walking, so sloped platforms do not block movement.
  static const double stepUpHeight = 8;

  // Simulation --------------------------------------------------------------

  /// The physics always advances in steps of exactly this many seconds, so
  /// a run recorded by the playtester replays frame for frame in the game.
  static const double fixedStep = 1 / 60;

  /// Most frame time simulated at once after a hitch, in seconds, so a long
  /// pause never triggers a burst of catch-up steps.
  static const double maxFrameDelta = 1 / 10;

  /// Overlap smaller than this (world units) is not treated as a collision.
  static const double collisionEpsilon = 0.01;

  /// Distance between collision boxes along a sloped platform.
  static const double slopeSampleStep = 6;

  // World objects -----------------------------------------------------------

  /// Width and height of the goal X, in world units.
  static const double goalSize = 48;

  /// Duration of the coin pickup scale-and-fade animation, in seconds.
  static const double coinCollectDuration = 0.25;

  /// Extra scale a coin grows by while it fades out after pickup.
  static const double coinCollectGrowth = 0.8;

  /// How far the deadly area of a spike strip is pulled in from its sides,
  /// in world units, so brushing a tooth tip is forgiven.
  static const double spikeSideInset = 4;

  /// Fraction of the spike height at the tips that does not hurt.
  static const double spikeTipForgiveness = 0.3;

  // Playtester --------------------------------------------------------------

  /// Distance the bot walks in one "walk" move before it re-plans, in frames.
  static const int botWalkFrames = 6;

  /// Longest single move the bot simulates before giving up on it, in frames.
  static const int botMaxMoveFrames = 240;

  /// Landing spots closer than this (world units) count as the same spot.
  static const double botStateGrid = 8;

  /// Upper limit of landing spots the bot explores before it gives up.
  static const int botMaxStates = 6000;

  // Camera ------------------------------------------------------------------

  /// How many world units fit across the game view horizontally.
  static const double visibleWorldWidth = 640;

  /// World units the camera always shows vertically, so a short landscape
  /// view still shows a full jump above the player and the drop below.
  static const double minVisibleWorldHeight = 420;

  /// Camera follow speed. Higher values follow the player more tightly.
  static const double cameraSmoothing = 6;

  // HUD and controls --------------------------------------------------------

  /// The HUD clock is refreshed in steps of this many seconds.
  static const double hudTimeStep = 0.1;

  /// Diameter of the left and right control buttons, in points.
  static const double moveButtonSize = 72;

  /// Diameter of the jump button, in points.
  static const double jumpButtonSize = 88;

  /// Size of the icons inside the control buttons, in points.
  static const double controlIconSize = 36;

  /// Diameter of the coin symbol shown in the HUD, in points.
  static const double hudCoinSize = 18;
}
