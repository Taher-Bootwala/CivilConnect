import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';

class BookingsDisputesView extends StatefulWidget {
  final bool canManageBookings;
  final bool canResolveDisputes;

  const BookingsDisputesView({
    super.key,
    required this.canManageBookings,
    required this.canResolveDisputes,
  });

  @override
  State<BookingsDisputesView> createState() => _BookingsDisputesViewState();
}

class _BookingsDisputesViewState extends State<BookingsDisputesView> {
  final _db = Supabase.instance.client;
  String _statusFilter = 'ALL';
  late Future<List<List<Map<String, dynamic>>>> _future = _load();

  Future<List<List<Map<String, dynamic>>>> _load() {
    return Future.wait([
      _db
          .from('bookings')
          .select(
            'id, booking_code, status, customer_id, labor_id, scheduled_at, address_snapshot, problem_description, created_at',
          )
          .order('created_at', ascending: false)
          .limit(150)
          .then((v) => List<Map<String, dynamic>>.from(v as List)),
      _db
          .from('disputes')
          .select(
            'id, booking_id, quote_id, reason, proposed_counter_amount_paise, status, admin_resolution_note, created_at',
          )
          .order('created_at', ascending: false)
          .limit(100)
          .then((v) => List<Map<String, dynamic>>.from(v as List)),
    ]);
  }

  Future<void> _cancelBooking(Map<String, dynamic> b) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel ${b['booking_code']}'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(labelText: 'Mandatory audit reason *'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () {
              if (reasonCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.rpc('cancel_booking', params: {
        'p_booking_id': b['id'],
        'p_reason': reasonCtrl.text.trim(),
      });
      if (mounted) setState(() => _future = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Could not cancel booking.'),
          ),
        );
      }
    }
  }

  Future<void> _reassignBooking(Map<String, dynamic> b) async {
    final workerIdCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reassign ${b['booking_code']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: workerIdCtrl,
              decoration: const InputDecoration(labelText: 'Eligible Worker UUID *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason for reassignment *'),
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
              if (workerIdCtrl.text.trim().isEmpty || reasonCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Reassign'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.functions.invoke('admin-operations', body: {
        'action': 'reassign_booking',
        'booking_id': b['id'],
        'labor_id': workerIdCtrl.text.trim(),
        'reason': reasonCtrl.text.trim(),
      });
      if (mounted) setState(() => _future = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Could not reassign booking.'),
          ),
        );
      }
    }
  }

  Future<void> _resolveDispute(Map<String, dynamic> d) async {
    final laborRupeesCtrl = TextEditingController();
    final materialRupeesCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arbitrate Quote Dispute'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Customer reason: ${d['reason']}'),
            if (d['proposed_counter_amount_paise'] != null)
              Text(
                'Proposed counter: ₹${((d['proposed_counter_amount_paise'] as num) / 100).toStringAsFixed(0)}',
              ),
            const SizedBox(height: 12),
            TextField(
              controller: laborRupeesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Final Labor Charge (₹) *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: materialRupeesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Final Material Charge (₹)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Resolution Note *'),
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
              final l = int.tryParse(laborRupeesCtrl.text.trim());
              if (l == null || l <= 0 || noteCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Finalize Decision'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _db.functions.invoke('admin-dispute-resolution', body: {
        'dispute_id': d['id'],
        'final_labor_paise': int.parse(laborRupeesCtrl.text.trim()) * 100,
        'final_material_paise':
            (int.tryParse(materialRupeesCtrl.text.trim()) ?? 0) * 100,
        'admin_resolution_note': noteCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('Dispute arbitrated and moved to payment pending.'),
        ),
      );
      setState(() => _future = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Dispute resolution failed.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const filters = [
      'ALL',
      'REQUESTED',
      'IN_PROGRESS',
      'DISPUTED',
      'PAYMENT_PENDING',
      'PAID',
      'CLOSED',
    ];

    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Bookings & Quote Disputes',
                    style: CivilConnectTypography.sectionHeading()),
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
                Tab(text: 'Live & Historical Bookings'),
                Tab(text: 'Open & Resolved Disputes'),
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
                    return Center(child: Text('Load error: ${snap.error}'));
                  }
                  final allBookings = snap.data![0];
                  final disputes = snap.data![1];
                  final filtered = _statusFilter == 'ALL'
                      ? allBookings
                      : allBookings
                          .where((b) => b['status'] == _statusFilter)
                          .toList();

                  return TabBarView(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final f in filters)
                                ChoiceChip(
                                  label: Text(f.replaceAll('_', ' ')),
                                  selected: _statusFilter == f,
                                  onSelected: (_) =>
                                      setState(() => _statusFilter = f),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final b = filtered[i];
                                final st = (b['status'] ?? '').toString();
                                final terminal = [
                                  'PAID',
                                  'CLOSED',
                                  'CANCELLED_BY_CUSTOMER',
                                  'CANCELLED_BY_WORKER',
                                  'CANCELLED_BY_ADMIN',
                                ].contains(st);

                                return Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: CivilConnectColors.pureWhite,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: CivilConnectColors.borderColor,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            '${b['booking_code']} · $st',
                                            style:
                                                CivilConnectTypography.body(weight: FontWeight.w600),
                                          ),
                                          if (widget.canManageBookings &&
                                              !terminal)
                                            Wrap(
                                              spacing: 8,
                                              children: [
                                                OutlinedButton(
                                                  onPressed: () =>
                                                      _reassignBooking(b),
                                                  child: const Text('Reassign'),
                                                ),
                                                TextButton(
                                                  onPressed: () =>
                                                      _cancelBooking(b),
                                                  child: const Text('Cancel',
                                                      style: TextStyle(
                                                          color:
                                                              CivilConnectColors
                                                                  .error)),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                      Text(
                                        '${b['problem_description'] ?? ''}',
                                        style: CivilConnectTypography.body(),
                                      ),
                                      Text(
                                        'Address: ${b['address_snapshot'] ?? ''} · Pro: ${b['labor_id'] ?? 'Unassigned'}',
                                        style: CivilConnectTypography.supporting(),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      ListView.separated(
                        itemCount: disputes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final d = disputes[i];
                          final open = d['status'] == 'open';
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: CivilConnectColors.pureWhite,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: open
                                    ? CivilConnectColors.error
                                    : CivilConnectColors.borderColor,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Booking ${d['booking_id']} · ${d['status']}',
                                        style:
                                            CivilConnectTypography.body(weight: FontWeight.w600),
                                      ),
                                      Text('Reason: ${d['reason']}',
                                          style: CivilConnectTypography.body()),
                                      if (d['admin_resolution_note'] != null)
                                        Text(
                                          'Resolution: ${d['admin_resolution_note']}',
                                          style:
                                              CivilConnectTypography.supporting(),
                                        ),
                                    ],
                                  ),
                                ),
                                if (widget.canResolveDisputes && open)
                                  FilledButton(
                                    onPressed: () => _resolveDispute(d),
                                    child: const Text('Arbitrate'),
                                  ),
                              ],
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
