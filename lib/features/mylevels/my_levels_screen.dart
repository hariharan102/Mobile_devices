import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/my_levels_store.dart';
import '../../data/session_progress.dart';
import '../../models/level.dart';
import '../game/game_screen.dart';
import '../levels/level_card.dart';
import '../playtest/playtester.dart';
import '../scan/photo_source.dart';
import '../scan/scan_screen.dart';
import 'empty_levels_illustration.dart';

/// The player's own scanned levels, and the way to scan a new one.
class MyLevelsScreen extends StatefulWidget {
  const MyLevelsScreen({super.key});

  @override
  State<MyLevelsScreen> createState() => _MyLevelsScreenState();
}

class _MyLevelsScreenState extends State<MyLevelsScreen> {
  final _store = MyLevelsStore.instance;

  @override
  void initState() {
    super.initState();
    _store.load();
  }

  Future<void> _scan() async {
    final photo = await PhotoSource.pick(context);
    if (photo == null || !mounted) return;
    await Navigator.of(
      context,
    ).push(CupertinoPageRoute<void>(builder: (_) => ScanScreen(photo: photo)));
  }

  void _open(List<Level> levels, int index) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => GameScreen(levels: levels, index: index),
      ),
    );
  }

  Future<void> _confirmDelete(Level level) async {
    final delete = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text('Delete ${level.name}?'),
        content: const Text('The level is removed from this phone.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (delete != true) return;
    PlaytestCache.instance.forget(level.id);
    await _store.delete(level.id);
  }

  /// Width of the scan button when it sits in the header (landscape).
  static const double headerButtonWidth = 260;

  @override
  Widget build(BuildContext context) {
    final landscape = context.isLandscape;
    final scan = PrimaryButton(
      label: 'New level',
      icon: Icons.add_rounded,
      onPressed: _scan,
    );
    return AppScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // In landscape the scan button moves into the header, so the
          // grid keeps the little height there is.
          AppHeader(
            title: 'My levels',
            trailing: landscape
                ? SizedBox(width: headerButtonWidth, child: scan)
                : null,
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([_store, SessionProgress.instance]),
              builder: (context, _) =>
                  _store.levels.isEmpty ? const _Empty() : _grid(_store.levels),
            ),
          ),
          if (!landscape) ...[
            const SizedBox(height: AppSpacing.md),
            scan,
            const SizedBox(height: AppSpacing.lg),
          ],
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hold a level to delete it.', style: AppText.caption),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < levels.length; i++)
                    SizedBox(
                      width: width,
                      child: GestureDetector(
                        onLongPress: () => _confirmDelete(levels[i]),
                        child: LevelCard(
                          level: levels[i],
                          number: i + 1,
                          result: SessionProgress.instance.resultFor(
                            levels[i].id,
                          ),
                          onTap: () => _open(levels, i),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: context.isLandscape
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          'No levels yet. Draw one on paper and scan it, or make it here.',
          style: AppText.body,
          textAlign: context.isLandscape ? TextAlign.start : TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'See How to Draw for the symbols.',
          style: AppText.caption.copyWith(color: AppColors.inkSoft),
          textAlign: context.isLandscape ? TextAlign.start : TextAlign.center,
        ),
      ],
    );
    if (context.isLandscape) {
      return Center(
        child: SingleChildScrollView(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const EmptyLevelsIllustration(),
              const SizedBox(width: AppSpacing.xl),
              Flexible(child: text),
            ],
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: Column(
          children: [
            const EmptyLevelsIllustration(),
            const SizedBox(height: AppSpacing.xl),
            text,
          ],
        ),
      ),
    );
  }
}
