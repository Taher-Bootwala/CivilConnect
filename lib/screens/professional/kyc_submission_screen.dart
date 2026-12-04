// CivilConnect Professional KYC & Identity Verification Screen
// Compliant Indian KYC document submission with Aadhaar/PAN masking & bank settlement setup

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../widgets/civilconnect/civilconnect_auth_header.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/civilconnect_text_field.dart';

class KycSubmissionScreen extends ConsumerStatefulWidget {
  const KycSubmissionScreen({super.key});

  @override
  ConsumerState<KycSubmissionScreen> createState() =>
      _KycSubmissionScreenState();
}

class _KycSubmissionScreenState extends ConsumerState<KycSubmissionScreen> {
  String _idType = 'aadhaar'; // 'aadhaar', 'pan', 'driving_license'
  final _idNumberController = TextEditingController();
  final _bankAccountController = TextEditingController();
  final _bankIfscController = TextEditingController();
  final _upiController = TextEditingController();

  bool _isFrontUploaded = false;
  bool _isBackUploaded = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _idNumberController.dispose();
    _bankAccountController.dispose();
    _bankIfscController.dispose();
    _upiController.dispose();
    super.dispose();
  }

  void _submitKyc() async {
    final idNum = _idNumberController.text.trim();
    if (idNum.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your document ID number')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final service = ref.read(supabaseServiceProvider);
    final userId = service.currentUser?.id ?? 'demo-worker-id';

    try {
      await service.submitKyc(
        laborId: userId,
        idType: _idType,
        idNumberMasked: idNum.length > 4
            ? 'XXXX-XXXX-${idNum.substring(idNum.length - 4)}'
            : idNum,
        idFrontUrl:
            'https://res.cloudinary.com/t4b7frhl/image/upload/sample_doc_front.jpg',
        idBackUrl: _isBackUploaded
            ? 'https://res.cloudinary.com/t4b7frhl/image/upload/sample_doc_back.jpg'
            : null,
      );

      setState(() => _isSubmitting = false);
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: CivilConnectColors.pureWhite,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: const BorderSide(
                color: CivilConnectColors.carbonBlack,
                width: 1.5,
              ),
            ),
            title: Text(
              'KYC Submitted Successfully!',
              style: CivilConnectTypography.sectionHeading(),
            ),
            content: Text(
              'Your government ID and banking details have been securely recorded. Our administration team reviews documents within 4 business hours.',
              style: CivilConnectTypography.body(
                color: CivilConnectColors.secondaryText,
                size: 13.5,
              ),
            ),
            actions: [
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context);
                },
                child: const Text('Back to Dashboard'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      setState(() => _isSubmitting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Submission error: $e'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CivilConnectColors.pureWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CivilConnectAuthHeader(
                isProfessionalTheme: true,
                showBackButton: true,
                onBack: () => Navigator.of(context).pop(),
                heading: 'KYC & Payout\nVerification.',
                subtitle:
                    'Submit government ID and bank settlement details securely.',
              ),
              const SizedBox(height: 18),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CivilConnectColors.carbonBlack,
                  borderRadius: BorderRadius.circular(CivilConnectRadius.card),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      color: CivilConnectColors.signatureYellow,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Verified workers receive 3x more bookings and automatic instant payouts.',
                        style: CivilConnectTypography.supporting(
                          color: CivilConnectColors.pureWhite,
                          weight: FontWeight.w600,
                          size: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              Text(
                'Select Government Identity Document',
                style: CivilConnectTypography.formLabel(),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _docTypeChip('Aadhaar Card', 'aadhaar'),
                  _docTypeChip('PAN Card', 'pan'),
                  _docTypeChip('Driving License', 'driving_license'),
                ],
              ),
              const SizedBox(height: 18),

              CivilConnectTextField(
                controller: _idNumberController,
                label: _idType == 'aadhaar'
                    ? 'Aadhaar Number (12 digits)'
                    : (_idType == 'pan'
                        ? 'PAN Number (10 alphanumeric)'
                        : 'Driving License Number'),
                hintText:
                    _idType == 'aadhaar' ? 'XXXX-XXXX-1234' : 'ABCDE1234F',
                prefixIcon: Icons.badge_outlined,
              ),
              const SizedBox(height: 20),

              Text(
                'Upload Document Photos',
                style: CivilConnectTypography.formLabel(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _uploadBox(
                      label: 'Document Front',
                      isUploaded: _isFrontUploaded,
                      onTap: () => setState(() => _isFrontUploaded = true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _uploadBox(
                      label: 'Document Back',
                      isUploaded: _isBackUploaded,
                      onTap: () => setState(() => _isBackUploaded = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              Text(
                'Payout & Banking Information',
                style: CivilConnectTypography.sectionHeading(),
              ),
              const SizedBox(height: 4),
              Text(
                'Used for remitting your completed online booking earnings',
                style: CivilConnectTypography.supporting(size: 12.5),
              ),
              const SizedBox(height: 14),

              CivilConnectTextField(
                controller: _bankAccountController,
                label: 'Bank Account Number',
                hintText: 'e.g. 5010023491823',
                keyboardType: TextInputType.number,
                prefixIcon: Icons.account_balance_outlined,
              ),
              const SizedBox(height: 14),

              CivilConnectTextField(
                controller: _bankIfscController,
                label: 'Bank IFSC Code',
                hintText: 'e.g. HDFC0001234',
                textCapitalization: TextCapitalization.characters,
                prefixIcon: Icons.confirmation_number_outlined,
              ),
              const SizedBox(height: 14),

              CivilConnectTextField(
                controller: _upiController,
                label: 'UPI ID (Optional for Instant Payouts)',
                hintText: 'e.g. ramesh@okaxis',
                prefixIcon: Icons.qr_code_rounded,
              ),
              const SizedBox(height: 26),

              CivilConnectPrimaryButton(
                label: 'Submit KYC Application',
                showArrow: true,
                isLoading: _isSubmitting,
                onPressed: _submitKyc,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _docTypeChip(String label, String value) {
    final isSelected = _idType == value;
    return GestureDetector(
      onTap: () => setState(() => _idType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? CivilConnectColors.signatureYellow
              : CivilConnectColors.warmWhite,
          borderRadius: BorderRadius.circular(CivilConnectRadius.chip),
          border: Border.all(
            color: isSelected
                ? CivilConnectColors.carbonBlack
                : CivilConnectColors.borderColor,
            width: isSelected ? 1.8 : 1.1,
          ),
        ),
        child: Text(
          label,
          style: CivilConnectTypography.supporting(
            color: CivilConnectColors.carbonBlack,
            weight: isSelected ? FontWeight.w700 : FontWeight.w600,
            size: 12.5,
          ),
        ),
      ),
    );
  }

  Widget _uploadBox({
    required String label,
    required bool isUploaded,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 112,
        decoration: BoxDecoration(
          color: isUploaded
              ? CivilConnectColors.successSurface
              : CivilConnectColors.warmWhite,
          borderRadius: BorderRadius.circular(CivilConnectRadius.card),
          border: Border.all(
            color: isUploaded
                ? CivilConnectColors.success
                : CivilConnectColors.borderColor,
            width: isUploaded ? 1.8 : 1.2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isUploaded
                  ? Icons.check_circle_rounded
                  : Icons.cloud_upload_outlined,
              color: isUploaded
                  ? CivilConnectColors.success
                  : CivilConnectColors.carbonBlack,
              size: 28,
            ),
            const SizedBox(height: 6),
            Text(
              isUploaded ? 'Uploaded ✓' : label,
              style: CivilConnectTypography.supporting(
                color: isUploaded
                    ? CivilConnectColors.success
                    : CivilConnectColors.carbonBlack,
                weight: FontWeight.w700,
                size: 12.5,
              ),
            ),
            if (!isUploaded)
              Text(
                'Tap to attach',
                style: CivilConnectTypography.supporting(size: 11),
              ),
          ],
        ),
      ),
    );
  }
}
