// Runs in the simulator or on an iPhone and drives the app like a player:
//   flutter test integration_test -d <device id>
//
// It makes levels in the on-screen editor by dragging symbols from the
// palette, so the whole path runs on the device: the editor, the level
// rules, the bot and the game.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sketchquest/data/level_repository.dart';
import 'package:sketchquest/features/draw/draw_screen.dart';
import 'package:sketchquest/main.dart';
import 'package:flutter/widgets.dart' show Scrollable, ScrollableState;

/// Waits (with real time passing) until [finder] shows, up to [seconds].
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  int seconds = 30,
}) async {
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

/// Drags the palette symbol [label] onto the sheet at [share] (shares of
/// the sheet's width and height), in small finger-like steps. Scrolls a
/// sheet wider than the screen first, so the spot is on screen.
Future<void> place(WidgetTester tester, String label, Offset share) async {
  final scrollables = find.descendant(
    of: find.byType(DrawScreen),
    matching: find.byType(Scrollable),
  );
  var sheet = tester.getRect(find.bySemanticsLabel('Level sheet'));
  if (scrollables.evaluate().isNotEmpty) {
    // The part of the sheet on screen; scroll so the spot is in its middle.
    final viewport = tester.getRect(scrollables.first);
    final position = tester.state<ScrollableState>(scrollables.first).position;
    final x = share.dx * sheet.width - viewport.width / 2;
    position.jumpTo(x.clamp(0, position.maxScrollExtent));
    await tester.pumpAndSettle();
    sheet = tester.getRect(find.bySemanticsLabel('Level sheet'));
  }
  final from = tester.getCenter(find.bySemanticsLabel(label));
  final to =
      sheet.topLeft + Offset(share.dx * sheet.width, share.dy * sheet.height);
  final gesture = await tester.startGesture(from);
  for (var i = 1; i <= 15; i++) {
    await gesture.moveTo(Offset.lerp(from, to, i / 15)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

Future<void> openEditor(WidgetTester tester) async {
  await tester.pumpWidget(SketchQuestApp(repository: LevelRepository()));
  await tester.pumpAndSettle();
  await tester.tap(find.text('My Levels'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('New level'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Make it on the phone'));
  await tester.pumpAndSettle();
  expect(find.text('Make a level'), findsOneWidget);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('make a two-row level, the bot plays it, then save and play', (
    tester,
  ) async {
    await openEditor(tester);
    // The upper platform overlaps the lower one: the player jumps up
    // through it. The start and goal snap onto their platforms.
    await place(tester, 'Platform', const Offset(0.3, 0.72));
    await place(tester, 'Platform', const Offset(0.55, 0.63));
    await place(tester, 'Start', const Offset(0.2, 0.67));
    await place(tester, 'Coin', const Offset(0.45, 0.52));
    await place(tester, 'Goal', const Offset(0.66, 0.58));
    await tester.tap(find.text('Use level'));

    await waitFor(tester, find.text('Save and play'), seconds: 60);
    expect(find.text('2 platforms'), findsOneWidget);
    expect(find.text('1 start'), findsOneWidget);
    expect(find.text('1 goal'), findsOneWidget);

    await tester.tap(find.text('Save and play'));
    await waitFor(tester, find.text('Bot plays first'), seconds: 30);
    // Let the bot's run play out on screen.
    await waitFor(tester, find.text('The bot made it!'), seconds: 60);
  });

  testWidgets('a level with two starts is rejected', (tester) async {
    await openEditor(tester);
    await place(tester, 'Platform', const Offset(0.5, 0.7));
    await place(tester, 'Start', const Offset(0.4, 0.66));
    await place(tester, 'Start', const Offset(0.55, 0.66));
    await place(tester, 'Goal', const Offset(0.62, 0.66));
    await tester.tap(find.text('Use level'));

    await waitFor(tester, find.text('Not a level yet'), seconds: 60);
    expect(find.textContaining('Found 2 starts'), findsOneWidget);
  });
}
