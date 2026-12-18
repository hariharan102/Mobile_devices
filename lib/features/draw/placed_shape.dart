import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/sketch/sketch_symbols.dart';
import '../../core/sketch/symbol_icon.dart';
import '../scan/drawing_detector.dart';

/// One symbol placed on the level editor's sheet.
///
/// Positions and sizes are shares of the sheet's width (x, and sizes) and
/// height (y), so a layout keeps its place when the sheet changes size,
/// e.g. when the phone is turned.
class PlacedShape {
  PlacedShape({
    required this.id,
    required this.symbol,
    required this.center,
    double? length,
  }) : length = length ?? defaultLength(symbol);

  /// Stable per shape; also seeds the hand-drawn wobble.
  final int id;
  final SketchSymbol symbol;

  /// Centre, as shares of the sheet's width and height.
  Offset center;

  /// Length of a platform or spike strip, as a share of the sheet's width.
  /// Other symbols have a fixed size.
  double length;

  PlacedShape copy() =>
      PlacedShape(id: id, symbol: symbol, center: center, length: length);

  /// Whether the shape can be made longer or shorter.
  bool get stretches =>
      symbol == SketchSymbol.line || symbol == SketchSymbol.zigzag;

  /// Size of the fixed-size symbols, as a share of the sheet's width.
  static const double symbolSize = 0.06;

  /// Spike strip height, as a share of the sheet's width.
  static const double spikeHeight = 0.035;

  /// Platform stroke, as a share of the sheet's width.
  static const double lineThickness = 0.012;

  static double defaultLength(SketchSymbol symbol) => switch (symbol) {
    SketchSymbol.line => 0.3,
    SketchSymbol.zigzag => 0.1,
    SketchSymbol.divider => 1,
    _ => symbolSize,
  };

  /// Shortest a platform may be: long enough to count as a platform under
  /// the level rules ([DrawingDetector.minPlatformFraction]), with room.
  static double minLength(SketchSymbol symbol) => switch (symbol) {
    SketchSymbol.line => 0.14,
    SketchSymbol.zigzag => 0.05,
    _ => symbolSize,
  };

  static const double maxLength = 0.95;

  /// Where the shape is drawn on a sheet of [size], in pixels.
  Rect rectOn(Size size) {
    final c = Offset(center.dx * size.width, center.dy * size.height);
    final w = size.width;
    return switch (symbol) {
      SketchSymbol.line => Rect.fromCenter(
        center: c,
        width: length * w,
        height: lineThickness * w,
      ),
      // Always across the whole sheet.
      SketchSymbol.divider => Rect.fromLTWH(
        0,
        c.dy - lineThickness * w / 2,
        w,
        lineThickness * w,
      ),
      SketchSymbol.zigzag => Rect.fromCenter(
        center: c,
        width: length * w,
        height: spikeHeight * w,
      ),
      _ => Rect.fromCenter(
        center: c,
        width: symbolSize * w,
        height: symbolSize * w,
      ),
    };
  }

  /// The detection the scanner would give for this shape, on an image of
  /// [size] pixels.
  DetectedShape toDetected(Size size) {
    final r = rectOn(size);
    final kind = switch (symbol) {
      SketchSymbol.line => ShapeKind.line,
      SketchSymbol.circle => ShapeKind.circle,
      SketchSymbol.triangle => ShapeKind.triangle,
      SketchSymbol.x => ShapeKind.cross,
      SketchSymbol.zigzag => ShapeKind.zigzag,
      SketchSymbol.square => ShapeKind.square,
      // Kept apart from the platforms in [PlacedLayout.detection].
      SketchSymbol.divider => ShapeKind.line,
    };
    final isLine = kind == ShapeKind.line;
    return DetectedShape(
      kind: kind,
      bounds: r,
      start: isLine ? r.centerLeft : r.center,
      end: isLine ? r.centerRight : r.center,
    );
  }
}

/// Drawing, snapping and exporting a layout of [PlacedShape]s.
abstract final class PlacedLayout {
  /// Size of the image a layout is exported as (the sheet's 3:2 shape).
  static const Size exportSize = Size(1500, 1000);

  /// Draws [shapes] on a sheet of [size] with the game's own painters.
  static void paint(Canvas canvas, Size size, List<PlacedShape> shapes) {
    // Platforms first, so symbols standing on them are drawn on top.
    final ordered = [
      ...shapes.where((s) => s.symbol == SketchSymbol.line),
      ...shapes.where((s) => s.symbol != SketchSymbol.line),
    ];
    for (final s in ordered) {
      final r = s.rectOn(size);
      switch (s.symbol) {
        case SketchSymbol.line:
          SketchSymbols.drawPlatform(
            canvas,
            r.centerLeft,
            r.centerRight,
            r.height,
            s.id,
          );
        case SketchSymbol.divider:
          SketchSymbols.drawDivider(
            canvas,
            r.centerLeft,
            r.centerRight,
            r.height,
          );
        case SketchSymbol.circle:
          SketchSymbols.drawCoin(canvas, r.center, r.width / 2);
        case SketchSymbol.triangle:
          SketchSymbols.drawStart(canvas, r.center, r.width);
        case SketchSymbol.x:
          SketchSymbols.drawGoal(canvas, r.center, r.width);
        case SketchSymbol.zigzag:
          SketchSymbols.drawSpikes(canvas, r);
        case SketchSymbol.square:
          SketchSymbols.drawBox(canvas, r, s.id);
      }
    }
  }

  /// The layout as a detection result: exactly what was placed, so the
  /// level rules and the bot see the same thing as the player. Measured on
  /// an image of [exportSize].
  static DetectionResult detection(List<PlacedShape> shapes) => DetectionResult(
    width: exportSize.width.round(),
    height: exportSize.height.round(),
    shapes: [
      for (final s in shapes)
        if (s.symbol != SketchSymbol.divider) s.toDetected(exportSize),
    ],
    dividers: [
      for (final s in shapes)
        if (s.symbol == SketchSymbol.divider) s.toDetected(exportSize),
    ],
    ignored: 0,
    millis: 0,
  );

  /// The layout drawn on white, as PNG bytes of [exportSize], for the scan
  /// result screen.
  static Future<Uint8List> png(List<PlacedShape> shapes) async {
    final size = exportSize;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    paint(canvas, size, shapes);
    final image = await recorder.endRecording().toImage(
      size.width.round(),
      size.height.round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  /// Moves [shape] so it stands on a platform it was dropped just above (or
  /// slightly into), the way spikes, boxes, the start and the goal belong.
  /// Coins float, and platforms never snap. [sheet] is the sheet's size.
  static void snap(PlacedShape shape, List<PlacedShape> all, Size sheet) {
    if (shape.symbol == SketchSymbol.line ||
        shape.symbol == SketchSymbol.circle ||
        shape.symbol == SketchSymbol.divider) {
      return;
    }
    final r = shape.rectOn(sheet);
    final reach = sheet.width * snapReach;
    double? best;
    for (final p in all) {
      if (p.symbol != SketchSymbol.line) continue;
      final line = p.rectOn(sheet);
      if (r.center.dx < line.left || r.center.dx > line.right) continue;
      final gap = line.top - r.bottom;
      if (gap < -r.height / 2 || gap > reach) continue;
      if (best == null || gap.abs() < (best - r.bottom).abs()) best = line.top;
    }
    if (best == null) return;
    final bottom = best;
    shape.center = Offset(
      shape.center.dx,
      (bottom - r.height / 2) / sheet.height,
    );
  }

  /// How far above a platform a dropped symbol still snaps onto it, as a
  /// share of the sheet's width.
  static const double snapReach = 0.06;

  /// Keeps a centre inside the sheet.
  static Offset clampToSheet(Offset share) =>
      Offset(share.dx.clamp(0.02, 0.98), share.dy.clamp(0.03, 0.97));

  /// Distance in pixels a finger may miss a shape by and still pick it.
  static double touchSlop(Size sheet) => math.max(14, sheet.width * 0.025);
}
