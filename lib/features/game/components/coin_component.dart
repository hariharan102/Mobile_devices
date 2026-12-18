import 'dart:ui';

import 'package:flame/components.dart';

import '../../../core/sketch/sketch_symbols.dart';
import '../../../models/level.dart';
import '../game_config.dart';

/// A collectible coin. When collected it plays a short scale-and-fade
/// animation and then removes itself from the world.
class CoinComponent extends Component {
  CoinComponent(this.coin);

  final Coin coin;

  bool _collected = false;
  double _animTime = 0;

  Offset get _center => Offset(coin.x, coin.y);

  /// Whether the coin can still be picked up.
  bool get isCollectable => !_collected;

  /// Whether the circle of this coin touches [rect].
  bool hits(Rect rect) {
    final nearest = Offset(
      coin.x.clamp(rect.left, rect.right),
      coin.y.clamp(rect.top, rect.bottom),
    );
    return (nearest - _center).distanceSquared <= coin.radius * coin.radius;
  }

  /// Marks the coin as collected and starts the pickup animation.
  void collect() => _collected = true;

  @override
  void update(double dt) {
    if (!_collected) return;
    _animTime += dt;
    if (_animTime >= GameConfig.coinCollectDuration) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final progress = (_animTime / GameConfig.coinCollectDuration).clamp(
      0.0,
      1.0,
    );
    SketchSymbols.drawCoin(
      canvas,
      _center,
      coin.radius * (1 + GameConfig.coinCollectGrowth * progress),
      opacity: 1 - progress,
    );
  }
}
