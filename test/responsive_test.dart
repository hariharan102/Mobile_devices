import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sketchquest/core/theme/app_theme.dart';
import 'package:sketchquest/data/level_repository.dart';
import 'package:sketchquest/data/my_levels_store.dart';
import 'package:sketchquest/features/game/game_screen.dart';
import 'package:sketchquest/features/game/game_session.dart';
import 'package:sketchquest/features/game/overlays/bot_overlays.dart';
import 'package:sketchquest/features/game/overlays/fail_overlay.dart';
import 'package:sketchquest/features/game/overlays/pause_overlay.dart';
import 'package:sketchquest/features/game/overlays/win_overlay.dart';
import 'package:sketchquest/features/home/home_screen.dart';
import 'package:sketchquest/features/howto/how_to_draw_screen.dart';
import 'package:sketchquest/features/levels/level_select_screen.dart';
import 'package:sketchquest/features/mylevels/my_levels_screen.dart';
import 'package:sketchquest/features/playtest/playtester.dart';
import 'package:sketchquest/features/scan/scan_screen.dart';

/// A phone screen in logical points, with its safe-area insets.
typedef _Screen = ({String name, Size size, EdgeInsets padding});

/// The largest and smallest iPhones the app runs on, both ways round.
const List<_Screen> _screens = [
  (
    name: 'Pro Max portrait',
    size: Size(430, 932),
    padding: EdgeInsets.only(top: 59, bottom: 34),
  ),
  (
    name: 'Pro Max landscape',
    size: Size(932, 430),
    padding: EdgeInsets.only(left: 59, right: 59, bottom: 21),
  ),
  (
    name: 'SE portrait',
    size: Size(375, 667),
    padding: EdgeInsets.only(top: 20),
  ),
  (name: 'SE landscape', size: Size(667, 375), padding: EdgeInsets.zero),
];

void _setScreen(WidgetTester tester, _Screen screen) {
  const ratio = 3.0;
  tester.view
    ..devicePixelRatio = ratio
    ..physicalSize = screen.size * ratio
    ..padding = FakeViewPadding(
      left: screen.padding.left * ratio,
      top: screen.padding.top * ratio,
      right: screen.padding.right * ratio,
      bottom: screen.padding.bottom * ratio,
    );
  addTearDown(tester.view.reset);
}

Widget _app(Widget home) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: AppTheme.light(),
  home: home,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repository = LevelRepository();

  // The scan screen names the new level from the saved ones; give the
  // level store a temporary documents folder.
  final documents = Directory.systemTemp.createTempSync('sketchquest_docs');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => documents.path,
      );
  // Load the shared store once, outside any single test, so later tests do
  // not wait on a load that belongs to an earlier test.
  setUpAll(MyLevelsStore.instance.load);

  // Each screen is laid out on every phone size. A layout overflow (the
  // yellow and black stripes) fails the test with a FlutterError.
  for (final screen in _screens) {
    group(screen.name, () {
      testWidgets('home', (tester) async {
        _setScreen(tester, screen);
        await tester.pumpWidget(_app(HomeScreen(repository: repository)));
        await tester.pumpAndSettle();
        expect(find.text('SketchQuest'), findsOneWidget);
      });

      testWidgets('how to draw', (tester) async {
        _setScreen(tester, screen);
        await tester.pumpWidget(_app(const HowToDrawScreen()));
        await tester.pumpAndSettle();
        expect(find.text('Line = platform'), findsOneWidget);
      });

      testWidgets('levels', (tester) async {
        _setScreen(tester, screen);
        await tester.runAsync(repository.loadAll);
        await tester.pumpWidget(
          _app(LevelSelectScreen(repository: repository)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Level 1'), findsOneWidget);
      });

      testWidgets('new level sheet', (tester) async {
        _setScreen(tester, screen);
        await tester.pumpWidget(_app(const MyLevelsScreen()));
        await tester.pumpAndSettle();
        await tester.tap(find.text('New level'));
        await tester.pumpAndSettle();
        expect(find.text('Make it on the phone'), findsOneWidget);
        expect(find.text('Choose from photos'), findsOneWidget);
      });

      testWidgets('scan result', (tester) async {
        _setScreen(tester, screen);
        final photo = File('test/drawings/drawing_playable.jpg')
            .readAsBytesSync();
        await tester.pumpWidget(_app(ScanScreen(photo: photo)));
        // Detection and the bot run on background isolates.
        for (
          var i = 0;
          i < 100 && find.text('Save and play').evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump();
        }
        // The verdict may be scrolled out of view; the button is always shown.
        expect(find.text('Save and play'), findsOneWidget);
      });

      testWidgets('game, bot playing', (tester) async {
        _setScreen(tester, screen);
        final levels = (await tester.runAsync(repository.loadAll))!;
        // The bot's result is cached for the app session; start fresh.
        PlaytestCache.instance.forget(levels.first.id);
        await tester.pumpWidget(_app(GameScreen(levels: levels, index: 0)));
        for (
          var i = 0;
          i < 100 && find.text('Bot plays first').evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(find.text('Bot plays first'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
      });

      testWidgets('game, player controls', (tester) async {
        _setScreen(tester, screen);
        final levels = (await tester.runAsync(repository.loadAll))!;
        await tester.pumpWidget(
          _app(GameScreen(levels: levels, index: 0, botFirst: false)),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.bySemanticsLabel('Jump'), findsOneWidget);
        expect(find.bySemanticsLabel('Move left'), findsOneWidget);
      });

      for (final (name, overlay) in <(String, Widget)>[
        (
          'win overlay',
          WinOverlay(
            time: const Duration(seconds: 12),
            coins: 3,
            totalCoins: 3,
            botTime: const Duration(seconds: 7),
            onReplay: () {},
            onNext: () {},
            onExit: () {},
          ),
        ),
        (
          'fail overlay',
          FailOverlay(
            reason: FailReason.spikes,
            onRetry: () {},
            onWatchBot: () {},
            onExit: () {},
          ),
        ),
        (
          'pause overlay',
          PauseOverlay(onResume: () {}, onRestart: () {}, onExit: () {}),
        ),
        (
          'bot done overlay',
          BotDoneOverlay(
            time: const Duration(seconds: 7),
            coins: 2,
            totalCoins: 3,
            onPlay: () {},
            onWatchAgain: () {},
            onExit: () {},
          ),
        ),
        (
          'bot stuck overlay',
          BotStuckOverlay(onPlayAnyway: () {}, onExit: () {}),
        ),
      ]) {
        testWidgets(name, (tester) async {
          _setScreen(tester, screen);
          await tester.pumpWidget(_app(Scaffold(body: overlay)));
          await tester.pumpAndSettle();
        });
      }
    });
  }
}
