// CivilConnect Approved Professional Partner Console
// 4 dedicated tabs: Home, Jobs, Earnings, Profile — strictly Worker role only.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/civilconnect_tokens.dart';
import '../../services/location_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/notifications_dialog.dart';
import '../../widgets/civilconnect/sign_out_confirmation_dialog.dart';
import '../../widgets/swipe_slider.dart';
import '../chat/chat_screen.dart';

class WorkerShell extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Future<void> Function() onSignOut;

  const WorkerShell({
    super.key,
    required this.profile,
    required this.onSignOut,
  });

  @override
  State<WorkerShell> createState() => _WorkerShellState();
}

class _WorkerShellState extends State<WorkerShell> {
  final _db = Supabase.instance.client;
  late final _api = SupabaseService(_db);
  int _tab = 0;
  bool _busy = false;
  String? _loadError;

  Map<String, dynamic>? _laborProfile;
  List<Map<String, dynamic>> _jobs = [];
  Map<String, dynamic>? _balance;
  List<Map<String, dynamic>> _settlements = [];
  List<String> _skills = [];

  String get _userId => widget.profile['id'] as String;
  String get _userName =>
      (widget.profile['full_name'] ?? 'Partner').toString().trim();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loadError = null);
    try {
      final laborFuture = _db
          .from('labor_profiles')
          .select(
            'is_online, is_occupied, is_cash_locked, cash_limit_paise, platform_dues_paise, gross_cash_collected_paise, completed_jobs_count, rating_avg, rating_count, travel_radius_km, bio, experience_years, upi_id, application_status, kyc_status',
          )
          .eq('id', _userId)
          .single();
      final jobsFuture = _db
          .from('bookings')
          .select(
            'id, booking_code, service_id, status, customer_id, labor_id, scheduled_at, address_snapshot, problem_description, created_at',
          )
          .eq('labor_id', _userId)
          .order('created_at', ascending: false);
      final settlementsFuture = _db
          .from('cash_settlements')
          .select('id, settlement_ref, amount_paise, status, settled_at, created_at')
          .eq('labor_id', _userId)
          .order('created_at', ascending: false)
          .limit(30);
      final skillsFuture = _db
          .from('labor_services')
          .select('services(name)')
          .eq('labor_id', _userId);

      Map<String, dynamic>? balance;
      try {
        balance = await _api.getWithdrawableBalance();
      } catch (_) {}

      final results = await Future.wait<dynamic>([
        laborFuture,
        jobsFuture,
        settlementsFuture,
        skillsFuture,
      ]);

      if (!mounted) return;
      setState(() {
        _laborProfile = results[0] as Map<String, dynamic>;
        _jobs = List<Map<String, dynamic>>.from(results[1] as List);
        _settlements = List<Map<String, dynamic>>.from(results[2] as List);
        _skills = (results[3] as List)
            .map((e) => (e['services']?['name'] ?? '').toString())
            .where((s) => s.isNotEmpty)
            .toList();
        _balance = balance;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Could not load partner workspace.');
    }
  }

  Future<void> _run(Future<void> Function() op) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await op();
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text(e.toString().replaceAll('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openQuoteBuilder(String bookingId) async {
    final laborCtrl = TextEditingController();
    final materialCtrl = TextEditingController(text: '0');
    final visitingCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CivilConnectColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final laborRupees = int.tryParse(laborCtrl.text.trim()) ?? 0;
          final materialRupees = int.tryParse(materialCtrl.text.trim()) ?? 0;
          final visitingRupees = int.tryParse(visitingCtrl.text.trim()) ?? 0;
          final estCommission = ((laborRupees + visitingRupees) * 0.15).round();
          final estNet = (laborRupees + materialRupees + visitingRupees) - estCommission;

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Submit Final Itemized Quote',
                      style: CivilConnectTypography.cardTitle()),
                  const SizedBox(height: 4),
                  Text(
                    'Enter amounts in whole Rupees (₹). Backend computes authoritative fees & taxes.',
                    style: CivilConnectTypography.supporting(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: laborCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setSheet(() {}),
                    decoration: const InputDecoration(labelText: 'Labor Charge (₹) *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: materialCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setSheet(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Materials / Parts Cost (₹) (0% Commission)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: visitingCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setSheet(() {}),
                    decoration: const InputDecoration(labelText: 'Visiting Charge (₹)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Work Explanation Note',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: CivilConnectColors.warningSurface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Estimated Commission (15%)'),
                            Text('- ₹$estCommission'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Estimated Net Earnings',
                                style: CivilConnectTypography.body(weight: FontWeight.w600)),
                            Text('₹$estNet',
                                style: CivilConnectTypography.body(weight: FontWeight.w600)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CivilConnectPrimaryButton(
                    label: 'Send Quote to Customer',
                    showArrow: true,
                    onPressed: () {
                      if (laborRupees <= 0) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Labor charge must be greater than ₹0.'),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (submitted == true) {
      await _run(
        () => _api.submitQuote(
          bookingId: bookingId,
          laborChargePaise: (int.tryParse(laborCtrl.text.trim()) ?? 0) * 100,
          materialChargePaise:
              (int.tryParse(materialCtrl.text.trim()) ?? 0) * 100,
          visitingChargePaise:
              (int.tryParse(visitingCtrl.text.trim()) ?? 0) * 100,
          explanationNote: noteCtrl.text.trim(),
        ),
      );
    }
  }

  Future<String?> _promptOtp() async {
    final otpCtrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Customer Start OTP'),
        content: TextField(
          controller: otpCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(
            labelText: '4-digit code from customer',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, otpCtrl.text.trim()),
            child: const Text('Start Work'),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    final lp = _laborProfile ?? {};
    final isOnline = lp['is_online'] == true;
    final isLocked = lp['is_cash_locked'] == true;
    final duesPaise = (lp['platform_dues_paise'] as num?)?.toInt() ?? 0;
    final limitPaise = (lp['cash_limit_paise'] as num?)?.toInt() ?? 500000;
    final ratio = limitPaise > 0 ? (duesPaise / limitPaise).clamp(0.0, 1.0) : 0.0;

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: CivilConnectColors.carbonBlack,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _userName,
                            style: CivilConnectTypography.sectionHeading(
                              color: CivilConnectColors.pureWhite,
                            ),
                          ),
                          Text(
                            '★ ${lp['rating_avg'] ?? '5.0'} · ${lp['completed_jobs_count'] ?? 0} completed jobs',
                            style: CivilConnectTypography.supporting(
                              color: CivilConnectColors.warningSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: isOnline,
                      activeColor: CivilConnectColors.signatureYellow,
                      onChanged: (v) => _run(() async {
                        final pos =
                            v ? await LocationService.getCurrentPosition() : null;
                        if (v && pos == null) {
                          throw Exception('Current GPS location is required to go online.');
                        }
                        await _api.setWorkerAvailability(
                          online: v,
                          lat: pos?.latitude,
                          lng: pos?.longitude,
                        );
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isLocked
                      ? 'Account cash-locked: Settle platform dues below to go online.'
                      : (isOnline
                          ? 'ONLINE — Receiving verified nearby bookings'
                          : 'OFFLINE — Toggle switch when ready for jobs'),
                  style: CivilConnectTypography.supporting(
                    color: isLocked
                        ? CivilConnectColors.vibrantOrange
                        : CivilConnectColors.pureWhite,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: CivilConnectColors.pureWhite,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: ratio >= 0.8
                    ? CivilConnectColors.error
                    : CivilConnectColors.borderColor,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Platform Cash Dues & Exposure',
                    style: CivilConnectTypography.cardTitle()),
                const SizedBox(height: 6),
                Text(
                  '₹${(duesPaise / 100).toStringAsFixed(2)} of ₹${(limitPaise / 100).toStringAsFixed(0)} threshold',
                  style: CivilConnectTypography.body(),
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  backgroundColor: CivilConnectColors.lightNeutral,
                  color: ratio >= 0.8
                      ? CivilConnectColors.error
                      : CivilConnectColors.carbonBlack,
                ),
                if (duesPaise > 0) ...[
                  const SizedBox(height: 14),
                  CivilConnectPrimaryButton(
                    label: 'Settle Dues via Razorpay',
                    showArrow: true,
                    onPressed: () => _run(() async {
                      final res = await _api.settlePlatformDues();
                      final uri = Uri.parse(res['url'] as String);
                      if (uri.scheme != 'https' ||
                          !await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          )) {
                        throw Exception('Could not open Razorpay dues link.');
                      }
                    }),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJobsTab() {
    if (_jobs.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No assigned jobs yet. Stay online to receive nearby dispatches.'),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _jobs.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final b = _jobs[i];
          final status = (b['status'] ?? '').toString();
          final action = const {
            'REQUESTED': 'accept',
            'ACCEPTED': 'on_the_way',
            'ON_THE_WAY': 'arrive',
            'ARRIVED': 'start_work',
            'IN_PROGRESS': 'complete_work',
          }[status];

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CivilConnectColors.pureWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: CivilConnectColors.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text((b['booking_code'] ?? '').toString(),
                        style: CivilConnectTypography.body(weight: FontWeight.w600)),
                    Chip(label: Text(status.replaceAll('_', ' '))),
                  ],
                ),
                const SizedBox(height: 6),
                Text((b['problem_description'] ?? '').toString()),
                const SizedBox(height: 4),
                Text(
                  status == 'REQUESTED'
                      ? 'Location revealed upon acceptance'
                      : (b['address_snapshot'] ?? '').toString(),
                  style: CivilConnectTypography.supporting(),
                ),
                const SizedBox(height: 12),
                if (status != 'REQUESTED' &&
                    !['CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN']
                        .contains(status))
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text('Chat with Customer'),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            bookingId: b['id'] as String,
                            bookingCode: (b['booking_code'] ?? '').toString(),
                            recipientName: 'Customer',
                          ),
                        ),
                      );
                    },
                  ),
                if (action != null) ...[
                  const SizedBox(height: 10),
                  SwipeToConfirmSlider(
                    key: ValueKey('${b['id']}-$action'),
                    label: 'Swipe: ${action.replaceAll('_', ' ')}',
                    onConfirmed: () => _run(() async {
                      if (action == 'accept') {
                        await _api.respondBooking(
                          bookingId: b['id'] as String,
                          action: 'accept',
                        );
                        return;
                      }
                      final otp = action == 'start_work' ? await _promptOtp() : null;
                      if (action == 'start_work' && (otp == null || otp.isEmpty)) {
                        return;
                      }
                      await _api.verifyJobStatus(
                        bookingId: b['id'] as String,
                        action: action,
                        otp: otp,
                      );
                    }),
                  ),
                ],
                if (status == 'REQUESTED') ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => _run(
                      () => _api.respondBooking(
                        bookingId: b['id'] as String,
                        action: 'reject',
                      ),
                    ),
                    child: const Text('Decline & Requeue',
                        style: TextStyle(color: CivilConnectColors.error)),
                  ),
                ],
                if (status == 'WORK_DONE' || status == 'DISPUTED') ...[
                  const SizedBox(height: 10),
                  CivilConnectPrimaryButton(
                    label: 'Submit Itemized Quote',
                    showArrow: true,
                    onPressed: () => _openQuoteBuilder(b['id'] as String),
                  ),
                ],
                if (status == 'PAYMENT_PENDING') ...[
                  const SizedBox(height: 10),
                  CivilConnectPrimaryButton(
                    label: 'Confirm Cash Collected',
                    backgroundColor: CivilConnectColors.success,
                    foregroundColor: CivilConnectColors.pureWhite,
                    onPressed: () => _run(
                      () => _api.confirmCashPayment(bookingId: b['id'] as String),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEarningsTab() {
    final withdrawable = _balance?['withdrawable_balance_rupees'] ?? '0.00';
    final duesPaise = (_laborProfile?['platform_dues_paise'] as num?)?.toInt() ?? 0;

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: CivilConnectColors.warningSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CivilConnectColors.signatureYellow),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Withdrawable Ledger Balance',
                    style: CivilConnectTypography.supporting()),
                const SizedBox(height: 4),
                Text('₹$withdrawable',
                    style: CivilConnectTypography.heroHeading()),
                const SizedBox(height: 8),
                Text(
                  'Pending Platform Dues: ₹${(duesPaise / 100).toStringAsFixed(2)}',
                  style: CivilConnectTypography.body(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('Dues Settlements', style: CivilConnectTypography.cardTitle()),
          const SizedBox(height: 8),
          if (_settlements.isEmpty)
            const Text('No platform dues settlements recorded yet.'),
          for (final s in _settlements)
            ListTile(
              title: Text((s['settlement_ref'] ?? '').toString()),
              subtitle: Text('${s['status']}'),
              trailing: Text(
                '₹${(((s['amount_paise'] as num?) ?? 0) / 100).toStringAsFixed(2)}',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProfileTab() {
    final lp = _laborProfile ?? {};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CivilConnectColors.pureWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: CivilConnectColors.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_userName, style: CivilConnectTypography.cardTitle()),
              const SizedBox(height: 4),
              Text('${widget.profile['email'] ?? ''}'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text('Status: ${lp['application_status'] ?? ''}')),
                  Chip(label: Text('KYC: ${lp['kyc_status'] ?? ''}')),
                  Chip(label: Text('Radius: ${lp['travel_radius_km'] ?? 15} km')),
                ],
              ),
              if (_skills.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Registered Skills: ${_skills.join(', ')}',
                    style: CivilConnectTypography.body()),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        CivilConnectSecondaryButton(
          label: 'Sign out',
          leadingIcon: Icons.logout_rounded,
          onPressed: () async {
            if (await showSignOutConfirmationDialog(context)) {
              await widget.onSignOut();
            }
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = const ['Home', 'Jobs', 'Earnings', 'Profile'];
    return Scaffold(
      backgroundColor: CivilConnectColors.warmWhite,
      appBar: AppBar(
        title: Text(
          _tab == 0 ? 'Partner Console' : labels[_tab],
          style: CivilConnectTypography.cardTitle(),
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => showNotificationsDialog(context, _db, _userId),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_loadError != null)
            MaterialBanner(
              content: Text(_loadError!),
              actions: [
                TextButton(onPressed: _loadData, child: const Text('Retry')),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _buildHomeTab(),
                _buildJobsTab(),
                _buildEarningsTab(),
                _buildProfileTab(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          _loadData();
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.handyman_outlined), label: 'Jobs'),
          NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              label: 'Earnings'),
          NavigationDestination(
              icon: Icon(Icons.person_outline_rounded), label: 'Profile'),
        ],
      ),
    );
  }
}
