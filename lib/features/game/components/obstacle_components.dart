import 'dart:ui';

import 'package:flame/components.dart';

import '../../../core/sketch/sketch_symbols.dart';
import '../../../models/level.dart';

/// A spike strip. Drawing only: the deadly area lives in `LevelRules`.
class SpikeComponent extends Component {
  SpikeComponent(Spike spike)
    : _rect = Rect.fromLTRB(spike.left, spike.top, spike.right, spike.bottom);

  final Rect _rect;

  @override
  void render(Canvas canvas) => SketchSymbols.drawSpikes(canvas, _rect);
}

/// A solid box. Drawing only: its collider lives in `LevelRules`.
class BoxComponent extends Component {
  BoxComponent(Box box, {required this.seed})
    : _rect = Rect.fromLTRB(box.left, box.top, box.right, box.bottom);

  final Rect _rect;
  final int seed;

  @override
  void render(Canvas canvas) => SketchSymbols.drawBox(canvas, _rect, seed);
}

/// The red ring that marks where the playtester got stuck.
class StuckMarkerComponent extends Component {
  StuckMarkerComponent(this.center);

  final Offset center;

  /// Radius of the marker ring, in world units.
  static const double radius = 46;

  @override
  void render(Canvas canvas) =>
      SketchSymbols.drawStuckMarker(canvas, center, radius);
}
