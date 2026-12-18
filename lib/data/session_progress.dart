import 'package:flutter/foundation.dart';

/// Best result for one level during the current app session.
class LevelResult {
  const LevelResult({required this.bestTime, required this.bestCoins});

  /// Fastest completion time.
  final Duration bestTime;

  /// Most coins collected in a single completed run.
  final int bestCoins;
}

/// Keeps the best time and coin count per level, in memory only.
///
/// Phase 1 has no saving, so results reset when the app is closed. Screens
/// listen to this notifier to refresh their stats.
class SessionProgress extends ChangeNotifier {
  SessionProgress._();

  /// Single app-wide instance.
  static final SessionProgress instance = SessionProgress._();

  final Map<String, LevelResult> _results = {};

  /// Result for [levelId], or null if it has not been completed yet.
  LevelResult? resultFor(String levelId) => _results[levelId];

  /// Records a completed run and keeps the best values.
  void recordWin(String levelId, {required Duration time, required int coins}) {
    final previous = _results[levelId];
    _results[levelId] = LevelResult(
      bestTime: previous == null || time < previous.bestTime
          ? time
          : previous.bestTime,
      bestCoins: previous == null || coins > previous.bestCoins
          ? coins
          : previous.bestCoins,
    );
    notifyListeners();
  }
}
