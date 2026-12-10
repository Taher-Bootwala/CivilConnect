import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';

class PermissionsMatrixView extends StatefulWidget {
  const PermissionsMatrixView({super.key});

  @override
  State<PermissionsMatrixView> createState() => _PermissionsMatrixViewState();
}

class _PermissionsMatrixViewState extends State<PermissionsMatrixView> {
  final _db = Supabase.instance.client;
  late Future<List<List<Map<String, dynamic>>>> _future = _load();

  Future<List<List<Map<String, dynamic>>>> _load() => Future.wait([
        _db
            .from('permissions')
            .select()
            .order('module')
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
        _db
            .from('permission_templates')
            .select()
            .order('name')
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
      ]);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          final perms = snap.data![0];
          final templates = snap.data![1];
          return ListView(
            children: [
              Text('RBAC Permissions Catalog & Templates',
                  style: CivilConnectTypography.sectionHeading()),
              const SizedBox(height: 16),
              Text('Role Templates', style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 8),
              for (final t in templates)
                Card(
                  child: ListTile(
                    title: Text('${t['name']}'),
                    subtitle: Text(
                      '${t['description']}\nPermissions: ${(t['permissions'] as List).join(', ')}',
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Text('Granular Permission Registry (${perms.length})',
                  style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 8),
              for (final p in perms)
                ListTile(
                  title: Text('${p['code']} (${p['module']})'),
                  subtitle: Text('${p['description']}'),
                ),
            ],
          );
        },
      ),
    );
  }
}

class PlatformSettingsView extends StatefulWidget {
  const PlatformSettingsView({super.key});

  @override
  State<PlatformSettingsView> createState() => _PlatformSettingsViewState();
}

class _PlatformSettingsViewState extends State<PlatformSettingsView> {
  final _db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _db.from('app_config').select().order('key');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> _editSetting(Map<String, dynamic> row) async {
    final key = row['key'] as String;
    final val = row['value'];
    if (key == 'maintenance_mode' && val is Map) {
      bool enabled = val['enabled'] == true;
      final msgCtrl = TextEditingController(text: '${val['message'] ?? ''}');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: const Text('Maintenance Mode Control'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('Enable Maintenance Mode'),
                  value: enabled,
                  onChanged: (v) => setDlg(() => enabled = v),
                ),
                TextField(
                  controller: msgCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Public notice message'),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
            ],
          ),
        ),
      );
      if (ok != true) return;
      await _db.rpc('admin_update_setting', params: {
        'p_key': key,
        'p_value': {'enabled': enabled, 'message': msgCtrl.text.trim()},
      });
      if (mounted) setState(() => _future = _load());
      return;
    }

    final ctrl = TextEditingController(text: jsonEncode(val));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Setting: $key'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'JSON Value'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final decoded = jsonDecode(ctrl.text.trim());
      await _db.rpc('admin_update_setting', params: {
        'p_key': key,
        'p_value': decoded,
      });
      if (mounted) setState(() => _future = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Invalid JSON payload or access denied.'),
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
              Text('Platform Settings & Maintenance Mode',
                  style: CivilConnectTypography.sectionHeading()),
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
                if (snap.hasError) return Center(child: Text('${snap.error}'));
                final rows = snap.data!;
                return ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    return Card(
                      child: ListTile(
                        title: Text('${r['key']}'),
                        subtitle: Text('${r['description'] ?? ''}\nValue: ${jsonEncode(r['value'])}'),
                        trailing: FilledButton(
                          onPressed: () => _editSetting(r),
                          child: const Text('Configure'),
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

class AuditLogsView extends StatefulWidget {
  const AuditLogsView({super.key});

  @override
  State<AuditLogsView> createState() => _AuditLogsViewState();
}

class _AuditLogsViewState extends State<AuditLogsView> {
  final _db = Supabase.instance.client;
  String _search = '';
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _db
        .from('audit_logs')
        .select()
        .order('created_at', ascending: false)
        .limit(200);
    return List<Map<String, dynamic>>.from(rows as List);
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
              Text('Immutable Administrative Audit Logs',
                  style: CivilConnectTypography.sectionHeading()),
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
              hintText: 'Filter by action, entity type, or actor UUID...',
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (_, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) return Center(child: Text('${snap.error}'));
                final rows = snap.data!.where((r) {
                  if (_search.isEmpty) return true;
                  final hay =
                      '${r['action']} ${r['entity_type']} ${r['entity_id'] ?? ''} ${r['actor_id'] ?? ''}'
                          .toLowerCase();
                  return hay.contains(_search);
                }).toList();

                return ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final log = rows[i];
                    return Card(
                      child: ExpansionTile(
                        title: Text('${log['action']} · ${log['entity_type']} (${log['entity_id'] ?? '-'})'),
                        subtitle: Text('Actor: ${log['actor_id'] ?? 'system'} · ${log['created_at']}'),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: SelectableText(
                              'Old: ${jsonEncode(log['old_data'])}\nNew: ${jsonEncode(log['new_data'])}',
                            ),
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
