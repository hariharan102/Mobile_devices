import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../../core/sketch/sketch_symbols.dart';
import '../../core/theme/app_colors.dart';
import '../../models/level.dart';
import 'components/coin_component.dart';
import 'components/goal_component.dart';
import 'components/obstacle_components.dart';
import 'components/platform_component.dart';
import 'components/player.dart';
import 'control_state.dart';
import 'game_config.dart';
import 'game_session.dart';
import 'level_rules.dart';
import 'physics/jump_physics.dart';
import 'physics/player_body.dart';

/// The Flame game for one attempt at a [Level].
///
/// It builds the world from the level data alone, runs the game rules
/// (coins, goal, spikes, falling out of the world) and a smoothed follow
/// camera, and reports progress through [session]. Restarting creates a new
/// instance.
///
/// The physics advances in fixed steps of [GameConfig.fixedStep]. With
/// [botInputs] the playtester bot plays a recorded run instead of the
/// player, and because the steps match the bot's simulation exactly, the
/// run plays out exactly as the bot found it.
class SketchGame extends FlameGame {
  SketchGame({
    required this.level,
    required this.session,
    this.botInputs,
    this.stuckAt,
    this.frozen = false,
  }) : rules = LevelRules(level),
       _physics = JumpPhysics.fromTuning(level.player);

  final Level level;
  final GameSession session;

  /// The bot's recorded run, or null when the player is in control.
  final Uint8List? botInputs;

  /// Where the playtester got stuck on a broken level, drawn as a red ring.
  final Offset? stuckAt;

  /// When true the world is drawn but nothing moves, and the camera looks
  /// at [stuckAt] if there is one. Used while the bot thinks or reports.
  final bool frozen;

  /// Input written by the on-screen controls.
  final ControlState controls = ControlState();

  /// Solid areas, hazards, goal and world limits shared with the bot.
  final LevelRules rules;

  final JumpPhysics _physics;
  final List<CoinComponent> _coins = [];
  late final Player _player;
  bool _snapCamera = true;
  double _pending = 0;

  bool get isBotRun => botInputs != null;

  @override
  Color backgroundColor() => AppColors.paper;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.center;

    for (var i = 0; i < level.platforms.length; i++) {
      world.add(
        PlatformComponent(
          level.platforms[i],
          seed: SketchSymbols.seedFor(level.id, i),
        ),
      );
    }
    for (var i = 0; i < level.boxes.length; i++) {
      world.add(
        BoxComponent(
          level.boxes[i],
          seed: SketchSymbols.seedFor('${level.id}-box', i),
        ),
      );
    }
    for (final spike in level.spikes) {
      world.add(SpikeComponent(spike));
    }
    for (final coin in level.coins) {
      final component = CoinComponent(coin);
      _coins.add(component);
      world.add(component);
    }
    world.add(GoalComponent(level.goal));
    final stuck = stuckAt;
    if (stuck != null) world.add(StuckMarkerComponent(stuck));

    _player = Player(
      PlayerBody(
        physics: _physics,
        start: Offset(level.start.x, level.start.y),
        worldWidth: level.world.width,
      ),
      botInputs: botInputs,
    );
    world.add(_player);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (size.x > 0) {
      // Show the configured world width, but never less than the minimum
      // height, so short landscape views still see enough above and below.
      camera.viewfinder.zoom = math.min(
        size.x / GameConfig.visibleWorldWidth,
        size.y / GameConfig.minVisibleWorldHeight,
      );
      _snapCamera = true;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!isLoaded) return;
    if (frozen) {
      _followCamera(dt, stuckAt ?? _player.body.rect.center);
      return;
    }
    if (session.status != GameStatus.playing) return;

    _pending += math.min(dt, GameConfig.maxFrameDelta);
    while (_pending >= GameConfig.fixedStep &&
        session.status == GameStatus.playing) {
      _pending -= GameConfig.fixedStep;
      _fixedStep();
    }
    _followCamera(dt, _player.body.rect.center);
  }

  void _fixedStep() {
    _player.fixedStep(controls, rules.colliders);
    session.tick(GameConfig.fixedStep);
    _collectCoins();
    switch (rules.check(_player.body.rect)) {
      case Touch.nothing:
        break;
      case Touch.goal:
        _finish(GameStatus.won);
      case Touch.spikes:
        session.failReason = FailReason.spikes;
        _finish(GameStatus.failed);
      case Touch.fell:
        session.failReason = FailReason.fell;
        _finish(GameStatus.failed);
    }
  }

  /// Pauses play and shows the pause overlay (via the session status).
  void pause() {
    if (session.status != GameStatus.playing) return;
    controls.reset();
    session.setStatus(GameStatus.paused);
    pauseEngine();
  }

  /// Resumes play after [pause].
  void resume() {
    if (session.status != GameStatus.paused) return;
    session.setStatus(GameStatus.playing);
    resumeEngine();
  }

  void _collectCoins() {
    final bounds = _player.body.rect;
    for (final coin in _coins) {
      if (coin.isCollectable && coin.hits(bounds)) {
        coin.collect();
        session.collectCoin();
        // TODO(sound): play the coin pickup sound here (no audio yet).
      }
    }
  }

  void _finish(GameStatus status) {
    controls.reset();
    session.setStatus(status);
    pauseEngine();
  }

  /// Moves the camera towards [target] with exponential smoothing, clamped
  /// so it never shows space outside the world bounds.
  void _followCamera(double dt, Offset target) {
    final zoom = camera.viewfinder.zoom;
    final targetX = _clampAxis(target.dx, size.x / zoom / 2, level.world.width);
    final targetY = _clampAxis(
      target.dy,
      size.y / zoom / 2,
      level.world.height,
    );

    final current = camera.viewfinder.position;
    final t = _snapCamera
        ? 1.0
        : 1 - math.exp(-GameConfig.cameraSmoothing * dt);
    _snapCamera = false;
    camera.viewfinder.position = Vector2(
      current.x + (targetX - current.x) * t,
      current.y + (targetY - current.y) * t,
    );
  }

  /// Clamps a camera centre so a view of half-size [half] stays inside a
  /// world [extent]. If the view is larger than the world, it is centred.
  static double _clampAxis(double value, double half, double extent) {
    if (half * 2 >= extent) return extent / 2;
    return value.clamp(half, extent - half);
  }
}
