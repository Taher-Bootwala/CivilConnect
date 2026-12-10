import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';
import 'lib/admin_guard.dart';

class _SuperAdminsData {
  final List<Map<String, dynamic>> rows;
  final bool hasPasskeyColumns;

  const _SuperAdminsData({
    required this.rows,
    required this.hasPasskeyColumns,
  });
}

class ManageSuperAdminsView extends StatefulWidget {
  const ManageSuperAdminsView({super.key});

  @override
  State<ManageSuperAdminsView> createState() => _ManageSuperAdminsViewState();
}

class _ManageSuperAdminsViewState extends State<ManageSuperAdminsView> {
  final _db = Supabase.instance.client;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _requirePasskeyOnFirstLogin = true;
  bool _obscurePassword = true;
  bool _submitting = false;
  late Future<_SuperAdminsData> _future = _load();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<_SuperAdminsData> _load() async {
    try {
      final res = await _db
          .from('profiles')
          .select(
            'id, email, full_name, is_active, require_passkey_setup, passkey_enrolled_at, created_at',
          )
          .eq('role', 'super_admin')
          .order('created_at', ascending: true);
      return _SuperAdminsData(
        rows: List<Map<String, dynamic>>.from(res as List),
        hasPasskeyColumns: true,
      );
    } catch (_) {
      final fallback = await _db
          .from('profiles')
          .select('id, email, full_name, is_active, created_at')
          .eq('role', 'super_admin')
          .order('created_at', ascending: true);
      return _SuperAdminsData(
        rows: List<Map<String, dynamic>>.from(fallback as List),
        hasPasskeyColumns: false,
      );
    }
  }

  String _generateStrongPassword() {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const symbols = '!@#\$%^&*_-+=';
    const all = '$upper$lower$digits$symbols';
    final rng = Random.secure();
    final chars = <String>[
      upper[rng.nextInt(upper.length)],
      lower[rng.nextInt(lower.length)],
      digits[rng.nextInt(digits.length)],
      symbols[rng.nextInt(symbols.length)],
      for (int i = 0; i < 12; i++) all[rng.nextInt(all.length)],
    ]..shuffle(rng);
    return chars.join();
  }

  void _showFeedback(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor:
            isError ? CivilConnectColors.error : CivilConnectColors.success,
        content: Text(text),
      ),
    );
  }

  String _extractFunctionError(Object error) {
    if (error is FunctionException) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        return details['error'].toString();
      }
      if (error.status == 404) {
        return 'Edge Function manage-super-admins is not deployed yet.';
      }
      return error.reasonPhrase ?? 'Super Admin request failed (${error.status}).';
    }
    return 'Super Admin operation failed. Verify permissions and configuration.';
  }

  Future<void> _createSuperAdmin() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text;
    final fullName = _nameCtrl.text.trim();

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _showFeedback('Enter a valid email address.', isError: true);
      return;
    }
    if (!isStrongAdminPassword(password)) {
      _showFeedback(
        'Password must be at least 12 characters with uppercase, lowercase, number, and symbol.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await _db.functions.invoke(
        'manage-super-admins',
        body: {
          'action': 'create_super_admin',
          'email': email,
          'password': password,
          'full_name': fullName,
          'require_passkey_setup': _requirePasskeyOnFirstLogin,
        },
      );
      _nameCtrl.clear();
      _emailCtrl.clear();
      _passwordCtrl.clear();
      if (mounted) {
        setState(() => _future = _load());
      }
      _showFeedback(
        _requirePasskeyOnFirstLogin
            ? 'Super Admin created. First sign-in will prompt for TOTP + device passkey setup.'
            : 'Super Admin created successfully.',
      );
    } catch (e) {
      _showFeedback(_extractFunctionError(e), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _updateSuperAdmin(
    Map<String, dynamic> target, {
    bool? isActive,
    bool? requirePasskeySetup,
  }) async {
    if (isActive != null) {
      final actionLabel = isActive ? 'Reactivate' : 'Suspend';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('$actionLabel Super Admin?'),
          content: Text(
            '$actionLabel access for ${target['email'] ?? target['id']}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(actionLabel),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _submitting = true);
    try {
      await _db.functions.invoke(
        'manage-super-admins',
        body: {
          'action': 'update_super_admin',
          'target_id': target['id'],
          'is_active': ?isActive,
          'require_passkey_setup': ?requirePasskeySetup,
        },
      );
      if (mounted) setState(() => _future = _load());
      _showFeedback('Super Admin account updated.');
    } catch (e) {
      _showFeedback(_extractFunctionError(e), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _db.auth.currentUser?.id;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: FutureBuilder<_SuperAdminsData>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _future = _load()),
                child: const Text('Retry loading Super Admins'),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snap.data!;
          final superAdmins = data.rows;

          return ListView(
            children: [
              Text(
                'Manage Super Admins',
                style: CivilConnectTypography.sectionHeading(),
              ),
              const SizedBox(height: 6),
              Text(
                'Provision new Super Admin credentials and control per-user first-login passkey enrollment.',
                style: CivilConnectTypography.supporting(),
              ),
              if (!data.hasPasskeyColumns) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.warningSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: CivilConnectColors.signatureYellow,
                    ),
                  ),
                  child: Text(
                    'Database update required: run migration 202612120001_super_admin_management_and_passkey.sql and deploy manage-super-admins to enable per-user passkey tracking.',
                    style: CivilConnectTypography.supporting(),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: CivilConnectColors.pureWhite,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: CivilConnectColors.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Create New Super Admin',
                      style: CivilConnectTypography.cardTitle(),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Creates a dedicated Super Admin account using Email ID and Password. Only newly created/flagged users are asked to register a device passkey on their first login.',
                      style: CivilConnectTypography.supporting(),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 260,
                          child: TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Full Name (optional)',
                              hintText: 'Operations Lead',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 300,
                          child: TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Super Admin Email ID',
                              hintText: 'superadmin@civilconnect.in',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _passwordCtrl,
                            obscureText: _obscurePassword,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Initial Password',
                              hintText: 'Minimum 12 chars (A-Z, a-z, 0-9, symbol)',
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Show password'
                                        : 'Hide password',
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                  if (_passwordCtrl.text.isNotEmpty)
                                    IconButton(
                                      tooltip: 'Copy password',
                                      icon: const Icon(Icons.copy_rounded),
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(text: _passwordCtrl.text),
                                        );
                                        _showFeedback('Password copied.');
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () {
                                  setState(() {
                                    _passwordCtrl.text =
                                        _generateStrongPassword();
                                    _obscurePassword = false;
                                  });
                                },
                          icon: const Icon(Icons.password_rounded, size: 18),
                          label: const Text('Generate Strong'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isStrongAdminPassword(_passwordCtrl.text)
                          ? 'Password meets complexity requirements (12+ chars, upper/lower/digit/symbol).'
                          : 'Required: 12+ characters including uppercase, lowercase, number, and symbol.',
                      style: CivilConnectTypography.supporting(
                        color: _passwordCtrl.text.isEmpty
                            ? CivilConnectColors.secondaryText
                            : (isStrongAdminPassword(_passwordCtrl.text)
                                ? CivilConnectColors.success
                                : CivilConnectColors.error),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Ask to add a Device Passkey on first login',
                      ),
                      subtitle: const Text(
                        'Prompts only this new Super Admin to enroll Windows Hello / Touch ID / Chrome Passkey after verifying TOTP MFA on first sign-in. Existing Super Admins are unaffected.',
                      ),
                      value: _requirePasskeyOnFirstLogin,
                      onChanged: _submitting
                          ? null
                          : (val) => setState(
                                () => _requirePasskeyOnFirstLogin = val,
                              ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _submitting ? null : _createSuperAdmin,
                      icon: _submitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Create Super Admin'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Super Admin Accounts (${superAdmins.length})',
                style: CivilConnectTypography.cardTitle(),
              ),
              const SizedBox(height: 8),
              for (final sa in superAdmins)
                Builder(
                  builder: (context) {
                    final isSelf = sa['id'] == currentUserId;
                    final isActive = sa['is_active'] == true;
                    final pendingPasskey = sa['require_passkey_setup'] == true;
                    final passkeyAt = sa['passkey_enrolled_at']?.toString();

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '${sa['email'] ?? sa['id']}',
                                          style: CivilConnectTypography.body(
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (isSelf) ...[
                                        const SizedBox(width: 8),
                                        const Chip(
                                          label: Text('YOU'),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        (sa['full_name'] ?? '').toString().isEmpty
                                            ? 'Super Admin'
                                            : '${sa['full_name']}',
                                        style:
                                            CivilConnectTypography.supporting(),
                                      ),
                                      Text(
                                        isActive ? '· Active' : '· Suspended',
                                        style: CivilConnectTypography.supporting(
                                          color: isActive
                                              ? CivilConnectColors.success
                                              : CivilConnectColors.error,
                                        ),
                                      ),
                                      if (data.hasPasskeyColumns)
                                        Text(
                                          pendingPasskey
                                              ? '· Passkey Setup Required (First Login)'
                                              : passkeyAt != null
                                                  ? '· Device Passkey Enrolled'
                                                  : '· Passkey Not Required',
                                          style: CivilConnectTypography
                                              .supporting(
                                            color: pendingPasskey
                                                ? CivilConnectColors.carbonBlack
                                                : CivilConnectColors
                                                    .secondaryText,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (!isSelf) ...[
                              if (data.hasPasskeyColumns)
                                OutlinedButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => _updateSuperAdmin(
                                            sa,
                                            requirePasskeySetup: !pendingPasskey,
                                          ),
                                  child: Text(
                                    pendingPasskey
                                        ? 'Skip Passkey Prompt'
                                        : 'Require Passkey',
                                  ),
                                ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _submitting
                                    ? null
                                    : () => _updateSuperAdmin(
                                          sa,
                                          isActive: !isActive,
                                        ),
                                child: Text(isActive ? 'Suspend' : 'Reactivate'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}
