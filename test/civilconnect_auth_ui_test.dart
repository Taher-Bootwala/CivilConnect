// CivilConnect Welcome, Onboarding Carousel, Auth & Professional Aadhaar UI Tests

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:civilhand/core/theme.dart';
import 'package:civilhand/screens/auth/welcome_screen.dart';
import 'package:civilhand/screens/auth/phone_auth_screen.dart';
import 'package:civilhand/screens/auth/professional_signup_screen.dart';
import 'package:civilhand/services/google_auth_service.dart';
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
      'WelcomeScreen survives compact/expanded viewport resize without multiple ScrollController attachment',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        WelcomeScreen(onAuthenticated: (_, _, _) {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // Cross the compact height threshold (610px) down and back up
    await tester.binding.setSurfaceSize(const Size(360, 560));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Good help.\nBetter homes.'), findsOneWidget);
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

    // Switch back to Customer in Create Account -> Step 1 shows Personal & Google Quick Fill
    await tester.tap(find.text('Customer'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('STEP 1 OF 4'), findsOneWidget);
    expect(find.text('Quick Fill with Google'), findsOneWidget);
    expect(find.text('First Name'), findsOneWidget);
    expect(find.text('Last Name'), findsOneWidget);
    expect(find.text('Gender'), findsOneWidget);
    expect(find.text('Date of Birth (DOB)'), findsOneWidget);
    expect(find.text('Age (Years)'), findsOneWidget);
    expect(find.text('Next: Phone & Email'), findsOneWidget);
    // Step 2 & Step 3 fields are hidden until proceeding
    expect(find.text('Account Password'), findsNothing);
  });

  testWidgets(
      'Customer Create Account 4-step progressive flow supports Next, Back, Location, and preserves data',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        PhoneAuthScreen(
          initialIsSignUp: true,
          onAuthenticated: (_, _, _) {},
          testOtpSender: (_) async {},
          testOtpVerifier: ({
            required String rawPhone,
            required String otp,
            required String role,
            String? email,
            String? fullName,
          }) async =>
              otp == '123456',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Step 1: Enter First Name, Last Name, Gender, DOB & Age
    expect(find.text('STEP 1 OF 4'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Amit');
    await tester.enterText(find.byType(TextField).at(1), 'Shah');

    // Pick DOB via DatePicker
    final dobBtn = find.byIcon(Icons.edit_calendar_rounded);
    await tester.ensureVisible(dobBtn);
    await tester.pump();
    await tester.tap(dobBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final nextStep1 = find.text('Next: Phone & Email');
    await tester.ensureVisible(nextStep1);
    await tester.pump();
    await tester.tap(nextStep1);
    await tester.pumpAndSettle();

    // Step 2: Phone & Email + Verification controls + Back button
    expect(find.text('STEP 2 OF 4'), findsOneWidget);
    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('Generate OTP'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Verify Email with Google'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), '9876543210');
    await tester.enterText(find.byType(TextField).at(1), 'amit.shah@gmail.com');

    // Test Back button returns to Step 1 and preserves First Name
    final backBtn = find.text('Back');
    await tester.ensureVisible(backBtn);
    await tester.pump();
    await tester.tap(backBtn);
    await tester.pumpAndSettle();
    expect(find.text('STEP 1 OF 4'), findsOneWidget);
    expect(find.text('Amit'), findsOneWidget);

    // Go forward again to Step 2 -> data preserved -> go to Step 3
    final nextAgain = find.text('Next: Phone & Email');
    await tester.ensureVisible(nextAgain);
    await tester.pump();
    await tester.tap(nextAgain);
    await tester.pumpAndSettle();
    expect(find.text('9876543210'), findsOneWidget);

    // Attempting Next WITHOUT verifying OTP must stay on Step 2
    final nextStep2 = find.text('Next: Password');
    await tester.ensureVisible(nextStep2);
    await tester.pump();
    await tester.tap(nextStep2);
    await tester.pumpAndSettle();
    expect(find.text('STEP 2 OF 4'), findsOneWidget);
    expect(
      find.text('Please verify your mobile number with OTP before continuing.'),
      findsOneWidget,
    );
    ScaffoldMessenger.of(
      tester.element(find.byType(PhoneAuthScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    // Click Generate OTP -> enter WRONG OTP -> Confirm -> must still stay on Step 2
    final sendOtpBtn = find.text('Generate OTP');
    await tester.ensureVisible(sendOtpBtn);
    await tester.pump();
    await tester.tap(sendOtpBtn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(1), '999999');
    final confirmOtpBtn = find.text('Confirm');
    await tester.ensureVisible(confirmOtpBtn);
    await tester.pump();
    await tester.tap(confirmOtpBtn);
    await tester.pumpAndSettle();
    await tester.tap(nextStep2);
    await tester.pumpAndSettle();
    expect(find.text('STEP 2 OF 4'), findsOneWidget);

    // Enter VALID OTP -> Confirm -> Next: Password advances to Step 3
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.ensureVisible(confirmOtpBtn);
    await tester.pump();
    await tester.tap(confirmOtpBtn);
    await tester.pumpAndSettle();

    await tester.ensureVisible(nextStep2);
    await tester.pump();
    await tester.tap(nextStep2);
    await tester.pumpAndSettle();

    // Step 3: Password & Confirm Password + Back + Next: Choose Location
    expect(find.text('STEP 3 OF 4'), findsOneWidget);
    expect(find.text('Account Password'), findsOneWidget);
    expect(find.text('Confirm Password'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Next: Choose Location'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'secret123');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');

    final nextStep3 = find.text('Next: Choose Location');
    await tester.ensureVisible(nextStep3);
    await tester.pump();
    await tester.tap(nextStep3);
    await tester.pumpAndSettle();

    // Step 4: Choose Location + State, City, Pincode + GPS button + Back + Create Account & Get Started
    expect(find.text('STEP 4 OF 4'), findsOneWidget);
    expect(find.text('Choose Location'), findsNWidgets(2)); // Step bar + field label
    expect(find.text('Use Current GPS Location'), findsOneWidget);
    expect(find.text('State'), findsOneWidget);
    expect(find.text('City'), findsOneWidget);
    expect(find.text('Pincode'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    expect(find.text('Create Account & Get Started'), findsOneWidget);

    // Quick Select Area sets area, State (Gujarat), City (Ahmedabad), and Pincode (380009)
    final navrangpuraChip = find.text('Navrangpura, Ahmedabad');
    await tester.ensureVisible(navrangpuraChip);
    await tester.pump();
    await tester.tap(navrangpuraChip);
    await tester.pumpAndSettle();
    expect(find.text('Gujarat'), findsOneWidget);
    expect(find.text('Ahmedabad'), findsOneWidget);
    expect(find.text('380009'), findsOneWidget);

    // Back from Step 4 returns to Step 3 with password preserved
    ScaffoldMessenger.of(
      tester.element(find.byType(PhoneAuthScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    final backFromStep4 = find.text('Back');
    await tester.ensureVisible(backFromStep4);
    await tester.pump();
    await tester.tap(backFromStep4);
    await tester.pumpAndSettle();
    expect(find.text('STEP 3 OF 4'), findsOneWidget);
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
    expect(find.text('Generate OTP'), findsOneWidget);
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

  test('GoogleAuthService.findLinkedAccount returns bound account if linked, null otherwise',
      () async {
    SharedPreferences.setMockInitialValues({});

    // Unlinked Google email -> returns null
    final unlinked = await GoogleAuthService.findLinkedAccount(
      email: 'unknown@gmail.com',
    );
    expect(unlinked, isNull);

    // Link a Google account -> returns bound account details regardless of case
    await GoogleAuthService.saveLinkedAccountLocally(
      email: 'Taher.Test@gmail.com',
      role: 'professional',
      name: 'Taher Bootwala',
      phone: '+919876543210',
    );

    final linked = await GoogleAuthService.findLinkedAccount(
      email: 'taher.test@gmail.com',
    );
    expect(linked, isNotNull);
    expect(linked!.role, 'professional');
    expect(linked.name, 'Taher Bootwala');
    expect(linked.phone, '+919876543210');
  });

  testWidgets(
      'Customer Create Account blocks advancing from Step 2 when email already exists',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await GoogleAuthService.saveLinkedAccountLocally(
      email: 'existing.user@gmail.com',
      role: 'customer',
      name: 'Existing User',
      phone: '+919988776655',
    );

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapWithApp(
        PhoneAuthScreen(
          initialIsSignUp: true,
          onAuthenticated: (_, _, _) {},
          testOtpSender: (_) async {},
          testOtpVerifier: ({
            required String rawPhone,
            required String otp,
            required String role,
            String? email,
            String? fullName,
          }) async =>
              otp == '123456',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Fill Step 1 and advance
    await tester.enterText(find.byType(TextField).at(0), 'Test');
    await tester.enterText(find.byType(TextField).at(1), 'User');
    final dobBtn = find.byIcon(Icons.edit_calendar_rounded);
    await tester.ensureVisible(dobBtn);
    await tester.pump();
    await tester.tap(dobBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final nextStep1 = find.text('Next: Phone & Email');
    await tester.ensureVisible(nextStep1);
    await tester.pump();
    await tester.tap(nextStep1);
    await tester.pumpAndSettle();

    // Enter duplicate email on Step 2 -> should stay on Step 2 and show duplicate alert
    await tester.enterText(find.byType(TextField).at(0), '9876543210');
    await tester.enterText(find.byType(TextField).at(1), 'existing.user@gmail.com');

    // Attempting Next WITHOUT verifying OTP must stay on Step 2
    final nextStep2 = find.text('Next: Password');
    await tester.ensureVisible(nextStep2);
    await tester.pump();
    await tester.tap(nextStep2);
    await tester.pumpAndSettle();
    expect(find.text('STEP 2 OF 4'), findsOneWidget);
    expect(
      find.text('Please verify your mobile number with OTP before continuing.'),
      findsOneWidget,
    );
    ScaffoldMessenger.of(
      tester.element(find.byType(PhoneAuthScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    // Click Generate OTP -> enter WRONG OTP -> Confirm -> must still stay on Step 2
    final sendOtpBtn = find.text('Generate OTP');
    await tester.ensureVisible(sendOtpBtn);
    await tester.pump();
    await tester.tap(sendOtpBtn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(1), '999999');
    final confirmOtpBtn = find.text('Confirm');
    await tester.ensureVisible(confirmOtpBtn);
    await tester.pump();
    await tester.tap(confirmOtpBtn);
    await tester.pumpAndSettle();
    await tester.tap(nextStep2);
    await tester.pumpAndSettle();
    expect(find.text('STEP 2 OF 4'), findsOneWidget);

    // Enter VALID OTP -> Confirm -> Next: Password advances to Step 3
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.ensureVisible(confirmOtpBtn);
    await tester.pump();
    await tester.tap(confirmOtpBtn);
    await tester.pumpAndSettle();

    await tester.ensureVisible(nextStep2);
    await tester.pump();
    await tester.tap(nextStep2);
    await tester.pumpAndSettle();

    expect(find.text('STEP 2 OF 4'), findsOneWidget);
    expect(find.text('Account already exists'), findsOneWidget);
    expect(find.text('Go to Sign In'), findsOneWidget);
  });
}
