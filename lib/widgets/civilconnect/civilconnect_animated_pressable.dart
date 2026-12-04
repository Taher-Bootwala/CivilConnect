// CivilConnect Animated Pressable Micro-Interaction
// Scale 1.0 -> 0.96 on press (120 ms), spring back (180 ms), light haptic feedback.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/civilconnect_tokens.dart';

class CivilConnectAnimatedPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;
  final double pressedScale;
  final bool enableHaptics;

  const CivilConnectAnimatedPressable({
    super.key,
    required this.child,
    this.onTap,
    this.enabled = true,
    this.pressedScale = 0.96,
    this.enableHaptics = true,
  });

  @override
  State<CivilConnectAnimatedPressable> createState() =>
      _CivilConnectAnimatedPressableState();
}

class _CivilConnectAnimatedPressableState
    extends State<CivilConnectAnimatedPressable> {
  bool _isPressed = false;

  void _setPressed(bool pressed) {
    if (!widget.enabled || widget.onTap == null) return;
    if (_isPressed != pressed) {
      setState(() => _isPressed = pressed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isInteractive = widget.enabled && widget.onTap != null;
    final reduceMotion = CivilConnectMotion.reduceMotion(context);
    final duration = reduceMotion
        ? Duration.zero
        : (_isPressed
            ? CivilConnectDurations.buttonPress
            : CivilConnectDurations.buttonRelease);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: isInteractive ? (_) => _setPressed(true) : null,
      onTapUp: isInteractive ? (_) => _setPressed(false) : null,
      onTapCancel: isInteractive ? () => _setPressed(false) : null,
      onTap: isInteractive
          ? () {
              if (widget.enableHaptics) {
                HapticFeedback.lightImpact();
              }
              widget.onTap?.call();
            }
          : null,
      child: AnimatedScale(
        scale: (_isPressed && !reduceMotion) ? widget.pressedScale : 1.0,
        duration: duration,
        curve: _isPressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}
