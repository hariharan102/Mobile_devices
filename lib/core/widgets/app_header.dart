import 'package:flutter/material.dart';

import '../layout/responsive.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text.dart';
import 'round_icon_button.dart';

/// Screen header with a circular back button, a display-style title and an
/// optional [trailing] action. Tighter on short (landscape) screens.
class AppHeader extends StatelessWidget {
  const AppHeader({super.key, required this.title, this.trailing});

  final String title;

  /// Shown at the right end, e.g. a screen's main button in landscape.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: context.isShort ? AppSpacing.sm : AppSpacing.lg,
      ),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.arrow_back_rounded,
            semanticLabel: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Text(
              title,
              style: AppText.display,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.lg),
            trailing!,
          ],
        ],
      ),
    );
  }
}
