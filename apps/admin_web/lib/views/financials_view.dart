import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';

class FinancialsView extends StatefulWidget {
  final bool duesFocus;
  final bool canRefund;
  final bool canManageDues;

  const FinancialsView({
    super.key,
    required this.duesFocus,
    required this.canRefund,
    required this.canManageDues,
  });

  @override
  State<FinancialsView> createState() => _FinancialsViewState();
}

class _FinancialsViewState extends State<FinancialsView> {
  final _db = Supabase.instance.client;
  late Future<List<List<Map<String, dynamic>>>> _future = _load();

  Future<List<List<Map<String, dynamic>>>> _load() {
    return Future.wait([
      _db
          .from('payments')
          .select(
            'id, booking_id, amount_paise, payment_method, payment_status, razorpay_order_id, razorpay_payment_id, created_at',
          )
          .order('created_at', ascending: false)
          .limit(100)
          .then((v) => List<Map<String, dynamic>>.from(v as List)),
      _db
          .from('cash_settlements')
          .select('id, settlement_ref, labor_id, amount_paise, status, settled_at, created_at')
          .order('created_at', ascending: false)
          .limit(100)
          .then((v) => List<Map<String, dynamic>>.from(v as List)),
      _db
          .from('labor_profiles')
          .select('id, platform_dues_paise, cash_limit_paise, gross_cash_collected_paise, is_cash_locked')
          .order('platform_dues_paise', ascending: false)
          .limit(100)
          .then((v) => List<Map<String, dynamic>>.from(v as List)),
      _db
          .from('ledger_entries')
          .select('id, transaction_id, account_id, debit_paise, credit_paise, created_at')
          .order('created_at', ascending: false)
          .limit(100)
          .then((v) => List<Map<String, dynamic>>.from(v as List)),
    ]);
  }

  Future<void> _issueRefund(Map<String, dynamic> payment) async {
    final amtCtrl = TextEditingController(
      text: ((payment['amount_paise'] as num) / 100).toStringAsFixed(0),
    );
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Issue Payment Refund'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Refund Amount (₹) *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Mandatory audit reason *'),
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
              final r = int.tryParse(amtCtrl.text.trim());
              if (r == null || r <= 0 || reasonCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Submit Refund'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.functions.invoke('admin-operations', body: {
        'action': 'issue_refund',
        'payment_id': payment['id'],
        'amount_paise': int.parse(amtCtrl.text.trim()) * 100,
        'reason': reasonCtrl.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.success,
            content: Text('Refund recorded successfully.'),
          ),
        );
        setState(() => _future = _load());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Could not process refund.'),
          ),
        );
      }
    }
  }

  Future<void> _adjustDues(Map<String, dynamic> worker) async {
    final amtCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String direction = 'credit';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Adjust Worker Platform Dues'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: direction,
                items: const [
                  DropdownMenuItem(value: 'credit', child: Text('Credit (Reduce Dues)')),
                  DropdownMenuItem(value: 'debit', child: Text('Debit (Add Dues)')),
                ],
                onChanged: (v) => setDlg(() => direction = v ?? 'credit'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Mandatory audit reason *'),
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
                final a = int.tryParse(amtCtrl.text.trim());
                if (a == null || a <= 0 || reasonCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Apply Adjustment'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _db.rpc('admin_adjust_dues', params: {
        'p_labor_id': worker['id'],
        'p_amount_paise': int.parse(amtCtrl.text.trim()) * 100,
        'p_direction': direction,
        'p_reason': reasonCtrl.text.trim(),
      });
      if (mounted) setState(() => _future = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Could not apply dues adjustment.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      initialIndex: widget.duesFocus ? 2 : 0,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.duesFocus
                      ? 'Platform Dues & Cash Exposure'
                      : 'Financials, Razorpay & Double-Entry Ledger',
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
            const TabBar(
              tabs: [
                Tab(text: 'Payments'),
                Tab(text: 'Settlements'),
                Tab(text: 'Worker Dues'),
                Tab(text: 'Ledger Entries'),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<List<List<Map<String, dynamic>>>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return Center(child: Text('Error loading financials: ${snap.error}'));
                  }
                  final payments = snap.data![0];
                  final settlements = snap.data![1];
                  final workerDues = snap.data![2];
                  final ledger = snap.data![3];

                  return TabBarView(
                    children: [
                      ListView.builder(
                        itemCount: payments.length,
                        itemBuilder: (_, i) {
                          final p = payments[i];
                          final captured = p['payment_status'] == 'captured';
                          return Card(
                            child: ListTile(
                              title: Text(
                                '₹${((p['amount_paise'] as num) / 100).toStringAsFixed(2)} · ${p['payment_method']} (${p['payment_status']})',
                              ),
                              subtitle: Text(
                                'Order: ${p['razorpay_order_id'] ?? 'Cash'} · Payment: ${p['razorpay_payment_id'] ?? '-'}',
                              ),
                              trailing: widget.canRefund && captured
                                  ? OutlinedButton(
                                      onPressed: () => _issueRefund(p),
                                      child: const Text('Refund'),
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                      ListView.builder(
                        itemCount: settlements.length,
                        itemBuilder: (_, i) {
                          final s = settlements[i];
                          return Card(
                            child: ListTile(
                              title: Text(
                                '${s['settlement_ref']} · ₹${((s['amount_paise'] as num) / 100).toStringAsFixed(2)}',
                              ),
                              subtitle: Text(
                                'Worker: ${s['labor_id']} · Status: ${s['status']}',
                              ),
                            ),
                          );
                        },
                      ),
                      ListView.builder(
                        itemCount: workerDues.length,
                        itemBuilder: (_, i) {
                          final w = workerDues[i];
                          final locked = w['is_cash_locked'] == true;
                          return Card(
                            child: ListTile(
                              title: Text(
                                'Worker ${w['id']} ${locked ? "(CASH LOCKED)" : ""}',
                              ),
                              subtitle: Text(
                                'Dues: ₹${(((w['platform_dues_paise'] as num?) ?? 0) / 100).toStringAsFixed(2)} / Limit ₹${(((w['cash_limit_paise'] as num?) ?? 500000) / 100).toStringAsFixed(0)} · Cash Collected: ₹${(((w['gross_cash_collected_paise'] as num?) ?? 0) / 100).toStringAsFixed(0)}',
                              ),
                              trailing: widget.canManageDues
                                  ? OutlinedButton(
                                      onPressed: () => _adjustDues(w),
                                      child: const Text('Adjust Dues'),
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                      ListView.builder(
                        itemCount: ledger.length,
                        itemBuilder: (_, i) {
                          final e = ledger[i];
                          return ListTile(
                            title: Text('Account ${e['account_id']}'),
                            subtitle: Text('Txn ${e['transaction_id']}'),
                            trailing: Text(
                              'DR ₹${((e['debit_paise'] as num) / 100).toStringAsFixed(2)} / CR ₹${((e['credit_paise'] as num) / 100).toStringAsFixed(2)}',
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
