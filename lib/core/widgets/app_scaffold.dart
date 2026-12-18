import 'package:flutter/material.dart';

import '../sketch/paper_grain.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Base page layout: paper background with subtle grain, safe area for the
/// notch and home indicator, and the default horizontal screen padding.
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.child, this.padded = true});

  final Widget child;

  /// Whether to apply the default horizontal screen padding.
  final bool padded;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        children: [
          const Positioned.fill(child: PaperGrain()),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: padded ? AppSpacing.screen : 0,
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
