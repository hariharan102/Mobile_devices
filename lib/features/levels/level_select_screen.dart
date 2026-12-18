import 'package:flutter/cupertino.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/level_repository.dart';
import '../../data/session_progress.dart';
import '../../models/level.dart';
import '../game/game_screen.dart';
import 'level_card.dart';

/// Grid of the bundled levels with drawn previews and session stats.
class LevelSelectScreen extends StatefulWidget {
  const LevelSelectScreen({super.key, required this.repository});

  final LevelRepository repository;

  @override
  State<LevelSelectScreen> createState() => _LevelSelectScreenState();
}

class _LevelSelectScreenState extends State<LevelSelectScreen> {
  late Future<List<Level>> _levels = widget.repository.loadAll();

  void _open(List<Level> levels, int index) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => GameScreen(levels: levels, index: index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppHeader(title: 'Levels'),
          Expanded(
            child: FutureBuilder<List<Level>>(
              future: _levels,
              builder: (context, snapshot) {
                if (snapshot.hasError) return _error(snapshot.error!);
                final levels = snapshot.data;
                if (levels == null) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                return ListenableBuilder(
                  listenable: SessionProgress.instance,
                  builder: (context, _) => _grid(levels),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Level> levels) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = Breakpoints.levelColumns(constraints.maxWidth);
        const gap = AppSpacing.lg;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < levels.length; i++)
                SizedBox(
                  width: width,
                  child: LevelCard(
                    level: levels[i],
                    number: i + 1,
                    result: SessionProgress.instance.resultFor(levels[i].id),
                    onTap: () => _open(levels, i),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _error(Object error) {
    final message = error is LevelFormatException ? error.message : '$error';
    return Center(
      child: AppCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Could not load levels',
              style: AppText.body.copyWith(color: AppColors.danger),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(message, style: AppText.caption, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Try again',
              onPressed: () =>
                  setState(() => _levels = widget.repository.loadAll()),
            ),
          ],
        ),
      ),
    );
  }
}
