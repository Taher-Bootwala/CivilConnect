// CivilConnect Full-Width Google Authentication Button (Offline SVG logo)

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/civilconnect_tokens.dart';
import 'civilconnect_animated_pressable.dart';

class CivilConnectGoogleButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isConnected;
  final String? connectedEmail;
  final String disconnectedLabel;
  final String? subtitle;

  const CivilConnectGoogleButton({
    super.key,
    required this.onPressed,
    this.isConnected = false,
    this.connectedEmail,
    this.disconnectedLabel = 'Continue with Google',
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.roleSelection,
    );

    return Semantics(
      button: true,
      label: isConnected
          ? 'Google account connected: ${connectedEmail ?? ''}. Tap to change'
          : disconnectedLabel,
      child: CivilConnectAnimatedPressable(
        onTap: onPressed,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isConnected
                ? CivilConnectColors.successSurface
                : CivilConnectColors.pureWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isConnected
                  ? CivilConnectColors.success
                  : CivilConnectColors.borderColor,
              width: isConnected ? 1.8 : 1.3,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: CivilConnectColors.warmWhite,
                  borderRadius:
                      BorderRadius.circular(CivilConnectRadius.smallIcon),
                ),
                child: SvgPicture.asset(
                  'assets/illustrations/google_g_logo.svg',
                  width: 22,
                  height: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isConnected
                          ? 'Google Account Connected'
                          : disconnectedLabel,
                      style: CivilConnectTypography.button(
                        color: isConnected
                            ? CivilConnectColors.success
                            : CivilConnectColors.carbonBlack,
                        size: 15,
                      ),
                    ),
                    if (isConnected && (connectedEmail?.isNotEmpty ?? false)) ...[
                      const SizedBox(height: 2),
                      Text(
                        connectedEmail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CivilConnectTypography.supporting(
                          color: CivilConnectColors.carbonBlack
                              .withValues(alpha: 0.72),
                          size: 12,
                        ),
                      ),
                    ] else if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CivilConnectTypography.supporting(size: 12),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isConnected)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.pureWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: CivilConnectColors.success),
                  ),
                  child: Text(
                    'Change',
                    style: CivilConnectTypography.supporting(
                      color: CivilConnectColors.success,
                      weight: FontWeight.w700,
                      size: 12,
                    ),
                  ),
                )
              else
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: CivilConnectColors.carbonBlack,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
