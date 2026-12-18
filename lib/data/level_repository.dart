import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/level.dart';

/// Loads the levels bundled with the app from `assets/levels/`.
///
/// Every `.json` file in that folder is picked up automatically, sorted by
/// file name, so adding a level never needs a code change.
class LevelRepository {
  LevelRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// Asset folder that holds the bundled level files.
  static const String levelFolder = 'assets/levels/';

  List<Level>? _cache;

  /// Returns all bundled levels in file-name order.
  ///
  /// Throws a [LevelFormatException] if any file is invalid.
  Future<List<Level>> loadAll() async {
    final cached = _cache;
    if (cached != null) return cached;

    final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
    final paths =
        manifest
            .listAssets()
            .where((p) => p.startsWith(levelFolder) && p.endsWith('.json'))
            .toList()
          ..sort();

    final levels = <Level>[];
    for (final path in paths) {
      levels.add(await _load(path));
    }
    return _cache = List.unmodifiable(levels);
  }

  Future<Level> _load(String path) async {
    final source = await _bundle.loadString(path);
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (e) {
      throw LevelFormatException('$path is not valid JSON: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw LevelFormatException('$path must contain a JSON object');
    }
    return Level.fromJson(decoded);
  }
}
