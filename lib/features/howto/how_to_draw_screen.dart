import 'package:flutter/material.dart';

import '../../core/layout/responsive.dart';
import '../../core/sketch/symbol_icon.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/app_scaffold.dart';

/// Static legend of the drawing symbols and the rules for drawing a level
/// that the app can read.
class HowToDrawScreen extends StatelessWidget {
  const HowToDrawScreen({super.key});

  /// Size of the drawn symbol in each legend row.
  static const double symbolSize = 56;

  static const _legend = [
    (
      SketchSymbol.line,
      'Line = platform',
      'A long line to land on. Jump up through it from below.',
    ),
    (SketchSymbol.circle, 'Circle = coin', 'Collect as many as you can.'),
    (
      SketchSymbol.triangle,
      'Triangle = start',
      'Exactly one: where your hero appears.',
    ),
    (SketchSymbol.x, 'X = goal', 'Exactly one: touch it to finish.'),
    (SketchSymbol.zigzag, 'Zigzag = spikes', 'Jump over them, they hurt.'),
    (SketchSymbol.square, 'Square = box', 'A solid crate to jump on.'),
    (
      SketchSymbol.divider,
      'Line across the page = continue',
      'The part below joins on after the end of the part above.',
    ),
  ];

  static const _rules = [
    (
      Icons.format_list_numbered_rounded,
      'Up to 5 platforms',
      'Long lines only, on one or more rows. Short dashes do not count.',
    ),
    (Icons.edit_rounded, 'Black marker', 'Thick, dark lines read best.'),
    (
      Icons.description_outlined,
      'White paper',
      'Plain paper, no lines or grid.',
    ),
    (Icons.wb_sunny_outlined, 'Good light', 'Even light without shadows.'),
    (
      Icons.horizontal_rule_rounded,
      'Draw on the lines',
      'Coins, spikes, boxes and the X can sit right on a platform.',
    ),
    (
      Icons.radio_button_unchecked_rounded,
      'Close your shapes',
      'Circles, triangles and squares read best with closed outlines.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final intro = Text(
      'Draw a level with six simple symbols.',
      style: AppText.body.copyWith(color: AppColors.inkSoft),
    );
    final legend = [
      for (final (symbol, title, hint) in _legend) ...[
        _LegendRow(symbol: symbol, title: title, hint: hint),
        const SizedBox(height: AppSpacing.md),
      ],
    ];
    final rules = [
      Text('Drawing rules', style: AppText.body),
      const SizedBox(height: AppSpacing.md),
      AppCard(
        child: Column(
          children: [
            for (var i = 0; i < _rules.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.lg),
              _RuleRow(
                icon: _rules[i].$1,
                title: _rules[i].$2,
                hint: _rules[i].$3,
              ),
            ],
          ],
        ),
      ),
    ];

    return AppScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppHeader(title: 'How to draw'),
          Expanded(
            child: context.isLandscape
                // Symbols on the left, rules on the right.
                ? SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              intro,
                              const SizedBox(height: AppSpacing.lg),
                              ...legend,
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xl),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: rules,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                    children: [
                      intro,
                      const SizedBox(height: AppSpacing.lg),
                      ...legend,
                      const SizedBox(height: AppSpacing.lg),
                      ...rules,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.symbol,
    required this.title,
    required this.hint,
  });

  final SketchSymbol symbol;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: AppColors.paper,
              borderRadius: AppRadius.small,
            ),
            child: SymbolIcon(symbol, size: HowToDrawScreen.symbolSize),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: _TitleAndHint(title: title, hint: hint),
          ),
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.icon, required this.title, required this.hint});

  final IconData icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: _TitleAndHint(title: title, hint: hint),
        ),
      ],
    );
  }
}

class _TitleAndHint extends StatelessWidget {
  const _TitleAndHint({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.body),
        Text(hint, style: AppText.caption),
      ],
    );
  }
}
