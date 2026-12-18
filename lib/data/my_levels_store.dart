import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/level.dart';

/// The player's own scanned levels, saved as level JSON files in the app's
/// documents folder (one file per level), newest first.
///
/// The files use exactly the bundled level format, so a saved scan could be
/// dropped into `assets/levels/` and would load as a built-in level.
class MyLevelsStore extends ChangeNotifier {
  MyLevelsStore._();

  /// Single app-wide instance.
  static final MyLevelsStore instance = MyLevelsStore._();

  /// Sub-folder of the documents directory that holds the level files.
  static const String folderName = 'my_levels';

  List<Level> _levels = const [];
  Future<void>? _loading;

  /// Saved levels, newest first. Empty until [load] completes.
  List<Level> get levels => _levels;

  Future<Directory> _folder() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/$folderName');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  /// Reads the saved levels once; later calls reuse the first load.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final dir = await _folder();
    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
    final levels = <Level>[];
    for (final f in files) {
      try {
        levels.add(
          Level.fromJson(
            jsonDecode(await f.readAsString()) as Map<String, dynamic>,
          ),
        );
      } on Object catch (e) {
        // A damaged file must not hide the other levels.
        debugPrint('Skipping ${f.path}: $e');
      }
    }
    _levels = List.unmodifiable(levels);
    notifyListeners();
  }

  /// Name for the next saved level, e.g. "My level 3".
  String nextName() => 'My level ${_levels.length + 1}';

  /// Saves [level] and puts it first in the list.
  Future<void> save(Level level) async {
    await load();
    final dir = await _folder();
    await File(
      '${dir.path}/${level.id}.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(level.toJson()));
    _levels = List.unmodifiable([
      level,
      ..._levels.where((l) => l.id != level.id),
    ]);
    notifyListeners();
  }

  /// Deletes the saved level with [id].
  Future<void> delete(String id) async {
    final dir = await _folder();
    final file = File('${dir.path}/$id.json');
    if (file.existsSync()) await file.delete();
    _levels = List.unmodifiable(_levels.where((l) => l.id != id));
    notifyListeners();
  }
}
