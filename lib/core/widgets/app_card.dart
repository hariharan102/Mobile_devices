import 'package:flutter/widgets.dart';

import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';

/// White card with the marker-style 2px ink border and medium radius.
///
/// When [onTap] is given the card gets the shared press feedback.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.shadow = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Whether to apply the single soft shadow token.
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: AppTheme.cardDecoration(shadow: shadow),
      child: child,
    );
    return onTap == null ? card : Pressable(onTap: onTap, child: card);
  }
}
