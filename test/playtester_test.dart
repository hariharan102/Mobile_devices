import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchquest/features/game/game_config.dart';
import 'package:sketchquest/features/game/level_rules.dart';
import 'package:sketchquest/features/game/physics/jump_physics.dart';
import 'package:sketchquest/features/game/physics/player_body.dart';
import 'package:sketchquest/features/playtest/playtester.dart';
import 'package:sketchquest/models/level.dart';

Level loadLevel(String path) =>
    Level.fromJson(jsonDecode(File(path).readAsStringSync()));

/// Replays [inputs] with the game's own rules and returns the last touch.
Touch replay(Level level, List<int> inputs) {
  final rules = LevelRules(level);
  final body = PlayerBody(
    physics: JumpPhysics.fromTuning(level.player),
    start: Offset(level.start.x, level.start.y),
    worldWidth: level.world.width,
  );
  for (final code in inputs) {
    if (BotInput.jump(code)) body.requestJump();
    body.step(GameConfig.fixedStep, BotInput.direction(code), rules.colliders);
    final touch = rules.check(body.rect);
    if (touch != Touch.nothing) return touch;
  }
  return Touch.nothing;
}

void main() {
  final files =
      Directory('assets/levels')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => f.path)
          .toList()
        ..sort();

  for (final path in files) {
    test('bot finishes $path and its run replays to the goal', () {
      final level = loadLevel(path);
      final watch = Stopwatch()..start();
      final result = Playtester(level).run();
      // ignore: avoid_print
      print(
        '${level.id}: solvable=${result.solvable} '
        'run=${result.runTime.inMilliseconds}ms '
        'explored=${result.explored} search=${watch.elapsedMilliseconds}ms',
      );
      expect(result.solvable, isTrue);
      expect(replay(level, result.inputs), Touch.goal);
    });
  }

  test('bot reports a gap that is too wide and marks the near edge', () {
    final level = Level.fromJson({
      'id': 'too_wide',
      'name': 'Too wide',
      'world': {'width': 1600, 'height': 900},
      'player': {'jumpHeight': 180, 'jumpDistance': 260, 'speed': 220},
      'start': {'x': 120, 'y': 700},
      'goal': {'x': 1400, 'y': 720},
      'platforms': [
        {'x1': 60, 'y1': 780, 'x2': 500, 'y2': 780, 'thickness': 14},
        {'x1': 1000, 'y1': 780, 'x2': 1540, 'y2': 780, 'thickness': 14},
      ],
      'coins': <Object>[],
    });
    final result = Playtester(level).run();
    expect(result.solvable, isFalse);
    expect(result.closest.dx, greaterThan(440));
    expect(result.closest.dx, lessThan(560));
  });

  test('bot will not walk through spikes', () {
    final level = Level.fromJson({
      'id': 'spike_wall',
      'name': 'Spike wall',
      'world': {'width': 1600, 'height': 900},
      'player': {'jumpHeight': 180, 'jumpDistance': 260, 'speed': 220},
      'start': {'x': 120, 'y': 700},
      'goal': {'x': 1400, 'y': 740},
      'platforms': [
        {'x1': 60, 'y1': 780, 'x2': 1540, 'y2': 780, 'thickness': 14},
      ],
      'coins': <Object>[],
      // Far wider than any jump.
      'spikes': [
        {'x': 800, 'y': 755, 'width': 600, 'height': 36},
      ],
    });
    expect(Playtester(level).run().solvable, isFalse);
  });
}
