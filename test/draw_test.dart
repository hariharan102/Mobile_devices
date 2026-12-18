import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sketchquest/core/sketch/symbol_icon.dart';
import 'package:sketchquest/core/theme/app_theme.dart';
import 'package:sketchquest/features/draw/draw_screen.dart';
import 'package:sketchquest/features/draw/placed_shape.dart';
import 'package:sketchquest/features/playtest/playtester.dart';
import 'package:sketchquest/features/scan/drawing_detector.dart';
import 'package:sketchquest/features/scan/level_builder.dart';

const sheet = Size(600, 400);

PlacedShape shape(
  int id,
  SketchSymbol s,
  double x,
  double y, {
  double? length,
}) => PlacedShape(id: id, symbol: s, center: Offset(x, y), length: length);

void main() {
  group('layout from the editor', () {
    test('a two-row layout is a level the bot finishes', () {
      // The upper platform overlaps the lower one: the player jumps up
      // through it from below.
      final lower = shape(1, SketchSymbol.line, 0.3, 0.72);
      final upper = shape(2, SketchSymbol.line, 0.55, 0.63);
      final start = shape(3, SketchSymbol.triangle, 0.2, 0.68);
      final coin = shape(4, SketchSymbol.circle, 0.5, 0.52);
      final goal = shape(5, SketchSymbol.x, 0.66, 0.58);
      final shapes = [lower, upper, start, coin, goal];
      for (final s in shapes) {
        PlacedLayout.snap(s, shapes, PlacedLayout.exportSize);
      }

      final detection = PlacedLayout.detection(shapes);
      expect(detection.count(ShapeKind.line), 2);
      expect(detection.count(ShapeKind.triangle), 1);
      expect(detection.count(ShapeKind.cross), 1);
      expect(detection.count(ShapeKind.circle), 1);
      final level = LevelBuilder.build(detection, id: 'made', name: 'Made');
      expect(level.goal.y, lessThan(level.start.y), reason: 'goal up top');
      expect(Playtester(level).run().solvable, isTrue);
    });

    test('the same level rules apply: two starts are rejected', () {
      final shapes = [
        shape(1, SketchSymbol.line, 0.5, 0.7),
        shape(2, SketchSymbol.triangle, 0.3, 0.66),
        shape(3, SketchSymbol.triangle, 0.5, 0.66),
        shape(4, SketchSymbol.x, 0.7, 0.66),
      ];
      expect(
        () => LevelBuilder.build(
          PlacedLayout.detection(shapes),
          id: 'r',
          name: 'r',
        ),
        throwsA(
          isA<LevelBuildException>().having(
            (e) => e.message,
            'message',
            contains('Found 2 starts'),
          ),
        ),
      );
    });

    test('the shortest platform is still long enough to count', () {
      expect(
        PlacedShape.minLength(SketchSymbol.line),
        greaterThan(DrawingDetector.minPlatformFraction),
      );
    });

    test('a divider continues the level: the part below joins on', () {
      // Part 1 on top, a divider, part 2 below with the goal.
      final shapes = [
        shape(1, SketchSymbol.line, 0.35, 0.3, length: 0.5),
        shape(2, SketchSymbol.triangle, 0.2, 0.26),
        shape(3, SketchSymbol.divider, 0.5, 0.5),
        shape(4, SketchSymbol.line, 0.45, 0.8, length: 0.6),
        shape(5, SketchSymbol.x, 0.7, 0.76),
      ];
      for (final s in shapes) {
        PlacedLayout.snap(s, shapes, PlacedLayout.exportSize);
      }
      final d = PlacedLayout.detection(shapes);
      expect(d.dividers, hasLength(1));
      expect(d.count(ShapeKind.line), 2);
      final level = LevelBuilder.build(d, id: 'parts', name: 'Parts');
      // The goal (drawn in part 2) is now after the end of part 1.
      expect(level.goal.x, greaterThan(level.platforms.first.x2));
      expect(Playtester(level).run().solvable, isTrue);
    });

    test('each part needs its own platforms', () {
      final shapes = [
        shape(1, SketchSymbol.line, 0.35, 0.3),
        shape(2, SketchSymbol.triangle, 0.3, 0.26),
        shape(3, SketchSymbol.divider, 0.5, 0.5),
        shape(4, SketchSymbol.x, 0.7, 0.76),
      ];
      expect(
        () => LevelBuilder.build(
          PlacedLayout.detection(shapes),
          id: 'r',
          name: 'r',
        ),
        throwsA(
          isA<LevelBuildException>().having(
            (e) => e.message,
            'message',
            contains('Part 2 has no platforms'),
          ),
        ),
      );
    });

    test('a goal dropped just above a platform snaps onto it', () {
      final line = shape(1, SketchSymbol.line, 0.5, 0.7);
      final goal = shape(2, SketchSymbol.x, 0.5, 0.6);
      PlacedLayout.snap(goal, [line, goal], sheet);
      expect(goal.rectOn(sheet).bottom, closeTo(line.rectOn(sheet).top, 0.01));
      // A coin floats where it is put.
      final coin = shape(3, SketchSymbol.circle, 0.5, 0.6);
      PlacedLayout.snap(coin, [line, coin], sheet);
      expect(coin.center.dy, 0.6);
    });
  });

  group('editor', () {
    Widget app() =>
        MaterialApp(theme: AppTheme.light(), home: const DrawScreen());
    List<PlacedShape> placed(WidgetTester t) =>
        t.state<DrawScreenState>(find.byType(DrawScreen)).shapes;
    Rect sheetRect(WidgetTester t) =>
        t.getRect(find.bySemanticsLabel('Level sheet'));

    testWidgets('tap a symbol to add it, × deletes it, Undo brings it back', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(placed(tester), isEmpty);

      await tester.tap(find.bySemanticsLabel('Platform'));
      await tester.pump();
      expect(placed(tester).single.symbol, SketchSymbol.line);

      await tester.tap(find.bySemanticsLabel('Delete shape'));
      await tester.pump();
      expect(placed(tester), isEmpty);

      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(placed(tester), hasLength(1));
    });

    testWidgets('drag a symbol from the palette onto the sheet', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final target = sheetRect(tester).topLeft + const Offset(120, 80);
      final from = tester.getCenter(find.bySemanticsLabel('Coin'));
      final gesture = await tester.startGesture(from);
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(Offset.lerp(from, target, i / 10)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();

      final coin = placed(tester).single;
      expect(coin.symbol, SketchSymbol.circle);
      final r = sheetRect(tester);
      final center = coin.rectOn(r.size).center + r.topLeft;
      expect((center - target).distance, lessThan(4));
    });

    testWidgets('drag a placed shape to move it, pull its end to stretch it', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Platform'));
      await tester.pump();
      final r = sheetRect(tester);
      final line = placed(tester).single;
      final start = line.center;

      // Grab it where it is on screen (the sheet may be scrolled).
      final grab = line.rectOn(r.size).center + r.topLeft;
      await tester.dragFrom(grab, const Offset(-60, 40));
      await tester.pump();
      expect(line.center.dx, closeTo(start.dx - 60 / r.width, 0.01));
      expect(line.center.dy, closeTo(start.dy + 40 / r.height, 0.01));

      final before = line.length;
      final rightEnd = line.rectOn(r.size).centerRight + r.topLeft;
      await tester.dragFrom(rightEnd, const Offset(80, 0));
      await tester.pump();
      expect(line.length, closeTo(before + 80 / r.width, 0.01));
    });

    testWidgets('in portrait, a swipe on empty paper scrolls the sheet', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 3
        ..physicalSize = const Size(430, 932) * 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final before = sheetRect(tester);
      expect(before.width, greaterThan(430), reason: 'wider than the screen');
      await tester.dragFrom(
        before.topLeft + const Offset(300, 40),
        const Offset(-150, 0),
      );
      await tester.pump();
      expect(sheetRect(tester).left, closeTo(before.left - 150, 2));
      // A tapped symbol lands in the middle of what is on screen.
      await tester.tap(find.bySemanticsLabel('Coin'));
      await tester.pump();
      final coin = placed(tester).single;
      final onScreen =
          coin.rectOn(sheetRect(tester).size).center.dx +
          sheetRect(tester).left;
      expect(onScreen, closeTo(215, 30));
    });

    testWidgets('a divider only moves up and down', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Divider'));
      await tester.pump();
      final divider = placed(tester).single;
      final r = sheetRect(tester);
      final y = r.top + divider.center.dy * r.height;
      await tester.dragFrom(Offset(r.center.dx, y), const Offset(-80, 60));
      await tester.pump();
      expect(divider.center.dx, 0.5);
      expect(divider.center.dy, closeTo(0.5 + 60 / r.height, 0.01));
    });

    for (final (name, size) in const [
      ('Pro Max portrait', Size(430, 932)),
      ('Pro Max landscape', Size(932, 430)),
      ('SE portrait', Size(375, 667)),
      ('SE landscape', Size(667, 375)),
    ]) {
      testWidgets('editor fits: $name', (tester) async {
        tester.view
          ..devicePixelRatio = 3
          ..physicalSize = size * 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();
        expect(find.text('Use level'), findsOneWidget);
        for (final label in const [
          'Platform',
          'Start',
          'Goal',
          'Coin',
          'Spikes',
          'Box',
          'Divider',
        ]) {
          expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
        }
        final r = sheetRect(tester);
        expect(r.width / r.height, closeTo(DrawScreen.aspectRatio, 0.02));
        // Tall enough for a finger to hold a shape: in portrait the sheet
        // is wider than the screen and scrolls.
        expect(r.height, greaterThan(size.height * 0.3));
      });
    }
  });
}
