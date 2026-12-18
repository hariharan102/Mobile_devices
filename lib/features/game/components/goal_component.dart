import 'dart:ui';

import 'package:flame/components.dart';

import '../../../core/sketch/sketch_symbols.dart';
import '../../../models/level.dart';
import '../game_config.dart';

/// The level exit, drawn as an ink X. Touching it completes the level.
class GoalComponent extends Component {
  GoalComponent(this.goal);

  final Goal goal;

  /// Area the player has to touch to win.
  Rect get bounds => Rect.fromCenter(
    center: Offset(goal.x, goal.y),
    width: GameConfig.goalSize,
    height: GameConfig.goalSize,
  );

  @override
  void render(Canvas canvas) {
    SketchSymbols.drawGoal(canvas, Offset(goal.x, goal.y), GameConfig.goalSize);
  }
}
