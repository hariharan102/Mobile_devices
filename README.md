# SketchQuest

SketchQuest is a 2D platformer for iPhone in which the player designs the
levels. Draw a level on paper, photograph it, and the app turns the drawing
into a playable level. Before you play, a bot tries the level to check that it
can be finished. Levels can also be put together on the phone by dragging
shapes onto a sheet.

Everything runs on the device: the image processing, the bot and the game.
There is no server and no account.

University project for the course *Technologies for Mobile Devices* (KTU).

## Features

- **Scan a drawing:** take a photo or choose one from the photo library. The
  shapes found are outlined and labelled on the photo.
- **Make a level on the phone:** drag shapes onto a sheet, move them, stretch
  platforms and spikes, delete, undo.
- **Level rules:** a drawing that breaks a rule is rejected with a message
  saying what to fix.
- **Bot playtester:** finds the fastest way to the goal and replays it on
  screen. If there is no way, a red ring marks how far it got.
- **Platformer game:** coins, spikes, boxes, platforms you can jump up
  through, touch controls, timer, pause, win and fail screens.
- **Six built-in levels**, and your own levels saved on the phone.
- **Portrait and landscape** layouts on every screen.

## How to draw a level

| Draw | It becomes |
|---|---|
| Long line | Platform |
| Triangle | Start |
| X | Goal |
| Circle | Coin |
| Zigzag | Spikes |
| Square | Box |
| Line across the whole page, with platforms above and below it | Divider: the part below continues after the right end of the part above |

Rules:

- Exactly one start and exactly one goal.
- One to five platforms. With a divider, one to five in each part.
- A line counts as a platform only if it is at least 10% of the drawing's
  width and 1.6 times as long as a typical symbol. Shorter lines are ignored.

A dark marker on plain white paper in even light works best.

## Requirements

- A Mac with Xcode. The app targets iOS 15.0 or later; there is no Android
  version.
- [Flutter](https://docs.flutter.dev/get-started/install) with Dart 3.13.5 or
  later. Developed with Flutter 3.47.7 and Xcode 27.3.
- CMake and Ninja, used to compile OpenCV:

  ```sh
  brew install cmake ninja
  ```

## Build and run

```sh
git clone https://github.com/hariharan102/Mobile_devices.git
cd Mobile_devices
flutter pub get
```

**The first build is slow.** OpenCV is compiled from source, which took about
5 to 10 minutes on the development Mac. This happens once for each target
(simulator, iPhone, tests) and build mode; later builds reuse the result.

### iOS Simulator

Start a simulator from Xcode, then:

```sh
flutter devices            # shows the simulator's id
flutter run -d <device id>
```

The simulator has no camera, so use *Choose from photos* or
*Make it on the phone*.

### iPhone

1. Open `ios/Runner.xcworkspace` in Xcode.
2. Select the *Runner* target, then *Signing & Capabilities*. Choose your own
   team and change the bundle identifier to one that is unique to you.
3. Turn on Developer Mode on the iPhone (*Settings > Privacy & Security*) and
   connect it to the Mac.
4. Build and install:

   ```sh
   flutter run --release -d <device id>
   ```

5. If the iPhone says *Untrusted Developer*, trust your certificate in
   *Settings > General > VPN & Device Management*.

With a free Apple ID the installed app stops opening after 7 days and has to
be installed again.

The Nunito font is downloaded the first time the app runs. Without an internet
connection the system font is used instead.

## Tests

```sh
flutter test        # unit and widget tests
flutter analyze     # static analysis
```

The tests cover the shape detector (on the drawings in `test/drawings/`), the
level rules, the bot, the player physics, the level format, the level editor,
and the screen layouts at four iPhone screen sizes.

`tool/test.sh` runs the same tests on a Mac that has only the Xcode Command
Line Tools.

The integration test makes levels in the editor and lets the bot play them in
the running app:

```sh
flutter test integration_test -d <device id>
```

## How it works

```
photo  ->  shape detector  \
                            ->  level rules  ->  level  ->  bot  ->  game
level editor               /
```

1. **Shape detector** (`lib/features/scan/drawing_detector.dart`). OpenCV
   separates the ink from the paper (adaptive threshold, morphological
   closing, a mask for the sheet), splits it into separate marks (connected
   components) and measures each one (contours, polygon approximation, rotated
   bounding box). Rules written in Dart then decide which symbol each mark is.
   No machine learning model is used.
2. **Level builder** (`lib/features/scan/level_builder.dart`). Checks the
   level rules, joins the parts of a divided drawing and scales everything to
   game units.
3. **Bot** (`lib/features/playtest/playtester.dart`). A shortest-time search
   (Dijkstra) over the spots the player can stand on. Each move is simulated
   with the game's own physics in fixed steps of 1/60 second, so replaying the
   recorded inputs gives the same run in the game.
4. **Game** (`lib/features/game/`). Built with Flame. The platforms, coins and
   characters are drawn in code, without image files.

The detector and the bot run on background isolates.

### Packages

| Package | Used for |
|---|---|
| `flame` | Game loop, camera and components |
| `dartcv4` | OpenCV bindings |
| `image_picker` | Camera and photo library |
| `path_provider` | Folder for saved levels |
| `google_fonts` | Nunito font |

## Project structure

```
lib/
  core/        Theme, shared widgets, layout helpers, symbol painters
  models/      Level model and JSON validation
  data/        Built-in levels, saved levels, best results of the session
  features/
    home/      Home screen
    levels/    Level selection
    mylevels/  Saved levels
    howto/     Drawing instructions
    scan/      Photo input, shape detector, level builder, result screen
    draw/      Level editor
    playtest/  Bot
    game/      Game, physics, controls, HUD, overlays
assets/levels/     Built-in levels (JSON)
test/              Unit and widget tests, with test drawings
integration_test/  Test that runs in the app on a device or simulator
tool/              Test script and app icon generator
ios/               iOS project
```

## Level format

Built-in and saved levels use the same JSON format. Every `.json` file in
`assets/levels/` is loaded and sorted by file name.

```json
{
  "id": "example",
  "name": "Example",
  "world": { "width": 1600, "height": 900 },
  "player": { "jumpHeight": 180, "jumpDistance": 260, "speed": 220 },
  "start": { "x": 120, "y": 700 },
  "goal": { "x": 1460, "y": 730 },
  "platforms": [
    { "x1": 60, "y1": 760, "x2": 1540, "y2": 760, "thickness": 14 }
  ],
  "coins": [{ "x": 300, "y": 728, "radius": 16 }],
  "spikes": [{ "x": 700, "y": 735, "width": 100, "height": 36 }],
  "boxes": [{ "x": 1000, "y": 723, "width": 60, "height": 60 }]
}
```

`x` grows to the right and `y` grows downwards. Positions are centres, except
for platforms, which run from (`x1`, `y1`) to (`x2`, `y2`). `spikes` and
`boxes` are optional.

## Known limitations

- Detection depends on the drawing. Very faint lines, overlapping symbols or
  lined paper can be misread; the labels on the photo show how each mark was
  read.
- The photo is not corrected for perspective, so take it from directly above.
- Best times and coins are kept only until the app is closed.
