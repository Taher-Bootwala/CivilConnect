import 'admin_routes.dart';

class AdminSessionState {
  final String userId;
  final String email;
  final String role; // 'admin' | 'super_admin'
  final bool isActive;
  final bool isMfaVerified; // AAL2
  final Set<String> permissions;

  static const Set<String> superAdminOnlyPermissions = {
    'admins.manage',
    'permissions.manage',
    'settings.manage',
    'financials.refund',
    'dues.manage',
    'audit.view',
  };

  const AdminSessionState({
    required this.userId,
    required this.email,
    required this.role,
    required this.isActive,
    required this.isMfaVerified,
    required this.permissions,
  });

  bool get isSuperAdmin => role == 'super_admin' && isActive && isMfaVerified;
  bool get isAuthorizedAdmin =>
      (role == 'admin' || role == 'super_admin') && isActive && isMfaVerified;

  bool hasPermission(String? code) {
    if (!isAuthorizedAdmin) return false;
    if (role == 'super_admin') return true;
    if (code == null || code.isEmpty) return true;
    if (superAdminOnlyPermissions.contains(code)) return false;
    return permissions.contains(code);
  }

  bool canAccessItem(AdminNavItem item) {
    if (!isAuthorizedAdmin) return false;
    if (item.superAdminOnly && !isSuperAdmin) return false;
    return hasPermission(item.requiredPermission);
  }

  List<AdminNavItem> get visibleNavItems =>
      AdminRoutes.navItems.where(canAccessItem).toList();

  String firstAllowedRoute() {
    final visible = visibleNavItems;
    if (visible.isNotEmpty) return visible.first.route;
    return AdminRoutes.dashboard;
  }
}

/// Neutralizes CSV / spreadsheet formula injection (CWE-1236) and applies RFC 4180 quoting.
String sanitizeCsvCell(Object? value) {
  final raw = (value ?? '').toString().replaceAll(RegExp(r'[\r\n]+'), ' ');
  final trimmedLeft = raw.trimLeft();
  final dangerousStart = RegExp(r'^[=+\-@]');
  final needsFormulaEscape =
      dangerousStart.hasMatch(trimmedLeft) ||
      raw.startsWith('\t') ||
      raw.startsWith('\r');
  final safe = needsFormulaEscape ? "'$raw" : raw;
  final escaped = safe.replaceAll('"', '""');
  return '"$escaped"';
}

bool isStrongAdminPassword(String password) =>
    password.length >= 12 &&
    RegExp(r'[A-Z]').hasMatch(password) &&
    RegExp(r'[a-z]').hasMatch(password) &&
    RegExp(r'\d').hasMatch(password) &&
    RegExp(r'[^A-Za-z0-9]').hasMatch(password);
