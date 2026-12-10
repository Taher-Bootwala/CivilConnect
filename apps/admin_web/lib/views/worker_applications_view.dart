import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:civilhand/core/civilconnect_tokens.dart';

class WorkerApplicationsView extends StatefulWidget {
  final bool canReview;
  const WorkerApplicationsView({super.key, required this.canReview});

  @override
  State<WorkerApplicationsView> createState() => _WorkerApplicationsViewState();
}

class _WorkerApplicationsViewState extends State<WorkerApplicationsView> {
  final _db = Supabase.instance.client;
  String _statusFilter = 'pending_review';
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final res = await _db.rpc('admin_worker_applications');
    return List<Map<String, dynamic>>.from(res as List);
  }

  Future<void> _review(Map<String, dynamic> worker, String decision) async {
    final reasonCtrl = TextEditingController();
    final requiresReason =
        decision == 'rejected' || decision == 'correction_required';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Decision: ${decision.replaceAll('_', ' ').toUpperCase()}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Applicant: ${worker['full_name'] ?? worker['id']}'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: requiresReason
                    ? 'Mandatory reason / instructions *'
                    : 'Review note (optional)',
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
              if (requiresReason && reasonCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a mandatory reason.'),
                  ),
                );
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Submit Decision'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await _db.rpc('review_worker', params: {
        'worker': worker['id'],
        'expected': worker['application_status'],
        'decision': decision,
        'reason': reasonCtrl.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('Application marked $decision.'),
        ),
      );
      setState(() => _future = _load());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text(
            'Could not apply decision. Verify KYC verification status and reviewer permissions.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const statuses = [
      'pending_review',
      'under_review',
      'correction_required',
      'approved',
      'rejected',
      'all',
    ];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Worker Onboarding & KYC Queue',
                      style: CivilConnectTypography.sectionHeading()),
                  Text(
                    'Masked identity metadata only (full Aadhaar numbers & raw documents are strictly restricted).',
                    style: CivilConnectTypography.supporting(),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _future = _load()),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final st in statuses)
                ChoiceChip(
                  label: Text(st.replaceAll('_', ' ').toUpperCase()),
                  selected: _statusFilter == st,
                  onSelected: (_) => setState(() => _statusFilter = st),
                ),
            ],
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
                  return const Center(child: Text('Unable to load worker applications queue.'));
                }
                final allRows = snap.data!;
                final rows = _statusFilter == 'all'
                    ? allRows
                    : allRows
                        .where((r) => r['application_status'] == _statusFilter)
                        .toList();

                if (rows.isEmpty) {
                  return Center(
                    child: Text(
                      'No applications in "${_statusFilter.replaceAll('_', ' ')}" state.',
                      style: CivilConnectTypography.body(
                        color: CivilConnectColors.secondaryText,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final w = rows[i];
                    final status = (w['application_status'] ?? '').toString();
                    final kyc = (w['kyc_status'] ?? 'pending').toString();
                    final skills = (w['skills'] as List?)?.join(', ') ?? 'None';
                    final reviewable =
                        status == 'pending_review' || status == 'under_review';

                    return Container(
                      padding: const EdgeInsets.all(18),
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
                              Expanded(
                                child: Text(
                                  '${w['full_name'] ?? 'Unnamed Applicant'} (${w['email'] ?? 'no-email'})',
                                  style: CivilConnectTypography.cardTitle(),
                                ),
                              ),
                              Wrap(
                                spacing: 6,
                                children: [
                                  Chip(label: Text('App: $status')),
                                  Chip(label: Text('KYC: $kyc')),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Masked Phone: ${w['phone_masked'] ?? 'N/A'} · Experience: ${w['experience_years'] ?? 0} yrs · Radius: ${w['travel_radius_km'] ?? 15} km',
                            style: CivilConnectTypography.supporting(),
                          ),
                          const SizedBox(height: 6),
                          Text('Skills: $skills',
                              style: CivilConnectTypography.body()),
                          if ((w['bio'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('Bio: ${w['bio']}',
                                style: CivilConnectTypography.body()),
                          ],
                          if ((w['review_reason'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Last Review Note: ${w['review_reason']}',
                              style: CivilConnectTypography.supporting(
                                color: CivilConnectColors.error,
                              ),
                            ),
                          ],
                          if (widget.canReview && reviewable) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (status == 'pending_review')
                                  OutlinedButton(
                                    onPressed: () => _review(w, 'under_review'),
                                    child: const Text('Mark Under Review'),
                                  ),
                                FilledButton(
                                  onPressed: () => _review(w, 'approved'),
                                  child: const Text('Approve Worker'),
                                ),
                                OutlinedButton(
                                  onPressed: () =>
                                      _review(w, 'correction_required'),
                                  child: const Text('Request Correction'),
                                ),
                                TextButton(
                                  onPressed: () => _review(w, 'rejected'),
                                  child: const Text(
                                    'Reject',
                                    style: TextStyle(color: CivilConnectColors.error),
                                  ),
                                ),
                              ],
                            ),
                          ],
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
