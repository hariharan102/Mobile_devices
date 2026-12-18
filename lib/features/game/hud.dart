import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/sketch/sketch_symbols.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/round_icon_button.dart';
import 'game_config.dart';
import 'game_session.dart';

/// Heads-up display above the game: coins collected out of the total, the
/// elapsed time, and the pause button.
class Hud extends StatelessWidget {
  const Hud({
    super.key,
    required this.session,
    required this.onPause,
    this.pauseIcon = Icons.pause_rounded,
    this.vertical = false,
  });

  final GameSession session;
  final VoidCallback onPause;

  /// Pause while the player plays; close while the bot plays.
  final IconData pauseIcon;

  /// Landscape: the chips stacked in the side panel, without the pause
  /// button, which the game screen puts on the other side.
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final coins = _HudChip(
          label: 'Coins',
          value: '${session.coinsCollected} / ${session.totalCoins}',
          leading: const _HudCoin(),
        );
        final time = _HudChip(
          label: 'Time',
          value: Format.duration(session.elapsed),
        );
        if (vertical) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              coins,
              const SizedBox(height: AppSpacing.sm),
              time,
            ],
          );
        }
        return Row(
          children: [
            coins,
            const SizedBox(width: AppSpacing.sm),
            time,
            const Spacer(),
            PauseButton(icon: pauseIcon, onPressed: onPause),
          ],
        );
      },
    );
  }
}

/// Pause while the player plays; close while the bot plays.
class PauseButton extends StatelessWidget {
  const PauseButton({super.key, required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return RoundIconButton(
      icon: icon,
      semanticLabel: icon == Icons.pause_rounded ? 'Pause' : 'Close',
      onPressed: onPressed,
    );
  }
}

class _HudChip extends StatelessWidget {
  const _HudChip({required this.label, required this.value, this.leading});

  final String label;
  final String value;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: AppTheme.cardDecoration().copyWith(
          borderRadius: AppRadius.small,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: AppSpacing.sm),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.caption),
                Text(value, style: AppText.body),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HudCoin extends StatelessWidget {
  const _HudCoin();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(GameConfig.hudCoinSize),
      painter: _CoinPainter(),
    );
  }
}

class _CoinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    SketchSymbols.drawCoin(
      canvas,
      size.center(Offset.zero),
      size.shortestSide / 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
