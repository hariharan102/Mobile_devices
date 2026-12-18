import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'data/level_repository.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Orientation is not set here: Info.plist allows portrait and both
  // landscape directions, and iOS rotates the app with the phone like any
  // other app. (Asking for orientations from Dart at launch sends iOS a
  // geometry request, which is only needed to force one orientation.)
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
  runApp(SketchQuestApp(repository: LevelRepository()));
}

/// Root widget: applies the SketchQuest theme and opens the home screen.
class SketchQuestApp extends StatelessWidget {
  const SketchQuestApp({super.key, required this.repository});

  final LevelRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SketchQuest',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: HomeScreen(repository: repository),
    );
  }
}
