import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../game_session.dart';
import 'overlay_panel.dart';

/// Shown when the player falls out of the world or touches spikes: retry,
/// watch the bot's run, or back to levels.
class FailOverlay extends StatelessWidget {
  const FailOverlay({
    super.key,
    required this.reason,
    required this.onRetry,
    required this.onExit,
    this.onWatchBot,
  });

  final FailReason reason;
  final VoidCallback onRetry;
  final VoidCallback onExit;

  /// Replays the bot's winning run; null when the bot has none.
  final VoidCallback? onWatchBot;

  @override
  Widget build(BuildContext context) {
    final (title, message) = switch (reason) {
      FailReason.fell => (
        'Oops, you fell!',
        'Hold the arrow while you jump to clear the gap.',
      ),
      FailReason.spikes => (
        'Ouch, spikes!',
        'Jump early and hold the arrow to sail over them.',
      ),
    };
    return OverlayPanel(
      title: title,
      titleColor: AppColors.danger,
      message: message,
      actions: [
        PrimaryButton(
          label: 'Retry',
          icon: Icons.replay_rounded,
          onPressed: onRetry,
        ),
        if (onWatchBot != null)
          SecondaryButton(
            label: 'Watch the bot',
            icon: Icons.smart_toy_outlined,
            onPressed: onWatchBot,
          ),
        SecondaryButton(
          label: 'Back to levels',
          icon: Icons.grid_view_rounded,
          onPressed: onExit,
        ),
      ],
    );
  }
}
