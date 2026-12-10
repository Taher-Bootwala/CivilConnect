// CivilConnect Primary & Secondary Action Buttons

import 'package:flutter/material.dart';
import '../../core/civilconnect_tokens.dart';
import 'civilconnect_animated_pressable.dart';

class CivilConnectPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool showArrow;
  final IconData? leadingIcon;
  final double height;
  final double? borderRadius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? arrowColor;

  const CivilConnectPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.showArrow = false,
    this.leadingIcon,
    this.height = 54,
    this.borderRadius,
    this.backgroundColor,
    this.foregroundColor,
    this.arrowColor,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? CivilConnectColors.carbonBlack;
    final fg = foregroundColor ?? CivilConnectColors.pureWhite;
    final trailColor = arrowColor ?? CivilConnectColors.signatureYellow;
    final isEnabled = onPressed != null && !isLoading;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: label,
      child: CivilConnectAnimatedPressable(
        enabled: isEnabled,
        onTap: isEnabled ? onPressed : null,
        child: AnimatedContainer(
          duration: CivilConnectMotion.effectiveDuration(
            context,
            CivilConnectDurations.buttonRelease,
          ),
          width: double.infinity,
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: isEnabled ? bg : bg.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(
              borderRadius ?? CivilConnectRadius.authButton,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: fg == CivilConnectColors.pureWhite
                        ? CivilConnectColors.signatureYellow
                        : fg,
                  ),
                )
              else ...[
                if (leadingIcon != null) ...[
                  Icon(leadingIcon, size: 19, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: CivilConnectTypography.authButton(color: fg),
                    ),
                  ),
                ),
                if (showArrow) ...[
                  const SizedBox(width: 10),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: trailColor,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CivilConnectSecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? leadingIcon;
  final double height;
  final double? borderRadius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;

  const CivilConnectSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.leadingIcon,
    this.height = 54,
    this.borderRadius,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? CivilConnectColors.signatureYellow;
    final fg = foregroundColor ?? CivilConnectColors.authPrimaryText;
    final isEnabled = onPressed != null && !isLoading;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: label,
      child: CivilConnectAnimatedPressable(
        enabled: isEnabled,
        onTap: isEnabled ? onPressed : null,
        child: AnimatedContainer(
          duration: CivilConnectMotion.effectiveDuration(
            context,
            CivilConnectDurations.buttonRelease,
          ),
          width: double.infinity,
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: isEnabled ? bg : bg.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(
              borderRadius ?? CivilConnectRadius.authButton,
            ),
            border: borderColor != null
                ? Border.all(color: borderColor!, width: 1.0)
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: fg,
                  ),
                )
              else ...[
                if (leadingIcon != null) ...[
                  Icon(leadingIcon, size: 19, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: CivilConnectTypography.authButton(color: fg),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
