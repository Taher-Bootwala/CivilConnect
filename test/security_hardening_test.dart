import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:civilhand/core/security_validators.dart';
import 'package:civilhand/screens/account_dashboard.dart';
import '../apps/admin_web/lib/admin_guard.dart';
import '../apps/admin_web/lib/admin_routes.dart';
import '../apps/admin_web/lib/totp_helpers.dart';

void main() {
  group('SecurityValidators — Aadhaar Verhoeff, Financial IDs & Passwords', () {
    test('Verhoeff checksum accepts valid 12-digit Aadhaar and rejects bad checksums', () {
      // Valid synthetic Verhoeff-check-digit test strings starting with 2..9
      expect(SecurityValidators.isValidAadhaar('234567891234'), isFalse);
      // Compute valid Verhoeff test candidate: 234567891238 (let's verify another valid known Verhoeff vector: '999999990019')
      expect(SecurityValidators.isValidAadhaar('999999990019'), isTrue);
      expect(SecurityValidators.isValidAadhaar('9999 9999 0019'), isTrue);
      // Transposition / single digit errors fail Verhoeff
      expect(SecurityValidators.isValidAadhaar('999999990091'), isFalse);
      expect(SecurityValidators.isValidAadhaar('999999990018'), isFalse);
      // Starts with 0 or 1 fails UIDAI format rule
      expect(SecurityValidators.isValidAadhaar('199999990019'), isFalse);
      expect(SecurityValidators.isValidAadhaar('012345678901'), isFalse);
      // Wrong length fails
      expect(SecurityValidators.isValidAadhaar('12345'), isFalse);
    });

    test('maskAadhaar returns XXXX-XXXX-last4 without exposing prefix digits', () {
      expect(SecurityValidators.maskAadhaar('999999990019'), 'XXXX-XXXX-0019');
      expect(() => SecurityValidators.maskAadhaar('12345'), throwsArgumentError);
    });

    test('PAN and IFSC validators reject malformed identifiers', () {
      expect(SecurityValidators.isValidPan('ABCDE1234F'), isTrue);
      expect(SecurityValidators.isValidPan('12345ABCDE'), isFalse);
      expect(SecurityValidators.isValidIfsc('HDFC0001234'), isTrue);
      expect(SecurityValidators.isValidIfsc('HDFC1001234'), isFalse);
    });

    test('Account and Admin password strength policies enforce requirements', () {
      expect(SecurityValidators.isValidAccountPassword('123456'), isFalse);
      expect(SecurityValidators.isValidAccountPassword('onlyletters'), isFalse);
      expect(SecurityValidators.isValidAccountPassword('secret123'), isTrue);

      expect(SecurityValidators.isValidAdminPassword('secret123'), isFalse);
      expect(SecurityValidators.isValidAdminPassword('WeakAdmin123'), isFalse);
      expect(SecurityValidators.isValidAdminPassword('Strong#Admin2026!'), isTrue);
    });
  });

  group('CSV Formula Injection Sanitization (CWE-1236)', () {
    test('Prefixes spreadsheet formula triggers with single quote and quotes cells', () {
      expect(sanitizeCsvCell('=cmd|\'/C calc\'!A0'), '"\'=cmd|\'/C calc\'!A0"');
      expect(sanitizeCsvCell('+SUM(A1:A2)'), '"\'+SUM(A1:A2)"');
      expect(sanitizeCsvCell('-2+3'), '"\'-2+3"');
      expect(sanitizeCsvCell('@HYPERLINK("http://evil.invalid")'), '"\'@HYPERLINK(""http://evil.invalid"")"');
      expect(sanitizeCsvCell('\t=1+1'), '"\'\t=1+1"');
      expect(sanitizeCsvCell('  =1+1'), '"\'  =1+1"');
      expect(sanitizeCsvCell('CH-2026-101'), '"CH-2026-101"');
      expect(sanitizeCsvCell('Line1\n=Line2'), '"Line1 =Line2"');
    });
  });

  group('Privilege Separation & Mobile Role Router Negative Guards', () {
    test('Regular admin cannot exercise Super Admin-only permissions even if injected client-side', () {
      const injectedAdmin = AdminSessionState(
        userId: 'a1',
        email: 'admin@civilconnect.in',
        role: 'admin',
        isActive: true,
        isMfaVerified: true,
        permissions: {
          'dashboard.view',
          'admins.manage',
          'permissions.manage',
          'settings.manage',
          'financials.refund',
          'dues.manage',
          'audit.view',
        },
      );

      expect(injectedAdmin.hasPermission('dashboard.view'), isTrue);
      for (final reserved in AdminSessionState.superAdminOnlyPermissions) {
        expect(injectedAdmin.hasPermission(reserved), isFalse);
      }
      expect(injectedAdmin.isSuperAdmin, isFalse);
    });

    testWidgets('AccountDashboard blocks unknown or admin role from mounting CustomerShell', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AccountDashboard(
            const {'id': 'u9', 'role': 'admin', 'full_name': 'Blocked Admin'},
            () async {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Account access is restricted in the mobile application.'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
    });

    test('Manage Super Admins route is strictly restricted to active MFA-verified Super Admins', () {
      final superAdminsNav = AdminRoutes.navItems.firstWhere(
        (item) => item.route == AdminRoutes.superAdmins,
      );
      expect(superAdminsNav.superAdminOnly, isTrue);

      const regularAdmin = AdminSessionState(
        userId: 'a2',
        email: 'ops@civilconnect.in',
        role: 'admin',
        isActive: true,
        isMfaVerified: true,
        permissions: {'dashboard.view', 'admins.manage'},
      );
      expect(regularAdmin.canAccessItem(superAdminsNav), isFalse);

      const unverifiedSuperAdmin = AdminSessionState(
        userId: 'sa0',
        email: 'sa@civilconnect.in',
        role: 'super_admin',
        isActive: true,
        isMfaVerified: false,
        permissions: {'admins.manage'},
      );
      expect(unverifiedSuperAdmin.canAccessItem(superAdminsNav), isFalse);

      const verifiedSuperAdmin = AdminSessionState(
        userId: 'sa1',
        email: 'sa@civilconnect.in',
        role: 'super_admin',
        isActive: true,
        isMfaVerified: true,
        permissions: {'admins.manage'},
      );
      expect(verifiedSuperAdmin.canAccessItem(superAdminsNav), isTrue);
    });

    test('extractTotpQrSvg decodes UTF-8, percent-encoded, and base64 SVG QR payloads safely', () {
      const sampleSvg = '<svg xmlns="http://www.w3.org/2000/svg"><rect width="10" height="10"/></svg>';
      expect(extractTotpQrSvg('data:image/svg+xml;utf-8,$sampleSvg'), sampleSvg);
      expect(
        extractTotpQrSvg('data:image/svg+xml;utf-8,${Uri.encodeComponent(sampleSvg)}'),
        sampleSvg,
      );
      expect(
        extractTotpQrSvg('data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciPjxyZWN0IHdpZHRoPSIxMCIgaGVpZ2h0PSIxMCIvPjwvc3ZnPg=='),
        sampleSvg,
      );
      expect(extractTotpQrSvg('not-an-svg'), isEmpty);
      expect(extractTotpQrSvg(''), isEmpty);
    });
  });
}
