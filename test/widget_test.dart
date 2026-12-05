import 'package:flutter_test/flutter_test.dart';
import 'package:civilhand/main.dart';
import 'package:civilhand/screens/account_dashboard.dart';

void main() {
  testWidgets(
    'An unauthenticated launch cannot mount a marketplace dashboard',
    (tester) async {
      await tester.pumpWidget(const CivilHandApp());
      await tester.pump();
      expect(find.byType(AccountDashboard), findsNothing);
      expect(find.text('Admin & Ledger'), findsNothing);
    },
  );
}
