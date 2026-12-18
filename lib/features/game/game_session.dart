import 'package:flutter/foundation.dart';

import 'game_config.dart';

/// The phase a single attempt at a level is in.
enum GameStatus { playing, paused, won, failed }

/// Why an attempt failed, so the fail overlay can give the right hint.
enum FailReason { fell, spikes }

/// Observable state of one attempt at a level: coins, clock and status.
///
/// The Flame game writes to it and the Flutter HUD and overlays listen to it.
/// A restart creates a brand new session, so nothing leaks between attempts.
class GameSession extends ChangeNotifier {
  GameSession({required this.totalCoins});

  /// Number of coins in the level.
  final int totalCoins;

  int _coinsCollected = 0;
  double _elapsedSeconds = 0;
  double _shownSeconds = 0;
  GameStatus _status = GameStatus.playing;

  int get coinsCollected => _coinsCollected;
  GameStatus get status => _status;

  /// Set by the game just before the status changes to failed.
  FailReason failReason = FailReason.fell;

  /// Elapsed play time, rounded down to the HUD step.
  Duration get elapsed =>
      Duration(milliseconds: (_shownSeconds * 1000).round());

  /// Advances the clock while playing. Listeners are only notified when the
  /// displayed value changes, not every frame.
  void tick(double dt) {
    if (_status != GameStatus.playing) return;
    _elapsedSeconds += dt;
    final step = GameConfig.hudTimeStep;
    final shown = (_elapsedSeconds / step).floor() * step;
    if (shown != _shownSeconds) {
      _shownSeconds = shown;
      notifyListeners();
    }
  }

  void collectCoin() {
    _coinsCollected++;
    notifyListeners();
  }

  void setStatus(GameStatus status) {
    if (_status == status) return;
    _status = status;
    if (status == GameStatus.won) _shownSeconds = _elapsedSeconds;
    notifyListeners();
  }
}
