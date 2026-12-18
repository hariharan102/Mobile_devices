import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/secondary_button.dart';
import '../draw/draw_screen.dart';

/// Where a new level's drawing comes from.
enum _Choice { camera, gallery, draw }

/// Asks whether to take a new photo, pick one from the library or make the
/// level on the phone. Returns the one photo's bytes, or null if the player
/// cancelled or made the level in the editor (which handles it itself).
/// One level is always made from exactly one photo.
abstract final class PhotoSource {
  /// Longest side requested from the picker. Plenty for detection, and it
  /// makes iOS hand back a JPEG even for HEIC photos.
  static const double maxSide = 2000;

  static final ImagePicker _picker = ImagePicker();

  static Future<Uint8List?> pick(BuildContext context) async {
    final hasCamera = _picker.supportsImageSource(ImageSource.camera);
    final choice = await showModalBottomSheet<_Choice>(
      context: context,
      // Lets the sheet be as tall as its content in landscape.
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.rLarge),
        ),
      ),
      builder: (context) => _SourceSheet(hasCamera: hasCamera),
    );
    if (choice == null || !context.mounted) return null;
    if (choice == _Choice.draw) {
      // The editor opens the scan result itself, so going back from there
      // returns to the layout.
      await Navigator.of(context)
          .push<void>(CupertinoPageRoute(builder: (_) => const DrawScreen()));
      return null;
    }
    final source = choice == _Choice.camera
        ? ImageSource.camera
        : ImageSource.gallery;
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: maxSide,
        maxHeight: maxSide,
        imageQuality: 90,
        requestFullMetadata: false,
      );
      return await file?.readAsBytes();
    } on PlatformException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              source == ImageSource.camera
                  ? 'The camera is not available. Choose a photo instead.'
                  : 'Could not open your photos (${e.code}).',
            ),
          ),
        );
      }
      return null;
    }
  }
}

class _SourceSheet extends StatelessWidget {
  const _SourceSheet({required this.hasCamera});

  final bool hasCamera;

  @override
  Widget build(BuildContext context) {
    final buttons = [
      PrimaryButton(
        label: hasCamera ? 'Take a photo' : 'Take a photo (no camera)',
        icon: Icons.photo_camera_outlined,
        onPressed: hasCamera
            ? () => Navigator.of(context).pop(_Choice.camera)
            : null,
      ),
      SecondaryButton(
        label: 'Choose from photos',
        icon: Icons.photo_library_outlined,
        onPressed: () => Navigator.of(context).pop(_Choice.gallery),
      ),
      SecondaryButton(
        label: 'Make it on the phone',
        icon: Icons.dashboard_customize_outlined,
        onPressed: () => Navigator.of(context).pop(_Choice.draw),
      ),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screen),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New level', style: AppText.display),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Photograph a drawing on paper (flat, in good light, the whole '
              'sheet in the photo), or place the shapes right here.',
              style: AppText.caption,
            ),
            SizedBox(height: context.isShort ? AppSpacing.lg : AppSpacing.xl),
            // Side by side in landscape, where there is little height.
            if (context.isLandscape)
              Row(
                children: [
                  for (final (i, b) in buttons.indexed) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.md),
                    Expanded(child: b),
                  ],
                ],
              )
            else
              for (final (i, b) in buttons.indexed) ...[
                if (i > 0) const SizedBox(height: AppSpacing.md),
                b,
              ],
          ],
        ),
      ),
    );
  }
}
