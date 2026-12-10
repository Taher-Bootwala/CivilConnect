// CivilConnect Centralized Design Tokens
// Refined Functional Minimalism for Auth & Preserved Brand Tokens

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Primary, Minimalist Auth, Secondary Expressive, and Semantic Palette
class CivilConnectColors {
  CivilConnectColors._();

  // Primary Brand & Neutral Palette
  static const Color signatureYellow = Color(0xFFFFD426);
  static const Color carbonBlack = Color(0xFF141414);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color warmWhite = Color(0xFFF5F4EF);
  static const Color lightNeutral = Color(0xFFEDEDE9);
  static const Color secondaryText = Color(0xFF707070);
  static const Color borderColor = Color(0xFFDEDEDE);

  // Refined Minimalist Auth Tokens
  static const Color authBackground = Color(0xFFFFFFFF);
  static const Color authPrimaryText = Color(0xFF171717);
  static const Color authSecondaryText = Color(0xFF737373);
  static const Color authPlaceholder = Color(0xFF999999);
  static const Color authNeutralSurface = Color(0xFFF5F5F5);
  static const Color authBorder = Color(0xFFE0E0E0);
  static const Color authSelectedBackground = Color(0xFFFFF8D9);

  // Secondary Expressive Colours (used selectively for banners, illustrations, accents)
  static const Color softSkyBlue = Color(0xFFD9E8FC);
  static const Color softLime = Color(0xFFD9EDB9);
  static const Color peachCoral = Color(0xFFFFD9C9);
  static const Color lavender = Color(0xFFE2D8FF);
  static const Color vibrantOrange = Color(0xFFFF8159);

  // Semantic Colours
  static const Color success = Color(0xFF218653);
  static const Color successSurface = Color(0xFFEBF7F0);
  static const Color error = Color(0xFFD93F3F);
  static const Color errorSurface = Color(0xFFFDF0F0);
  static const Color warning = Color(0xFFE4A11B);
  static const Color warningSurface = Color(0xFFFEF7E6);
  static const Color information = Color(0xFF3978C6);
  static const Color informationSurface = Color(0xFFEDF4FC);
}

/// Editorial Typography System: Plus Jakarta Sans for Headings, Inter for Body
class CivilConnectTypography {
  CivilConnectTypography._();

  static TextStyle heroHeading({Color color = CivilConnectColors.carbonBlack}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: 36,
        fontWeight: FontWeight.w800,
        height: 1.06,
        letterSpacing: -1.0,
        color: color,
      );

  static TextStyle screenHeading({Color color = CivilConnectColors.carbonBlack}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        height: 1.12,
        letterSpacing: -0.7,
        color: color,
      );

  static TextStyle sectionHeading({Color color = CivilConnectColors.carbonBlack}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.22,
        letterSpacing: -0.35,
        color: color,
      );

  static TextStyle cardTitle({Color color = CivilConnectColors.carbonBlack}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        height: 1.28,
        letterSpacing: -0.2,
        color: color,
      );

  static TextStyle body({
    Color color = CivilConnectColors.carbonBlack,
    FontWeight weight = FontWeight.w400,
    double size = 15,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        height: 1.48,
        color: color,
      );

  static TextStyle formLabel({Color color = CivilConnectColors.carbonBlack}) =>
      GoogleFonts.inter(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: color,
      );

  static TextStyle button({
    Color color = CivilConnectColors.pureWhite,
    double size = 15.5,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.1,
        color: color,
      );

  static TextStyle supporting({
    Color color = CivilConnectColors.secondaryText,
    FontWeight weight = FontWeight.w500,
    double size = 12.5,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        height: 1.4,
        color: color,
      );

  // Refined Functional Minimalism Auth Typography (Inter)
  static TextStyle authHeading({Color color = CivilConnectColors.authPrimaryText}) =>
      GoogleFonts.inter(
        fontSize: 27,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: -0.4,
        color: color,
      );

  static TextStyle authSubtitle({Color color = CivilConnectColors.authSecondaryText}) =>
      GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: color,
      );

  static TextStyle authSectionHeading({Color color = CivilConnectColors.authPrimaryText}) =>
      GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -0.15,
        color: color,
      );

  static TextStyle authLabel({Color color = CivilConnectColors.authPrimaryText}) =>
      GoogleFonts.inter(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: color,
      );

  static TextStyle authInput({
    Color color = CivilConnectColors.authPrimaryText,
    FontWeight weight = FontWeight.w400,
    double size = 15.5,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        height: 1.4,
        color: color,
      );

  static TextStyle authButton({
    Color color = CivilConnectColors.authPrimaryText,
    double size = 15,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: color,
      );

  static TextStyle authSupporting({
    Color color = CivilConnectColors.authSecondaryText,
    FontWeight weight = FontWeight.w400,
    double size = 12.5,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        height: 1.4,
        color: color,
      );
}

/// Consistent Spacing Scale
class CivilConnectSpacing {
  CivilConnectSpacing._();

  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 40.0;
}

/// Rounded Component Geometry Tokens
class CivilConnectRadius {
  CivilConnectRadius._();

  static const double primaryButton = 18.0;
  static const double secondaryButton = 18.0;
  static const double inputField = 15.0;
  static const double card = 20.0;
  static const double roleCard = 22.0;
  static const double onboardingBanner = 28.0;
  static const double bottomSheetTop = 30.0;
  static const double smallIcon = 12.0;
  static const double otpBox = 12.0;
  static const double chip = 100.0;

  // Minimalist Auth Corner Radius Tokens
  static const double authField = 12.0;
  static const double authButton = 12.0;
  static const double authSegmented = 12.0;
  static const double authChip = 10.0;
  static const double authDialog = 20.0;
  static const double authBottomSheet = 24.0;
}

/// Animation Timing & Curve Specifications
class CivilConnectDurations {
  CivilConnectDurations._();

  static const Duration bannerAutoAdvance = Duration(seconds: 5);
  static const Duration bannerTransition = Duration(milliseconds: 520);
  static const Curve bannerCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Duration buttonPress = Duration(milliseconds: 130);
  static const Duration buttonRelease = Duration(milliseconds: 140);
  static const Duration roleSelection = Duration(milliseconds: 200);
  static const Duration inputFocus = Duration(milliseconds: 150);
  static const Duration stepTransition = Duration(milliseconds: 220);
  static const Duration screenNavigation = Duration(milliseconds: 250);
  static const Duration illustrationEntrance = Duration(milliseconds: 350);
  static const Duration successfulVerification = Duration(milliseconds: 550);
  static const Duration invalidOtpShake = Duration(milliseconds: 220);
}

/// Reduced-motion accessibility helper
class CivilConnectMotion {
  CivilConnectMotion._();

  static bool reduceMotion(BuildContext context) {
    final mq = MediaQuery.maybeOf(context);
    return (mq?.disableAnimations ?? false) || (mq?.accessibleNavigation ?? false);
  }

  static Duration effectiveDuration(BuildContext context, Duration normal) {
    return reduceMotion(context) ? Duration.zero : normal;
  }
}
