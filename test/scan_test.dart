import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchquest/features/playtest/playtester.dart';
import 'package:sketchquest/features/scan/drawing_detector.dart';
import 'package:sketchquest/features/scan/level_builder.dart';

DetectionResult detectFile(String name) {
  final result = DrawingDetector.detect(
    File('test/drawings/$name').readAsBytesSync(),
  );
  // ignore: avoid_print
  print(
    '$name: ${result.width}x${result.height} in ${result.millis}ms, '
    'ignored ${result.ignored}: '
    '${result.shapes.map((s) => '${s.kind.name}@${s.center.dx.round()},${s.center.dy.round()}').join(' ')}',
  );
  return result;
}

void main() {
  test('every symbol is recognised on the legend sheet', () {
    final r = detectFile('drawing_legend.jpg');
    for (final kind in ShapeKind.values) {
      expect(r.count(kind), 1, reason: kind.name);
    }
  });

  test('a playable drawing becomes a level the bot can finish', () {
    final r = detectFile('drawing_playable.jpg');
    expect(r.count(ShapeKind.line), 4);
    expect(r.count(ShapeKind.circle), 3);
    expect(r.count(ShapeKind.triangle), 1);
    expect(r.count(ShapeKind.cross), 1);
    expect(r.count(ShapeKind.zigzag), 1);
    expect(r.count(ShapeKind.square), 1);
    final level = LevelBuilder.build(r, id: 'scan_test', name: 'Scan');
    final result = Playtester(level).run();
    expect(result.solvable, isTrue);
  });

  test('a small zigzag with steep teeth is spikes, not a platform', () {
    // Cut from a ChatGPT drawing that used to read the zigzag as a line.
    final r = detectFile('chatgpt_small_zigzag.jpg');
    expect(r.count(ShapeKind.zigzag), 1);
    expect(r.count(ShapeKind.line), 2);
    expect(r.count(ShapeKind.square), 1);
    expect(r.count(ShapeKind.circle), 1);
  });

  // Quick ballpoint sketches like a child draws them: thin wobbly lines,
  // small oval coins, and coins, the start, spikes, a box and the X drawn
  // sitting right on the platform lines (made by make_child_drawings.py).
  final expected = jsonDecode(
    File('test/drawings/child_expected.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  for (final MapEntry(key: name, value: counts) in expected.entries) {
    test('child-style drawing $name: symbols touching the lines', () {
      final r = detectFile(name);
      for (final kind in ShapeKind.values) {
        expect(
          r.count(kind),
          (counts as Map<String, dynamic>)[kind.name],
          reason: kind.name,
        );
      }
    });
  }

  test('a drawing with a huge gap is reported as broken', () {
    final r = detectFile('drawing_broken.jpg');
    final level = LevelBuilder.build(r, id: 'scan_broken', name: 'Broken');
    final result = Playtester(level).run();
    expect(result.solvable, isFalse);
  });

  group('level rules', () {
    Matcher rejectedWith(String words) => throwsA(
      isA<LevelBuildException>().having(
        (e) => e.message,
        'message',
        contains(words),
      ),
    );

    test('a drawing on a computer with 1 px lines, on three rows', () {
      // Drawn with a thin pen in a paint program: the box has a gap at one
      // corner and the X is a long stroke crossed by a short one.
      final r = detectFile('user_three_rows.png');
      // The middle line crosses the whole drawing with nothing on it and
      // rows above and below: a divider, so the bottom row continues the
      // level after the top row.
      expect(r.count(ShapeKind.line), 2);
      expect(r.dividers, hasLength(1));
      expect(r.count(ShapeKind.square), 1);
      expect(r.count(ShapeKind.cross), 1);
      expect(r.count(ShapeKind.triangle), 2);
      expect(r.count(ShapeKind.zigzag), 0);
      expect(
        () => LevelBuilder.build(r, id: 'r', name: 'r'),
        rejectedWith('Found 2 starts'),
      );
    });

    test('platforms on several rows: the bot jumps up through one', () {
      final r = detectFile('rule_three_rows.jpg');
      expect(r.count(ShapeKind.line), 3);
      final level = LevelBuilder.build(r, id: 'rows', name: 'Rows');
      final start = level.start.y;
      expect(level.goal.y, lessThan(start - 150), reason: 'goal two rows up');
      expect(Playtester(level).run().solvable, isTrue);
    });

    test('more than five platforms is not allowed', () {
      final r = detectFile('rule_six_platforms.jpg');
      expect(r.count(ShapeKind.line), 6);
      expect(
        () => LevelBuilder.build(r, id: 'r', name: 'r'),
        rejectedWith('Found 6 platforms'),
      );
    });

    test('a short dash is not a platform', () {
      final r = detectFile('rule_short_dash.jpg');
      expect(r.count(ShapeKind.line), 2);
      expect(r.shortLines, hasLength(1));
    });

    test('a line across the page continues the level below it', () {
      final r = detectFile('rule_continued.jpg');
      expect(r.dividers, hasLength(1));
      expect(r.count(ShapeKind.line), 4);
      final level = LevelBuilder.build(r, id: 'cont', name: 'Continued');
      // Part 2 is joined after part 1: the goal is right of everything in
      // part 1, and the level is about twice as wide as one page.
      expect(
        level.goal.x,
        greaterThan(
          level.platforms.map((p) => p.x2).reduce((a, b) => a < b ? a : b),
        ),
      );
      expect(level.world.width, greaterThan(LevelBuilder.targetWidth * 1.6));
      expect(Playtester(level).run().solvable, isTrue);
    });

    test('a long ground line with symbols on it is not a divider', () {
      final r = detectFile('rule_two_goals.jpg');
      expect(r.dividers, isEmpty);
      expect(r.count(ShapeKind.line), 1);
    });

    test('two goals are not allowed', () {
      final r = detectFile('rule_two_goals.jpg');
      expect(r.count(ShapeKind.cross), 2);
      expect(
        () => LevelBuilder.build(r, id: 'r', name: 'r'),
        rejectedWith('Found 2 goals'),
      );
    });
  });
}
