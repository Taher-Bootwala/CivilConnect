// CivilConnect Welcome, Onboarding Carousel, Auth & Professional Aadhaar UI Tests

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:civilhand/core/theme.dart';
import 'package:civilhand/screens/auth/welcome_screen.dart';
import 'package:civilhand/screens/auth/phone_auth_screen.dart';
import 'package:civilhand/screens/auth/professional_signup_screen.dart';
import 'package:civilhand/widgets/civilconnect/civilconnect_progress_indicator.dart';

void main() {
  Widget wrapWithApp(Widget child, {Size surfaceSize = const Size(390, 844)}) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(size: surfaceSize),
          child: child,
        ),
      ),
    );
  }

  testWidgets(
      'WelcomeScreen displays CivilConnect header, banner 1, and stationary buttons',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        WelcomeScreen(onAuthenticated: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('CivilConnect'), findsOneWidget);
    expect(find.text('01 / 05'), findsNothing);
    expect(find.text('01'), findsNothing);
    expect(find.text('Good help.\nBetter homes.'), findsOneWidget);
    expect(find.byType(CivilConnectProgressIndicator), findsNothing);
    expect(find.byType(CivilConnectCarouselDots), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Your home. Our connection.'), findsOneWidget);
  });

  testWidgets('WelcomeScreen carousel auto-advances every 5 seconds and loops',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        WelcomeScreen(onAuthenticated: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Good help.\nBetter homes.'), findsOneWidget);

    // Advance 5 seconds -> transitions (520 ms) to Banner 2
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    for (int j = 0; j < 7; j++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('One app.\nMany services.'), findsOneWidget);

    // Advance through banners 3, 4, 5, and loop back to 1
    for (final expectedHeadline in [
      'Your home.\nYour schedule.',
      'From booking\nto completion.',
      'Your skills.\nYour opportunity.',
      'Good help.\nBetter homes.',
    ]) {
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      for (int j = 0; j < 7; j++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(expectedHeadline), findsOneWidget);
    }
  });

  testWidgets('WelcomeScreen manual swipe updates banner',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        WelcomeScreen(onAuthenticated: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('One app.\nMany services.'), findsOneWidget);
  });

  testWidgets(
      'WelcomeScreen adapts cleanly on small Android viewport without overflow',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        WelcomeScreen(onAuthenticated: (_, _, _) {}),
        surfaceSize: const Size(320, 540),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Create an account'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Sign In & Create Account keep Customer and Professional roles inside the page',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        WelcomeScreen(onAuthenticated: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Navigate to Sign In
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Good to have\nyou back.'), findsOneWidget);
    expect(find.text('Create Account'), findsNothing);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('Professional'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Registered Mobile Number'), findsOneWidget);

    // Switch role to Professional inside Sign In
    await tester.tap(find.text('Professional'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Professional Console Sign In'), findsOneWidget);

    // Switch to Create Account inside the same screen
    final createLink = find.text('Create an account.').last;
    await tester.ensureVisible(createLink);
    await tester.pump();
    await tester.tap(createLink);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Aadhaar & Google Verification'), findsOneWidget);
    expect(find.text('Start Professional Registration →'), findsOneWidget);

    // Switch back to Customer in Create Account and verify all fields are preserved
    await tester.tap(find.text('Customer'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('First Name'), findsOneWidget);
    expect(find.text('Last Name'), findsOneWidget);
    expect(find.text('Gender'), findsOneWidget);
    expect(find.text('Date of Birth (DOB)'), findsOneWidget);
    expect(find.text('Age (Years)'), findsOneWidget);
    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Account Password'), findsOneWidget);
    expect(find.text('Confirm Password'), findsOneWidget);
  });

  testWidgets(
      'ProfessionalSignupScreen preserves 4-step flow including Aadhaar verification',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        ProfessionalSignupScreen(onCompleted: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('STEP 1 OF 4'), findsOneWidget);
    expect(find.text('Personal & Account'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Next: Select Skills & Experience'), findsOneWidget);
  });

  testWidgets(
      'PhoneAuthScreen direct entry preserves Create Account & Sign In flow',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        PhoneAuthScreen(onAuthenticated: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('CivilConnect'), findsOneWidget);
    expect(find.text('Choose Your Account Type'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('Professional'), findsOneWidget);
  });
}
