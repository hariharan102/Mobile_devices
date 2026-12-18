import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchquest/models/level.dart';

/// A complete, valid level as decoded JSON. Each test gets a fresh copy.
/// It is round-tripped through [jsonDecode] so nested maps and lists have
/// the same dynamic types as a real level file.
Map<String, dynamic> validJson() =>
    jsonDecode(jsonEncode(_validLevel)) as Map<String, dynamic>;

const _validLevel = {
  'id': 'test_level',
  'name': 'Test Level',
  'world': {'width': 1600, 'height': 900},
  'player': {'jumpHeight': 180, 'jumpDistance': 260, 'speed': 220},
  'start': {'x': 120, 'y': 700},
  'goal': {'x': 1450, 'y': 420},
  'platforms': [
    {'x1': 60, 'y1': 760, 'x2': 420, 'y2': 760, 'thickness': 14},
  ],
  'coins': [
    {'x': 300, 'y': 690, 'radius': 16},
  ],
};

Matcher throwsLevelError(String fragment) => throwsA(
  isA<LevelFormatException>().having(
    (e) => e.message,
    'message',
    contains(fragment),
  ),
);

void main() {
  group('Level.fromJson', () {
    test('parses a valid file', () {
      final level = Level.fromJson(validJson());

      expect(level.id, 'test_level');
      expect(level.name, 'Test Level');
      expect(level.world.width, 1600);
      expect(level.world.height, 900);
      expect(level.player.jumpHeight, 180);
      expect(level.player.jumpDistance, 260);
      expect(level.player.speed, 220);
      expect(level.start.x, 120);
      expect(level.goal.y, 420);
      expect(level.platforms, hasLength(1));
      expect(level.platforms.single.x2, 420);
      expect(level.platforms.single.thickness, 14);
      expect(level.coins.single.radius, 16);
    });

    test('round-trips through toJson', () {
      final level = Level.fromJson(validJson());
      final again = Level.fromJson(
        jsonDecode(jsonEncode(level.toJson())) as Map<String, dynamic>,
      );
      expect(again.toJson(), level.toJson());
    });

    test('throws a readable error when a top-level field is missing', () {
      final json = validJson()..remove('goal');
      expect(
        () => Level.fromJson(json),
        throwsLevelError('missing required field "goal"'),
      );
    });

    test('names the full path of a missing nested field', () {
      final json = validJson();
      (json['platforms'] as List).first.remove('y2');
      expect(
        () => Level.fromJson(json),
        throwsLevelError('missing required field "platforms[0].y2"'),
      );
    });

    test('throws when the platform list is empty', () {
      final json = validJson()..['platforms'] = <dynamic>[];
      expect(
        () => Level.fromJson(json),
        throwsLevelError('at least one platform'),
      );
    });

    test('throws when a value has the wrong type', () {
      final json = validJson();
      (json['world'] as Map)['width'] = 'wide';
      expect(
        () => Level.fromJson(json),
        throwsLevelError('"world.width" must be a number'),
      );
    });
  });

  group('bundled levels', () {
    final files =
        Directory('assets/levels')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    test('there are six built-in levels', () {
      expect(files, hasLength(6));
    });

    for (final file in files) {
      test('${file.uri.pathSegments.last} parses', () {
        final json = jsonDecode(file.readAsStringSync());
        expect(
          () => Level.fromJson(json as Map<String, dynamic>),
          returnsNormally,
        );
      });
    }
  });
}
