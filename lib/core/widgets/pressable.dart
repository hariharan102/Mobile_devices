import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Wraps a child with the shared tap behaviour of SketchQuest buttons:
/// a light press-scale animation (0.96) and iOS haptic feedback on tap.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap});

  /// The visual content of the button.
  final Widget child;

  /// Called on tap. When null the child is shown without press feedback.
  final VoidCallback? onTap;

  /// Scale applied while the finger is down.
  static const double pressedScale = 0.96;

  /// Duration of the press-scale animation.
  static const Duration duration = Duration(milliseconds: 90);

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _pressed ? Pressable.pressedScale : 1,
        duration: Pressable.duration,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
