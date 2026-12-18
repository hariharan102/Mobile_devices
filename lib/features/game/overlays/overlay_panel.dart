import 'package:flutter/material.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';

/// Shared layout for the pause, win and fail overlays: a dimmed backdrop
/// with a centred card holding a headline, optional content and actions.
class OverlayPanel extends StatelessWidget {
  const OverlayPanel({
    super.key,
    required this.title,
    required this.actions,
    this.titleColor = AppColors.ink,
    this.message,
    this.content,
    this.alignment = Alignment.center,
  });

  final String title;
  final Color titleColor;

  /// Optional short line under the headline.
  final String? message;

  /// Optional content between the headline and the actions, e.g. stats.
  final Widget? content;

  /// Buttons, top to bottom.
  final List<Widget> actions;

  /// Where the card sits. Bottom keeps the middle of the game visible, e.g.
  /// for the playtester's stuck marker.
  final Alignment alignment;

  /// Opacity of the backdrop that dims the game behind the card.
  static const double scrimOpacity = 0.35;

  /// Widest the card grows on large screens.
  static const double maxCardWidth = 380;

  /// Widest the side-by-side card grows on short (landscape) screens.
  static const double maxWideCardWidth = 680;

  /// Width of the button column in the side-by-side card.
  static const double wideActionsWidth = 260;

  static const Duration _enterDuration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.ink.withValues(alpha: scrimOpacity),
      child: SafeArea(
        child: Align(
          alignment: alignment,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.9, end: 1),
              duration: _enterDuration,
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: context.isShort && actions.isNotEmpty
                  ? _wideCard()
                  : _card(),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration get _decoration => BoxDecoration(
    color: AppColors.card,
    borderRadius: AppRadius.large,
    border: AppTheme.cardBorder,
    boxShadow: AppTheme.softShadow,
  );

  /// Headline, message and content, centred.
  List<Widget> _text() => [
    Text(
      title,
      style: AppText.display.copyWith(color: titleColor),
      textAlign: TextAlign.center,
    ),
    if (message != null) ...[
      const SizedBox(height: AppSpacing.sm),
      Text(
        message!,
        style: AppText.body.copyWith(color: AppColors.inkSoft),
        textAlign: TextAlign.center,
      ),
    ],
    if (content != null) ...[const SizedBox(height: AppSpacing.xl), content!],
  ];

  List<Widget> _actionList() => [
    for (var i = 0; i < actions.length; i++) ...[
      if (i > 0) const SizedBox(height: AppSpacing.md),
      actions[i],
    ],
  ];

  /// Portrait: everything stacked in one narrow card.
  Widget _card() {
    return Container(
      constraints: const BoxConstraints(maxWidth: maxCardWidth),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: _decoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._text(),
          if (actions.isNotEmpty) const SizedBox(height: AppSpacing.xl),
          ..._actionList(),
        ],
      ),
    );
  }

  /// Landscape: the text on the left and the buttons on the right, so the
  /// card stays short enough to fit without scrolling.
  Widget _wideCard() {
    return Container(
      constraints: const BoxConstraints(maxWidth: maxWideCardWidth),
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: _decoration,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _text(),
            ),
          ),
          const SizedBox(width: AppSpacing.xl),
          SizedBox(
            width: wideActionsWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _actionList(),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row of [OverlayStat]s sharing the card's width equally. A value that
/// does not fit its share is scaled down instead of overflowing.
class OverlayStats extends StatelessWidget {
  const OverlayStats({super.key, required this.stats});

  final List<OverlayStat> stats;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final stat in stats)
          Expanded(
            child: FittedBox(fit: BoxFit.scaleDown, child: stat),
          ),
      ],
    );
  }
}

/// A big number with a caption label, used for results in overlays.
class OverlayStat extends StatelessWidget {
  const OverlayStat({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: AppText.display),
        Text(label, style: AppText.caption),
      ],
    );
  }
}
