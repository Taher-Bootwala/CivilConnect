import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';
import '../admin_guard.dart';

class SupportTicketsAdminView extends StatefulWidget {
  final bool canManage;
  const SupportTicketsAdminView({super.key, required this.canManage});

  @override
  State<SupportTicketsAdminView> createState() => _SupportTicketsAdminViewState();
}

class _SupportTicketsAdminViewState extends State<SupportTicketsAdminView> {
  final _db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _db
        .from('support_tickets')
        .select()
        .order('created_at', ascending: false)
        .limit(100);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> _respond(Map<String, dynamic> ticket) async {
    String status = (ticket['status'] ?? 'open').toString();
    String priority = (ticket['priority'] ?? 'medium').toString();
    bool isInternal = false;
    final replyCtrl = TextEditingController();
    final resNoteCtrl = TextEditingController(
      text: (ticket['resolution_notes'] ?? '').toString(),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Ticket ${ticket['ticket_number']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${ticket['subject']}\n${ticket['description']}'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'open', child: Text('open')),
                    DropdownMenuItem(value: 'in_progress', child: Text('in_progress')),
                    DropdownMenuItem(value: 'resolved', child: Text('resolved')),
                    DropdownMenuItem(value: 'closed', child: Text('closed')),
                  ],
                  onChanged: (v) => setDlg(() => status = v ?? status),
                  decoration: const InputDecoration(labelText: 'Status'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: priority,
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('low')),
                    DropdownMenuItem(value: 'medium', child: Text('medium')),
                    DropdownMenuItem(value: 'high', child: Text('high')),
                    DropdownMenuItem(value: 'urgent', child: Text('urgent')),
                  ],
                  onChanged: (v) => setDlg(() => priority = v ?? priority),
                  decoration: const InputDecoration(labelText: 'Priority'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: replyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Reply message'),
                ),
                CheckboxListTile(
                  value: isInternal,
                  onChanged: (v) => setDlg(() => isInternal = v == true),
                  title: const Text('Internal note only'),
                ),
                TextField(
                  controller: resNoteCtrl,
                  decoration: const InputDecoration(labelText: 'Resolution notes'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save & Send'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _db.rpc('admin_update_support_ticket', params: {
        'p_ticket_id': ticket['id'],
        'p_status': status,
        'p_priority': priority,
        'p_reply': replyCtrl.text.trim(),
        'p_is_internal': isInternal,
        'p_resolution_notes': resNoteCtrl.text.trim(),
      });
      if (mounted) setState(() => _future = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Could not update support ticket.'),
          ),
        );
      }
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
              Text('Support Desk', style: CivilConnectTypography.sectionHeading()),
              OutlinedButton.icon(
                onPressed: () => setState(() => _future = _load()),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (_, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return const Center(child: Text('Unable to load support tickets.'));
                }
                final rows = snap.data!;
                if (rows.isEmpty) {
                  return const Center(child: Text('No support tickets.'));
                }
                return ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final t = rows[i];
                    return Card(
                      child: ListTile(
                        title: Text('${t['ticket_number']} · ${t['subject']}'),
                        subtitle: Text('${t['category']} · ${t['status']} · ${t['priority']}'),
                        trailing: widget.canManage
                            ? FilledButton(
                                onPressed: () => _respond(t),
                                child: const Text('Manage'),
                              )
                            : null,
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

class BannersAdminView extends StatefulWidget {
  const BannersAdminView({super.key});

  @override
  State<BannersAdminView> createState() => _BannersAdminViewState();
}

class _BannersAdminViewState extends State<BannersAdminView> {
  final _db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _db.from('banners').select().order('display_order');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final titleCtrl = TextEditingController(text: (row?['title'] ?? '').toString());
    final subCtrl = TextEditingController(text: (row?['subtitle'] ?? '').toString());
    final badgeCtrl = TextEditingController(text: (row?['badge_text'] ?? '').toString());
    final orderCtrl = TextEditingController(text: '${row?['display_order'] ?? 0}');
    String targetRole = (row?['target_role'] ?? 'customer').toString();
    bool active = row?['is_active'] != false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(row == null ? 'New Promotional Banner' : 'Edit Banner'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title *')),
                const SizedBox(height: 8),
                TextField(controller: subCtrl, decoration: const InputDecoration(labelText: 'Subtitle')),
                const SizedBox(height: 8),
                TextField(controller: badgeCtrl, decoration: const InputDecoration(labelText: 'Badge text')),
                const SizedBox(height: 8),
                TextField(controller: orderCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Display order')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: targetRole,
                  items: const [
                    DropdownMenuItem(value: 'customer', child: Text('Customer')),
                    DropdownMenuItem(value: 'worker', child: Text('Worker')),
                    DropdownMenuItem(value: 'all', child: Text('All')),
                  ],
                  onChanged: (v) => setDlg(() => targetRole = v ?? 'customer'),
                ),
                SwitchListTile(
                  value: active,
                  onChanged: (v) => setDlg(() => active = v),
                  title: const Text('Active'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final payload = {
      'title': titleCtrl.text.trim(),
      'subtitle': subCtrl.text.trim(),
      'badge_text': badgeCtrl.text.trim(),
      'target_role': targetRole,
      'display_order': int.tryParse(orderCtrl.text.trim()) ?? 0,
      'is_active': active,
    };
    if (row == null) {
      await _db.from('banners').insert(payload);
    } else {
      await _db.from('banners').update(payload).eq('id', row['id']);
    }
    if (mounted) setState(() => _future = _load());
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
              Text('Promotional Banners', style: CivilConnectTypography.sectionHeading()),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Banner'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (_, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) return const Center(child: Text('Unable to load banners.'));
                final rows = snap.data!;
                return ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final b = rows[i];
                    return Card(
                      child: ListTile(
                        title: Text('${b['title']} (${b['target_role']})'),
                        subtitle: Text('${b['subtitle'] ?? ''} · Active: ${b['is_active']}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(b),
                        ),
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

class NotificationsBroadcastView extends StatefulWidget {
  const NotificationsBroadcastView({super.key});

  @override
  State<NotificationsBroadcastView> createState() =>
      _NotificationsBroadcastViewState();
}

class _NotificationsBroadcastViewState extends State<NotificationsBroadcastView> {
  final _db = Supabase.instance.client;
  final _titleCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  final _userIdCtrl = TextEditingController();
  String _targetRole = 'all';
  bool _sending = false;

  Future<void> _send() async {
    if (_titleCtrl.text.trim().isEmpty || _msgCtrl.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      final res = await _db.functions.invoke('admin-operations', body: {
        'action': 'broadcast_notification',
        'target_role': _targetRole,
        if (_userIdCtrl.text.trim().isNotEmpty)
          'target_user_id': _userIdCtrl.text.trim(),
        'title': _titleCtrl.text.trim(),
        'message': _msgCtrl.text.trim(),
      });
      if (!mounted) return;
      final count = (res.data as Map?)?['recipients'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('Dispatched notification to $count account(s).'),
        ),
      );
      _titleCtrl.clear();
      _msgCtrl.clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Notification broadcast failed.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Notifications Dispatch Center',
            style: CivilConnectTypography.sectionHeading()),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _targetRole,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('All Active Customers & Workers')),
            DropdownMenuItem(value: 'customer', child: Text('All Active Customers')),
            DropdownMenuItem(value: 'worker', child: Text('All Active Workers')),
          ],
          onChanged: (v) => setState(() => _targetRole = v ?? 'all'),
          decoration: const InputDecoration(labelText: 'Audience'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _userIdCtrl,
          decoration: const InputDecoration(
            labelText: 'Specific User UUID (optional, overrides audience)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(labelText: 'Notification Title *'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _msgCtrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Message Body *'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.send_rounded),
          label: Text(_sending ? 'Dispatching...' : 'Send Notification'),
        ),
      ],
    );
  }
}

class ReportsExportView extends StatefulWidget {
  const ReportsExportView({super.key});

  @override
  State<ReportsExportView> createState() => _ReportsExportViewState();
}

class _ReportsExportViewState extends State<ReportsExportView> {
  final _db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _db
        .from('bookings')
        .select('booking_code, status, customer_id, labor_id, scheduled_at, created_at')
        .order('created_at', ascending: false)
        .limit(500);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return const Center(child: Text('Unable to load report data.'));
          final rows = snap.data!;
          final byStatus = <String, int>{};
          for (final r in rows) {
            final s = (r['status'] ?? 'UNKNOWN').toString();
            byStatus[s] = (byStatus[s] ?? 0) + 1;
          }
          final csvBuffer = StringBuffer('booking_code,status,customer_id,labor_id,scheduled_at\n');
          for (final r in rows) {
            csvBuffer.writeln(
              [
                sanitizeCsvCell(r['booking_code']),
                sanitizeCsvCell(r['status']),
                sanitizeCsvCell(r['customer_id']),
                sanitizeCsvCell(r['labor_id']),
                sanitizeCsvCell(r['scheduled_at']),
              ].join(','),
            );
          }

          return ListView(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Operational & Financial Reports',
                      style: CivilConnectTypography.sectionHeading()),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: csvBuffer.toString()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Copied ${rows.length} booking rows as CSV to clipboard.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_all_rounded),
                    label: const Text('Copy Bookings CSV'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Booking Status Distribution (${rows.length} recent records)',
                  style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 10),
              for (final entry in byStatus.entries)
                ListTile(
                  title: Text(entry.key.replaceAll('_', ' ')),
                  trailing: Text('${entry.value}', style: CivilConnectTypography.body(weight: FontWeight.w600)),
                ),
            ],
          );
        },
      ),
    );
  }
}
