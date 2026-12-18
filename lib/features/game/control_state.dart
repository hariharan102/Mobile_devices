/// Current state of the on-screen controls, written by the Flutter control
/// buttons and read by the player every frame.
class ControlState {
  bool left = false;
  bool right = false;

  /// Set when jump is pressed; the player consumes it.
  bool jumpPressed = false;

  /// -1 when moving left, 1 when moving right, 0 when idle or both held.
  int get direction => (right ? 1 : 0) - (left ? 1 : 0);

  void reset() {
    left = false;
    right = false;
    jumpPressed = false;
  }
}
