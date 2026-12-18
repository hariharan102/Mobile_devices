import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import '../../models/level.dart';
import '../game/game_config.dart';
import '../game/level_rules.dart';
import '../game/physics/jump_physics.dart';
import '../game/physics/platform_colliders.dart';
import '../game/physics/player_body.dart';

/// One frame of bot input, packed into a byte: bits 0-1 hold the direction
/// plus one (0 = left, 1 = none, 2 = right) and bit 2 is a jump press.
abstract final class BotInput {
  static int encode(int direction, {bool jump = false}) =>
      (direction + 1) | (jump ? 4 : 0);

  static int direction(int code) => (code & 3) - 1;

  static bool jump(int code) => code & 4 != 0;
}

/// What the playtester found out about a level.
class PlaytestResult {
  const PlaytestResult({
    required this.solvable,
    required this.inputs,
    required this.closest,
    required this.explored,
  });

  /// Whether the bot reached the goal.
  final bool solvable;

  /// The bot's winning run, one [BotInput] code per fixed physics step.
  /// Empty when the level is not solvable.
  final Uint8List inputs;

  /// Centre of the landing spot nearest to the goal the bot could reach.
  /// This is where a broken level gets its red marker.
  final Offset closest;

  /// Number of distinct landing spots the bot explored.
  final int explored;

  /// How long the winning run takes.
  Duration get runTime => Duration(
    milliseconds: (inputs.length * GameConfig.fixedStep * 1000).round(),
  );
}

/// The automatic playtester: a virtual player that tries to finish a level
/// before the real player does.
///
/// It does not use a simplified model. It drives the same [PlayerBody] with
/// the same fixed time step and the same [LevelRules] as the game, trying
/// short moves (walk a little, or jump while holding a direction for part of
/// the jump) from every spot it can stand on. Each spot is a node, each move
/// that lands somewhere new is an edge, and a shortest-time search (Dijkstra)
/// looks for a path to the goal. Because the simulation is deterministic,
/// replaying the recorded inputs in the game reproduces the run exactly.
class Playtester {
  Playtester(this.level)
    : _rules = LevelRules(level),
      _physics = JumpPhysics.fromTuning(level.player);

  final Level level;
  final LevelRules _rules;
  final JumpPhysics _physics;

  /// Runs the playtester on a background isolate so the UI stays smooth.
  static Future<PlaytestResult> runInBackground(Level level) =>
      Isolate.run(() => Playtester(level).run());

  /// Frames a full jump stays in the air (take-off to same-height landing).
  int get _airFrames =>
      (level.player.jumpDistance / level.player.speed / GameConfig.fixedStep)
          .round();

  /// The moves tried from every standing spot. Each move lists, per frame,
  /// the direction held; a jump is pressed on the first frame when [jump].
  late final List<_Move> _moves = () {
    final air = _airFrames;
    return [
      for (final dir in const [-1, 1])
        _Move(
          List.filled(GameConfig.botWalkFrames, dir),
          jump: false,
          holdAfter: dir,
        ),
      _Move(const [], jump: true, holdAfter: 0),
      for (final dir in const [-1, 1]) ...[
        _Move(const [], jump: true, holdAfter: dir),
        for (final part in const [0.75, 0.5, 0.25])
          _Move(List.filled((air * part).round(), dir), jump: true),
        // Straight up first, then drift: for ledges right above the player.
        _Move([
          ...List.filled((air * 0.4).round(), 0),
          ...List.filled((air * 0.6).round(), dir),
        ], jump: true),
      ],
    ];
  }();

  PlaytestResult run() {
    final start = PlayerBody(
      physics: _physics,
      start: Offset(level.start.x, level.start.y),
      worldWidth: level.world.width,
    );

    // Let the player drop from the start marker onto the ground first.
    final settle = _simulate(start, const _Move([], jump: false, holdAfter: 0));
    if (settle.touch == Touch.goal) {
      return _success(settle.inputs, 1);
    }
    if (settle.touch != Touch.nothing || !settle.body.grounded) {
      return _failure(start.rect.center, 0);
    }

    final goalCenter = _rules.goal.center;
    final root = _Node(settle.body, null, settle.inputs, settle.inputs.length);
    final best = <int, int>{_key(root.body): root.frames};
    final queue = _NodeQueue()..add(root);
    var closest = root.body.rect.center;
    var closestDistance = (closest - goalCenter).distance;
    var explored = 0;

    while (queue.isNotEmpty && explored < GameConfig.botMaxStates) {
      final node = queue.removeFirst();
      if (best[_key(node.body)]! < node.frames) continue; // stale entry
      explored++;

      final distance = (node.body.rect.center - goalCenter).distance;
      if (distance < closestDistance) {
        closestDistance = distance;
        closest = node.body.rect.center;
      }

      for (final move in _moves) {
        final out = _simulate(node.body, move);
        if (out.touch == Touch.goal) {
          return _success(_pathInputs(node, out.inputs), explored);
        }
        if (out.touch != Touch.nothing || !out.body.grounded) continue;
        final key = _key(out.body);
        final frames = node.frames + out.inputs.length;
        final known = best[key];
        if (known != null && known <= frames) continue;
        best[key] = frames;
        queue.add(_Node(out.body, node, out.inputs, frames));
      }
    }
    return _failure(closest, explored);
  }

  /// Plays [move] from [from] until the player stands on something again,
  /// touches the goal or a hazard, falls out, or the move takes too long.
  _Outcome _simulate(PlayerBody from, _Move move) {
    final body = from.copy();
    final inputs = <int>[];
    final colliders = _collidersNear(body.rect.center.dx);
    var airborne = !body.grounded;

    for (var frame = 0; frame < GameConfig.botMaxMoveFrames; frame++) {
      final dir = frame < move.directions.length
          ? move.directions[frame]
          : move.holdAfter;
      final jump = move.jump && frame == 0;
      if (jump) body.requestJump();
      body.step(GameConfig.fixedStep, dir, colliders);
      inputs.add(BotInput.encode(dir, jump: jump));

      final touch = _rules.check(body.rect);
      if (touch != Touch.nothing) return _Outcome(body, inputs, touch);

      if (!body.grounded) airborne = true;
      final walkDone = !move.jump && frame + 1 >= move.directions.length;
      if (body.grounded && (airborne || walkDone)) {
        return _Outcome(body, inputs, Touch.nothing);
      }
    }
    return _Outcome(body, inputs, Touch.fell);
  }

  /// Colliders within reach of a single move starting at [x]. Cuts the work
  /// per frame on wide levels without changing any result.
  List<Collider> _collidersNear(double x) {
    final reach =
        level.player.speed *
            GameConfig.botMaxMoveFrames *
            GameConfig.fixedStep +
        GameConfig.playerSize;
    return [
      for (final c in _rules.colliders)
        if (c.rect.right >= x - reach && c.rect.left <= x + reach) c,
    ];
  }

  int _key(PlayerBody body) {
    final c = body.rect.center;
    final gx = (c.dx / GameConfig.botStateGrid).round();
    final gy = (c.dy / GameConfig.botStateGrid).round();
    return gx * 100000 + gy;
  }

  Uint8List _pathInputs(_Node last, List<int> finalMove) {
    final parts = <List<int>>[finalMove];
    for (_Node? n = last; n != null; n = n.parent) {
      parts.add(n.inputs);
    }
    return Uint8List.fromList([for (final p in parts.reversed) ...p]);
  }

  PlaytestResult _success(List<int> inputs, int explored) => PlaytestResult(
    solvable: true,
    inputs: Uint8List.fromList(inputs),
    closest: _rules.goal.center,
    explored: explored,
  );

  PlaytestResult _failure(Offset closest, int explored) => PlaytestResult(
    solvable: false,
    inputs: Uint8List(0),
    closest: closest,
    explored: explored,
  );
}

class _Move {
  const _Move(this.directions, {required this.jump, this.holdAfter = 0});

  /// Direction held on each of the first frames of the move.
  final List<int> directions;

  /// Whether jump is pressed on the first frame.
  final bool jump;

  /// Direction held after [directions] runs out, until the move ends.
  final int holdAfter;
}

class _Outcome {
  _Outcome(this.body, this.inputs, this.touch);

  final PlayerBody body;
  final List<int> inputs;
  final Touch touch;
}

class _Node {
  _Node(this.body, this.parent, this.inputs, this.frames);

  final PlayerBody body;
  final _Node? parent;

  /// Inputs of the move that led here from [parent].
  final List<int> inputs;

  /// Total frames from the start to this spot.
  final int frames;
}

/// A small binary min-heap of nodes ordered by total frames.
class _NodeQueue {
  final List<_Node> _heap = [];

  bool get isNotEmpty => _heap.isNotEmpty;

  void add(_Node node) {
    _heap.add(node);
    var i = _heap.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_heap[parent].frames <= _heap[i].frames) break;
      _swap(i, parent);
      i = parent;
    }
  }

  _Node removeFirst() {
    final first = _heap.first;
    final last = _heap.removeLast();
    if (_heap.isNotEmpty) {
      _heap[0] = last;
      var i = 0;
      while (true) {
        final l = i * 2 + 1;
        final r = l + 1;
        var smallest = i;
        if (l < _heap.length && _heap[l].frames < _heap[smallest].frames) {
          smallest = l;
        }
        if (r < _heap.length && _heap[r].frames < _heap[smallest].frames) {
          smallest = r;
        }
        if (smallest == i) break;
        _swap(i, smallest);
        i = smallest;
      }
    }
    return first;
  }

  void _swap(int a, int b) {
    final t = _heap[a];
    _heap[a] = _heap[b];
    _heap[b] = t;
  }
}

/// Keeps the playtest result of each level for the app session, so the bot
/// only thinks once per level.
class PlaytestCache {
  PlaytestCache._();

  static final PlaytestCache instance = PlaytestCache._();

  final Map<String, Future<PlaytestResult>> _results = {};

  Future<PlaytestResult> resultFor(Level level) =>
      _results.putIfAbsent(level.id, () => Playtester.runInBackground(level));

  /// Stores a result computed elsewhere, e.g. on the scan screen.
  void remember(String levelId, PlaytestResult result) =>
      _results[levelId] = Future.value(result);

  /// Forgets a level, e.g. when a scanned level is deleted.
  void forget(String levelId) => _results.remove(levelId);
}
