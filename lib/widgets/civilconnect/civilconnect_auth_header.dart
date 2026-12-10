// CivilConnect Minimalist Auth Header & Brand Mark

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/civilconnect_tokens.dart';

class CivilConnectBrandRow extends StatelessWidget {
  final bool darkAccent;

  const CivilConnectBrandRow({super.key, this.darkAccent = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/illustrations/civilconnect_mark.svg',
          width: 26,
          height: 26,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'CivilConnect',
              maxLines: 1,
              style: GoogleFonts.inter(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: CivilConnectColors.authPrimaryText,
              ),
            ),
          ),
        ),
        if (darkAccent) ...[
          const SizedBox(width: 8),
          Text(
            'Pro',
            style: CivilConnectTypography.authSupporting(
              color: CivilConnectColors.authSecondaryText,
              weight: FontWeight.w600,
              size: 12.5,
            ),
          ),
        ],
      ],
    );
  }
}

class CivilConnectAuthHeader extends StatelessWidget {
  final String heading;
  final String subtitle;
  final VoidCallback? onBack;
  final bool showBackButton;
  final bool isProfessionalTheme;
  final Widget? trailing;

  const CivilConnectAuthHeader({
    super.key,
    required this.heading,
    required this.subtitle,
    this.onBack,
    this.showBackButton = true,
    this.isProfessionalTheme = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 40,
          child: Row(
            children: [
              if (showBackButton && onBack != null) ...[
                Semantics(
                  button: true,
                  label: 'Go back',
                  child: IconButton(
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      size: 22,
                      color: CivilConnectColors.authPrimaryText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: CivilConnectBrandRow(darkAccent: isProfessionalTheme),
              ),
              ?trailing,
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          heading,
          style: CivilConnectTypography.authHeading(),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: CivilConnectTypography.authSubtitle(),
        ),
      ],
    );
  }
}
