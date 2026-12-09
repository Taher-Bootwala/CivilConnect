// CivilConnect Customer Mobile Shell
// 4 dedicated tabs: Home, Bookings, Support, Profile — strictly Customer role only.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/civilconnect_tokens.dart';
import '../../models/quote_model.dart';
import '../../models/service_model.dart';
import '../../services/location_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/notifications_dialog.dart';
import '../../widgets/civilconnect/sign_out_confirmation_dialog.dart';
import '../chat/chat_screen.dart';
import 'quote_approval_sheet.dart';
import 'rating_review_screen.dart';

class CustomerShell extends StatefulWidget {
  final Map<String, dynamic> profile;
  final Future<void> Function() onSignOut;

  const CustomerShell({
    super.key,
    required this.profile,
    required this.onSignOut,
  });

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  final _db = Supabase.instance.client;
  late final _api = SupabaseService(_db);
  int _tab = 0;
  bool _busy = false;
  String _search = '';

  List<ServiceCategory> _categories = [];
  List<ServiceItem> _services = [];
  List<Map<String, dynamic>> _banners = [];
  List<Map<String, dynamic>> _bookings = [];
  List<Map<String, dynamic>> _tickets = [];
  Map<String, dynamic>? _customerProfile;
  String? _loadError;

  String get _userId => widget.profile['id'] as String;
  String get _userName =>
      (widget.profile['full_name'] ?? 'Customer').toString().trim();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loadError = null;
    });
    try {
      final catsFuture = _api.getCategories();
      final svcsFuture = _db
          .from('services')
          .select()
          .eq('is_active', true)
          .order('name');
      final bannersFuture = _api.getActiveBanners('customer');
      final bookingsFuture = _db
          .from('bookings')
          .select(
            'id, booking_code, service_id, status, customer_id, labor_id, scheduled_at, address_snapshot, problem_description, created_at',
          )
          .eq('customer_id', _userId)
          .order('created_at', ascending: false);
      final ticketsFuture = _api.getSupportTickets(_userId);
      final custProfFuture = _db
          .from('customer_profiles')
          .select('default_address, default_latitude, default_longitude, strikes_count, outstanding_penalty_paise')
          .eq('id', _userId)
          .maybeSingle();

      final results = await Future.wait<dynamic>([
        catsFuture,
        svcsFuture,
        bannersFuture,
        bookingsFuture,
        ticketsFuture,
        custProfFuture,
      ]);

      if (!mounted) return;
      setState(() {
        _categories = results[0] as List<ServiceCategory>;
        _services = (results[1] as List)
            .map((e) => ServiceItem.fromJson(e as Map<String, dynamic>))
            .toList();
        _banners = results[2] as List<Map<String, dynamic>>;
        _bookings = List<Map<String, dynamic>>.from(results[3] as List);
        _tickets = results[4] as List<Map<String, dynamic>>;
        _customerProfile = results[5] as Map<String, dynamic>?;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not load workspace data.';
      });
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

  Future<void> _openBookingComposer(ServiceItem service) async {
    final problemCtrl = TextEditingController();
    final landmarkCtrl = TextEditingController();
    bool isAsap = true;
    DateTime scheduledAt = DateTime.now().add(const Duration(minutes: 45));
    String dispatchMode = 'auto';
    String? selectedLaborId;
    List<Map<String, dynamic>>? nearbyPros;
    bool searchingPros = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CivilConnectColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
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
                Text(service.name, style: CivilConnectTypography.cardTitle()),
                const SizedBox(height: 4),
                Text(
                  '${service.description}\nVisiting ${service.visitingChargeRupees} · Est ${service.estimateRangeRupees}',
                  style: CivilConnectTypography.supporting(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: problemCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Describe the work needed *',
                    hintText: 'e.g., Kitchen sink pipe leaking under basin...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: landmarkCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Landmark / Flat No. (optional)',
                  ),
                ),
                const SizedBox(height: 14),
                Text('When do you need help?',
                    style: CivilConnectTypography.body(weight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Immediate (ASAP)'),
                      selected: isAsap,
                      onSelected: (_) => setSheet(() => isAsap = true),
                    ),
                    ChoiceChip(
                      label: const Text('Schedule (+30 min)'),
                      selected: !isAsap,
                      onSelected: (_) async {
                        final minTime =
                            DateTime.now().add(const Duration(minutes: 35));
                        final pickedDate = await showDatePicker(
                          context: ctx,
                          initialDate: minTime,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 30)),
                        );
                        if (pickedDate == null || !ctx.mounted) return;
                        final pickedTime = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.fromDateTime(minTime),
                        );
                        if (pickedTime == null) return;
                        final combined = DateTime(
                          pickedDate.year,
                          pickedDate.month,
                          pickedDate.day,
                          pickedTime.hour,
                          pickedTime.minute,
                        );
                        setSheet(() {
                          isAsap = false;
                          scheduledAt = combined;
                        });
                      },
                    ),
                  ],
                ),
                if (!isAsap) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Scheduled: ${scheduledAt.toLocal().toString().substring(0, 16)}',
                    style: CivilConnectTypography.supporting(
                      color: CivilConnectColors.carbonBlack,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Matching mode',
                        style: CivilConnectTypography.body(weight: FontWeight.w600)),
                    TextButton(
                      onPressed: searchingPros
                          ? null
                          : () async {
                              setSheet(() => searchingPros = true);
                              try {
                                final pos =
                                    await LocationService.getCurrentPosition();
                                if (pos == null) {
                                  throw Exception('GPS location required.');
                                }
                                final pros = await _api.findNearbyPros(
                                  latitude: pos.latitude,
                                  longitude: pos.longitude,
                                  serviceId: service.id,
                                );
                                setSheet(() {
                                  nearbyPros = pros;
                                  dispatchMode = 'manual';
                                  searchingPros = false;
                                });
                              } catch (e) {
                                setSheet(() => searchingPros = false);
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        e.toString().replaceAll('Exception: ', ''),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                      child: Text(
                        searchingPros ? 'Searching...' : 'Browse Nearby Pros',
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Auto Best-Rated Match'),
                      selected: dispatchMode == 'auto',
                      onSelected: (_) => setSheet(() {
                        dispatchMode = 'auto';
                        selectedLaborId = null;
                      }),
                    ),
                    if (nearbyPros != null)
                      ChoiceChip(
                        label: Text('Choose Pro (${nearbyPros!.length})'),
                        selected: dispatchMode == 'manual',
                        onSelected: (_) =>
                            setSheet(() => dispatchMode = 'manual'),
                      ),
                  ],
                ),
                if (dispatchMode == 'manual' && nearbyPros != null) ...[
                  const SizedBox(height: 10),
                  if (nearbyPros!.isEmpty)
                    Text(
                      'No verified professionals online nearby. Auto match will queue your request.',
                      style: CivilConnectTypography.supporting(),
                    )
                  else
                    for (final pro in nearbyPros!)
                      RadioListTile<String>(
                        dense: true,
                        value: pro['labor_id'] as String,
                        groupValue: selectedLaborId,
                        onChanged: (v) => setSheet(() => selectedLaborId = v),
                        title: Text(pro['full_name'] ?? 'Verified Pro'),
                        subtitle: Text(
                          '★ ${pro['bayesian_rating']} (${pro['completed_jobs_count']} jobs) · ${((pro['distance_meters'] as num) / 1000).toStringAsFixed(1)} km',
                        ),
                      ),
                ],
                const SizedBox(height: 18),
                CivilConnectPrimaryButton(
                  label: 'Confirm Booking (No Upfront Charge)',
                  showArrow: true,
                  onPressed: () {
                    final problem = problemCtrl.text.trim();
                    if (problem.isEmpty) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Please describe the work needed.'),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(ctx);
                    _run(() async {
                      final pos = await LocationService.getCurrentPosition();
                      if (pos == null) {
                        throw Exception('Current GPS location is required.');
                      }
                      final addr =
                          await LocationService.getAddressFromCoordinates(
                        pos.latitude,
                        pos.longitude,
                      );
                      final res = await _db.functions.invoke('dispatch-booking', body: {
                        'service_id': service.id,
                        'latitude': pos.latitude,
                        'longitude': pos.longitude,
                        'address_snapshot': addr ?? '${pos.latitude}, ${pos.longitude}',
                        'address_landmark': landmarkCtrl.text.trim(),
                        'problem_description': problem,
                        'dispatch_mode':
                            selectedLaborId != null ? 'manual' : 'auto',
                        'selected_labor_id': selectedLaborId,
                        'is_asap': isAsap,
                        if (!isAsap) 'scheduled_at': scheduledAt.toUtc().toIso8601String(),
                      });
                      final data = Map<String, dynamic>.from(res.data as Map);
                      if (!mounted) return;
                      await showDialog<void>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                          title: Text('Booking ${data['booking_code']}'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Share this 4-digit security code with the professional ONLY when they arrive to start work:',
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                decoration: BoxDecoration(
                                  color: CivilConnectColors.warningSurface,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Center(
                                  child: SelectableText(
                                    '${data['start_otp']}',
                                    style: CivilConnectTypography.heroHeading(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () {
                                Navigator.pop(dCtx);
                                setState(() => _tab = 1);
                              },
                              child: const Text('Track Booking'),
                            ),
                          ],
                        ),
                      );
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    final filteredServices = _services.where((s) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.description.toLowerCase().contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: CivilConnectColors.carbonBlack,
              borderRadius: BorderRadius.circular(CivilConnectRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hello, $_userName',
                  style: CivilConnectTypography.sectionHeading(
                    color: CivilConnectColors.pureWhite,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  (_customerProfile?['default_address'] ??
                          'Verified local professionals at your doorstep.')
                      .toString(),
                  style: CivilConnectTypography.supporting(
                    color: CivilConnectColors.warningSurface,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  style: const TextStyle(color: CivilConnectColors.carbonBlack),
                  decoration: InputDecoration(
                    hintText: 'Search plumber, electrician, AC repair...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: CivilConnectColors.pureWhite,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_banners.isNotEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 122,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _banners.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final b = _banners[i];
                  return Container(
                    width: 290,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: CivilConnectColors.warningSurface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: CivilConnectColors.signatureYellow,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if ((b['badge_text'] ?? '').toString().isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: CivilConnectColors.carbonBlack,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              b['badge_text'].toString(),
                              style: CivilConnectTypography.supporting(
                                color: CivilConnectColors.signatureYellow,
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          (b['title'] ?? '').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CivilConnectTypography.body(weight: FontWeight.w600),
                        ),
                        if ((b['subtitle'] ?? '').toString().isNotEmpty)
                          Text(
                            b['subtitle'].toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: CivilConnectTypography.supporting(),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text('Service Categories', style: CivilConnectTypography.cardTitle()),
          const SizedBox(height: 10),
          if (_categories.isEmpty && filteredServices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('No services available yet.')),
            ),
          for (final cat in _categories)
            Builder(
              builder: (_) {
                final catServices = filteredServices
                    .where((s) => s.categoryId == cat.id)
                    .toList();
                if (catServices.isEmpty && _search.isNotEmpty) {
                  return const SizedBox.shrink();
                }
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(
                      color: CivilConnectColors.borderColor,
                    ),
                  ),
                  child: ExpansionTile(
                    initiallyExpanded: _search.isNotEmpty || _categories.indexOf(cat) == 0,
                    title: Text(cat.name, style: CivilConnectTypography.body(weight: FontWeight.w600)),
                    subtitle: Text(
                      '${catServices.length} services available',
                      style: CivilConnectTypography.supporting(),
                    ),
                    children: [
                      for (final s in catServices)
                        ListTile(
                          title: Text(s.name),
                          subtitle: Text(
                            '${s.description}\nVisit ${s.visitingChargeRupees} · Est ${s.estimateRangeRupees}',
                          ),
                          trailing: FilledButton(
                            onPressed: () => _openBookingComposer(s),
                            child: const Text('Book'),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildBookingsTab() {
    if (_bookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'You have no bookings yet. Pick a service on Home to request a verified professional.',
            textAlign: TextAlign.center,
            style: CivilConnectTypography.body(
              color: CivilConnectColors.secondaryText,
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _bookings.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final b = _bookings[i];
          final status = (b['status'] ?? '').toString();
          final hasWorker = b['labor_id'] != null;
          final canCancel = ['REQUESTED', 'ACCEPTED', 'ON_THE_WAY', 'ARRIVED']
              .contains(status);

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
                    Text(
                      (b['booking_code'] ?? '').toString(),
                      style: CivilConnectTypography.body(weight: FontWeight.w600),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CivilConnectColors.warningSurface,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status.replaceAll('_', ' '),
                        style: CivilConnectTypography.supporting(
                          color: CivilConnectColors.carbonBlack,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  (b['problem_description'] ?? '').toString(),
                  style: CivilConnectTypography.body(),
                ),
                const SizedBox(height: 4),
                Text(
                  '${b['address_snapshot'] ?? ''}',
                  style: CivilConnectTypography.supporting(),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (hasWorker &&
                        !['CANCELLED_BY_CUSTOMER', 'CANCELLED_BY_WORKER', 'CANCELLED_BY_ADMIN']
                            .contains(status))
                      OutlinedButton.icon(
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Masked Chat'),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                bookingId: b['id'] as String,
                                bookingCode: (b['booking_code'] ?? '').toString(),
                                recipientName: 'Assigned Professional',
                              ),
                            ),
                          );
                        },
                      ),
                    if (status == 'AMOUNT_PENDING_APPROVAL')
                      FilledButton.icon(
                        icon: const Icon(Icons.receipt_long_rounded, size: 18),
                        label: const Text('Review Final Quote'),
                        onPressed: () => _run(() async {
                          final quotes =
                              await _api.getBookingQuotes(b['id'] as String);
                          final pending = quotes
                              .where((q) => q['status'] == 'pending')
                              .toList();
                          if (pending.isEmpty || !mounted) return;
                          final qModel = QuoteModel.fromJson(pending.first);
                          await showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (ctx) => QuoteApprovalSheet(
                              quote: qModel,
                              onApproved: () async {
                                Navigator.pop(ctx);
                                await _api.approveQuote(
                                  bookingId: b['id'] as String,
                                  quoteId: qModel.id,
                                );
                              },
                              onDisputed: (reason, counterPaise) async {
                                Navigator.pop(ctx);
                                await _api.disputeQuote(
                                  bookingId: b['id'] as String,
                                  quoteId: qModel.id,
                                  reason: reason,
                                  counterAmountPaise: counterPaise,
                                );
                              },
                            ),
                          );
                        }),
                      ),
                    if (status == 'PAYMENT_PENDING') ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.payment_rounded, size: 18),
                        label: const Text('Pay Online (Razorpay)'),
                        onPressed: () => _run(() async {
                          final res = await _api.createOnlinePaymentLink(
                            bookingId: b['id'] as String,
                          );
                          final uri = Uri.parse(res['url'] as String);
                          if (uri.scheme != 'https' ||
                              !await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              )) {
                            throw Exception('Could not open Razorpay checkout.');
                          }
                        }),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: const Text('Pay Cash to Pro'),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Pay cash directly to your professional — they will confirm receipt in their Partner Console.',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    if ((status == 'PAID' || status == 'CLOSED') && hasWorker)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.star_outline_rounded, size: 18),
                        label: const Text('Rate Service'),
                        onPressed: () {
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (ctx) => RatingReviewSheet(
                              bookingId: b['id'] as String,
                              workerName: 'Professional',
                              laborId: b['labor_id'] as String,
                              onSubmitted: () {
                                Navigator.pop(ctx);
                                _loadData();
                              },
                            ),
                          );
                        },
                      ),
                    if (canCancel)
                      TextButton(
                        onPressed: () async {
                          final reasonCtrl = TextEditingController();
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Cancel Booking'),
                              content: TextField(
                                controller: reasonCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Reason for cancellation',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Back'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Cancel Booking'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true &&
                              reasonCtrl.text.trim().isNotEmpty) {
                            await _run(
                              () => _api.cancelBooking(
                                bookingId: b['id'] as String,
                                reason: reasonCtrl.text.trim(),
                              ),
                            );
                          }
                        },
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: CivilConnectColors.error),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openTicketThread(Map<String, dynamic> ticket) async {
    final msgCtrl = TextEditingController();
    var messages = await _api.getSupportMessages(ticket['id'] as String);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CivilConnectColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SizedBox(
            height: 440,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (ticket['subject'] ?? '').toString(),
                  style: CivilConnectTypography.cardTitle(),
                ),
                Text(
                  '${ticket['ticket_number']} · ${ticket['status']}',
                  style: CivilConnectTypography.supporting(),
                ),
                const Divider(height: 20),
                Expanded(
                  child: ListView(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: CivilConnectColors.lightNeutral,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text((ticket['description'] ?? '').toString()),
                      ),
                      for (final m in messages)
                        Align(
                          alignment: m['sender_id'] == _userId
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: m['sender_id'] == _userId
                                  ? CivilConnectColors.warningSurface
                                  : CivilConnectColors.softSkyBlue,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text((m['message_text'] ?? '').toString()),
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: msgCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Write a reply...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      icon: const Icon(Icons.send_rounded),
                      onPressed: () async {
                        if (msgCtrl.text.trim().isEmpty) return;
                        final text = msgCtrl.text.trim();
                        msgCtrl.clear();
                        await _api.sendSupportMessage(
                          ticketId: ticket['id'] as String,
                          senderId: _userId,
                          senderRole: 'customer',
                          messageText: text,
                        );
                        messages = await _api
                            .getSupportMessages(ticket['id'] as String);
                        setSheet(() {});
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSupportTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        CivilConnectPrimaryButton(
          label: 'Create Support Ticket',
          leadingIcon: Icons.support_agent_rounded,
          onPressed: () async {
            final subjectCtrl = TextEditingController();
            final descCtrl = TextEditingController();
            String category = 'booking';
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => StatefulBuilder(
                builder: (ctx, setDlg) => AlertDialog(
                  title: const Text('New Support Ticket'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        value: category,
                        items: const [
                          DropdownMenuItem(value: 'booking', child: Text('Booking Issue')),
                          DropdownMenuItem(value: 'payment', child: Text('Payment & Receipt')),
                          DropdownMenuItem(value: 'safety', child: Text('Safety & Conduct')),
                          DropdownMenuItem(value: 'general', child: Text('General Help')),
                        ],
                        onChanged: (v) => setDlg(() => category = v ?? 'booking'),
                        decoration: const InputDecoration(labelText: 'Category'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: subjectCtrl,
                        decoration: const InputDecoration(labelText: 'Subject'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Details'),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Submit'),
                    ),
                  ],
                ),
              ),
            );
            if (ok == true && subjectCtrl.text.trim().isNotEmpty) {
              await _run(
                () => _api.createSupportTicket(
                  raisedBy: _userId,
                  category: category,
                  subject: subjectCtrl.text.trim(),
                  description: descCtrl.text.trim().isNotEmpty
                      ? descCtrl.text.trim()
                      : subjectCtrl.text.trim(),
                ),
              );
            }
          },
        ),
        const SizedBox(height: 16),
        if (_tickets.isEmpty)
          const Center(child: Text('No support tickets raised yet.')),
        for (final t in _tickets)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              title: Text((t['subject'] ?? '').toString()),
              subtitle: Text('${t['category']} · ${t['status']}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openTicketThread(t),
            ),
          ),
      ],
    );
  }

  Widget _buildProfileTab() {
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
              Text(
                '${widget.profile['email'] ?? 'Verified Customer'}',
                style: CivilConnectTypography.supporting(),
              ),
              const SizedBox(height: 12),
              Text(
                'Saved Address: ${_customerProfile?['default_address'] ?? 'Not configured'}',
                style: CivilConnectTypography.body(),
              ),
              const SizedBox(height: 12),
              CivilConnectSecondaryButton(
                label: 'Update Default GPS Location',
                leadingIcon: Icons.my_location_rounded,
                onPressed: () => _run(() async {
                  final pos = await LocationService.getCurrentPosition();
                  if (pos == null) throw Exception('GPS location required.');
                  final addr = await LocationService.getAddressFromCoordinates(
                    pos.latitude,
                    pos.longitude,
                  );
                  await _api.updateCustomerAccount(
                    address: addr ?? '${pos.latitude}, ${pos.longitude}',
                    lat: pos.latitude,
                    lng: pos.longitude,
                  );
                }),
              ),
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
    final labels = const ['Home', 'Bookings', 'Support', 'Profile'];
    return Scaffold(
      backgroundColor: CivilConnectColors.warmWhite,
      appBar: AppBar(
        title: Text(
          _tab == 0 ? 'CivilConnect' : labels[_tab],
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
                _buildBookingsTab(),
                _buildSupportTab(),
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
              icon: Icon(Icons.calendar_month_outlined), label: 'Bookings'),
          NavigationDestination(
              icon: Icon(Icons.support_agent_outlined), label: 'Support'),
          NavigationDestination(
              icon: Icon(Icons.person_outline_rounded), label: 'Profile'),
        ],
      ),
    );
  }
}
