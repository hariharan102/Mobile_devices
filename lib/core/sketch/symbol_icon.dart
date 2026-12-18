import 'package:flutter/widgets.dart';

import 'sketch_symbols.dart';

/// The symbols a player can draw on paper.
enum SketchSymbol {
  line,
  circle,
  triangle,
  x,
  zigzag,
  square,

  /// A line across the whole page: the level continues below it.
  divider,
}

/// Shows one [SketchSymbol] at [size] using the same painters as the game.
class SymbolIcon extends StatelessWidget {
  const SymbolIcon(this.symbol, {super.key, required this.size});

  final SketchSymbol symbol;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SymbolPainter(symbol),
    );
  }
}

class _SymbolPainter extends CustomPainter {
  const _SymbolPainter(this.symbol);

  final SketchSymbol symbol;

  /// Symbol size as a fraction of the box, leaving room for stroke caps.
  static const double fill = 0.7;

  /// Platform line thickness as a fraction of the box.
  static const double lineThickness = 0.12;

  /// Seed for the legend line wobble.
  static const int lineSeed = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final extent = size.shortestSide * fill;
    switch (symbol) {
      case SketchSymbol.line:
        SketchSymbols.drawPlatform(
          canvas,
          center - Offset(extent / 2, 0),
          center + Offset(extent / 2, 0),
          size.shortestSide * lineThickness,
          lineSeed,
        );
      case SketchSymbol.circle:
        SketchSymbols.drawCoin(canvas, center, extent / 2);
      case SketchSymbol.triangle:
        SketchSymbols.drawStart(canvas, center, extent);
      case SketchSymbol.x:
        SketchSymbols.drawGoal(canvas, center, extent);
      case SketchSymbol.zigzag:
        SketchSymbols.drawSpikes(
          canvas,
          Rect.fromCenter(center: center, width: extent, height: extent / 2.5),
        );
      case SketchSymbol.divider:
        SketchSymbols.drawDivider(
          canvas,
          Offset(0, center.dy),
          Offset(size.width, center.dy),
          size.shortestSide * lineThickness,
        );
      case SketchSymbol.square:
        SketchSymbols.drawBox(
          canvas,
          Rect.fromCenter(center: center, width: extent, height: extent),
          lineSeed,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _SymbolPainter oldDelegate) =>
      oldDelegate.symbol != symbol;
}
