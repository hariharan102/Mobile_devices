import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/layout/responsive.dart';
import '../../core/sketch/sketch_symbols.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/secondary_button.dart';
import '../../data/level_repository.dart';
import '../howto/how_to_draw_screen.dart';
import '../levels/level_select_screen.dart';
import '../mylevels/my_levels_screen.dart';

/// Start screen: the app title, a small drawn scene and the three main
/// actions (Play, My Levels, How to Draw).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.repository});

  final LevelRepository repository;

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context)
        .push(CupertinoPageRoute<void>(builder: (_) => screen));
  }

  /// Width of the button column next to the title in landscape.
  static const double landscapeButtonsWidth = 320;

  @override
  Widget build(BuildContext context) {
    final buttons = [
      PrimaryButton(
        label: 'Play',
        icon: Icons.play_arrow_rounded,
        onPressed: () =>
            _push(context, LevelSelectScreen(repository: repository)),
      ),
      const SizedBox(height: AppSpacing.md),
      SecondaryButton(
        label: 'My Levels',
        icon: Icons.folder_open_rounded,
        onPressed: () => _push(context, const MyLevelsScreen()),
      ),
      const SizedBox(height: AppSpacing.md),
      SecondaryButton(
        label: 'How to Draw',
        icon: Icons.edit_rounded,
        onPressed: () => _push(context, const HowToDrawScreen()),
      ),
    ];

    if (context.isLandscape) {
      // Title on the left, actions on the right.
      return AppScaffold(
        child: Row(
          children: [
            const Expanded(child: Center(child: _Title())),
            const SizedBox(width: AppSpacing.xxl),
            SizedBox(
              width: landscapeButtonsWidth,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: buttons,
              ),
            ),
          ],
        ),
      );
    }
    return AppScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          const _Title(),
          const Spacer(),
          ...buttons,
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}

/// The drawn scene, the app name and the tagline.
class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: _HeroSketch()),
        SizedBox(height: context.isShort ? AppSpacing.lg : AppSpacing.xxl),
        Text(
          'SketchQuest',
          style: AppText.display,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Draw a level. Snap it. Play it.',
          style: AppText.body,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// A tiny marker drawing of a level: the player on a ledge, a coin over a
/// gap, and the goal on the far side.
class _HeroSketch extends StatelessWidget {
  const _HeroSketch();

  static const Size size = Size(220, 120);

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: size, painter: _HeroPainter()),
    );
  }
}

class _HeroPainter extends CustomPainter {
  static const double lineThickness = 9;
  static const double playerSize = 30;
  static const double coinRadius = 11;
  static const double goalSize = 28;
  static const int seed = 5;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double x, double y) => Offset(size.width * x, size.height * y);

    SketchSymbols.drawPlatform(
      canvas,
      at(0.04, 0.86),
      at(0.42, 0.86),
      lineThickness,
      seed,
    );
    SketchSymbols.drawPlatform(
      canvas,
      at(0.6, 0.66),
      at(0.96, 0.66),
      lineThickness,
      seed + 1,
    );
    final feet = at(0.2, 0.86).dy - lineThickness / 2;
    SketchSymbols.drawPlayer(
      canvas,
      Rect.fromLTWH(
        at(0.2, 0).dx - playerSize / 2,
        feet - playerSize,
        playerSize,
        playerSize,
      ),
    );
    SketchSymbols.drawCoin(canvas, at(0.51, 0.3), coinRadius);
    SketchSymbols.drawGoal(canvas, at(0.82, 0.38), goalSize);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
