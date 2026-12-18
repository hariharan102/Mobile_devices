import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';

import '../../../core/sketch/sketch_symbols.dart';
import '../../playtest/playtester.dart';
import '../control_state.dart';
import '../game_config.dart';
import '../physics/platform_colliders.dart';
import '../physics/player_body.dart';

/// The character on screen. It is driven either by the on-screen controls
/// (the player) or by a recorded run (the playtester bot), and the game
/// advances it one fixed physics step at a time.
class Player extends Component {
  Player(this.body, {this.botInputs});

  /// Physical state of the character in world units.
  final PlayerBody body;

  /// The bot's recorded run, or null when the human player is in control.
  final Uint8List? botInputs;

  int _frame = 0;

  bool get isBot => botInputs != null;

  /// Advances one fixed physics step using the bot's next recorded input or
  /// the current state of the on-screen [controls].
  void fixedStep(ControlState controls, List<Collider> colliders) {
    final bot = botInputs;
    int direction;
    if (bot != null) {
      final code = _frame < bot.length ? bot[_frame] : BotInput.encode(0);
      direction = BotInput.direction(code);
      if (BotInput.jump(code)) body.requestJump();
    } else {
      direction = controls.direction;
      if (controls.jumpPressed) {
        body.requestJump();
        controls.jumpPressed = false;
      }
    }
    body.step(GameConfig.fixedStep, direction, colliders);
    _frame++;
  }

  @override
  void render(Canvas canvas) {
    if (isBot) {
      SketchSymbols.drawBot(canvas, body.rect, facing: body.facing);
    } else {
      SketchSymbols.drawPlayer(canvas, body.rect, facing: body.facing);
    }
  }
}
