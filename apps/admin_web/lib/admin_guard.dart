import 'admin_routes.dart';

class AdminSessionState {
  final String userId;
  final String email;
  final String role; // 'admin' | 'super_admin'
  final bool isActive;
  final bool isMfaVerified; // AAL2
  final Set<String> permissions;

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
