import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchquest/features/game/game_config.dart';
import 'package:sketchquest/features/game/physics/jump_physics.dart';
import 'package:sketchquest/features/game/physics/platform_colliders.dart';
import 'package:sketchquest/features/game/physics/player_body.dart';
import 'package:sketchquest/models/level.dart';

const tuning = PlayerTuning(jumpHeight: 180, jumpDistance: 260, speed: 220);
const dt = 1 / 120;

/// A long floor whose top surface is at y = 500.
final floor = [const Collider(Rect.fromLTRB(-1000, 500, 5000, 520))];

PlayerBody bodyOnFloor({double x = 100}) {
  final body = PlayerBody(
    physics: JumpPhysics.fromTuning(tuning),
    start: Offset(x, 500 - GameConfig.playerSize / 2),
    worldWidth: 4000,
  );
  body.step(dt, 0, floor); // settle onto the floor
  return body;
}

void main() {
  test('derived physics give the requested jump height and distance', () {
    final body = bodyOnFloor();
    final startX = body.rect.left;
    final startBottom = body.rect.bottom;

    body.requestJump();
    var highest = startBottom;
    var steps = 0;
    do {
      body.step(dt, 1, floor);
      highest = math.min(highest, body.rect.bottom);
      steps++;
    } while (!body.grounded && steps < 1000);

    expect(startBottom - highest, closeTo(tuning.jumpHeight, 2));
    expect(body.rect.left - startX, closeTo(tuning.jumpDistance, 4));
  });

  test('lands on top of a platform', () {
    final body = bodyOnFloor();
    expect(body.grounded, isTrue);
    expect(body.rect.bottom, closeTo(500, 0.001));
  });

  test('is blocked by the side of a box', () {
    const wall = Collider(Rect.fromLTRB(200, 300, 220, 500));
    final body = bodyOnFloor();
    for (var i = 0; i < 200; i++) {
      body.step(dt, 1, [...floor, wall]);
    }
    expect(body.rect.right, closeTo(wall.rect.left, 0.001));
  });

  test('bumps its head on the underside of a box', () {
    const ceiling = Collider(Rect.fromLTRB(0, 420, 400, 430));
    final body = bodyOnFloor();
    body.requestJump();
    for (var i = 0; i < 30; i++) {
      body.step(dt, 0, [...floor, ceiling]);
      expect(body.rect.top, greaterThanOrEqualTo(ceiling.rect.bottom - 0.001));
    }
  });

  test('jumps up through a platform and lands on top of it', () {
    // A platform 100 above the floor, right over the player.
    const platform = Collider(Rect.fromLTRB(0, 393, 400, 407), oneWay: true);
    final body = bodyOnFloor();
    body.requestJump();
    var wentThrough = false;
    for (var i = 0; i < 400; i++) {
      body.step(dt, 0, [...floor, platform]);
      if (body.rect.bottom < platform.rect.top) wentThrough = true;
      if (wentThrough && body.grounded) break;
    }
    expect(wentThrough, isTrue);
    expect(body.grounded, isTrue);
    expect(body.rect.bottom, closeTo(platform.rect.top, 0.001));
  });

  test('walks through the end of a platform', () {
    const platform = Collider(Rect.fromLTRB(200, 470, 400, 484), oneWay: true);
    final body = bodyOnFloor();
    for (var i = 0; i < 200; i++) {
      body.step(dt, 1, [...floor, platform]);
    }
    expect(body.rect.left, greaterThan(platform.rect.right));
    expect(body.rect.bottom, closeTo(500, 0.001));
  });
}
