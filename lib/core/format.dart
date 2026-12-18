/// Text formatting helpers shared by several screens.
abstract final class Format {
  /// Formats a play time as `12.3s` or, from a minute on, `1:05.2`.
  static String duration(Duration d) {
    final tenths = (d.inMilliseconds / 100).floor();
    final minutes = tenths ~/ 600;
    final seconds = (tenths % 600) / 10;
    if (minutes == 0) return '${seconds.toStringAsFixed(1)}s';
    return '$minutes:${seconds.toStringAsFixed(1).padLeft(4, '0')}';
  }
}
