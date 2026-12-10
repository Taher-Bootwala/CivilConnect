import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';
import 'lib/admin_guard.dart';

class Administrators extends StatefulWidget {
  const Administrators({super.key});
  @override
  State<Administrators> createState() => _AdministratorsState();
}

class _AdministratorsState extends State<Administrators> {
  final db = Supabase.instance.client;
  final inviteEmailCtrl = TextEditingController();
  late Future<List<List<Map<String, dynamic>>>> records = load();

  @override
  void dispose() {
    inviteEmailCtrl.dispose();
    super.dispose();
  }

  Future<List<List<Map<String, dynamic>>>> load() => Future.wait([
        db
            .from('profiles')
            .select('id, email, full_name, is_active')
            .eq('role', 'admin')
            .order('email')
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
        db
            .from('admin_permissions')
            .select()
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
        db
            .from('admin_invitations')
            .select('email, id, accepted_at, revoked_at, expires_at')
            .order('created_at', ascending: false)
            .limit(100)
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
        db
            .from('permissions')
            .select()
            .order('module')
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
        db
            .from('permission_templates')
            .select()
            .order('name')
            .then((v) => List<Map<String, dynamic>>.from(v as List)),
      ]);

  Future<void> change(Future<void> Function() op) async {
    try {
      await op();
      if (mounted) setState(() => records = load());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Could not update administrator access. Check permissions and target status.'),
          ),
        );
      }
    }
  }

  Future<void> edit(
    Map<String, dynamic> admin,
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> catalog,
    List<Map<String, dynamic>> templates,
  ) async {
    bool active = admin['is_active'] == true;
    final permissions = rows
        .where((r) => r['admin_id'] == admin['id'])
        .map((r) => r['permission'] as String)
        .toSet();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('${admin['email'] ?? admin['id']}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    title: const Text('Account Active'),
                    value: active,
                    onChanged: (v) => setDlg(() => active = v),
                  ),
                  if (templates.isNotEmpty) ...[
                    const Divider(),
                    Text('Quick Presets',
                        style: CivilConnectTypography.supporting()),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in templates)
                          ActionChip(
                            label: Text('${t['name']}'),
                            onPressed: () => setDlg(() {
                              permissions
                                ..clear()
                                ..addAll(
                                  (t['permissions'] as List)
                                      .map((e) => '$e')
                                      .where((code) => !AdminSessionState
                                          .superAdminOnlyPermissions
                                          .contains(code)),
                                );
                            }),
                          ),
                      ],
                    ),
                  ],
                  const Divider(),
                  for (final p in catalog.where(
                    (c) => !AdminSessionState.superAdminOnlyPermissions
                        .contains(c['code']),
                  ))
                    CheckboxListTile(
                      dense: true,
                      title: Text('${p['code']}'),
                      subtitle: Text('${p['module']} · ${p['description']}'),
                      value: permissions.contains(p['code']),
                      onChanged: (v) => setDlg(() {
                        if (v == true) {
                          permissions.add(p['code'] as String);
                        } else {
                          permissions.remove(p['code']);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Access & Permissions'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await change(() async {
        await db.rpc('manage_admin', params: {
          'target': admin['id'],
          'active': active,
          'permissions': permissions.toList(),
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: FutureBuilder<List<List<Map<String, dynamic>>>>(
        future: records,
        builder: (c, s) {
          if (s.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => records = load()),
                child: const Text('Retry loading administrators'),
              ),
            );
          }
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final admins = s.data![0];
          final assignedPerms = s.data![1];
          final invitations = s.data![2];
          final catalog = s.data![3];
          final templates = s.data![4];

          return ListView(
            children: [
              Text('Administrators & Invitations',
                  style: CivilConnectTypography.sectionHeading()),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: CivilConnectColors.warningSurface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: CivilConnectColors.signatureYellow),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Invite New Administrator',
                        style: CivilConnectTypography.cardTitle()),
                    const SizedBox(height: 4),
                    Text(
                      'Sends a single-use 24-hour invitation email bound to the recipient. Recipient must set password and enroll TOTP MFA before gaining access.',
                      style: CivilConnectTypography.supporting(),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: inviteEmailCtrl,
                            decoration: const InputDecoration(
                              hintText: 'work.email@civilconnect.in',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: () => change(() async {
                            final addr = inviteEmailCtrl.text.trim();
                            if (addr.isEmpty) return;
                            await db.functions.invoke('invite-admin', body: {
                              'email': addr,
                            });
                            inviteEmailCtrl.clear();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: CivilConnectColors.success,
                                  content: Text('Invitation dispatched.'),
                                ),
                              );
                            }
                          }),
                          child: const Text('Send Invite'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Active & Suspended Administrators (${admins.length})',
                  style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 8),
              if (admins.isEmpty) const Text('No administrators yet.'),
              for (final a in admins)
                Card(
                  child: ListTile(
                    title: Text('${a['email'] ?? a['id']}'),
                    subtitle: Text(
                      '${a['is_active'] == true ? 'Active' : 'Suspended'} · ${assignedPerms.where((r) => r['admin_id'] == a['id']).length} permission(s)',
                    ),
                    trailing: FilledButton(
                      onPressed: () => edit(a, assignedPerms, catalog, templates),
                      child: const Text('Edit Access'),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Text('Pending & Past Invitations (${invitations.length})',
                  style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 8),
              if (invitations.isEmpty) const Text('No invitations yet.'),
              for (final i in invitations)
                Card(
                  child: ListTile(
                    title: Text('${i['email']}'),
                    subtitle: Text(
                      i['accepted_at'] != null
                          ? 'Accepted at ${i['accepted_at']}'
                          : i['revoked_at'] != null
                              ? 'Revoked'
                              : 'Expires ${i['expires_at']}',
                    ),
                    trailing: i['accepted_at'] == null && i['revoked_at'] == null
                        ? OutlinedButton(
                            onPressed: () => change(() async {
                              await db.rpc('revoke_admin_invitation', params: {
                                'invitation': i['id'],
                              });
                            }),
                            child: const Text('Revoke'),
                          )
                        : null,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
