// CivilConnect Outlined Google Authentication Button (Offline SVG logo)

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/civilconnect_tokens.dart';
import 'civilconnect_animated_pressable.dart';

class CivilConnectGoogleButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isConnected;
  final bool isLoading;
  final String? connectedEmail;
  final String disconnectedLabel;
  final String? subtitle;

  const CivilConnectGoogleButton({
    super.key,
    required this.onPressed,
    this.isConnected = false,
    this.isLoading = false,
    this.connectedEmail,
    this.disconnectedLabel = 'Continue with Google',
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.buttonRelease,
    );

    final String label = isConnected
        ? (connectedEmail?.isNotEmpty == true
            ? connectedEmail!
            : 'Google account connected')
        : disconnectedLabel;

    return Semantics(
      button: true,
      label: isConnected
          ? 'Google account connected: ${connectedEmail ?? ''}. Tap to change'
          : disconnectedLabel,
      child: CivilConnectAnimatedPressable(
        enabled: !isLoading,
        onTap: isLoading ? null : onPressed,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          width: double.infinity,
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: isConnected
                ? CivilConnectColors.successSurface
                : CivilConnectColors.authBackground,
            borderRadius: BorderRadius.circular(CivilConnectRadius.authButton),
            border: Border.all(
              color: isConnected
                  ? CivilConnectColors.success
                  : CivilConnectColors.authBorder,
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.0,
                    color: CivilConnectColors.authPrimaryText,
                  ),
                )
              else
                SvgPicture.asset(
                  'assets/illustrations/google_g_logo.svg',
                  width: 20,
                  height: 20,
                ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CivilConnectTypography.authButton(
                    color: isConnected
                        ? CivilConnectColors.success
                        : CivilConnectColors.authPrimaryText,
                    size: 14.5,
                  ),
                ),
              ),
              if (isConnected) ...[
                const SizedBox(width: 8),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: CivilConnectColors.success,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
