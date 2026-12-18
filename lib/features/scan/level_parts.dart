import 'dart:math' as math;
import 'dart:ui';

import 'drawing_detector.dart';

/// A level drawn in parts, like the rows of a comic strip.
///
/// A divider (a line across the whole drawing, see
/// [DetectionResult.dividers]) means "the level continues below": the part
/// under it is joined after the right end of the part above it.
///
/// The first platform of a part starts exactly where the last platform of
/// the part before it ends, at the same height, so the join can always be
/// walked: a child does not mean a gap across the page break. Everything
/// in the part moves with its first platform.
class LevelParts {
  LevelParts._(this.parts, this.joined, this.referenceWidth);

  /// The shapes of each part, top to bottom, where they were drawn.
  final List<List<DetectedShape>> parts;

  /// All shapes, moved so the parts form one long level.
  final List<DetectedShape> joined;

  /// The width a single part (page) is drawn at: the level is scaled so
  /// this width matches a built-in level's width, whatever the number of
  /// parts.
  final double referenceWidth;

  int get count => parts.length;

  static LevelParts of(DetectionResult result) {
    final dividers = [...result.dividers]
      ..sort((a, b) => a.center.dy.compareTo(b.center.dy));
    final parts = [
      for (var i = 0; i <= dividers.length; i++) <DetectedShape>[],
    ];
    for (final s in result.shapes) {
      var part = 0;
      while (part < dividers.length && s.center.dy > dividers[part].center.dy) {
        part++;
      }
      parts[part].add(s);
    }

    final joined = <DetectedShape>[...parts.first];
    var shift = Offset.zero;
    for (var k = 1; k < parts.length; k++) {
      final previous = _platforms(parts[k - 1]);
      final next = _platforms(parts[k]);
      if (previous.isNotEmpty && next.isNotEmpty) {
        final last = previous.reduce(
          (a, b) => _right(a).dx >= _right(b).dx ? a : b,
        );
        final first = next.reduce((a, b) => _left(a).dx <= _left(b).dx ? a : b);
        // Part k's first platform starts where part k-1's last one ends.
        shift = _right(last) + shift - _left(first);
      }
      joined.addAll([for (final s in parts[k]) _moved(s, shift)]);
    }

    double widthOf(List<DetectedShape> part) {
      if (part.isEmpty) return 0;
      var r = part.first.bounds;
      for (final s in part.skip(1)) {
        r = r.expandToInclude(s.bounds);
      }
      return r.width;
    }

    final reference = parts.map(widthOf).fold<double>(0, math.max);
    return LevelParts._(parts, joined, reference);
  }

  static List<DetectedShape> _platforms(List<DetectedShape> part) => [
    for (final s in part)
      if (s.kind == ShapeKind.line) s,
  ];

  static Offset _left(DetectedShape l) =>
      l.start.dx <= l.end.dx ? l.start : l.end;

  static Offset _right(DetectedShape l) =>
      l.start.dx <= l.end.dx ? l.end : l.start;

  static DetectedShape _moved(DetectedShape s, Offset by) => DetectedShape(
    kind: s.kind,
    bounds: s.bounds.shift(by),
    start: s.start + by,
    end: s.end + by,
  );
}
