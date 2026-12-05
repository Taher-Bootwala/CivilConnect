import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';

class DashboardView extends StatefulWidget {
  final void Function(String route) onNavigate;
  const DashboardView({super.key, required this.onNavigate});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  final _db = Supabase.instance.client;
  late Future<Map<String, dynamic>> _summaryFuture = _loadSummary();

  Future<Map<String, dynamic>> _loadSummary() async {
    final res = await _db.rpc('admin_dashboard_summary');
    return Map<String, dynamic>.from(res as Map);
  }

  String _rupees(dynamic paise) {
    final val = ((paise as num?) ?? 0) / 100.0;
    return '₹${val.toStringAsFixed(0)}';
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required IconData icon,
    Color bg = CivilConnectColors.pureWhite,
    VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: CivilConnectColors.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: CivilConnectTypography.supporting(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, size: 20, color: CivilConnectColors.carbonBlack),
              ],
            ),
            const SizedBox(height: 12),
            Text(value, style: CivilConnectTypography.sectionHeading()),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _summaryFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Unable to load executive metrics (check dashboard.view permission).'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => setState(() => _summaryFuture = _loadSummary()),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        final d = snap.data!;
        final maint = d['maintenance_mode'] is Map
            ? Map<String, dynamic>.from(d['maintenance_mode'] as Map)
            : <String, dynamic>{};
        final maintEnabled = maint['enabled'] == true;

        return RefreshIndicator(
          onRefresh: () async => setState(() => _summaryFuture = _loadSummary()),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Platform Operations Overview',
                          style: CivilConnectTypography.sectionHeading()),
                      Text('Live PostgreSQL metrics verified under AAL2 session',
                          style: CivilConnectTypography.supporting()),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _summaryFuture = _loadSummary()),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              if (maintEnabled) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.peachCoral,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: CivilConnectColors.error),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          color: CivilConnectColors.error),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Maintenance Mode ACTIVE: ${maint['message'] ?? ''}',
                          style: CivilConnectTypography.body(weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth > 1050
                      ? 4
                      : constraints.maxWidth > 680
                          ? 2
                          : 1;
                  return GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: cols,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: cols == 1 ? 2.6 : 1.75,
                    children: [
                      _kpiCard(
                        label: 'Customers',
                        value: '${d['total_customers'] ?? 0}',
                        icon: Icons.people_outline,
                        onTap: () => widget.onNavigate('/customers'),
                      ),
                      _kpiCard(
                        label: 'Approved / Total Workers',
                        value:
                            '${d['approved_workers'] ?? 0} / ${d['total_workers'] ?? 0}',
                        icon: Icons.engineering_outlined,
                        onTap: () => widget.onNavigate('/workers'),
                      ),
                      _kpiCard(
                        label: 'Pending Applications',
                        value: '${d['pending_applications'] ?? 0}',
                        icon: Icons.verified_user_outlined,
                        bg: CivilConnectColors.warningSurface,
                        onTap: () => widget.onNavigate('/workers/applications'),
                      ),
                      _kpiCard(
                        label: 'Online / Cash-Locked Pros',
                        value:
                            '${d['online_workers'] ?? 0} / ${d['cash_locked_workers'] ?? 0}',
                        icon: Icons.bolt_rounded,
                        bg: CivilConnectColors.softSkyBlue,
                        onTap: () => widget.onNavigate('/platform-dues'),
                      ),
                      _kpiCard(
                        label: 'Total / Active Bookings',
                        value:
                            '${d['total_bookings'] ?? 0} / ${d['active_bookings'] ?? 0}',
                        icon: Icons.event_note_outlined,
                        onTap: () => widget.onNavigate('/bookings'),
                      ),
                      _kpiCard(
                        label: 'Captured GMV (Online / Cash)',
                        value:
                            '${_rupees(d['total_gmv_paise'])} (${_rupees(d['online_gmv_paise'])} / ${_rupees(d['cash_gmv_paise'])})',
                        icon: Icons.currency_rupee_rounded,
                        bg: CivilConnectColors.softLime,
                        onTap: () => widget.onNavigate('/transactions'),
                      ),
                      _kpiCard(
                        label: 'Commission Earned',
                        value: _rupees(d['total_commission_paise']),
                        icon: Icons.trending_up_rounded,
                        onTap: () => widget.onNavigate('/reports'),
                      ),
                      _kpiCard(
                        label: 'Outstanding Dues · Open Disputes/Tickets',
                        value:
                            '${_rupees(d['outstanding_dues_paise'])} · ${d['open_disputes'] ?? 0}/${d['open_tickets'] ?? 0}',
                        icon: Icons.report_problem_outlined,
                        bg: CivilConnectColors.peachCoral,
                        onTap: () => widget.onNavigate('/support'),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
