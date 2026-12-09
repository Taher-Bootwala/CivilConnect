import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:civilhand/screens/professional/application_status_screen.dart';
import '../apps/admin_web/lib/admin_guard.dart';
import '../apps/admin_web/lib/admin_routes.dart';

void main() {
  group('AdminSessionState RBAC & Route Guards', () {
    test('Unverified MFA (not AAL2) denies every permission and route', () {
      const state = AdminSessionState(
        userId: 'u1',
        email: 'admin@civilconnect.in',
        role: 'super_admin',
        isActive: true,
        isMfaVerified: false,
        permissions: {'dashboard.view', 'admins.manage'},
      );

      expect(state.isAuthorizedAdmin, isFalse);
      expect(state.hasPermission('dashboard.view'), isFalse);
      expect(state.visibleNavItems, isEmpty);
    });

    test('Suspended admin denies every permission even with AAL2', () {
      const state = AdminSessionState(
        userId: 'u2',
        email: 'suspended@civilconnect.in',
        role: 'admin',
        isActive: false,
        isMfaVerified: true,
        permissions: {'workers.review'},
      );

      expect(state.isAuthorizedAdmin, isFalse);
      expect(state.hasPermission('workers.review'), isFalse);
      expect(state.visibleNavItems, isEmpty);
    });

    test('Regular admin only sees explicitly granted permission routes', () {
      const state = AdminSessionState(
        userId: 'u3',
        email: 'reviewer@civilconnect.in',
        role: 'admin',
        isActive: true,
        isMfaVerified: true,
        permissions: {'dashboard.view', 'workers.review'},
      );

      expect(state.isAuthorizedAdmin, isTrue);
      expect(state.isSuperAdmin, isFalse);
      expect(state.hasPermission('workers.review'), isTrue);
      expect(state.hasPermission('settings.manage'), isFalse);
      expect(state.hasPermission('admins.manage'), isFalse);

      final visibleRoutes = state.visibleNavItems.map((e) => e.route).toSet();
      expect(visibleRoutes, {AdminRoutes.dashboard, AdminRoutes.workerApplications});
    });

    test('Super admin with AAL2 sees all administrative & super admin routes', () {
      const state = AdminSessionState(
        userId: 'u4',
        email: 'super@civilconnect.in',
        role: 'super_admin',
        isActive: true,
        isMfaVerified: true,
        permissions: {},
      );

      expect(state.isSuperAdmin, isTrue);
      expect(state.hasPermission('admins.manage'), isTrue);
      expect(state.hasPermission('settings.manage'), isTrue);
      expect(state.visibleNavItems.length, AdminRoutes.navItems.length);
    });
  });

  group('Mobile Worker Application Status Gates', () {
    testWidgets('Correction required shows reviewer feedback and Resubmit button',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ApplicationStatusScreen(
            profile: const {
              'id': 'w1',
              'role': 'worker',
              'is_active': true,
              'application_status': 'correction_required',
              'kyc_status': 'submitted',
              'review_reason': 'Clarify plumbing experience years.',
            },
            restrictionMessage: 'Application correction_required',
            onRefresh: () {},
            onSignOut: () async {},
          ),
        ),
      );

      expect(find.text('Correction Required'), findsOneWidget);
      expect(find.text('Clarify plumbing experience years.'), findsOneWidget);
      expect(find.text('Update & Resubmit Application'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('Suspended account displays Account Restricted and hides resubmit',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ApplicationStatusScreen(
            profile: const {
              'id': 'w2',
              'role': 'worker',
              'is_active': false,
              'application_status': 'approved',
              'kyc_status': 'verified',
            },
            restrictionMessage: 'Your account is restricted.',
            onRefresh: () {},
            onSignOut: () async {},
          ),
        ),
      );

      expect(find.text('Account Restricted'), findsOneWidget);
      expect(find.text('Update & Resubmit Application'), findsNothing);
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('Tapping Sign out shows confirmation warning before calling onSignOut',
        (tester) async {
      var signedOut = false;
      await tester.pumpWidget(
        MaterialApp(
          home: ApplicationStatusScreen(
            profile: const {
              'id': 'w3',
              'role': 'worker',
              'is_active': true,
              'application_status': 'pending_review',
              'kyc_status': 'submitted',
            },
            restrictionMessage: 'Application pending_review',
            onRefresh: () {},
            onSignOut: () async {
              signedOut = true;
            },
          ),
        ),
      );

      final signOutBtn = find.text('Sign out');
      await tester.ensureVisible(signOutBtn);
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();

      // Warning dialog shown; not signed out yet
      expect(find.text('Are you sure you want to sign out?'), findsOneWidget);
      expect(signedOut, isFalse);

      // Cancel keeps user signed in
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(signedOut, isFalse);

      // Re-open and confirm Sign out inside dialog
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out').last);
      await tester.pumpAndSettle();
      expect(signedOut, isTrue);
    });
  });
}
