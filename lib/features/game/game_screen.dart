import 'package:flame/game.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/secondary_button.dart';
import '../../data/session_progress.dart';
import '../../models/level.dart';
import '../playtest/playtester.dart';
import 'controls.dart';
import 'game_config.dart';
import 'game_session.dart';
import 'hud.dart';
import 'overlays/bot_overlays.dart';
import 'overlays/fail_overlay.dart';
import 'overlays/pause_overlay.dart';
import 'overlays/win_overlay.dart';
import 'sketch_game.dart';

/// Who is in control of the current attempt.
enum _Phase {
  /// The playtester is still searching for a way through.
  checking,

  /// The bot is showing its winning run.
  bot,

  /// The bot finished and is waiting for the player to take over.
  botDone,

  /// The bot could not finish the level; the stuck spot is marked.
  broken,

  /// The player is playing.
  player,
}

/// Gameplay screen: HUD on top, the Flame game in the middle, touch
/// controls at the bottom, and the overlays on top.
///
/// The bot plays first: before the player's first attempt, the playtester
/// checks the level and plays its winning run, then hands over. If it
/// cannot finish, the screen says so and marks where it got stuck.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.levels,
    required this.index,
    this.botFirst = true,
  });

  /// All playable levels, so the win overlay can offer the next one.
  final List<Level> levels;

  /// Index of the level to play in [levels].
  final int index;

  /// Whether the playtester bot plays the level before the player.
  final bool botFirst;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late GameSession _session;
  late SketchGame _game;
  GameStatus _status = GameStatus.playing;
  late _Phase _phase;
  PlaytestResult? _playtest;

  Level get _level => widget.levels[widget.index];
  bool get _hasNext => widget.index + 1 < widget.levels.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _phase = widget.botFirst ? _Phase.checking : _Phase.player;
    _startAttempt();
    PlaytestCache.instance.resultFor(_level).then(_onPlaytest);
  }

  void _onPlaytest(PlaytestResult result) {
    if (!mounted) return;
    setState(() {
      _playtest = result;
      if (_phase != _Phase.checking) {
        // The player is already playing: only add the stuck marker.
        if (!result.solvable && _phase == _Phase.player) _replaceAttempt();
        return;
      }
      _phase = result.solvable ? _Phase.bot : _Phase.broken;
      _replaceAttempt();
    });
  }

  /// Builds a fresh session and game for the current phase, so a restart
  /// has no leftover state.
  void _startAttempt() {
    final result = _playtest;
    _session = GameSession(totalCoins: _level.coins.length)
      ..addListener(_onSessionChanged);
    _game = SketchGame(
      level: _level,
      session: _session,
      botInputs: _phase == _Phase.bot ? result?.inputs : null,
      stuckAt: result != null && !result.solvable ? result.closest : null,
      frozen: _phase == _Phase.checking || _phase == _Phase.broken,
    );
    _status = GameStatus.playing;
  }

  void _replaceAttempt() {
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    _startAttempt();
  }

  void _restart() => setState(_replaceAttempt);

  void _play() => setState(() {
    _phase = _Phase.player;
    _replaceAttempt();
  });

  void _watchBot() => setState(() {
    _phase = _Phase.bot;
    _replaceAttempt();
  });

  void _onSessionChanged() {
    if (_session.status == _status) return;
    if (_game.isBotRun) {
      if (_session.status == GameStatus.won) {
        setState(() {
          _status = _session.status;
          _phase = _Phase.botDone;
        });
      } else {
        setState(() => _status = _session.status);
      }
      return;
    }
    if (_session.status == GameStatus.won) {
      SessionProgress.instance.recordWin(
        _level.id,
        time: _session.elapsed,
        coins: _session.coinsCollected,
      );
    }
    setState(() => _status = _session.status);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _game.pause();
  }

  void _exitToLevels() => Navigator.of(context).pop();

  void _nextLevel() {
    Navigator.of(context).pushReplacement(
      CupertinoPageRoute<void>(
        builder: (_) => GameScreen(
          levels: widget.levels,
          index: widget.index + 1,
          botFirst: widget.botFirst,
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overlay = _buildOverlay();
    final playing = _phase == _Phase.player && _status == GameStatus.playing;
    return PopScope(
      canPop: !playing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _game.pause();
      },
      child: Stack(
        children: [
          context.isLandscape ? _landscape() : _portrait(),
          if (overlay != null)
            Positioned.fill(
              // Overlays sit outside the Scaffold, so they need their own
              // Material for correct text styling.
              child: Material(type: MaterialType.transparency, child: overlay),
            ),
        ],
      ),
    );
  }

  IconData get _pauseIcon =>
      _phase == _Phase.player ? Icons.pause_rounded : Icons.close_rounded;

  VoidCallback get _onPause =>
      _phase == _Phase.player ? _game.pause : _exitToLevels;

  /// HUD on top, the game in the middle, the controls at the bottom.
  Widget _portrait() {
    return AppScaffold(
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.sm),
          Hud(session: _session, onPause: _onPause, pauseIcon: _pauseIcon),
          const SizedBox(height: AppSpacing.md),
          Expanded(child: _gameFrame()),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: GameConfig.jumpButtonSize,
            child: _phase == _Phase.player
                ? GameControls(controls: _game.controls)
                : _BotBar(
                    checking: _phase == _Phase.checking,
                    onSkip: _phase == _Phase.bot ? _play : null,
                  ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }

  /// The game fills the middle. The left panel holds the coins and time
  /// above the move buttons (under the left thumb); the right panel holds
  /// pause above the jump button (under the right thumb).
  Widget _landscape() {
    final player = _phase == _Phase.player;
    return AppScaffold(
      padded: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            SizedBox(
              width: MoveControls.width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Hud(session: _session, onPause: _onPause, vertical: true),
                  const Spacer(),
                  if (player)
                    MoveControls(controls: _game.controls)
                  else
                    _BotStatus(checking: _phase == _Phase.checking),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: _gameFrame()),
            const SizedBox(width: AppSpacing.lg),
            SizedBox(
              width: GameConfig.jumpButtonSize,
              child: Column(
                children: [
                  PauseButton(icon: _pauseIcon, onPressed: _onPause),
                  const Spacer(),
                  if (player)
                    JumpControl(controls: _game.controls)
                  else if (_phase == _Phase.bot)
                    _SkipButton(onPressed: _play),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gameFrame() {
    return Container(
      foregroundDecoration: BoxDecoration(
        border: AppTheme.cardBorder,
        borderRadius: AppRadius.medium,
      ),
      child: ClipRRect(
        borderRadius: AppRadius.medium,
        // A global key keeps the running game when the device rotates and
        // the frame moves to a different layout.
        child: GameWidget(key: GlobalObjectKey(_game), game: _game),
      ),
    );
  }

  Widget? _buildOverlay() {
    final playtest = _playtest;
    switch (_phase) {
      case _Phase.checking:
        return const BotCheckingOverlay();
      case _Phase.broken:
        return BotStuckOverlay(onPlayAnyway: _play, onExit: _exitToLevels);
      case _Phase.botDone:
        return BotDoneOverlay(
          time: _session.elapsed,
          coins: _session.coinsCollected,
          totalCoins: _session.totalCoins,
          onPlay: _play,
          onWatchAgain: _watchBot,
          onExit: _exitToLevels,
        );
      case _Phase.bot:
        // A finished bot run moves to botDone; anything else means the
        // replay drifted, so let the player take over.
        if (_status == GameStatus.failed) {
          return BotStuckOverlay(onPlayAnyway: _play, onExit: _exitToLevels);
        }
        return null;
      case _Phase.player:
        break;
    }
    switch (_status) {
      case GameStatus.playing:
        return null;
      case GameStatus.paused:
        return PauseOverlay(
          onResume: _game.resume,
          onRestart: _restart,
          onExit: _exitToLevels,
        );
      case GameStatus.won:
        return WinOverlay(
          time: _session.elapsed,
          coins: _session.coinsCollected,
          totalCoins: _session.totalCoins,
          botTime: playtest != null && playtest.solvable
              ? playtest.runTime
              : null,
          onReplay: _restart,
          onNext: _hasNext ? _nextLevel : null,
          onExit: _exitToLevels,
        );
      case GameStatus.failed:
        return FailOverlay(
          reason: _session.failReason,
          onRetry: _restart,
          onWatchBot: playtest != null && playtest.solvable ? _watchBot : null,
          onExit: _exitToLevels,
        );
    }
  }
}

/// Replaces the touch controls while the bot is in charge: a status chip
/// and a button to skip straight to the player's turn.
class _BotBar extends StatelessWidget {
  const _BotBar({required this.checking, required this.onSkip});

  final bool checking;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            decoration: AppTheme.cardDecoration().copyWith(
              borderRadius: AppRadius.large,
            ),
            child: Row(
              children: [
                const Icon(Icons.smart_toy_outlined, color: AppColors.inkSoft),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    checking ? 'Bot is thinking…' : 'Bot plays first',
                    style: AppText.body,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (onSkip != null) ...[
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            width: 140,
            child: SecondaryButton(
              label: 'Skip',
              icon: Icons.skip_next_rounded,
              onPressed: onSkip,
            ),
          ),
        ],
      ],
    );
  }
}

/// The bot's status in the landscape side panel, in place of the move
/// buttons.
class _BotStatus extends StatelessWidget {
  const _BotStatus({required this.checking});

  final bool checking;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: AppTheme.cardDecoration().copyWith(
        borderRadius: AppRadius.large,
      ),
      child: Row(
        children: [
          const Icon(Icons.smart_toy_outlined, color: AppColors.inkSoft),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              checking ? 'Bot is thinking…' : 'Bot plays first',
              style: AppText.body,
            ),
          ),
        ],
      ),
    );
  }
}

/// Skip the bot's run, in the landscape side panel where the jump button
/// will be.
class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Skip the bot',
      excludeSemantics: true,
      child: Pressable(
        onTap: onPressed,
        child: Container(
          width: GameConfig.jumpButtonSize,
          height: GameConfig.jumpButtonSize,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: AppRadius.full,
            border: AppTheme.cardBorder,
            boxShadow: AppTheme.softShadow,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.skip_next_rounded, color: AppColors.ink),
              Text('Skip', style: AppText.caption),
            ],
          ),
        ),
      ),
    );
  }
}
