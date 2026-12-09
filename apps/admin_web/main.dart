import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/constants.dart';
import 'package:civilhand/core/theme.dart';
import 'package:civilhand/widgets/civilconnect/sign_out_confirmation_dialog.dart';
import 'administrators.dart';
import 'catalogue.dart';
import 'lib/admin_guard.dart';
import 'lib/admin_routes.dart';
import 'lib/views/bookings_disputes_view.dart';
import 'lib/views/dashboard_view.dart';
import 'lib/views/financials_view.dart';
import 'lib/views/super_admin_views.dart';
import 'lib/views/support_marketing_reports_view.dart';
import 'lib/views/users_directory_view.dart';
import 'lib/views/worker_applications_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConstants.supabaseUrl.isNotEmpty &&
      AppConstants.supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: AppConstants.supabaseUrl,
      publishableKey: AppConstants.supabaseAnonKey,
    );
  }
  runApp(const CivilConnectAdminApp());
}

class CivilConnectAdminApp extends StatelessWidget {
  const CivilConnectAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CivilConnect Administration',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: AppConstants.supabaseUrl.isEmpty
          ? const Scaffold(
              body: Center(
                child: Text(
                  'Configure SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define-from-file.',
                ),
              ),
            )
          : const Console(),
    );
  }
}

class Console extends StatefulWidget {
  const Console({super.key});
  @override
  State<Console> createState() => _ConsoleState();
}

class _ConsoleState extends State<Console> {
  final db = Supabase.instance.client;
  final email = TextEditingController();
  final password = TextEditingController();
  final code = TextEditingController();

  String stage = 'loading'; // loading | login | invited | mfa | reset | console
  String currentRoute = AdminRoutes.dashboard;
  String message = '';
  String factor = '';
  String secret = '';
  bool busy = false;
  AdminSessionState? sessionState;

  @override
  void initState() {
    super.initState();
    run(refresh);
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await fn();
    } catch (_) {
      message = 'Authentication or operation check failed. Verify credentials and access.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> refresh() async {
    stage = 'login';
    sessionState = null;
    final user = db.auth.currentUser;
    if (user == null) return;

    final p = await db
        .from('profiles')
        .select('role, is_active, email')
        .eq('id', user.id)
        .single();

    if (p['role'] == 'customer' && user.toJson()['invited_at'] != null) {
      stage = 'invited';
      return;
    }

    if (!['admin', 'super_admin'].contains(p['role']) ||
        p['is_active'] != true) {
      await db.auth.signOut();
      message = 'Unauthorized account.';
      return;
    }

    final aal = db.auth.mfa.getAuthenticatorAssuranceLevel().currentLevel;
    if (aal != AuthenticatorAssuranceLevels.aal2) {
      final factors = (await db.auth.mfa.listFactors()).totp;
      if (factors.isEmpty) {
        final enrolled = await db.auth.mfa.enroll(factorType: FactorType.totp);
        factor = enrolled.id;
        secret = enrolled.totp!.secret;
      } else {
        factor = factors.first.id;
        secret = '';
      }
      stage = 'mfa';
      return;
    }

    final permsRaw = await db.rpc('get_my_permissions');
    final perms = Set<String>.from((permsRaw as List? ?? []).map((e) => '$e'));

    sessionState = AdminSessionState(
      userId: user.id,
      email: (p['email'] ?? user.email ?? '').toString(),
      role: p['role'] as String,
      isActive: p['is_active'] == true,
      isMfaVerified: true,
      permissions: perms,
    );

    if (!sessionState!.visibleNavItems
        .any((item) => item.route == currentRoute)) {
      currentRoute = sessionState!.firstAllowedRoute();
    }
    secret = '';
    stage = 'console';
  }

  Widget _buildAuthStage() {
    return Scaffold(
      backgroundColor: CivilConnectColors.warmWhite,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: CivilConnectColors.pureWhite,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: CivilConnectColors.borderColor),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: CivilConnectColors.signatureYellow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.admin_panel_settings_rounded,
                          color: CivilConnectColors.carbonBlack,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('CivilConnect Administration',
                                style: CivilConnectTypography.cardTitle()),
                            Text('MFA-Protected Internal Portal',
                                style: CivilConnectTypography.supporting()),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (busy) const LinearProgressIndicator(),
                  if (stage == 'login' || stage == 'invited') ...[
                    if (stage == 'invited')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Complete your administrator invitation by setting a strong password.',
                          style: CivilConnectTypography.body(),
                        ),
                      ),
                    if (stage == 'login') ...[
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        decoration:
                            const InputDecoration(labelText: 'Work Email'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: password,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: stage == 'invited'
                            ? 'Set Administrator Password'
                            : 'Password',
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                                if (stage == 'invited') {
                                  await db.auth.updateUser(
                                    UserAttributes(password: password.text),
                                  );
                                  await db.rpc('accept_admin_invitation');
                                  await db.auth.signOut();
                                } else {
                                  await db.auth.signInWithPassword(
                                    email: email.text.trim(),
                                    password: password.text,
                                  );
                                }
                                password.clear();
                                await refresh();
                              }),
                      child: Text(
                        stage == 'invited'
                            ? 'Accept Invitation & Activate'
                            : 'Sign In',
                      ),
                    ),
                    if (stage == 'login') ...[
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                  stage = 'reset';
                                  message = '';
                                }),
                        child: const Text('Reset administrator password'),
                      ),
                    ],
                  ],
                  if (stage == 'reset') ...[
                    Text(
                      'Enter your authorized work email to receive a password recovery link.',
                      style: CivilConnectTypography.body(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: email,
                      decoration:
                          const InputDecoration(labelText: 'Work Email'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                                await db.auth
                                    .resetPasswordForEmail(email.text.trim());
                                message =
                                    'If authorized, recovery instructions have been sent.';
                              }),
                      child: const Text('Send Recovery Email'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => stage = 'login'),
                      child: const Text('Back to Sign In'),
                    ),
                  ],
                  if (stage == 'mfa') ...[
                    Text(
                      secret.isNotEmpty
                          ? 'Enroll TOTP Multi-Factor Authentication'
                          : 'Verify Authenticator Code (AAL2)',
                      style: CivilConnectTypography.cardTitle(),
                    ),
                    const SizedBox(height: 8),
                    if (secret.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: CivilConnectColors.warningSurface,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: SelectableText(
                          'Authenticator Setup Key:\n$secret',
                          style: CivilConnectTypography.body(weight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: code,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        labelText: '6-digit TOTP Code',
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                                await db.auth.mfa.challengeAndVerify(
                                  factorId: factor,
                                  code: code.text.trim(),
                                );
                                code.clear();
                                await refresh();
                              }),
                      child: const Text('Verify MFA Session'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (!await showSignOutConfirmationDialog(
                                  context)) {
                                return;
                              }
                              await run(() async {
                                await db.auth.signOut();
                                await refresh();
                              });
                            },
                      child: const Text('Sign out'),
                    ),
                  ],
                  if (message.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      message,
                      style: CivilConnectTypography.supporting(
                        color: CivilConnectColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveRouteContent(AdminSessionState state) {
    final navItem = AdminRoutes.navItems.where((n) => n.route == currentRoute).firstOrNull;
    if (navItem == null || !state.canAccessItem(navItem)) {
      return Center(
        child: Text(
          'Access denied for this section. Contact a Super Admin if permission is required.',
          style: CivilConnectTypography.body(),
        ),
      );
    }

    switch (currentRoute) {
      case AdminRoutes.dashboard:
        return DashboardView(
          onNavigate: (r) => setState(() => currentRoute = r),
        );
      case AdminRoutes.workerApplications:
        return WorkerApplicationsView(
          canReview: state.hasPermission('workers.review'),
        );
      case AdminRoutes.workers:
        return UsersDirectoryView(
          targetRole: 'worker',
          canManage: state.hasPermission('workers.manage'),
        );
      case AdminRoutes.customers:
        return UsersDirectoryView(
          targetRole: 'customer',
          canManage: state.hasPermission('customers.manage'),
        );
      case AdminRoutes.categories:
      case AdminRoutes.services:
        return const Catalogue();
      case AdminRoutes.bookings:
        return BookingsDisputesView(
          canManageBookings: state.hasPermission('bookings.manage'),
          canResolveDisputes: state.hasPermission('disputes.resolve'),
        );
      case AdminRoutes.transactions:
      case AdminRoutes.platformDues:
        return FinancialsView(
          duesFocus: currentRoute == AdminRoutes.platformDues,
          canRefund: state.hasPermission('financials.refund'),
          canManageDues: state.hasPermission('dues.manage'),
        );
      case AdminRoutes.support:
        return SupportTicketsAdminView(
          canManage: state.hasPermission('support.manage'),
        );
      case AdminRoutes.banners:
        return const BannersAdminView();
      case AdminRoutes.notifications:
        return const NotificationsBroadcastView();
      case AdminRoutes.reports:
        return const ReportsExportView();
      case AdminRoutes.administrators:
        return const Administrators();
      case AdminRoutes.permissions:
        return const PermissionsMatrixView();
      case AdminRoutes.platformSettings:
        return const PlatformSettingsView();
      case AdminRoutes.auditLogs:
        return const AuditLogsView();
      default:
        return DashboardView(
          onNavigate: (r) => setState(() => currentRoute = r),
        );
    }
  }

  Widget _buildSidebarList(AdminSessionState state, {bool closeDrawer = false}) {
    final items = state.visibleNavItems;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CivilConnect', style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 2),
              Text(
                state.role == 'super_admin' ? 'SUPER ADMIN CONSOLE' : 'ADMIN PORTAL',
                style: CivilConnectTypography.supporting(
                  color: CivilConnectColors.carbonBlack,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 16),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              dense: true,
              selected: currentRoute == item.route,
              selectedTileColor: CivilConnectColors.signatureYellow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: Icon(
                item.icon,
                color: CivilConnectColors.carbonBlack,
                size: 20,
              ),
              title: Text(
                item.title,
                style: CivilConnectTypography.body(weight: FontWeight.w600),
              ),
              onTap: () {
                setState(() => currentRoute = item.route);
                if (closeDrawer) Navigator.pop(context);
              },
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (stage != 'console' || sessionState == null) {
      return _buildAuthStage();
    }

    final state = sessionState!;
    final isWide = MediaQuery.of(context).size.width >= 960;

    return Scaffold(
      backgroundColor: CivilConnectColors.warmWhite,
      drawer: isWide
          ? null
          : Drawer(
              child: SafeArea(
                child: _buildSidebarList(state, closeDrawer: true),
              ),
            ),
      appBar: AppBar(
        title: Text(
          'CivilConnect Administration',
          style: CivilConnectTypography.cardTitle(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Chip(
              backgroundColor: CivilConnectColors.softLime,
              label: Text(
                'AAL2 · ${state.email}',
                style: CivilConnectTypography.supporting(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh Permissions',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => run(refresh),
          ),
          TextButton.icon(
            onPressed: busy
                ? null
                : () async {
                    if (!await showSignOutConfirmationDialog(context)) {
                      return;
                    }
                    await run(() async {
                      await db.auth.signOut();
                      await refresh();
                    });
                  },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign out'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (isWide)
            Container(
              width: 260,
              decoration: const BoxDecoration(
                color: CivilConnectColors.pureWhite,
                border: Border(
                  right: BorderSide(color: CivilConnectColors.borderColor),
                ),
              ),
              child: _buildSidebarList(state),
            ),
          Expanded(
            child: _buildActiveRouteContent(state),
          ),
        ],
      ),
    );
  }
}
