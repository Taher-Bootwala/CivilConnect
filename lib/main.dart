import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/constants.dart';
import 'core/theme.dart';
import 'screens/account_dashboard.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/professional/application_status_screen.dart';
import 'widgets/location_guard_wrapper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConstants.supabaseUrl.isNotEmpty &&
      AppConstants.supabaseAnonKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: AppConstants.supabaseUrl,
        publishableKey: AppConstants.supabaseAnonKey,
      ).timeout(const Duration(seconds: 5));
    } catch (_) {}
  }
  runApp(const ProviderScope(child: CivilHandApp()));
}

class CivilHandApp extends StatefulWidget {
  const CivilHandApp({super.key});
  @override
  State<CivilHandApp> createState() => _AppState();
}

class _AppState extends State<CivilHandApp> {
  Map<String, dynamic>? profile;
  String? restriction;
  bool loading = true;
  StreamSubscription<AuthState>? subscription;
  int request = 0;
  @override
  void initState() {
    super.initState();
    check(null, false);
    try {
      subscription = Supabase.instance.client.auth.onAuthStateChange.listen((
        event,
      ) {
        if (event.event == AuthChangeEvent.signedOut) check();
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  Future<void> check([String? selected, bool notifyLoading = true]) async {
    final generation = ++request;
    if (notifyLoading && mounted) {
      setState(() {
        loading = true;
        profile = null;
        restriction = null;
      });
    }
    Map<String, dynamic>? row;
    String? message;
    try {
      if (AppConstants.supabaseUrl.isEmpty ||
          AppConstants.supabaseAnonKey.isEmpty) {
        if (selected != null) {
          message =
              'Backend configuration missing. Run with SUPABASE_URL and SUPABASE_ANON_KEY.';
        }
      } else {
        final db = Supabase.instance.client;
        final user = db.auth.currentUser;
        if (user == null && selected != null) {
          message = 'No active authentication session was created. Please sign in again.';
        } else if (user != null) {
        row = await db
            .from('profiles')
            .select('id,role,is_active,full_name,email')
            .eq('id', user.id)
            .single();
        if (!['customer', 'worker'].contains(row['role'])) {
          message = 'This account cannot access the app.';
        } else if (!row['is_active']) {
          message = 'Your account is restricted.';
        } else if (selected != null &&
            (selected == 'professional' ? 'worker' : selected) != row['role']) {
          message = 'This account belongs to a different account type.';
        } else if (row['role'] == 'worker') {
          final l = await db
              .from('labor_profiles')
              .select('application_status,review_reason,kyc_status')
              .eq('id', user.id)
              .single();
          row['application_status'] = l['application_status'];
          row['review_reason'] = l['review_reason'];
          row['kyc_status'] = l['kyc_status'];
          if (l['application_status'] != 'approved' ||
              l['kyc_status'] != 'verified') {
            message =
                'Application ${l['application_status']}\n${l['review_reason'] ?? ''}';
          }
        }
      }
        if (message == null && user != null) {
          try {
            final mRow = await db
                .from('app_config')
                .select('value')
                .eq('key', 'maintenance_mode')
                .maybeSingle();
            final val = mRow?['value'];
            if (val is Map && val['enabled'] == true) {
              message = (val['message'] ?? 'CivilConnect is undergoing scheduled maintenance.').toString();
            }
          } catch (_) {}
        }
      }
    } catch (_) {
      if (AppConstants.supabaseUrl.isNotEmpty)
        message = 'Account verification unavailable.';
    }
    if (mounted && generation == request)
      setState(() {
        profile = row;
        restriction = message;
        loading = false;
      });
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key
        in prefs
            .getKeys()
            .where(
              (k) =>
                  k.startsWith('user_') ||
                  [
                    'kyc_status',
                    'registered_accounts_by_email',
                    'is_authenticated',
                  ].contains(k),
            )
            .toList()) {
      await prefs.remove(key);
    }
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    await check();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'CivilConnect',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.lightTheme,
    home: loading
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : restriction != null
        ? ApplicationStatusScreen(
            profile: profile,
            restrictionMessage: restriction!,
            onRefresh: check,
            onSignOut: logout,
          )
        : profile == null
        ? WelcomeScreen(onAuthenticated: (role, _, _) => check(role))
        : LocationGuardWrapper(
            child: AccountDashboard(
              profile!,
              logout,
              key: ValueKey(profile!['id']),
            ),
          ),
  );
}
