import 'dart:ui';

import 'package:flame/components.dart';

import '../../../core/sketch/sketch_symbols.dart';
import '../../../models/level.dart';

/// Renders one platform as a thick, hand-drawn ink line.
///
/// The wobbly path is built once from a per-level seed, so it stays the same
/// on every frame. Collision is handled separately by `PlatformColliders`.
class PlatformComponent extends Component {
  PlatformComponent(this.platform, {required int seed})
    : _path = SketchSymbols.wobblyLinePath(
        Offset(platform.x1, platform.y1),
        Offset(platform.x2, platform.y2),
        platform.thickness,
        seed,
      ),
      _paint = SketchSymbols.markerPaint(platform.thickness);

  final Platform platform;
  final Path _path;
  final Paint _paint;

  @override
  void render(Canvas canvas) => canvas.drawPath(_path, _paint);
}
