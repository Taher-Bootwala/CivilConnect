// CivilConnect Compact Brand & Editorial Auth Header

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/civilconnect_tokens.dart';
import 'civilconnect_animated_pressable.dart';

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
          width: 30,
          height: 30,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'CivilConnect',
              maxLines: 1,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: CivilConnectColors.carbonBlack,
              ),
            ),
          ),
        ),
        if (darkAccent) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: CivilConnectColors.carbonBlack,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'PRO',
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: CivilConnectColors.signatureYellow,
              ),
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  if (showBackButton && onBack != null) ...[
                    Semantics(
                      button: true,
                      label: 'Go back',
                      child: CivilConnectAnimatedPressable(
                        onTap: onBack,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: CivilConnectColors.warmWhite,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: CivilConnectColors.borderColor,
                              width: 1.2,
                            ),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                            color: CivilConnectColors.carbonBlack,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: CivilConnectBrandRow(darkAccent: isProfessionalTheme),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 5,
              height: 36,
              margin: const EdgeInsets.only(top: 3, right: 12),
              decoration: BoxDecoration(
                color: CivilConnectColors.signatureYellow,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: CivilConnectColors.carbonBlack,
                  width: 1,
                ),
              ),
            ),
            Expanded(
              child: Text(
                heading,
                style: CivilConnectTypography.screenHeading(
                  color: CivilConnectColors.carbonBlack,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 17),
          child: Text(
            subtitle,
            style: CivilConnectTypography.body(
              color: CivilConnectColors.secondaryText,
              size: 14.5,
            ),
          ),
        ),
      ],
    );
  }
}
