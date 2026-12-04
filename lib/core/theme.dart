// CivilConnect Design System & AppTheme
// Centralizes CivilConnect theme tokens while maintaining backward-compatible aliases for existing modules.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'civilconnect_tokens.dart';

export 'civilconnect_tokens.dart';

class AppTheme {
  // Primary CivilConnect aliases (plus backward-compatible tokens for untouched modules)
  static const Color primaryIndigo = CivilConnectColors.carbonBlack;
  static const Color primaryDark = CivilConnectColors.carbonBlack;
  static const Color primaryLight = CivilConnectColors.warmWhite;
  static const Color accentTeal = CivilConnectColors.signatureYellow;

  static const Color slate900 = CivilConnectColors.carbonBlack;
  static const Color slate800 = Color(0xFF262626);
  static const Color slate700 = Color(0xFF3F3F3F);
  static const Color slate600 = Color(0xFF575757);
  static const Color slate500 = CivilConnectColors.secondaryText;
  static const Color slate400 = Color(0xFF949494);
  static const Color slate300 = CivilConnectColors.borderColor;
  static const Color slate200 = CivilConnectColors.borderColor;
  static const Color slate100 = CivilConnectColors.lightNeutral;
  static const Color slate50 = CivilConnectColors.warmWhite;

  static const Color successGreen = CivilConnectColors.success;
  static const Color warningAmber = CivilConnectColors.warning;
  static const Color dangerRose = CivilConnectColors.error;

  static ThemeData get lightTheme {
    final baseText = GoogleFonts.interTextTheme();

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: CivilConnectColors.pureWhite,
      colorScheme: const ColorScheme.light(
        primary: CivilConnectColors.carbonBlack,
        onPrimary: CivilConnectColors.pureWhite,
        secondary: CivilConnectColors.signatureYellow,
        onSecondary: CivilConnectColors.carbonBlack,
        surface: CivilConnectColors.pureWhite,
        onSurface: CivilConnectColors.carbonBlack,
        error: CivilConnectColors.error,
      ),
      textTheme: baseText.copyWith(
        displaySmall: CivilConnectTypography.heroHeading(),
        headlineMedium: CivilConnectTypography.screenHeading(),
        titleLarge: CivilConnectTypography.sectionHeading(),
        titleMedium: CivilConnectTypography.cardTitle(),
        bodyLarge: CivilConnectTypography.body(size: 16),
        bodyMedium: CivilConnectTypography.body(size: 14),
        bodySmall: CivilConnectTypography.supporting(),
      ),
      cardTheme: CardThemeData(
        color: CivilConnectColors.pureWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CivilConnectRadius.card),
          side: const BorderSide(color: CivilConnectColors.borderColor, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: CivilConnectColors.pureWhite,
        foregroundColor: CivilConnectColors.carbonBlack,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        titleTextStyle: CivilConnectTypography.sectionHeading(),
        iconTheme: const IconThemeData(color: CivilConnectColors.carbonBlack),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: CivilConnectColors.carbonBlack,
          foregroundColor: CivilConnectColors.pureWhite,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CivilConnectRadius.primaryButton),
          ),
          textStyle: CivilConnectTypography.button(),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: CivilConnectColors.pureWhite,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: CivilConnectColors.carbonBlack, width: 1.5),
        ),
        headerBackgroundColor: CivilConnectColors.signatureYellow,
        headerForegroundColor: CivilConnectColors.carbonBlack,
        todayBorder: const BorderSide(color: CivilConnectColors.carbonBlack, width: 1.5),
        todayForegroundColor: WidgetStateProperty.all(CivilConnectColors.carbonBlack),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return CivilConnectColors.carbonBlack;
          }
          return null;
        }),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return CivilConnectColors.signatureYellow;
          }
          return CivilConnectColors.carbonBlack;
        }),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: CivilConnectColors.carbonBlack,
          backgroundColor: CivilConnectColors.signatureYellow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: CivilConnectTypography.button(color: CivilConnectColors.carbonBlack, size: 14),
        ),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: CivilConnectColors.secondaryText,
          textStyle: CivilConnectTypography.button(color: CivilConnectColors.secondaryText, size: 14),
        ),
      ),
    );
  }

  /// Smooth custom PageRoute with horizontal slide & fade (300 ms, respects reduced motion)
  static PageRouteBuilder<T> smoothRoute<T>(Widget page) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration: CivilConnectDurations.screenNavigation,
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (CivilConnectMotion.reduceMotion(context)) {
          return child;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final slideTween = Tween<Offset>(
          begin: const Offset(0.18, 0.0),
          end: Offset.zero,
        );

        return SlideTransition(
          position: curved.drive(slideTween),
          child: FadeTransition(
            opacity: curved,
            child: child,
          ),
        );
      },
    );
  }
}
