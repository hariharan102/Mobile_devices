import 'package:flutter/material.dart';

import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import 'overlay_panel.dart';

/// Shown while the game is paused: resume, restart or leave to the levels.
class PauseOverlay extends StatelessWidget {
  const PauseOverlay({
    super.key,
    required this.onResume,
    required this.onRestart,
    required this.onExit,
  });

  final VoidCallback onResume;
  final VoidCallback onRestart;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return OverlayPanel(
      title: 'Paused',
      message: 'Take a breather. Your run is waiting.',
      actions: [
        PrimaryButton(
          label: 'Resume',
          icon: Icons.play_arrow_rounded,
          onPressed: onResume,
        ),
        SecondaryButton(
          label: 'Restart',
          icon: Icons.replay_rounded,
          onPressed: onRestart,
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
