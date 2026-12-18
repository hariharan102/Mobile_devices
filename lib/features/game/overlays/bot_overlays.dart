import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import 'overlay_panel.dart';

/// Shown for the moment the playtester needs to search the level.
class BotCheckingOverlay extends StatelessWidget {
  const BotCheckingOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return const OverlayPanel(
      title: 'Bot is testing…',
      message: 'A robot player is trying your level before you do.',
      content: CupertinoActivityIndicator(radius: 14),
      actions: [],
    );
  }
}

/// Shown when the bot reached the goal: the level is possible, now it is the
/// player's turn.
class BotDoneOverlay extends StatelessWidget {
  const BotDoneOverlay({
    super.key,
    required this.time,
    required this.coins,
    required this.totalCoins,
    required this.onPlay,
    required this.onWatchAgain,
    required this.onExit,
  });

  final Duration time;
  final int coins;
  final int totalCoins;
  final VoidCallback onPlay;
  final VoidCallback onWatchAgain;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return OverlayPanel(
      title: 'The bot made it!',
      message: 'This level can be finished. Can you beat its time?',
      content: OverlayStats(
        stats: [
          OverlayStat(label: 'Bot time', value: Format.duration(time)),
          OverlayStat(label: 'Coins', value: '$coins / $totalCoins'),
        ],
      ),
      actions: [
        PrimaryButton(
          label: 'My turn',
          icon: Icons.play_arrow_rounded,
          onPressed: onPlay,
        ),
        SecondaryButton(
          label: 'Watch again',
          icon: Icons.replay_rounded,
          onPressed: onWatchAgain,
        ),
        SecondaryButton(
          label: 'Back',
          icon: Icons.arrow_back_rounded,
          onPressed: onExit,
        ),
      ],
    );
  }
}

/// Shown when the bot could not reach the goal: the level is probably
/// impossible, and the red ring marks the furthest spot it got to.
class BotStuckOverlay extends StatelessWidget {
  const BotStuckOverlay({
    super.key,
    required this.onPlayAnyway,
    required this.onExit,
  });

  final VoidCallback onPlayAnyway;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return OverlayPanel(
      alignment: Alignment.bottomCenter,
      title: 'The bot got stuck',
      titleColor: AppColors.danger,
      message:
          'It could not reach the X. The red ring shows how far it got: '
          'make the next gap shorter or the next step lower.',
      actions: [
        PrimaryButton(
          label: 'Play anyway',
          icon: Icons.play_arrow_rounded,
          onPressed: onPlayAnyway,
        ),
        SecondaryButton(
          label: 'Back',
          icon: Icons.arrow_back_rounded,
          onPressed: onExit,
        ),
      ],
    );
  }
}
