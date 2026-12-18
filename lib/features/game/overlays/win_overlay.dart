import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import 'overlay_panel.dart';

/// Shown when the player reaches the goal: time and coins, then replay,
/// next level (if there is one) and back to levels.
class WinOverlay extends StatelessWidget {
  const WinOverlay({
    super.key,
    required this.time,
    required this.coins,
    required this.totalCoins,
    required this.onReplay,
    required this.onExit,
    this.onNext,
    this.botTime,
  });

  final Duration time;
  final int coins;
  final int totalCoins;
  final VoidCallback onReplay;
  final VoidCallback onExit;

  /// Null on the last level, which hides the next level button.
  final VoidCallback? onNext;

  /// The playtester bot's time on this level, shown for comparison.
  final Duration? botTime;

  @override
  Widget build(BuildContext context) {
    return OverlayPanel(
      title: 'Level complete!',
      message: _message(),
      content: OverlayStats(
        stats: [
          OverlayStat(label: 'Time', value: Format.duration(time)),
          OverlayStat(label: 'Coins', value: '$coins / $totalCoins'),
          if (botTime != null)
            OverlayStat(label: 'Bot', value: Format.duration(botTime!)),
        ],
      ),
      actions: [
        if (onNext != null)
          PrimaryButton(
            label: 'Next level',
            icon: Icons.arrow_forward_rounded,
            onPressed: onNext,
          ),
        SecondaryButton(
          label: 'Replay',
          icon: Icons.replay_rounded,
          onPressed: onReplay,
        ),
        SecondaryButton(
          label: 'Back to levels',
          icon: Icons.grid_view_rounded,
          onPressed: onExit,
        ),
      ],
    );
  }

  String? _message() {
    final bot = botTime;
    if (bot != null && time < bot) return 'You beat the bot!';
    if (onNext == null) return 'You finished every level.';
    return null;
  }
}
