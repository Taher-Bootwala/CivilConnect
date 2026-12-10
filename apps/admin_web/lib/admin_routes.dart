import 'package:flutter/material.dart';

class AdminNavItem {
  final String route;
  final String title;
  final String section;
  final IconData icon;
  final String? requiredPermission;
  final bool superAdminOnly;

  const AdminNavItem({
    required this.route,
    required this.title,
    required this.section,
    required this.icon,
    this.requiredPermission,
    this.superAdminOnly = false,
  });
}

class AdminRoutes {
  static const String login = '/login';
  static const String acceptInvite = '/invitation/accept';
  static const String resetPassword = '/password/reset';
  static const String mfaSetup = '/mfa/setup';
  static const String mfaVerify = '/mfa/verify';

  static const String dashboard = '/dashboard';
  static const String workerApplications = '/workers/applications';
  static const String workers = '/workers';
  static const String customers = '/customers';
  static const String categories = '/categories';
  static const String services = '/services';
  static const String bookings = '/bookings';
  static const String transactions = '/transactions';
  static const String platformDues = '/platform-dues';
  static const String support = '/support';
  static const String banners = '/banners';
  static const String notifications = '/notifications';
  static const String reports = '/reports';
  static const String administrators = '/administrators';
  static const String superAdmins = '/super-admins';
  static const String permissions = '/permissions';
  static const String platformSettings = '/platform-settings';
  static const String auditLogs = '/audit-logs';

  static const List<AdminNavItem> navItems = [
    AdminNavItem(
      route: dashboard,
      title: 'Dashboard',
      section: 'Overview',
      icon: Icons.space_dashboard_outlined,
      requiredPermission: 'dashboard.view',
    ),
    AdminNavItem(
      route: workerApplications,
      title: 'Worker Applications',
      section: 'Operations',
      icon: Icons.verified_user_outlined,
      requiredPermission: 'workers.review',
    ),
    AdminNavItem(
      route: workers,
      title: 'Workers Directory',
      section: 'Operations',
      icon: Icons.engineering_outlined,
      requiredPermission: 'workers.view',
    ),
    AdminNavItem(
      route: customers,
      title: 'Customers',
      section: 'Operations',
      icon: Icons.people_outline_rounded,
      requiredPermission: 'customers.view',
    ),
    AdminNavItem(
      route: bookings,
      title: 'Bookings & Disputes',
      section: 'Operations',
      icon: Icons.event_note_outlined,
      requiredPermission: 'bookings.view',
    ),
    AdminNavItem(
      route: categories,
      title: 'Categories & Services',
      section: 'Catalogue',
      icon: Icons.category_outlined,
      requiredPermission: 'catalog.manage',
    ),
    AdminNavItem(
      route: transactions,
      title: 'Transactions & Ledger',
      section: 'Finance & Risk',
      icon: Icons.receipt_long_outlined,
      requiredPermission: 'financials.view',
    ),
    AdminNavItem(
      route: platformDues,
      title: 'Platform Dues',
      section: 'Finance & Risk',
      icon: Icons.account_balance_wallet_outlined,
      requiredPermission: 'dues.manage',
    ),
    AdminNavItem(
      route: support,
      title: 'Support Desk',
      section: 'Engagement',
      icon: Icons.support_agent_outlined,
      requiredPermission: 'support.view',
    ),
    AdminNavItem(
      route: banners,
      title: 'Banners',
      section: 'Engagement',
      icon: Icons.campaign_outlined,
      requiredPermission: 'banners.manage',
    ),
    AdminNavItem(
      route: notifications,
      title: 'Notifications',
      section: 'Engagement',
      icon: Icons.notifications_active_outlined,
      requiredPermission: 'notifications.manage',
    ),
    AdminNavItem(
      route: reports,
      title: 'Reports & Export',
      section: 'Engagement',
      icon: Icons.analytics_outlined,
      requiredPermission: 'reports.view',
    ),
    AdminNavItem(
      route: administrators,
      title: 'Administrators',
      section: 'Super Admin',
      icon: Icons.admin_panel_settings_outlined,
      requiredPermission: 'admins.manage',
    ),
    AdminNavItem(
      route: superAdmins,
      title: 'Manage Super Admins',
      section: 'Super Admin',
      icon: Icons.security_rounded,
      requiredPermission: 'admins.manage',
      superAdminOnly: true,
    ),
    AdminNavItem(
      route: permissions,
      title: 'Permissions Matrix',
      section: 'Super Admin',
      icon: Icons.lock_person_outlined,
      requiredPermission: 'permissions.manage',
    ),
    AdminNavItem(
      route: platformSettings,
      title: 'Platform Settings',
      section: 'Super Admin',
      icon: Icons.tune_rounded,
      requiredPermission: 'settings.manage',
    ),
    AdminNavItem(
      route: auditLogs,
      title: 'Audit Logs',
      section: 'Super Admin',
      icon: Icons.history_edu_outlined,
      requiredPermission: 'audit.view',
    ),
  ];
}
