import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:dartcv4/dartcv.dart' as cv;

/// The kinds of marks the detector recognises on a drawing.
enum ShapeKind {
  /// A straight stroke: a platform.
  line,

  /// A closed round outline: a coin.
  circle,

  /// A closed three-cornered outline: the start.
  triangle,

  /// Two crossing strokes: the goal.
  cross,

  /// A stroke that zigzags up and down: a spike strip.
  zigzag,

  /// A closed four-cornered outline: a box.
  square,
}

/// One recognised mark, in pixels of the analysed (downscaled) image.
class DetectedShape {
  const DetectedShape({
    required this.kind,
    required this.bounds,
    required this.start,
    required this.end,
  });

  final ShapeKind kind;

  /// Bounding box of the ink.
  final Rect bounds;

  /// For a line, its two end points; for other shapes, both are the centre.
  final Offset start;
  final Offset end;

  Offset get center => bounds.center;
}

/// Everything the detector found, plus the size of the analysed image so
/// the shapes can be drawn over the photo.
class DetectionResult {
  const DetectionResult({
    required this.width,
    required this.height,
    required this.shapes,
    required this.ignored,
    required this.millis,
    this.shortLines = const [],
    this.dividers = const [],
  });

  final int width;
  final int height;
  final List<DetectedShape> shapes;

  /// Straight strokes too short to be a platform (see
  /// [DrawingDetector.minPlatformFraction]). Not in [shapes].
  final List<DetectedShape> shortLines;

  /// Lines across the whole drawing that split it into parts: the level
  /// continues after the right end of the part above (see `LevelParts`).
  /// Not platforms, and not in [shapes].
  final List<DetectedShape> dividers;

  /// Ink marks that matched no symbol (smudges, scribbles, text).
  final int ignored;

  /// How long the analysis took, in milliseconds.
  final int millis;

  int count(ShapeKind kind) => shapes.where((s) => s.kind == kind).length;
}

/// Thrown when the photo cannot be read as an image.
class DetectorException implements Exception {
  const DetectorException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Finds the SketchQuest symbols in a photo of a marker drawing, using
/// OpenCV (through the dartcv4 bindings) on the device.
///
/// 1. `imdecode` reads the photo as greyscale and applies the camera
///    orientation; `resize` (area interpolation) shrinks it to
///    [analysisSize].
/// 2. `adaptiveThreshold`: a pixel is ink when it is clearly darker than
///    the mean of its neighbourhood. This copes with uneven light and
///    shadows.
/// 3. `morphologyEx` closing joins tiny breaks in the marker strokes, and
///    only ink on the paper is kept (Otsu `threshold` and `findContours`
///    find the sheet).
/// 4. `connectedComponentsWithStats`: every separate mark is one candidate
///    shape, with its area and bounding box. Marks touching the photo edge
///    (the table, the paper edge) are dropped.
/// 5. Each mark is measured with `findContours` (outline and holes),
///    `arcLength`, `contourArea`, `minAreaRect` and `approxPolyDP`.
/// 6. Simple rules turn the measurements into a [ShapeKind].
abstract final class DrawingDetector {
  /// Longest side of the analysed image, in pixels.
  static const int analysisSize = 1000;

  /// Grey levels a pixel must be below its neighbourhood mean to be ink.
  static const double inkContrast = 30;

  /// Empty border added around each mark before its contours are traced.
  static const int _pad = 6;

  /// Runs [detect] on a background isolate.
  static Future<DetectionResult> detectInBackground(Uint8List bytes) =>
      Isolate.run(() => detect(bytes));

  static DetectionResult detect(Uint8List bytes) {
    final watch = Stopwatch()..start();
    cv.Mat color;
    try {
      color = cv.imdecode(bytes, cv.IMREAD_COLOR);
    } on cv.CvException {
      color = cv.Mat.empty();
    }
    if (color.isEmpty) {
      throw const DetectorException('That file is not a photo we can read.');
    }
    final longest = math.max(color.cols, color.rows);
    if (longest > analysisSize) {
      final scale = analysisSize / longest;
      color = cv.resize(color, (
        (color.cols * scale).round(),
        (color.rows * scale).round(),
      ), interpolation: cv.INTER_AREA);
    }
    final gray = _darkestChannel(color);
    final w = gray.cols;
    final h = gray.rows;

    final block = math.max(17, math.min(w, h) ~/ 12) | 1;
    final threshold = cv.adaptiveThreshold(
      gray,
      255,
      cv.ADAPTIVE_THRESH_MEAN_C,
      cv.THRESH_BINARY_INV,
      block,
      inkContrast,
    );
    final closed = cv.morphologyEx(
      threshold,
      cv.MORPH_CLOSE,
      cv.getStructuringElement(cv.MORPH_RECT, (3, 3)),
    );
    final ink = _thickenThin(cv.bitwiseAND(closed, _paperMask(gray, block)));

    final labelsMat = cv.Mat.empty();
    final statsMat = cv.Mat.empty();
    final centroids = cv.Mat.empty();
    final count = cv.connectedComponentsWithStats(
      ink,
      labelsMat,
      statsMat,
      centroids,
      8,
      cv.MatType.CV_32S,
      cv.CCL_DEFAULT,
    );
    final labels = Int32List.fromList(_int32(labelsMat, w * h));
    final stats = Int32List.fromList(_int32(statsMat, count * 5));

    // Small enough for a ballpoint coin a child drew in a corner.
    final minArea = math.max(30, (w * h * 0.00006).round());
    final shapes = <DetectedShape>[];
    var ignored = 0;
    for (var label = 1; label < count; label++) {
      final left = stats[label * 5 + cv.CC_STAT_LEFT];
      final top = stats[label * 5 + cv.CC_STAT_TOP];
      final width = stats[label * 5 + cv.CC_STAT_WIDTH];
      final height = stats[label * 5 + cv.CC_STAT_HEIGHT];
      final area = stats[label * 5 + cv.CC_STAT_AREA];
      if (area < minArea) continue;
      final touchesEdge =
          left == 0 || top == 0 || left + width == w || top + height == h;
      if (touchesEdge) continue;
      if (width * height > w * h * 0.5) continue;
      final region = _Region.ofLabel(
        labels,
        w,
        label,
        left,
        top,
        width,
        height,
      );
      final found = _shapesIn(region);
      if (found.isEmpty) {
        ignored++;
      } else {
        shapes.addAll(found);
      }
    }
    final (kept, short) = _splitShortLines(_mergeRetracedLines(shapes));
    final (marks, dividers) = splitDividers(kept);
    return DetectionResult(
      width: w,
      height: h,
      shapes: marks,
      shortLines: short,
      dividers: dividers,
      ignored: ignored,
      millis: watch.elapsedMilliseconds,
    );
  }

  /// Finds the dividers among the lines: a line is a divider when it runs
  /// across (nearly) the whole drawing, is about level, nothing stands on
  /// it or crosses it (every other mark is clearly above or below it), and
  /// there are platforms both above and below it. A long ground line with
  /// symbols on it, or with nothing under it, stays a platform.
  static (List<DetectedShape>, List<DetectedShape>) splitDividers(
    List<DetectedShape> shapes,
  ) {
    if (shapes.length < 3) return (shapes, const []);
    var content = shapes.first.bounds;
    for (final s in shapes.skip(1)) {
      content = content.expandToInclude(s.bounds);
    }
    final dividers = <DetectedShape>[];
    for (final line in shapes) {
      if (line.kind != ShapeKind.line) continue;
      final b = line.bounds;
      if (b.width < content.width * dividerSpan) continue;
      if ((line.end.dy - line.start.dy).abs() > b.width * 0.06) continue;
      // Clear of everything else, with a margin for a symbol that sits on
      // the line.
      final margin = math.max(4.0, content.width * 0.012);
      var above = 0, below = 0, clear = true;
      for (final other in shapes) {
        if (identical(other, line)) continue;
        if (other.bounds.bottom < b.top - margin) {
          if (other.kind == ShapeKind.line) above++;
        } else if (other.bounds.top > b.bottom + margin) {
          if (other.kind == ShapeKind.line) below++;
        } else {
          clear = false;
          break;
        }
      }
      if (clear && above > 0 && below > 0) dividers.add(line);
    }
    return (
      [
        for (final s in shapes)
          if (!dividers.contains(s)) s,
      ],
      dividers,
    );
  }

  /// A divider spans at least this share of the drawing's width.
  static const double dividerSpan = 0.85;

  /// A platform must be at least this share of the drawing's width...
  static const double minPlatformFraction = 0.10;

  /// ...and at least this many times as long as a typical symbol.
  static const double minPlatformSymbols = 1.6;

  /// Separates real platforms from short straight strokes (a stray mark, a
  /// box side drawn apart, a dash), which are not platforms. A platform is
  /// long compared with the whole drawing and with the symbols on it.
  static (List<DetectedShape>, List<DetectedShape>) _splitShortLines(
    List<DetectedShape> shapes,
  ) {
    if (shapes.isEmpty) return (shapes, const []);
    var content = shapes.first.bounds;
    for (final s in shapes.skip(1)) {
      content = content.expandToInclude(s.bounds);
    }
    final symbols = [
      for (final s in shapes)
        if (s.kind != ShapeKind.line) math.max(s.bounds.width, s.bounds.height),
    ]..sort();
    final typicalSymbol = symbols.isEmpty ? 0.0 : symbols[symbols.length ~/ 2];
    final minLength = math.max(
      content.width * minPlatformFraction,
      typicalSymbol * minPlatformSymbols,
    );
    final kept = <DetectedShape>[];
    final short = <DetectedShape>[];
    for (final s in shapes) {
      final isShort =
          s.kind == ShapeKind.line && (s.end - s.start).distance < minLength;
      (isShort ? short : kept).add(s);
    }
    return (kept, short);
  }

  /// A line drawn over again as a separate stroke, just above or below
  /// the first, is one platform, not two: lines that overlap along most of
  /// the shorter one and lie within a few pixels of each other are merged.
  static List<DetectedShape> _mergeRetracedLines(List<DetectedShape> shapes) {
    const closeness = 10.0;
    final lines = [
      for (final s in shapes)
        if (s.kind == ShapeKind.line) s,
    ];
    final others = [
      for (final s in shapes)
        if (s.kind != ShapeKind.line) s,
    ];
    double yAt(DetectedShape l, double x) {
      final (a, b) = l.start.dx <= l.end.dx
          ? (l.start, l.end)
          : (l.end, l.start);
      if (b.dx == a.dx) return a.dy;
      return a.dy + (b.dy - a.dy) * ((x - a.dx) / (b.dx - a.dx)).clamp(0, 1);
    }

    var merged = true;
    while (merged) {
      merged = false;
      for (var i = 0; i < lines.length && !merged; i++) {
        for (var j = i + 1; j < lines.length && !merged; j++) {
          final a = lines[i], b = lines[j];
          final from = math.max(a.bounds.left, b.bounds.left);
          final to = math.min(a.bounds.right, b.bounds.right);
          final shorter = math.min(a.bounds.width, b.bounds.width);
          if (to - from < 0.5 * shorter) continue;
          final mid = (from + to) / 2;
          if ((yAt(a, mid) - yAt(b, mid)).abs() > closeness) continue;
          // Keep the longer stroke's path, stretched over both.
          final long = a.bounds.width >= b.bounds.width ? a : b;
          final left = math.min(a.bounds.left, b.bounds.left);
          final right = math.max(a.bounds.right, b.bounds.right);
          lines[i] = DetectedShape(
            kind: ShapeKind.line,
            bounds: a.bounds.expandToInclude(b.bounds),
            start: Offset(left, yAt(long, left)),
            end: Offset(right, yAt(long, right)),
          );
          lines.removeAt(j);
          merged = true;
        }
      }
    }
    return [...lines, ...others];
  }

  /// Hair-thin drawings (drawn on a computer or phone with a 1 px pen, or a
  /// fine pen photographed from far away) break apart once the image is
  /// shrunk: a box loses a corner, an X falls into pieces. When the ink is
  /// that thin everywhere, the strokes are thickened (dilated) before the
  /// shapes are read. Marker drawings are left as they are.
  ///
  /// Thickness is judged from the ink as a whole: a stroke t pixels wide
  /// and L long has about L*t ink pixels and 2L edge pixels, so ink / edge
  /// is about t / 2. At one or two pixels wide every ink pixel is an edge.
  static cv.Mat _thickenThin(cv.Mat ink) {
    final w = ink.cols;
    final h = ink.rows;
    final px = ink.data;
    var area = 0;
    var edge = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        if (px[i] == 0) continue;
        area++;
        if (px[i - 1] == 0 ||
            px[i + 1] == 0 ||
            px[i - w] == 0 ||
            px[i + w] == 0) {
          edge++;
        }
      }
    }
    if (edge == 0 || area / edge >= thinInkRatio) return ink;
    return cv.dilate(ink, cv.getStructuringElement(cv.MORPH_ELLIPSE, (5, 5)));
  }

  /// Ink pixels per edge pixel below which a drawing counts as hair-thin
  /// (strokes about two pixels wide or less).
  static const double thinInkRatio = 1.25;

  /// The photo as one channel where ink is dark, whatever its colour: each
  /// pixel takes its darkest colour channel. White paper is bright in all
  /// three; a red or pink pen is dark in green and blue, a blue pen in red,
  /// pencil in all of them. A plain grey conversion would turn a light red
  /// pen almost as pale as the paper.
  static cv.Mat _darkestChannel(cv.Mat color) {
    if (color.channels == 1) return color;
    // Done in Dart on the pixel bytes: OpenCV's split hands back channel
    // wrappers that free memory still owned by their container.
    final rows = color.rows;
    final cols = color.cols;
    final step = color.channels;
    final bgr = color.data;
    final out = Uint8List(rows * cols);
    for (var i = 0, j = 0; i < out.length; i++, j += step) {
      final b = bgr[j], g = bgr[j + 1], r = bgr[j + 2];
      out[i] = b < g ? (b < r ? b : r) : (g < r ? g : r);
    }
    return cv.Mat.fromList(rows, cols, cv.MatType.CV_8UC1, out);
  }

  /// Where the paper is, so the table (or another page) next to the sheet
  /// is not read as ink.
  ///
  /// Otsu's threshold splits the photo into bright and dark areas. Each
  /// large dark area is judged by its border with the bright paper: off the
  /// sheet (a table, a notebook's other page) the brightness jumps sharply
  /// there, so the area is masked out; shading or a camera vignette on the
  /// paper fades gently, so that area is kept, drawing and all.
  static cv.Mat _paperMask(cv.Mat gray, int block) {
    final w = gray.cols;
    final h = gray.rows;
    final (_, bright) = cv.threshold(
      gray,
      0,
      255,
      cv.THRESH_BINARY | cv.THRESH_OTSU,
    );
    final labelsMat = cv.Mat.empty();
    final statsMat = cv.Mat.empty();
    final centroids = cv.Mat.empty();
    final count = cv.connectedComponentsWithStats(
      cv.bitwiseNOT(bright),
      labelsMat,
      statsMat,
      centroids,
      8,
      cv.MatType.CV_32S,
      cv.CCL_DEFAULT,
    );
    final labels = Int32List.fromList(_int32(labelsMat, w * h));
    final stats = Int32List.fromList(_int32(statsMat, count * 5));
    final blurred = cv.gaussianBlur(gray, (0, 0), 2);
    final pixels = Uint8List.fromList(blurred.data);

    // Steepness along each large dark area's border with the paper.
    final minArea = w * h * 0.01;
    final slopes = <int, List<double>>{
      for (var i = 1; i < count; i++)
        if (stats[i * 5 + cv.CC_STAT_AREA] >= minArea) i: <double>[],
    };
    if (slopes.isEmpty) {
      return cv.Mat.fromScalar(h, w, cv.MatType.CV_8UC1, cv.Scalar.all(255));
    }
    for (var y = 4; y < h - 4; y++) {
      for (var x = 4; x < w - 4; x++) {
        final i = y * w + x;
        final list = slopes[labels[i]];
        if (list == null) continue;
        // A border pixel: dark, with bright paper right next to it.
        if (labels[i - 1] != 0 &&
            labels[i + 1] != 0 &&
            labels[i - w] != 0 &&
            labels[i + w] != 0) {
          continue;
        }
        final gx = (pixels[i + 2] - pixels[i - 2]) / 4;
        final gy = (pixels[i + 2 * w] - pixels[i - 2 * w]) / 4;
        list.add(math.sqrt(gx * gx + gy * gy));
      }
    }
    final offPaper = <int>{
      for (final MapEntry(key: label, value: list) in slopes.entries)
        if (list.length >= 40 && (list..sort())[list.length ~/ 2] >= 3) label,
    };
    if (offPaper.isEmpty) {
      return cv.Mat.fromScalar(h, w, cv.MatType.CV_8UC1, cv.Scalar.all(255));
    }
    final paper = Uint8List(w * h);
    for (var i = 0; i < paper.length; i++) {
      if (!offPaper.contains(labels[i])) paper[i] = 255;
    }
    // Stay a little inside the sheet, clear of its shadowed edge.
    final margin = math.max(3, block ~/ 4) | 1;
    return cv.erode(
      cv.Mat.fromList(h, w, cv.MatType.CV_8UC1, paper),
      cv.getStructuringElement(cv.MORPH_RECT, (margin, margin)),
    );
  }

  static Int32List _int32(cv.Mat mat, int length) {
    final bytes = mat.data;
    return bytes.buffer.asInt32List(bytes.offsetInBytes, length);
  }

  /// The shapes in one connected mark.
  ///
  /// Children draw symbols touching the platform under them, so a mark is
  /// often a line with coins, a triangle, spikes, a box or an X stuck on
  /// top. When the mark contains a platform line, the line is lifted out
  /// and what was standing on it is recognised piece by piece.
  static List<DetectedShape> _shapesIn(_Region region) {
    final line = _LineSplit.find(region);
    if (line == null) return _classifyRegion(region);
    return [line.shape, ..._standingOn(region, line)];
  }

  /// The symbols left once [line] is removed from [region].
  static List<DetectedShape> _standingOn(_Region region, _LineSplit line) {
    final cols = region.cols;
    final rows = region.rows;
    final labelsMat = cv.Mat.empty();
    final statsMat = cv.Mat.empty();
    final centroids = cv.Mat.empty();
    final count = cv.connectedComponentsWithStats(
      region.withData(line.residual).toMat(),
      labelsMat,
      statsMat,
      centroids,
      8,
      cv.MatType.CV_32S,
      cv.CCL_DEFAULT,
    );
    final labels = Int32List.fromList(_int32(labelsMat, cols * rows));
    final stats = Int32List.fromList(_int32(statsMat, count * 5));

    // Spike teeth can be only a few pixels once the line is gone, so keep
    // small pieces too; a small piece that is not part of a row of teeth is
    // a crumb of the line and dropped later.
    final t = line.thickness;
    final minArea = math.max(6, (t * t).round());
    final minHeight = math.max(2, t.round());

    final pieces = <_Piece>[];
    for (var label = 1; label < count; label++) {
      final x0 = stats[label * 5 + cv.CC_STAT_LEFT];
      final y0 = stats[label * 5 + cv.CC_STAT_TOP];
      final pw = stats[label * 5 + cv.CC_STAT_WIDTH];
      final ph = stats[label * 5 + cv.CC_STAT_HEIGHT];
      final area = stats[label * 5 + cv.CC_STAT_AREA];
      if (area < minArea || ph < minHeight) continue;
      final x1 = x0 + pw - 1;
      final y1 = y0 + ph - 1;
      final data = Uint8List(cols * rows);
      for (var y = y0; y <= y1; y++) {
        for (var x = x0; x <= x1; x++) {
          if (labels[y * cols + x] == label) data[y * cols + x] = 255;
        }
      }
      final touches = line.touches(x0, x1, y1);
      final found = _pieceShapes(region, data, x0, y0, x1, y1, line);
      pieces.add(
        _Piece(
          bounds: Rect.fromLTRB(
            region.ox + x0.toDouble(),
            region.oy + y0.toDouble(),
            region.ox + x1 + 1.0,
            region.oy + y1 + 1.0,
          ),
          touches: touches,
          shapes: found,
          area: area,
        ),
      );
    }
    return _groupSpikes(pieces, t);
  }

  /// Spike teeth drawn on a line come apart when the line is lifted out:
  /// each tooth is a small open "^". Neighbouring teeth of similar height
  /// standing on the line are joined back into one strip of spikes.
  static List<DetectedShape> _groupSpikes(List<_Piece> pieces, double t) {
    bool tooth(_Piece p) =>
        p.touches &&
        p.shapes.every(
          (s) =>
              s.kind == ShapeKind.triangle ||
              s.kind == ShapeKind.cross ||
              s.kind == ShapeKind.zigzag,
        ) &&
        p.shapes.length <= 1;

    final sorted = [...pieces]
      ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
    final out = <DetectedShape>[];
    var i = 0;
    while (i < sorted.length) {
      var j = i;
      if (tooth(sorted[i])) {
        while (j + 1 < sorted.length && tooth(sorted[j + 1])) {
          final a = sorted[j].bounds;
          final b = sorted[j + 1].bounds;
          final gap = b.left - a.right;
          final similar =
              math.max(a.height, b.height) <=
              1.7 * math.min(a.height, b.height);
          final near = gap <= math.max(3 * t, 0.7 * math.min(a.width, b.width));
          if (!similar || !near) break;
          j++;
        }
      }
      if (j > i) {
        var bounds = sorted[i].bounds;
        for (var k = i + 1; k <= j; k++) {
          bounds = bounds.expandToInclude(sorted[k].bounds);
        }
        out.add(
          DetectedShape(
            kind: ShapeKind.zigzag,
            bounds: bounds,
            start: bounds.center,
            end: bounds.center,
          ),
        );
      } else if (sorted[i].area >= 3 * t * t) {
        out.addAll(sorted[i].shapes);
      }
      i = j + 1;
    }
    return out;
  }

  /// Horizontal ink runs in each row of a piece, top to bottom.
  static List<int> _rowRuns(
    Uint8List data,
    int cols,
    int x0,
    int y0,
    int x1,
    int y1,
  ) => [
    for (var y = y0; y <= y1; y++)
      () {
        var n = 0;
        var inside = false;
        for (var x = x0; x <= x1; x++) {
          final ink = data[y * cols + x] != 0;
          if (ink && !inside) n++;
          inside = ink;
        }
        return n;
      }(),
  ];

  /// The row pattern of a piece: how many separate strokes cross it, top
  /// to bottom, as steady segments (one-row blips removed), each with its
  /// first and last row. Counts above two are kept as they are, so a row of
  /// spike tips shows as 3 or more.
  static List<({int n, int from, int to})> _pattern(
    List<int> runs,
    double stroke,
  ) {
    final out = <({int n, int from, int to})>[];
    for (var i = 0; i < runs.length; i++) {
      final n = math.min(runs[i], 3);
      if (n == 0) continue;
      if (out.isNotEmpty && out.last.n == n) {
        out[out.length - 1] = (n: n, from: out.last.from, to: i);
        continue;
      }
      final steady = i + 1 < runs.length && math.min(runs[i + 1], 3) == n;
      if (!steady && i + 1 < runs.length) continue;
      out.add((n: n, from: i, to: i));
    }
    // One tip of an X drawn a little higher than the other makes a short
    // single stroke at the very top; a real top (a coin's arc, a box's
    // edge, a triangle's point) is at least most of a stroke thick.
    final minLead = math.max(2, (0.6 * stroke).round());
    if (out.length > 1 &&
        out.first.n == 1 &&
        out.first.to - out.first.from + 1 < minLead) {
      out.removeAt(0);
    }
    // Likewise a sliver at the very bottom is a crumb of the line it stood
    // on, not part of the symbol.
    if (out.length > 1 && out.last.to - out.last.from + 1 < minLead) {
      out.removeLast();
    }
    return out;
  }

  /// Removes a leading single stroke that is only one tip of an X drawn
  /// higher than the other. A real closed top (a coin's arc, a box's edge,
  /// a triangle's point) reaches across, over the gap between the two
  /// strokes just below it; a lone tip sits over one of them only.
  static void _dropLoneTip(
    List<({int n, int from, int to})> segments,
    Uint8List data,
    int cols,
    int x0,
    int y0,
    int x1,
  ) {
    if (segments.length < 2 || segments[0].n != 1 || segments[1].n != 2) {
      return;
    }
    List<(int, int)> runsIn(int y) {
      final out = <(int, int)>[];
      var start = -1;
      for (var x = x0; x <= x1 + 1; x++) {
        final ink = x <= x1 && data[y * cols + x] != 0;
        if (ink && start == -1) start = x;
        if (!ink && start != -1) {
          out.add((start, x - 1));
          start = -1;
        }
      }
      return out;
    }

    final above = runsIn(y0 + segments[0].to);
    final below = runsIn(y0 + segments[1].from);
    if (above.length != 1 || below.length < 2) return;
    final (left, right) = above.first;
    final gapFrom = below[0].$2 + 1;
    final gapTo = below[1].$1 - 1;
    final spans = left <= gapFrom + 1 && right >= gapTo - 1;
    if (!spans) segments.removeAt(0);
  }

  /// The shapes in one piece that stood on a platform line, read from its
  /// row pattern:
  ///
  /// * long, low and with several tips: a strip of spikes;
  /// * two outlines stacked (1, 2, 1, 2 ...): split where they meet, e.g. a
  ///   coin standing on a box;
  /// * two tips at the top (2, 1 ...): an X;
  /// * one stroke across the top, then two (1, 2): an outline whose bottom
  ///   went with the line; (1, 2, 1): a closed outline, even when its hole
  ///   is too small to see. Its profile says which one.
  static List<DetectedShape> _pieceShapes(
    _Region region,
    Uint8List data,
    int x0,
    int y0,
    int x1,
    int y1,
    _LineSplit line, {
    int depth = 0,
  }) {
    final cols = region.cols;
    final t = line.thickness;
    final rect = Rect.fromLTRB(
      region.ox + x0.toDouble(),
      region.oy + y0.toDouble(),
      region.ox + x1 + 1.0,
      region.oy + y1 + 1.0,
    );
    DetectedShape shape(ShapeKind kind) => DetectedShape(
      kind: kind,
      bounds: rect,
      start: rect.center,
      end: rect.center,
    );

    final pw = x1 - x0 + 1;
    final ph = y1 - y0 + 1;
    final runs = _rowRuns(data, cols, x0, y0, x1, y1);
    final segments = _pattern(runs, t);
    _dropLoneTip(segments, data, cols, x0, y0, x1);
    final pattern = [for (final s in segments) s.n];
    final touches = line.touches(x0, x1, y1);
    final flat = ph <= 3 * t + 2 && pw >= 2 * ph;

    // Spike teeth: several tips along the top that join into one stroke at
    // the bottom (the valleys). A faint stroke broken into bits also shows
    // several pieces per row, but they never join.
    final topRows = math.max(1, (ph / 3).ceil());
    final teeth =
        runs.take(topRows).any((n) => n >= 3) &&
        runs.skip(ph - topRows).any((n) => n == 1);
    // Only spike teeth put three or more strokes across a row of a piece
    // much wider than tall (two tips level and one lower still counts).
    final manyTips = runs.where((n) => n >= 3).length >= 2;
    if (touches &&
        (flat || pw >= 1.8 * ph) &&
        manyTips &&
        runs.skip(ph - topRows).any((n) => n == 1)) {
      return [shape(ShapeKind.zigzag)];
    }
    if (touches && flat && teeth) {
      return [shape(ShapeKind.zigzag)];
    }

    // Stacked outlines: split in the middle of the single stroke between
    // the first two "two strokes" stretches.
    // Two symbols stacked make a piece clearly taller than wide; a coin with
    // a bar across (θ) has the same row pattern but is about round.
    if (depth < 3 && ph >= 1.3 * pw) {
      for (var i = 1; i + 1 < pattern.length; i++) {
        if (pattern[i] == 1 &&
            pattern[i - 1] >= 2 &&
            pattern[i + 1] >= 2 &&
            pattern.first == 1) {
          // The rows where they meet belong to both: the bottom of one and
          // the top of the other.
          final joinFrom = y0 + segments[i].from;
          final joinTo = y0 + segments[i].to;
          List<DetectedShape> part(int from, int to) {
            final d = Uint8List(data.length);
            var px0 = x1, px1 = x0, py0 = to, py1 = from;
            for (var y = from; y <= to; y++) {
              for (var x = x0; x <= x1; x++) {
                if (data[y * cols + x] == 0) continue;
                d[y * cols + x] = 255;
                px0 = math.min(px0, x);
                px1 = math.max(px1, x);
                py0 = math.min(py0, y);
                py1 = math.max(py1, y);
              }
            }
            if (px1 < px0) return const [];
            return _pieceShapes(
              region,
              d,
              px0,
              py0,
              px1,
              py1,
              line,
              depth: depth + 1,
            );
          }

          return [...part(y0, joinTo), ...part(joinFrom, y1)];
        }
      }
    }

    // A crate: a box with a stroke across its inside (a diagonal, as How
    // to Draw shows it, or an X). Either some rows cross three strokes, or
    // its bottom went with the line but the triangle the diagonal closes
    // under the flat top is still there; a coin that lost its bottom has no
    // closed inside left. Plain outlines are told apart by their profile.
    if (runs.any((n) => n >= 3) && _isBox(data, cols, x0, y0, x1, y1)) {
      return [shape(ShapeKind.square)];
    }
    if (touches && pw < 2 * ph && pw > 0.5 * ph) {
      final inside = _outlines(region.withData(data).toMat()).holes;
      final closedTriangle = _bigHoles(inside)
          .any((h) => h.kind == ShapeKind.triangle && h.area >= 0.08 * pw * ph);
      if (closedTriangle &&
          _profileKind(data, cols, x0, y0, x1, y1, closed: false) ==
              ShapeKind.square) {
        return [shape(ShapeKind.square)];
      }
    }

    // Three or more tips along the top: spike teeth. Exactly two: an X.
    if (touches && pattern.isNotEmpty && pattern.first >= 3 && teeth) {
      return [shape(ShapeKind.zigzag)];
    }
    if (touches && pattern.isNotEmpty && pattern.first == 2 && !flat) {
      return [shape(ShapeKind.cross)];
    }
    if (pattern.length == 2 && pattern[0] == 1 && pattern[1] == 2) {
      return [shape(_profileKind(data, cols, x0, y0, x1, y1, closed: false))];
    }
    if (pattern.length == 3 &&
        pattern[0] == 1 &&
        pattern[1] == 2 &&
        pattern[2] == 1) {
      return [
        shape(
          _profileKind(
            data,
            cols,
            x0,
            y0,
            x1,
            y1,
            closed: true,
            onLine: touches,
          ),
        ),
      ];
    }

    final found = _classifyRegion(region.withData(data));
    // A thin stroke lying along the platform (smooth or a little wavy,
    // no taller than a couple of line widths) is the line drawn over again
    // (children retrace), not a symbol: it is part of the platform.
    final thin = ph < 2.5 * t;
    if (touches &&
        found.isNotEmpty &&
        found.every(
          (s) =>
              s.kind == ShapeKind.line ||
              (thin && flat && s.kind == ShapeKind.zigzag),
        )) {
      return const [];
    }
    // Something long and low that zigzags, and stands clearly taller than
    // the line, is a strip of spikes even when its teeth are small.
    if (touches && flat && found.every((s) => s.kind == ShapeKind.zigzag)) {
      return [shape(ShapeKind.zigzag)];
    }
    return found;
  }

  /// How wide the ink is at [fraction] of a piece's height, as a share of
  /// its full width.
  static double _spanAt(
    Uint8List data,
    int cols,
    int x0,
    int y0,
    int x1,
    int y1,
    double fraction,
  ) {
    final height = y1 - y0 + 1;
    final y = y0 + (height * fraction).floor().clamp(0, height - 1);
    var left = x1 + 1, right = x0 - 1;
    for (var x = x0; x <= x1; x++) {
      if (data[y * cols + x] == 0) continue;
      left = math.min(left, x);
      right = math.max(right, x);
    }
    return right >= left ? (right - left + 1) / (x1 - x0 + 1) : 0;
  }

  /// Whether a piece is a box: a flat top as wide as itself and straight
  /// sides down most of its height. What is drawn inside does not matter,
  /// so a crate with a diagonal (as the How to Draw page shows it) counts.
  /// A coin's sides are short arcs; a triangle and an X have no sides.
  static bool _isBox(Uint8List data, int cols, int x0, int y0, int x1, int y1) {
    final width = x1 - x0 + 1;
    final height = y1 - y0 + 1;
    if (width < 6 || height < 6) return false;
    final strip = math.max(2, (width * 0.15).round());

    // How many rows have ink in the column strip starting at [from]. A side
    // runs down the whole box; the strip slides over the outer 40% so an
    // overhanging top edge or a slightly slanted side still counts.
    int covered(int from) {
      var n = 0;
      for (var y = y0; y <= y1; y++) {
        for (var x = from; x < from + strip && x <= x1; x++) {
          if (data[y * cols + x] != 0) {
            n++;
            break;
          }
        }
      }
      return n;
    }

    final reach = math.max(1, (width * 0.4).round() - strip + 1);
    var left = 0, right = 0;
    for (var k = 0; k < reach; k++) {
      left = math.max(left, covered(x0 + k));
      right = math.max(right, covered(x1 - strip + 1 - k));
    }

    // A flat top: one long run in the upper rows.
    var top = 0;
    for (var y = y0; y <= y0 + math.max(1, (height * 0.15).round()); y++) {
      var len = 0;
      for (var x = x0; x <= x1; x++) {
        len = data[y * cols + x] != 0 ? len + 1 : 0;
        top = math.max(top, len);
      }
    }
    return top >= 0.75 * width &&
        left >= 0.85 * height &&
        right >= 0.85 * height;
  }

  /// What a small outline is, from its profile: a box has a flat top (and,
  /// when closed, a flat bottom) as wide as itself; a triangle comes to a
  /// point; a coin is round: narrow at the very top, then quickly wide.
  /// [closed] is false for an outline that lost its bottom edge.
  static ShapeKind _profileKind(
    Uint8List data,
    int cols,
    int x0,
    int y0,
    int x1,
    int y1, {
    required bool closed,
    bool onLine = false,
  }) {
    final width = (x1 - x0 + 1).toDouble();
    final height = y1 - y0 + 1;
    double spanAt(double fraction) =>
        _spanAt(data, cols, x0, y0, x1, y1, fraction);

    double longestRun(int from, int to) {
      var best = 0;
      for (var y = from; y <= to; y++) {
        var len = 0;
        for (var x = x0; x <= x1; x++) {
          len = data[y * cols + x] != 0 ? len + 1 : 0;
          best = math.max(best, len);
        }
      }
      return best / width;
    }

    // A box's top edge spans its whole width; a coin's flattest top is
    // two thirds of it at most. A triangle is pointed on top and widens
    // downwards (its base may have gone with the line).
    final top = longestRun(y0, math.min(y1, y0 + 1));
    // How far the ink spreads across the bottom tenth: a triangle's base
    // spans it even when drawn a little tilted; an oval's bottom does not.
    var base = 0.0;
    final baseRows = math.max(2, (height * 0.1).round());
    for (var k = 0; k < baseRows; k++) {
      base = math.max(base, spanAt((height - 1 - k) / height));
    }
    final upper = spanAt(0.3);
    final lower = spanAt(0.7);
    if (top >= 0.8 && lower >= 0.8) return ShapeKind.square;
    // A closed triangle has a flat base; a tilted oval coin does not. On a
    // line the base went with the line, so the point is enough.
    if (upper < 0.6 &&
        lower >= upper + 0.2 &&
        (!closed || onLine || base >= 0.5)) {
      return ShapeKind.triangle;
    }
    if (closed && top >= 0.8 && lower < 0.6) return ShapeKind.triangle;
    return ShapeKind.circle;
  }

  /// The outline and holes of [mask], measured. `RETR_CCOMP` gives a
  /// two-level tree where the holes are the children of the outer contour.
  ///
  /// Everything is measured inside this function and only plain Dart values
  /// leave it: indexing `contours` returns views into its native memory,
  /// which is freed with it, so no contour may outlive this scope.
  static _Outlines _outlines(cv.Mat mask) {
    final (contours, hierarchy) = cv.findContours(
      mask,
      cv.RETR_CCOMP,
      cv.CHAIN_APPROX_NONE,
    );
    var outer = -1;
    for (var i = 0; i < contours.length; i++) {
      if (hierarchy[i].val4 != -1) continue;
      if (outer == -1 || contours[i].length > contours[outer].length) {
        outer = i;
      }
    }
    if (outer == -1 || contours[outer].length < 3) return const _Outlines();

    final o = contours[outer];
    final box = cv.minAreaRect(o);
    // Named, so the vector stays alive while it is read.
    final corners = box.points;
    final perimeter = cv.arcLength(o, true);
    final outline = _Outline(
      points: [for (final p in o) (p.x.toDouble(), p.y.toDouble())],
      perimeter: perimeter,
      box: [for (final p in corners) Offset(p.x, p.y)],
      kind: _shapeOf(
        corners: cv.approxPolyDP(o, 0.04 * perimeter, true).length,
        fill: cv.contourArea(o) / math.max(1, box.size.width * box.size.height),
      ),
    );
    final holes = [
      for (var i = 0; i < contours.length; i++)
        if (hierarchy[i].val4 == outer) _measureHole(contours[i]),
    ];
    return _Outlines(outline: outline, holes: holes);
  }

  /// Measures one hole contour. [hole] is a view into its parent container,
  /// so it is only used for the duration of this call.
  static _Hole _measureHole(cv.VecPoint hole) {
    final area = cv.contourArea(hole);
    final perimeter = cv.arcLength(hole, true);
    final b = cv.boundingRect(hole);
    return _Hole(
      area: area,
      perimeter: perimeter,
      kind: _outlineKind(hole, area, perimeter),
      bounds: Rect.fromLTWH(
        b.x.toDouble(),
        b.y.toDouble(),
        b.width.toDouble(),
        b.height.toDouble(),
      ),
    );
  }

  /// Closed shape from an outline's corners and how much of its rotated
  /// bounding box it fills: a triangle fills half, a circle 79%, a square
  /// nearly all of it.
  static ShapeKind _shapeOf({required int corners, required double fill}) {
    if (corners == 3 && fill < 0.75) return ShapeKind.triangle;
    if (corners == 4 && fill >= 0.85) return ShapeKind.square;
    if (fill < 0.68) return ShapeKind.triangle;
    if (fill < 0.87) return ShapeKind.circle;
    return ShapeKind.square;
  }

  /// Holes smaller than this (pixels, either side) are too few pixels to
  /// read a shape from, so the mark's outside outline decides instead.
  static const double _smallHole = 12;

  /// The holes that count: not specks, and not tiny next to the biggest
  /// one (a coin on a box has a hole an eighth the box's size or more).
  static List<_Hole> _bigHoles(List<_Hole> holes) {
    final largest = holes.fold<double>(0, (m, h) => math.max(m, h.area));
    return [
      for (final h in holes)
        if (h.area >= math.max(6, largest * 0.12)) h,
    ]..sort((a, b) => b.area.compareTo(a.area));
  }

  // Steps 5 and 6 ------------------------------------------------------------

  static List<DetectedShape> _classifyRegion(
    _Region r, {
    bool gapClosed = false,
  }) {
    final extent = r.extent();
    if (extent == null) return const [];
    final (:x0, :y0, :x1, :y1, :area) = extent;
    final mask = r.toMat();
    final found = _outlines(mask);
    final outer = found.outline;
    if (outer == null) return const [];
    final holes = found.holes;
    final offset = Offset(r.ox.toDouble(), r.oy.toDouble());

    // Boundary length of the ink, outline plus holes. arcLength counts a
    // diagonal step as sqrt(2), so slanted strokes are measured correctly.
    var perimeter = outer.perimeter;
    for (final hole in holes) {
      perimeter += hole.perimeter;
    }
    final strokeWidth = math.max(1.0, 2 * area / math.max(1, perimeter));

    // The tightest rotated box gives the mark's length, width and direction.
    final corners = [for (final p in outer.box) p + offset];
    final sideA = (corners[1] - corners[0]).distance;
    final sideB = (corners[2] - corners[1]).distance;
    final length = math.max(sideA, sideB);
    final thickness = math.max(1.0, math.min(sideA, sideB));
    final elongation = length / thickness;
    // Line end points: the middles of the two short sides.
    final (startPoint, endPoint) = sideA >= sideB
        ? ((corners[1] + corners[2]) / 2, (corners[3] + corners[0]) / 2)
        : ((corners[0] + corners[1]) / 2, (corners[2] + corners[3]) / 2);
    final axis = endPoint - startPoint;
    final axisLength = math.max(1e-6, axis.distance);
    final ux = axis.dx / axisLength;
    final uy = axis.dy / axisLength;

    // A stroke of length L and width s has area L*s and perimeter about 2L,
    // so its drawn path is P/2 long; a straight one is as long as its box.
    final straightness = length / (perimeter / 2);

    final bounds = Rect.fromLTRB(
      offset.dx + x0,
      offset.dy + y0,
      offset.dx + x1 + 1,
      offset.dy + y1 + 1,
    );
    DetectedShape make(ShapeKind kind, [Rect? at]) {
      final b = at ?? bounds;
      return DetectedShape(
        kind: kind,
        bounds: b,
        start: kind == ShapeKind.line ? startPoint : b.center,
        end: kind == ShapeKind.line ? endPoint : b.center,
      );
    }

    final boxArea = ((x1 - x0 + 1) * (y1 - y0 + 1)).toDouble();
    if (elongation < 1.8 &&
        _rowRuns(r.data, r.cols, x0, y0, x1, y1).any((n) => n >= 3) &&
        _isBox(r.data, r.cols, x0, y0, x1, y1)) {
      return [make(ShapeKind.square)];
    }
    final big = _bigHoles(holes);

    // Two separate enclosed areas in one mark are two touching outlines,
    // e.g. a coin drawn touching the top of a box, or spike teeth closed
    // by the line under them: split when the mark is long or the holes are
    // different shapes.
    // A crate: a box with a diagonal (as How to Draw shows it) or an X
    // inside splits its inside into triangles; it is compact and not round
    // outside (a coin with a bar across, like a θ, is round outside).
    if (big.length >= 2 &&
        elongation < 1.6 &&
        outer.kind != ShapeKind.circle &&
        big.every((h) => h.kind == ShapeKind.triangle)) {
      return [make(ShapeKind.square)];
    }
    final mixed = big.length >= 2 && big.map((h) => h.kind).toSet().length > 1;
    if (big.length >= 2 && (elongation >= 1.7 || mixed)) {
      final teeth = big.where((h) => h.kind == ShapeKind.triangle).toList();
      if (teeth.length >= 2 && teeth.length >= big.length - 1) {
        return [make(ShapeKind.zigzag)];
      }
      return [
        for (final h in big)
          make(h.kind, h.bounds.shift(offset).inflate(strokeWidth)),
      ];
    }

    // Look for enclosed paper on the stroke as drawn; if there is none, try
    // again with the stroke thickened (dilate), which closes a gap where the
    // pen lifted, at the cost of a smaller hole.
    var hole = big.isEmpty ? null : big.first;
    if (hole != null && hole.area < boxArea * 0.05) hole = null;
    if (hole == null) {
      final grow = (strokeWidth / 2).clamp(1, 4).round();
      final grown = cv.dilate(
        mask,
        cv.getStructuringElement(cv.MORPH_ELLIPSE, (
          grow * 2 + 1,
          grow * 2 + 1,
        )),
      );
      final retry = _largest(_outlines(grown).holes);
      hole = retry != null && retry.area >= boxArea * 0.025 ? retry : null;
    }
    if (hole != null) {
      // A big hole shows the shape best; a tiny one (small symbol, thin
      // pen) is only a few pixels, so read the outside outline instead.
      final small =
          hole.bounds.width < _smallHole || hole.bounds.height < _smallHole;
      final profile = _profileKind(
        r.data,
        r.cols,
        x0,
        y0,
        x1,
        y1,
        closed: true,
      );
      // Corners decide a box, which may be drawn tilted, and a clear
      // triangle with a pointed top; otherwise the profile, which is more
      // forgiving of sloppy, oval coins.
      final pointed = _spanAt(r.data, r.cols, x0, y0, x1, y1, 0.3) < 0.7;
      final kind = small
          ? profile
          : hole.kind == ShapeKind.square
          ? ShapeKind.square
          : hole.kind == ShapeKind.triangle && pointed
          ? ShapeKind.triangle
          : profile;
      return [make(kind)];
    }

    // The centre line (skeleton) of a compact mark tells two things the
    // outline cannot: an X is strokes crossing (three or four arms from one
    // crossing point; a zigzag is one path with two ends and no crossing),
    // and an outline with a small gap where the pen lifted is a path whose
    // two ends nearly meet after going all the way round.
    if (elongation < 3) {
      final skeleton = _Skeleton.of(
        r.data,
        r.cols,
        x0,
        y0,
        x1,
        y1,
        strokeWidth,
      );
      if (skeleton.junctions == 1 &&
          (skeleton.ends.length == 3 || skeleton.ends.length == 4)) {
        return [make(ShapeKind.cross)];
      }
      if (!gapClosed &&
          skeleton.junctions == 0 &&
          skeleton.ends.length == 2 &&
          skeleton.length >= (x1 - x0 + y1 - y0) * 1.5) {
        final (a, b) = (skeleton.ends[0], skeleton.ends[1]);
        final gap = math.sqrt(
          math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2),
        );
        if (gap <= 0.4 * math.max(x1 - x0, y1 - y0)) {
          final closed = Uint8List.fromList(r.data);
          _drawStroke(closed, r.cols, r.rows, a, b, strokeWidth);
          return _classifyRegion(r.withData(closed), gapClosed: true);
        }
      }
    }

    final coverage = area / boxArea;
    // A small closed outline whose hole filled in (thin pen, tiny coin)
    // still has the closed row pattern: one stroke, two, one.
    final rowSegments = _pattern(
      _rowRuns(r.data, r.cols, x0, y0, x1, y1),
      strokeWidth,
    );
    _dropLoneTip(rowSegments, r.data, r.cols, x0, y0, x1);
    final pattern = [for (final s in rowSegments) s.n];
    if (elongation < 2 &&
        pattern.length == 3 &&
        pattern[0] == 1 &&
        pattern[1] == 2 &&
        pattern[2] == 1) {
      return [make(_profileKind(r.data, r.cols, x0, y0, x1, y1, closed: true))];
    }
    // A zigzag's centre line swings up and down along its length. Checked
    // before straightness, which can overrate small zigzags with steep teeth.
    if (elongation >= 2 && _swings(outer.points, ux, uy) >= 3) {
      return [make(ShapeKind.zigzag)];
    }
    if (straightness >= 0.8 && elongation >= 4) return [make(ShapeKind.line)];
    if (straightness < 0.8 && elongation >= 2) return [make(ShapeKind.zigzag)];
    if (elongation < 2 && coverage < 0.5 && straightness < 0.85) {
      return [make(ShapeKind.cross)];
    }
    if (straightness >= 0.8 && length > strokeWidth * 5) {
      return [make(ShapeKind.line)];
    }
    return const [];
  }

  /// Paints a straight stroke [width] pixels thick from [a] to [b] into
  /// [data], to join the two ends of an outline the pen left open.
  static void _drawStroke(
    Uint8List data,
    int cols,
    int rows,
    (int, int) a,
    (int, int) b,
    double width,
  ) {
    final r = math.max(1, (width / 2).ceil());
    final steps = math.max((b.$1 - a.$1).abs(), (b.$2 - a.$2).abs());
    for (var i = 0; i <= steps; i++) {
      final t = steps == 0 ? 0.0 : i / steps;
      final cx = (a.$1 + (b.$1 - a.$1) * t).round();
      final cy = (a.$2 + (b.$2 - a.$2) * t).round();
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          if (dx * dx + dy * dy > r * r) continue;
          final x = cx + dx, y = cy + dy;
          if (x < 0 || y < 0 || x >= cols || y >= rows) continue;
          data[y * cols + x] = 255;
        }
      }
    }
  }

  static _Hole? _largest(List<_Hole> holes) {
    _Hole? best;
    for (final hole in holes) {
      if (best == null || hole.area > best.area) best = hole;
    }
    return best;
  }

  /// What a closed outline is, from the shape of the paper it encloses.
  ///
  /// `approxPolyDP` simplifies the hole to its corners: three corners is a
  /// triangle, four corners filling their rotated box is a square (even
  /// when drawn tilted). Otherwise how much of its bounding box the hole
  /// fills decides: a triangle fills about half, a circle about 79%, a
  /// square nearly all of it.
  static ShapeKind _outlineKind(
    cv.VecPoint hole,
    double area,
    double perimeter,
  ) {
    final polygon = cv.approxPolyDP(hole, 0.04 * perimeter, true);
    final corners = polygon.length;
    if (corners == 3) return ShapeKind.triangle;
    if (corners == 4) {
      final r = cv.minAreaRect(hole);
      final rectArea = r.size.width * r.size.height;
      if (rectArea > 0 && area / rectArea >= 0.85) return ShapeKind.square;
      // A slanted box (a parallelogram) does not fill its rectangle, but
      // its four corners still trace it closely. Four points on an oval
      // cover only about two thirds of it.
      final pts = [for (final p in polygon) (p.x.toDouble(), p.y.toDouble())];
      var twice = 0.0;
      for (var i = 0; i < pts.length; i++) {
        final (ax, ay) = pts[i];
        final (bx, by) = pts[(i + 1) % pts.length];
        twice += ax * by - bx * ay;
      }
      if (area > 0 && twice.abs() / 2 >= 0.88 * area) return ShapeKind.square;
    }
    final b = cv.boundingRect(hole);
    final fill = area / math.max(1, b.width * b.height);
    if (fill < 0.64) return ShapeKind.triangle;
    if (fill < 0.86) return ShapeKind.circle;
    return ShapeKind.square;
  }

  /// How many times the centre line of an elongated mark turns between up
  /// and down across its long axis (direction [ux], [uy]).
  ///
  /// The outline is cut into thin slices along the axis. Each slice gives
  /// the middle of the ink across the axis (the centre line) and its width,
  /// which gives the stroke thickness. A straight or gently curved line has
  /// a centre line that barely moves or bends once; a zigzag swings by more
  /// than its stroke is thick, once per tooth side. Small wobbles are
  /// ignored by only counting a turn once the centre line has come back a
  /// clear distance.
  static int _swings(List<(double, double)> points, double ux, double uy) {
    var tMin = double.infinity, tMax = double.negativeInfinity;
    for (final (x, y) in points) {
      final t = x * ux + y * uy;
      tMin = math.min(tMin, t);
      tMax = math.max(tMax, t);
    }
    final extent = tMax - tMin;
    final slice = math.max(2.0, extent / 60);
    final count = (extent / slice).floor() + 1;
    final lo = List.filled(count, double.infinity);
    final hi = List.filled(count, double.negativeInfinity);
    for (final (x, y) in points) {
      final i = ((x * ux + y * uy - tMin) / slice).floor().clamp(0, count - 1);
      final n = -x * uy + y * ux;
      if (n < lo[i]) lo[i] = n;
      if (n > hi[i]) hi[i] = n;
    }
    final centre = <double>[];
    final widths = <double>[];
    for (var i = 0; i < count; i++) {
      if (lo[i] > hi[i]) continue;
      centre.add((lo[i] + hi[i]) / 2);
      widths.add(hi[i] - lo[i] + 1);
    }
    if (centre.length < 5) return 0;
    // Across a diagonal tooth the ink looks wider than the pen stroke, by
    // 1/cos of its slope; undo that with the centre line's local slope.
    final strokes = [
      for (var i = 1; i < centre.length - 1; i++)
        widths[i] /
            math.sqrt(
              1 + math.pow((centre[i + 1] - centre[i - 1]) / (2 * slice), 2),
            ),
    ]..sort();
    final thickness = strokes[strokes.length ~/ 2];
    final amplitude = centre.reduce(math.max) - centre.reduce(math.min);
    if (amplitude < thickness * 1.5) return 0;

    final step = math.max(thickness * 0.75, amplitude * 0.35);
    var turns = 0;
    var direction = 0; // 1 rising, -1 falling, 0 not known yet
    var high = centre.first, low = centre.first, extreme = centre.first;
    for (final v in centre.skip(1)) {
      if (direction == 0) {
        high = math.max(high, v);
        low = math.min(low, v);
        if (high - low >= step) {
          direction = v == high ? 1 : -1;
          extreme = v;
        }
      } else if (direction == 1) {
        if (v > extreme) {
          extreme = v;
        } else if (extreme - v >= step) {
          turns++;
          direction = -1;
          extreme = v;
        }
      } else {
        if (v < extreme) {
          extreme = v;
        } else if (v - extreme >= step) {
          turns++;
          direction = 1;
          extreme = v;
        }
      }
    }
    return turns;
  }
}

/// The measured outline and holes of one mark, as plain Dart values.
class _Outlines {
  const _Outlines({this.outline, this.holes = const []});

  /// Null when the mark has no usable outline.
  final _Outline? outline;
  final List<_Hole> holes;
}

class _Outline {
  const _Outline({
    required this.points,
    required this.perimeter,
    required this.box,
    required this.kind,
  });

  /// Boundary pixels, in region coordinates.
  final List<(double, double)> points;

  /// `arcLength` of the outline.
  final double perimeter;

  /// Corners of the `minAreaRect`, in region coordinates.
  final List<Offset> box;

  /// What the mark would be if it is a closed outline, read from its
  /// outside shape.
  final ShapeKind kind;
}

class _Hole {
  const _Hole({
    required this.area,
    required this.perimeter,
    required this.kind,
    required this.bounds,
  });

  final double area;
  final double perimeter;

  /// The outline this hole makes: triangle, circle or square.
  final ShapeKind kind;

  /// Bounding box of the hole, in region coordinates.
  final Rect bounds;
}

/// A symbol standing on a platform line, once the line is lifted out.
class _Piece {
  const _Piece({
    required this.bounds,
    required this.touches,
    required this.shapes,
    required this.area,
  });

  final Rect bounds;

  /// Ink pixels.
  final int area;

  /// Whether its bottom rests on the line.
  final bool touches;
  final List<DetectedShape> shapes;
}

/// Some ink as a mask: bytes (0 or 255) with an empty border of
/// [DrawingDetector._pad], and where its top-left pixel is in the analysed
/// image ([ox], [oy]).
class _Region {
  _Region(this.data, this.cols, this.rows, this.ox, this.oy);

  /// Just one labelled mark (other marks in its box are left out).
  factory _Region.ofLabel(
    Int32List labels,
    int w,
    int label,
    int left,
    int top,
    int width,
    int height,
  ) {
    const pad = DrawingDetector._pad;
    final cols = width + pad * 2;
    final rows = height + pad * 2;
    final data = Uint8List(cols * rows);
    for (var y = 0; y < height; y++) {
      final row = (top + y) * w + left;
      final out = (y + pad) * cols + pad;
      for (var x = 0; x < width; x++) {
        if (labels[row + x] == label) data[out + x] = 255;
      }
    }
    return _Region(data, cols, rows, left - pad, top - pad);
  }

  final Uint8List data;
  final int cols;
  final int rows;
  final int ox;
  final int oy;

  /// The same frame with other ink in it.
  _Region withData(Uint8List other) => _Region(other, cols, rows, ox, oy);

  cv.Mat toMat() => cv.Mat.fromList(rows, cols, cv.MatType.CV_8UC1, data);

  /// Bounding box of the ink (inclusive) and its pixel count.
  ({int x0, int y0, int x1, int y1, int area})? extent() {
    var x0 = cols, y0 = rows, x1 = -1, y1 = -1, area = 0;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if (data[y * cols + x] == 0) continue;
        area++;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    return area == 0 ? null : (x0: x0, y0: y0, x1: x1, y1: y1, area: area);
  }
}

/// A platform line found inside a mark, and the mark without it.
///
/// Each column of the mark is scanned from the bottom: on a platform, the
/// lowest ink is the line, and it runs along a steady path; a zigzag's
/// lowest ink jumps up and down, and symbols stand above the line. The
/// path is smoothed with a running median, so hand-drawn wobble and slope
/// are fine.
class _LineSplit {
  _LineSplit._({
    required this.band,
    required this.residual,
    required this.thickness,
    required this.shape,
    required this.x0,
    required this.x1,
    required this.bandTop,
  });

  /// The line's pixels.
  final Uint8List band;

  /// The mark without the line: the symbols that stood on it.
  final Uint8List residual;

  /// Stroke thickness of the line, in pixels.
  final double thickness;

  /// The platform.
  final DetectedShape shape;

  /// First and last column of the line, in region coordinates.
  final int x0;
  final int x1;

  /// Top row of the line in each column (region coordinates).
  final List<double> bandTop;

  /// Whether a piece spanning columns [px0]..[px1] with its lowest pixel at
  /// row [py1] rests on the line.
  bool touches(int px0, int px1, int py1) {
    final from = math.max(px0, x0);
    final to = math.min(px1, x1);
    if (from > to) return false;
    var top = double.infinity;
    for (var x = from; x <= to; x++) {
      top = math.min(top, bandTop[x]);
    }
    return py1 >= top - math.max(2.0, thickness);
  }

  /// How many times [values] reverse direction by at least [step].
  static int _turns(List<double> values, double step) {
    if (values.isEmpty) return 0;
    var turns = 0;
    var direction = 0;
    var high = values.first, low = values.first, extreme = values.first;
    for (final v in values.skip(1)) {
      if (direction == 0) {
        high = math.max(high, v);
        low = math.min(low, v);
        if (high - low >= step) {
          direction = v == high ? 1 : -1;
          extreme = v;
        }
      } else if (direction == 1) {
        if (v > extreme) {
          extreme = v;
        } else if (extreme - v >= step) {
          turns++;
          direction = -1;
          extreme = v;
        }
      } else {
        if (v < extreme) {
          extreme = v;
        } else if (v - extreme >= step) {
          turns++;
          direction = 1;
          extreme = v;
        }
      }
    }
    return turns;
  }

  static _LineSplit? find(_Region r) {
    final cols = r.cols;
    final rows = r.rows;
    final data = r.data;
    final bottom = List<int>.filled(cols, -1);
    final run = List<int>.filled(cols, 0);
    final topInk = List<int>.filled(cols, -1);
    for (var x = 0; x < cols; x++) {
      for (var y = rows - 1; y >= 0; y--) {
        if (data[y * cols + x] == 0) continue;
        if (bottom[x] == -1) {
          bottom[x] = y;
          var yy = y;
          while (yy >= 0 && data[yy * cols + x] != 0) {
            yy--;
          }
          run[x] = y - yy;
        }
        topInk[x] = y;
      }
    }
    final inkCols = [
      for (var x = 0; x < cols; x++)
        if (bottom[x] != -1) x,
    ];
    if (inkCols.length < 24) return null;

    // A thin estimate of the stroke: most columns of a line are just it.
    final runs = [for (final x in inkCols) run[x]]..sort();
    final t = math.max(1, runs[(runs.length * 0.3).floor()]).toDouble();

    // Smoothed path of the lowest ink.
    final half = math.max(4, (3 * t).round());
    final baseline = List<double>.filled(cols, double.nan);
    for (final x in inkCols) {
      final window = [
        for (
          var k = math.max(0, x - half);
          k <= math.min(cols - 1, x + half);
          k++
        )
          if (bottom[k] != -1) bottom[k],
      ]..sort();
      baseline[x] = window[window.length ~/ 2].toDouble();
    }
    final tolerance = math.max(2.0, 0.8 * t);
    bool supported(int x) =>
        bottom[x] != -1 && (bottom[x] - baseline[x]).abs() <= tolerance;
    bool pure(int x) => supported(x) && run[x] <= 2.5 * t;

    // The longest stretch of supported columns, bridging small gaps.
    final maxGap = math.max(3, (3 * t).round());
    var bestStart = -1, bestEnd = -1, start = -1, last = -1;
    for (var x = 0; x < cols; x++) {
      if (!supported(x)) continue;
      if (start == -1 || x - last > maxGap) start = x;
      last = x;
      if (last - start > bestEnd - bestStart) {
        bestStart = start;
        bestEnd = last;
      }
    }
    if (bestStart == -1) return null;
    final length = bestEnd - bestStart + 1;
    if (length < math.max(30, 8 * t)) return null;
    var pureCount = 0;
    var supportedCount = 0;
    for (var x = bestStart; x <= bestEnd; x++) {
      if (pure(x)) pureCount++;
      if (supported(x)) supportedCount++;
    }
    if (pureCount < length * 0.5 || supportedCount < length * 0.7) return null;

    // A zigzag's lowest ink turns up and down again and again; a line's
    // only wobbles a little, less than its own thickness.
    if (_turns([
          for (var x = bestStart; x <= bestEnd; x++)
            if (bottom[x] != -1) bottom[x].toDouble(),
        ], math.max(2.0, t)) >=
        3) {
      return null;
    }

    // The line must be long next to what stands on it; a lone box's
    // bottom edge is not a platform.
    var tallest = 0.0;
    for (final x in inkCols) {
      final ref = baseline[x.clamp(bestStart, bestEnd)];
      final base = ref.isNaN ? bottom[x].toDouble() : ref;
      tallest = math.max(tallest, base - topInk[x]);
    }
    if (length < 2.5 * tallest) return null;

    // The line's own thickness: most supported columns are just the line.
    final lineThickness = () {
      final lineRuns = [
        for (var x = bestStart; x <= bestEnd; x++)
          if (pure(x)) run[x],
      ]..sort();
      return lineRuns[lineRuns.length ~/ 2].toDouble();
    }();
    // A column that is only the line, nothing touching it.
    bool onlyLine(int x) =>
        supported(x) &&
        run[x] <= lineThickness + math.max(1.0, 0.3 * lineThickness);

    // Lift the line out. Where a column is just the line, take exactly its
    // ink; where a symbol touches it, take one line thickness from the
    // bottom, so small symbols (spike teeth) keep their shape.
    final band = Uint8List(cols * rows);
    final residual = Uint8List.fromList(data);
    final bandTop = List<double>.filled(cols, double.infinity);
    var lastBottom = baseline[bestStart];
    for (var x = bestStart; x <= bestEnd; x++) {
      final lineBottom = supported(x)
          ? bottom[x].toDouble()
          : (baseline[x].isNaN ? lastBottom : baseline[x]);
      lastBottom = lineBottom;
      final yTop = onlyLine(x)
          ? bottom[x] - run[x] + 1
          : (lineBottom - lineThickness).round();
      bandTop[x] = yTop.toDouble();
      final yEnd = math.min(rows - 1, lineBottom.round() + 1);
      for (var y = math.max(0, yTop); y <= yEnd; y++) {
        final i = y * cols + x;
        if (data[i] != 0) {
          band[i] = 255;
          residual[i] = 0;
        }
      }
    }

    // End points: the middle of the stroke at each end.
    double centreAt(int from, int step) {
      final ys = <double>[];
      for (
        var x = from;
        x >= bestStart && x <= bestEnd && ys.length < 5;
        x += step
      ) {
        if (supported(x)) ys.add(bottom[x] - lineThickness / 2 + 0.5);
      }
      ys.sort();
      return ys[ys.length ~/ 2];
    }

    final ox = r.ox.toDouble();
    final oy = r.oy.toDouble();
    final startPoint = Offset(ox + bestStart, oy + centreAt(bestStart, 1));
    final endPoint = Offset(ox + bestEnd + 1, oy + centreAt(bestEnd, -1));
    var top = double.infinity, low = -double.infinity;
    for (var x = bestStart; x <= bestEnd; x++) {
      top = math.min(top, bandTop[x]);
      low = math.max(low, bottom[x] == -1 ? bandTop[x] : bottom[x].toDouble());
    }
    final shape = DetectedShape(
      kind: ShapeKind.line,
      bounds: Rect.fromLTRB(
        ox + bestStart,
        oy + top,
        ox + bestEnd + 1,
        oy + low + 1,
      ),
      start: startPoint,
      end: endPoint,
    );
    return _LineSplit._(
      band: band,
      residual: residual,
      thickness: lineThickness,
      shape: shape,
      x0: bestStart,
      x1: bestEnd,
      bandTop: bandTop,
    );
  }
}

/// The centre line of a mark, one pixel wide (Zhang-Suen thinning), with
/// its end points and crossings. Short side branches that thinning leaves
/// on a thick or uneven stroke are pruned, so only real arms count.
class _Skeleton {
  _Skeleton._(this.ends, this.junctions, this.length);

  /// Ends of the centre line, in the mark's frame.
  final List<(int, int)> ends;

  /// Separate crossing points (clusters of pixels with three or more
  /// neighbours).
  final int junctions;

  /// Number of centre line pixels: about the drawn path's length.
  final int length;

  static _Skeleton of(
    Uint8List data,
    int cols,
    int x0,
    int y0,
    int x1,
    int y1,
    double strokeWidth,
  ) {
    // Work on the mark's box with a one pixel empty border.
    final w = x1 - x0 + 3;
    final h = y1 - y0 + 3;
    final px = Uint8List(w * h);
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        if (data[y * cols + x] != 0) px[(y - y0 + 1) * w + (x - x0 + 1)] = 1;
      }
    }
    _thin(px, w, h);
    _prune(px, w, h, math.max(3, (strokeWidth * 1.2).round()));

    final ends = <(int, int)>[];
    final junctionPixels = <int>[];
    var length = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        if (px[i] == 0) continue;
        length++;
        final t = _transitions(px, w, i);
        if (t == 1) ends.add((x - 1 + x0, y - 1 + y0));
        if (t >= 3) junctionPixels.add(i);
      }
    }
    // Crossing pixels close together are one crossing.
    final reach = math.max(2, strokeWidth.round());
    final clusters = <(int, int)>[];
    for (final i in junctionPixels) {
      final x = i % w, y = i ~/ w;
      final near = clusters.any(
        (c) => (c.$1 - x).abs() <= reach && (c.$2 - y).abs() <= reach,
      );
      if (!near) clusters.add((x, y));
    }
    return _Skeleton._(ends, clusters.length, length);
  }

  static const _dx = [0, 1, 1, 1, 0, -1, -1, -1];
  static const _dy = [-1, -1, 0, 1, 1, 1, 0, -1];

  /// Paper-to-ink changes going once round a pixel: 1 at the end of a
  /// line, 2 along it (including the staircase of a diagonal), 3 or more
  /// where lines cross. Unlike a neighbour count, a staircase step is not
  /// mistaken for a crossing.
  static int _transitions(Uint8List px, int w, int i) {
    var t = 0;
    for (var k = 0; k < 8; k++) {
      final a = px[i + _dy[k] * w + _dx[k]];
      final b = px[i + _dy[(k + 1) % 8] * w + _dx[(k + 1) % 8]];
      if (a == 0 && b == 1) t++;
    }
    return t;
  }

  /// Zhang-Suen thinning, in place.
  static void _thin(Uint8List px, int w, int h) {
    final remove = <int>[];
    var changed = true;
    while (changed) {
      changed = false;
      for (var pass = 0; pass < 2; pass++) {
        remove.clear();
        for (var y = 1; y < h - 1; y++) {
          for (var x = 1; x < w - 1; x++) {
            final i = y * w + x;
            if (px[i] == 0) continue;
            final p = [for (var k = 0; k < 8; k++) px[i + _dy[k] * w + _dx[k]]];
            final b = p.reduce((a, c) => a + c);
            if (b < 2 || b > 6) continue;
            var a = 0;
            for (var k = 0; k < 8; k++) {
              if (p[k] == 0 && p[(k + 1) % 8] == 1) a++;
            }
            if (a != 1) continue;
            // p[0] north, p[2] east, p[4] south, p[6] west.
            if (pass == 0) {
              if (p[0] * p[2] * p[4] != 0) continue;
              if (p[2] * p[4] * p[6] != 0) continue;
            } else {
              if (p[0] * p[2] * p[6] != 0) continue;
              if (p[0] * p[4] * p[6] != 0) continue;
            }
            remove.add(i);
          }
        }
        for (final i in remove) {
          px[i] = 0;
        }
        if (remove.isNotEmpty) changed = true;
      }
    }
  }

  /// Removes branches shorter than [spur] pixels that run from an end to a
  /// crossing: the whiskers thinning leaves at bumps and corners.
  static void _prune(Uint8List px, int w, int h, int spur) {
    for (var round = 0; round < 2; round++) {
      var removed = false;
      for (var y = 1; y < h - 1; y++) {
        for (var x = 1; x < w - 1; x++) {
          final start = y * w + x;
          if (px[start] == 0 || _transitions(px, w, start) != 1) continue;
          final path = <int>[start];
          var prev = -1;
          var at = start;
          var reachedCrossing = false;
          while (path.length <= spur) {
            var next = -1;
            for (var k = 0; k < 8; k++) {
              final j = at + _dy[k] * w + _dx[k];
              if (px[j] == 1 && j != prev && !path.contains(j)) {
                next = j;
                break;
              }
            }
            if (next < 0) break;
            if (_transitions(px, w, next) >= 3) {
              reachedCrossing = true;
              break;
            }
            prev = at;
            at = next;
            path.add(next);
          }
          if (reachedCrossing && path.length < spur) {
            for (final i in path) {
              px[i] = 0;
            }
            removed = true;
          }
        }
      }
      if (!removed) break;
    }
  }
}
