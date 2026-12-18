import 'json_reader.dart';

export 'json_reader.dart' show LevelFormatException;

/// A playable level: world size, player tuning, start, goal, platforms,
/// coins and the optional obstacles (spikes and boxes). This is the contract between level sources and the game, so the
/// game never needs to know whether a level was bundled or scanned.
class Level {
  const Level({
    required this.id,
    required this.name,
    required this.world,
    required this.player,
    required this.start,
    required this.goal,
    required this.platforms,
    required this.coins,
    this.spikes = const [],
    this.boxes = const [],
  });

  final String id;
  final String name;
  final WorldSize world;
  final PlayerTuning player;
  final StartPoint start;
  final Goal goal;
  final List<Platform> platforms;
  final List<Coin> coins;

  /// Deadly spike strips (a zigzag in a drawing). Optional in the file.
  final List<Spike> spikes;

  /// Solid boxes (a square in a drawing). Optional in the file.
  final List<Box> boxes;

  /// Parses and validates a decoded level file.
  ///
  /// Throws a [LevelFormatException] naming the offending field when a
  /// required field is missing, has the wrong type, or the level has no
  /// platforms.
  factory Level.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final idForErrors = rawId is String && rawId.isNotEmpty ? rawId : '?';
    final reader = JsonReader(json, levelId: idForErrors);

    final id = reader.string('id');
    final name = reader.string('name');
    final world = WorldSize._read(reader.object('world'));
    final player = PlayerTuning._read(reader.object('player'));
    final start = StartPoint._read(reader.object('start'));
    final goal = Goal._read(reader.object('goal'));
    final platforms = reader.list('platforms').map(Platform._read).toList();
    if (platforms.isEmpty) {
      reader.fail('"platforms" must contain at least one platform');
    }
    final coins = reader.list('coins').map(Coin._read).toList();
    final spikes = reader.optionalList('spikes').map(Spike._read).toList();
    final boxes = reader.optionalList('boxes').map(Box._read).toList();

    return Level(
      id: id,
      name: name,
      world: world,
      player: player,
      start: start,
      goal: goal,
      platforms: List.unmodifiable(platforms),
      coins: List.unmodifiable(coins),
      spikes: List.unmodifiable(spikes),
      boxes: List.unmodifiable(boxes),
    );
  }

  /// A copy with a different [id] and [name], used when saving a scan.
  Level renamed({required String id, required String name}) => Level(
    id: id,
    name: name,
    world: world,
    player: player,
    start: start,
    goal: goal,
    platforms: platforms,
    coins: coins,
    spikes: spikes,
    boxes: boxes,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'world': world.toJson(),
    'player': player.toJson(),
    'start': start.toJson(),
    'goal': goal.toJson(),
    'platforms': [for (final p in platforms) p.toJson()],
    'coins': [for (final c in coins) c.toJson()],
    'spikes': [for (final s in spikes) s.toJson()],
    'boxes': [for (final b in boxes) b.toJson()],
  };
}

/// Size of the level world in world units (y grows downwards).
class WorldSize {
  const WorldSize({required this.width, required this.height});

  final double width;
  final double height;

  factory WorldSize._read(JsonReader r) => WorldSize(
    width: r.number('width', positive: true),
    height: r.number('height', positive: true),
  );

  Map<String, dynamic> toJson() => {'width': width, 'height': height};
}

/// Movement tuning for the player in this level. The game derives gravity
/// and jump impulse from these values, so they are the jump limits a level
/// designer (or a later playtester) can rely on.
class PlayerTuning {
  const PlayerTuning({
    required this.jumpHeight,
    required this.jumpDistance,
    required this.speed,
  });

  /// Peak height of a jump, in world units.
  final double jumpHeight;

  /// Horizontal distance covered by a jump at full speed, landing at the
  /// same height it started from.
  final double jumpDistance;

  /// Horizontal run speed, in world units per second.
  final double speed;

  factory PlayerTuning._read(JsonReader r) => PlayerTuning(
    jumpHeight: r.number('jumpHeight', positive: true),
    jumpDistance: r.number('jumpDistance', positive: true),
    speed: r.number('speed', positive: true),
  );

  Map<String, dynamic> toJson() => {
    'jumpHeight': jumpHeight,
    'jumpDistance': jumpDistance,
    'speed': speed,
  };
}

/// Where the player spawns (the triangle in a drawing). This is the centre
/// of the player.
class StartPoint {
  const StartPoint({required this.x, required this.y});

  final double x;
  final double y;

  factory StartPoint._read(JsonReader r) =>
      StartPoint(x: r.number('x'), y: r.number('y'));

  Map<String, dynamic> toJson() => {'x': x, 'y': y};
}

/// The level exit (the X in a drawing). Touching it completes the level.
class Goal {
  const Goal({required this.x, required this.y});

  final double x;
  final double y;

  factory Goal._read(JsonReader r) => Goal(x: r.number('x'), y: r.number('y'));

  Map<String, dynamic> toJson() => {'x': x, 'y': y};
}

/// A solid platform (a line in a drawing) from (x1, y1) to (x2, y2).
class Platform {
  const Platform({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.thickness,
  });

  final double x1;
  final double y1;
  final double x2;
  final double y2;

  /// Stroke thickness in world units; also the collision thickness.
  final double thickness;

  factory Platform._read(JsonReader r) => Platform(
    x1: r.number('x1'),
    y1: r.number('y1'),
    x2: r.number('x2'),
    y2: r.number('y2'),
    thickness: r.number('thickness', positive: true),
  );

  Map<String, dynamic> toJson() => {
    'x1': x1,
    'y1': y1,
    'x2': x2,
    'y2': y2,
    'thickness': thickness,
  };
}

/// A collectible coin (a circle in a drawing).
class Coin {
  const Coin({required this.x, required this.y, required this.radius});

  final double x;
  final double y;
  final double radius;

  factory Coin._read(JsonReader r) => Coin(
    x: r.number('x'),
    y: r.number('y'),
    radius: r.number('radius', positive: true),
  );

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'radius': radius};
}

/// An axis-aligned area given by its centre and size, in world units.
abstract class _AreaObject {
  const _AreaObject({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  double get left => x - width / 2;
  double get top => y - height / 2;
  double get right => x + width / 2;
  double get bottom => y + height / 2;

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };
}

/// A strip of spikes (a zigzag in a drawing). Touching it fails the level.
/// The teeth point up and fill the area.
class Spike extends _AreaObject {
  const Spike({
    required super.x,
    required super.y,
    required super.width,
    required super.height,
  });

  factory Spike._read(JsonReader r) => Spike(
    x: r.number('x'),
    y: r.number('y'),
    width: r.number('width', positive: true),
    height: r.number('height', positive: true),
  );
}

/// A solid box (a square in a drawing): an obstacle to jump over or stand on.
class Box extends _AreaObject {
  const Box({
    required super.x,
    required super.y,
    required super.width,
    required super.height,
  });

  factory Box._read(JsonReader r) => Box(
    x: r.number('x'),
    y: r.number('y'),
    width: r.number('width', positive: true),
    height: r.number('height', positive: true),
  );
}
