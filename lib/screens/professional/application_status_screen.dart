// CivilConnect Account Restriction & Worker Application Status Gate Screen
// Enforces backend authoritative role and worker review status without exposing admin entry points.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/civilconnect_tokens.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/sign_out_confirmation_dialog.dart';

class ApplicationStatusScreen extends StatefulWidget {
  final Map<String, dynamic>? profile;
  final String restrictionMessage;
  final VoidCallback onRefresh;
  final Future<void> Function() onSignOut;

  const ApplicationStatusScreen({
    super.key,
    required this.profile,
    required this.restrictionMessage,
    required this.onRefresh,
    required this.onSignOut,
  });

  @override
  State<ApplicationStatusScreen> createState() =>
      _ApplicationStatusScreenState();
}

class _ApplicationStatusScreenState extends State<ApplicationStatusScreen> {
  bool _submitting = false;

  String get _status =>
      (widget.profile?['application_status'] ?? '').toString();
  String get _role => (widget.profile?['role'] ?? '').toString();
  bool get _isActive => widget.profile?['is_active'] != false;
  String get _reviewReason =>
      (widget.profile?['review_reason'] ?? '').toString();

  Future<void> _openCorrectionDialog() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CivilConnectRadius.card),
        ),
        title: Text(
          'Update Application Details',
          style: CivilConnectTypography.cardTitle(),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_reviewReason.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CivilConnectColors.peachCoral,
                  borderRadius: BorderRadius.circular(CivilConnectRadius.chip),
                ),
                child: Text(
                  'Reviewer feedback: $_reviewReason',
                  style: CivilConnectTypography.supporting(
                    color: CivilConnectColors.carbonBlack,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: controller,
              maxLines: 4,
              maxLength: 1500,
              decoration: InputDecoration(
                labelText: 'Professional bio & craft experience',
                hintText: 'Describe your skills, tools, and years of service...',
                filled: true,
                fillColor: CivilConnectColors.lightNeutral,
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(CivilConnectRadius.inputField),
                  borderSide: const BorderSide(color: CivilConnectColors.borderColor),
                ),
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Resubmit for Review'),
          ),
        ],
      ),
    );

    if (ok != true || controller.text.trim().isEmpty) return;
    setState(() => _submitting = true);
    try {
      await Supabase.instance.client.rpc(
        'resubmit_professional',
        params: {'corrected_bio': controller.text.trim()},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('Correction submitted for review.'),
        ),
      );
      widget.onRefresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Could not resubmit. Refresh your status and try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWorker = _role == 'worker';
    final isSuspended = widget.profile != null && !_isActive;
    final isCorrection = _status == 'correction_required';
    final isRejected = _status == 'rejected';
    final isPending = isWorker &&
        !isSuspended &&
        !isCorrection &&
        !isRejected &&
        ['draft', 'pending_review', 'under_review', ''].contains(_status);

    IconData icon = Icons.shield_outlined;
    Color accentBg = CivilConnectColors.warningSurface;
    String heading = 'Account Verification';
    String subtitle = widget.restrictionMessage;

    if (isSuspended) {
      icon = Icons.block_rounded;
      accentBg = CivilConnectColors.peachCoral;
      heading = 'Account Restricted';
      subtitle =
          'Your account has been suspended by CivilConnect moderation. Contact support if you believe this is in error.';
    } else if (isCorrection) {
      icon = Icons.edit_note_rounded;
      accentBg = CivilConnectColors.peachCoral;
      heading = 'Correction Required';
      subtitle = _reviewReason.isNotEmpty
          ? _reviewReason
          : 'Please update your professional application details and resubmit.';
    } else if (isRejected) {
      icon = Icons.cancel_outlined;
      accentBg = CivilConnectColors.peachCoral;
      heading = 'Application Not Approved';
      subtitle = _reviewReason.isNotEmpty
          ? _reviewReason
          : 'Your professional partner application did not meet verification requirements.';
    } else if (isPending) {
      icon = Icons.hourglass_top_rounded;
      accentBg = CivilConnectColors.softSkyBlue;
      heading = _status == 'under_review'
          ? 'Application Under Review'
          : 'Application Pending Review';
      subtitle =
          'Our onboarding team is verifying your details and Aadhaar KYC status. You can accept bookings once approved.';
    }

    return Scaffold(
      backgroundColor: CivilConnectColors.warmWhite,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: CivilConnectColors.pureWhite,
                  borderRadius:
                      BorderRadius.circular(CivilConnectRadius.card),
                  border: Border.all(color: CivilConnectColors.borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: accentBg,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        icon,
                        size: 28,
                        color: CivilConnectColors.carbonBlack,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(heading, style: CivilConnectTypography.sectionHeading()),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: CivilConnectTypography.body(
                        color: CivilConnectColors.secondaryText,
                      ),
                    ),
                    if (isWorker && _status.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: CivilConnectColors.lightNeutral,
                          borderRadius:
                              BorderRadius.circular(CivilConnectRadius.chip),
                        ),
                        child: Text(
                          'Status: ${_status.replaceAll('_', ' ').toUpperCase()} · KYC: ${(widget.profile?['kyc_status'] ?? 'pending').toString().toUpperCase()}',
                          style: CivilConnectTypography.supporting(
                            color: CivilConnectColors.carbonBlack,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (isCorrection) ...[
                      CivilConnectPrimaryButton(
                        label: 'Update & Resubmit Application',
                        showArrow: true,
                        isLoading: _submitting,
                        onPressed: _openCorrectionDialog,
                      ),
                      const SizedBox(height: 12),
                    ],
                    CivilConnectSecondaryButton(
                      label: 'Refresh Account Status',
                      leadingIcon: Icons.refresh_rounded,
                      onPressed: widget.onRefresh,
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: TextButton(
                        onPressed: () async {
                          if (await showSignOutConfirmationDialog(context)) {
                            await widget.onSignOut();
                          }
                        },
                        child: Text(
                          'Sign out',
                          style: CivilConnectTypography.body(
                            color: CivilConnectColors.secondaryText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
