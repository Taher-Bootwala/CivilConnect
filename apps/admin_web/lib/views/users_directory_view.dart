import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';

class UsersDirectoryView extends StatefulWidget {
  final String targetRole; // 'worker' or 'customer'
  final bool canManage;

  const UsersDirectoryView({
    super.key,
    required this.targetRole,
    required this.canManage,
  });

  @override
  State<UsersDirectoryView> createState() => _UsersDirectoryViewState();
}

class _UsersDirectoryViewState extends State<UsersDirectoryView> {
  final _db = Supabase.instance.client;
  String _search = '';
  late Future<List<Map<String, dynamic>>> _future = _load();

  bool get _isWorker => widget.targetRole == 'worker';

  Future<List<Map<String, dynamic>>> _load() async {
    if (_isWorker) {
      final rows = await _db
          .from('profiles')
          .select(
            'id, full_name, email, phone, is_active, created_at, labor_profiles(application_status, kyc_status, is_online, is_cash_locked, platform_dues_paise, cash_limit_paise, rating_avg, completed_jobs_count)',
          )
          .eq('role', 'worker')
          .order('created_at', ascending: false)
          .limit(200);
      return List<Map<String, dynamic>>.from(rows as List);
    }
    final rows = await _db
        .from('profiles')
        .select(
          'id, full_name, email, phone, is_active, created_at, customer_profiles(default_address, strikes_count, outstanding_penalty_paise)',
        )
        .eq('role', 'customer')
        .order('created_at', ascending: false)
        .limit(200);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> _toggleStatus(Map<String, dynamic> user) async {
    final currentlyActive = user['is_active'] == true;
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(currentlyActive ? 'Suspend Account' : 'Reactivate Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${user['full_name'] ?? user['email'] ?? user['id']}'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Mandatory audit reason *',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (reasonCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: Text(currentlyActive ? 'Suspend' : 'Reactivate'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.rpc('admin_toggle_user_status', params: {
        'p_user_id': user['id'],
        'p_active': !currentlyActive,
        'p_reason': reasonCtrl.text.trim(),
      });
      if (!mounted) return;
      setState(() => _future = _load());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Moderation update denied or failed.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _isWorker ? 'Workers Directory' : 'Customers Directory',
                style: CivilConnectTypography.sectionHeading(),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _future = _load()),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Filter by name, email, or phone...',
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return const Center(child: Text('Unable to load user directory.'));
                }
                final rows = snap.data!.where((r) {
                  if (_search.isEmpty) return true;
                  final hay =
                      '${r['full_name'] ?? ''} ${r['email'] ?? ''} ${r['phone'] ?? ''}'
                          .toLowerCase();
                  return hay.contains(_search);
                }).toList();

                if (rows.isEmpty) {
                  return const Center(child: Text('No matching accounts.'));
                }

                return ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final u = rows[i];
                    final active = u['is_active'] == true;
                    final lp = u['labor_profiles'];
                    final cp = u['customer_profiles'];
                    final extra = _isWorker && lp is Map
                        ? 'Status: ${lp['application_status']} · KYC: ${lp['kyc_status']} · ★ ${lp['rating_avg']} · Jobs: ${lp['completed_jobs_count']} · Dues: ₹${(((lp['platform_dues_paise'] as num?) ?? 0) / 100).toStringAsFixed(0)}'
                        : cp is Map
                            ? 'Address: ${cp['default_address'] ?? 'N/A'} · Strikes: ${cp['strikes_count'] ?? 0}'
                            : 'Active marketplace account';

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: CivilConnectColors.pureWhite,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: active
                              ? CivilConnectColors.borderColor
                              : CivilConnectColors.error,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${u['full_name'] ?? 'Unnamed'} (${active ? 'ACTIVE' : 'SUSPENDED'})',
                                  style: CivilConnectTypography.body(weight: FontWeight.w600),
                                ),
                                Text(
                                  '${u['email'] ?? 'no-email'} · ${u['phone'] ?? 'no-phone'}',
                                  style: CivilConnectTypography.supporting(),
                                ),
                                const SizedBox(height: 4),
                                Text(extra, style: CivilConnectTypography.supporting()),
                              ],
                            ),
                          ),
                          if (widget.canManage)
                            OutlinedButton(
                              onPressed: () => _toggleStatus(u),
                              child: Text(active ? 'Suspend' : 'Reactivate'),
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
