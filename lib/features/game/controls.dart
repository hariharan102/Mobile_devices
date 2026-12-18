import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pressable.dart';
import 'control_state.dart';
import 'game_config.dart';

/// On-screen touch controls: left and right on the left side, jump on the
/// right side. Buttons are held, and several can be pressed at once.
///
/// In landscape the game screen places [MoveControls] and [JumpControl]
/// itself, on either side of the game.
class GameControls extends StatelessWidget {
  const GameControls({super.key, required this.controls});

  final ControlState controls;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        MoveControls(controls: controls),
        const Spacer(),
        JumpControl(controls: controls),
      ],
    );
  }
}

/// The left and right buttons, side by side.
class MoveControls extends StatelessWidget {
  const MoveControls({super.key, required this.controls});

  final ControlState controls;

  /// Width of the pair, for laying out the landscape side panel.
  static const double width = GameConfig.moveButtonSize * 2 + AppSpacing.lg;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _HoldButton(
          icon: Icons.arrow_back_rounded,
          label: 'Move left',
          size: GameConfig.moveButtonSize,
          onChanged: (down) => controls.left = down,
        ),
        const SizedBox(width: AppSpacing.lg),
        _HoldButton(
          icon: Icons.arrow_forward_rounded,
          label: 'Move right',
          size: GameConfig.moveButtonSize,
          onChanged: (down) => controls.right = down,
        ),
      ],
    );
  }
}

/// The jump button.
class JumpControl extends StatelessWidget {
  const JumpControl({super.key, required this.controls});

  final ControlState controls;

  @override
  Widget build(BuildContext context) {
    return _HoldButton(
      icon: Icons.arrow_upward_rounded,
      label: 'Jump',
      size: GameConfig.jumpButtonSize,
      filled: true,
      onChanged: (down) {
        if (down) controls.jumpPressed = true;
      },
    );
  }
}

/// A circular button that reports when it is pressed and released, with
/// press scale and haptic feedback. Supports multi-touch.
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    required this.icon,
    required this.label,
    required this.size,
    required this.onChanged,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final double size;
  final ValueChanged<bool> onChanged;

  /// Filled primary style (jump) instead of the outlined style (move).
  final bool filled;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  final Set<int> _pointers = {};

  bool get _pressed => _pointers.isNotEmpty;

  void _down(PointerDownEvent event) {
    final wasPressed = _pressed;
    setState(() => _pointers.add(event.pointer));
    if (!wasPressed) {
      HapticFeedback.selectionClick();
      widget.onChanged(true);
    }
  }

  void _up(PointerEvent event) {
    setState(() => _pointers.remove(event.pointer));
    if (!_pressed) widget.onChanged(false);
  }

  @override
  Widget build(BuildContext context) {
    final fill = widget.filled
        ? AppColors.primary
        : (_pressed ? AppColors.line : AppColors.card);
    final iconColor = widget.filled ? AppColors.card : AppColors.ink;
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: AnimatedScale(
          scale: _pressed ? Pressable.pressedScale : 1,
          duration: Pressable.duration,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: AppRadius.full,
              border: widget.filled ? null : AppTheme.cardBorder,
              boxShadow: AppTheme.softShadow,
            ),
            child: Icon(
              widget.icon,
              color: iconColor,
              size: GameConfig.controlIconSize,
            ),
          ),
        ),
      ),
    );
  }
}
