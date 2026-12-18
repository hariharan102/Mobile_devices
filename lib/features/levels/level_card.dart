import 'package:flutter/widgets.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/app_card.dart';
import '../../data/session_progress.dart';
import '../../models/level.dart';
import 'level_preview_painter.dart';

/// A tile in the level grid: a drawn preview of the level, its name and,
/// once completed this session, the best time and coins.
class LevelCard extends StatelessWidget {
  const LevelCard({
    super.key,
    required this.level,
    required this.number,
    required this.result,
    required this.onTap,
  });

  final Level level;

  /// 1-based position shown as "Level n".
  final int number;

  /// Best result this session, or null if not completed yet.
  final LevelResult? result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Level $number, ${level.name}. ${_statsText()}',
      excludeSemantics: true,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: const BoxDecoration(
                color: AppColors.paper,
                borderRadius: AppRadius.small,
              ),
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: AspectRatio(
                aspectRatio: level.world.width / level.world.height,
                child: CustomPaint(painter: LevelPreviewPainter(level)),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Level $number', style: AppText.caption),
            Text(
              level.name,
              style: AppText.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _statsText(),
              style: AppText.caption.copyWith(
                color: result == null ? AppColors.inkSoft : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _statsText() {
    final r = result;
    if (r == null) return 'Not played yet';
    return 'Best ${Format.duration(r.bestTime)} · '
        '${r.bestCoins}/${level.coins.length} coins';
  }
}
