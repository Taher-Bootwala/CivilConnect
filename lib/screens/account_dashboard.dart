// CivilConnect Mobile Role Router
// Strictly routes authoritative 'customer' or approved 'worker' accounts to separate shells.

import 'package:flutter/material.dart';
import 'customer/customer_shell.dart';
import 'professional/worker_shell.dart';

class AccountDashboard extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Future<void> Function() logout;

  const AccountDashboard(this.profile, this.logout, {super.key});

  @override
  Widget build(BuildContext context) {
    final role = (profile['role'] ?? '').toString();
    if (role == 'worker') {
      return WorkerShell(profile: profile, onSignOut: logout);
    }
    return CustomerShell(profile: profile, onSignOut: logout);
  }
}
