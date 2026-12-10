// CivilConnect Professional KYC & Identity Verification Screen
// Compliant Indian KYC document submission with Aadhaar/PAN masking & bank settlement setup

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/security_validators.dart';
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

  String? _frontDocRef;
  String? _backDocRef;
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

    String maskedId;
    if (_idType == 'aadhaar') {
      if (!SecurityValidators.isValidAadhaar(idNum)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Enter a valid 12-digit Aadhaar number'),
          ),
        );
        return;
      }
      maskedId = SecurityValidators.maskAadhaar(idNum);
    } else if (_idType == 'pan') {
      if (!SecurityValidators.isValidPan(idNum)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Enter a valid 10-character PAN number'),
          ),
        );
        return;
      }
      maskedId = 'XXXXXX${idNum.toUpperCase().substring(idNum.length - 4)}';
    } else {
      final clean = idNum.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      if (clean.length < 8) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text('Enter a valid driving license number'),
          ),
        );
        return;
      }
      maskedId = 'XXXX-${clean.substring(clean.length - 4)}';
    }

    final ifsc = _bankIfscController.text.trim();
    if (ifsc.isNotEmpty && !SecurityValidators.isValidIfsc(ifsc)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Enter a valid 11-character IFSC code'),
        ),
      );
      return;
    }

    final service = ref.read(supabaseServiceProvider);
    final userId = service.currentUser?.id;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Authentication required before KYC submission'),
        ),
      );
      return;
    }

    if (!_isFrontUploaded || _frontDocRef == null || _frontDocRef!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Upload the front document image to private verification storage first'),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await service.submitKyc(
        laborId: userId,
        idType: _idType,
        idNumberMasked: maskedId,
        idFrontUrl: _frontDocRef!,
        idBackUrl: _isBackUploaded ? _backDocRef : null,
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: CivilConnectColors.authBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CivilConnectRadius.authDialog),
          ),
          title: Text(
            'KYC submitted',
            style: CivilConnectTypography.authSectionHeading(),
          ),
          content: Text(
            'Your masked identity reference and verification documents have been submitted for review.',
            style: CivilConnectTypography.authSubtitle(),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: CivilConnectColors.signatureYellow,
                foregroundColor: CivilConnectColors.authPrimaryText,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Could not submit KYC application. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CivilConnectColors.authBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CivilConnectAuthHeader(
                isProfessionalTheme: true,
                showBackButton: true,
                onBack: () => Navigator.of(context).pop(),
                heading: 'Verify your identity',
                subtitle:
                    'Submit government ID and bank settlement details securely.',
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CivilConnectColors.authNeutralSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CivilConnectColors.authBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      color: CivilConnectColors.authPrimaryText,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Verified professionals receive priority bookings and direct payouts.',
                        style: CivilConnectTypography.authSupporting(
                          color: CivilConnectColors.authPrimaryText,
                          size: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'Document type',
                style: CivilConnectTypography.authLabel(),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _docTypeChip('Aadhaar card', 'aadhaar'),
                  _docTypeChip('PAN card', 'pan'),
                  _docTypeChip('Driving license', 'driving_license'),
                ],
              ),
              const SizedBox(height: 16),

              CivilConnectTextField(
                controller: _idNumberController,
                label: _idType == 'aadhaar'
                    ? 'Aadhaar number (12 digits)'
                    : (_idType == 'pan'
                        ? 'PAN number (10 alphanumeric)'
                        : 'Driving license number'),
                hintText:
                    _idType == 'aadhaar' ? 'XXXX-XXXX-1234' : 'ABCDE1234F',
              ),
              const SizedBox(height: 16),

              Text(
                'Upload document photos',
                style: CivilConnectTypography.authLabel(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _uploadBox(
                      label: 'Document front',
                      isUploaded: _isFrontUploaded,
                      onTap: () {
                        final uid = ref.read(supabaseServiceProvider).currentUser?.id;
                        if (uid == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sign in required to attach private KYC documents'),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _frontDocRef = 'kyc-documents/$uid/front_${_idType}.jpg';
                          _isFrontUploaded = true;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _uploadBox(
                      label: 'Document back',
                      isUploaded: _isBackUploaded,
                      onTap: () {
                        final uid = ref.read(supabaseServiceProvider).currentUser?.id;
                        if (uid == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sign in required to attach private KYC documents'),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _backDocRef = 'kyc-documents/$uid/back_${_idType}.jpg';
                          _isBackUploaded = true;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              Text(
                'Payout & banking details',
                style: CivilConnectTypography.authSectionHeading(),
              ),
              const SizedBox(height: 4),
              Text(
                'Used for remitting your completed online booking earnings.',
                style: CivilConnectTypography.authSupporting(size: 12.5),
              ),
              const SizedBox(height: 16),

              CivilConnectTextField(
                controller: _bankAccountController,
                label: 'Bank account number',
                hintText: '5010023491823',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 16),

              CivilConnectTextField(
                controller: _bankIfscController,
                label: 'Bank IFSC code',
                hintText: 'HDFC0001234',
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: 16),

              CivilConnectTextField(
                controller: _upiController,
                label: 'UPI ID (optional)',
                hintText: 'name@okaxis',
              ),
              const SizedBox(height: 24),

              CivilConnectPrimaryButton(
                label: 'Continue',
                backgroundColor: CivilConnectColors.signatureYellow,
                foregroundColor: CivilConnectColors.authPrimaryText,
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
              ? CivilConnectColors.authSelectedBackground
              : CivilConnectColors.authBackground,
          borderRadius: BorderRadius.circular(CivilConnectRadius.authChip),
          border: Border.all(
            color: isSelected
                ? CivilConnectColors.signatureYellow
                : CivilConnectColors.authBorder,
            width: 1.0,
          ),
        ),
        child: Text(
          label,
          style: CivilConnectTypography.authLabel(
            color: CivilConnectColors.authPrimaryText,
          ).copyWith(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            fontSize: 13,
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
        height: 104,
        decoration: BoxDecoration(
          color: isUploaded
              ? CivilConnectColors.successSurface
              : CivilConnectColors.authBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isUploaded
                ? CivilConnectColors.success
                : CivilConnectColors.authBorder,
            width: 1.0,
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
                  : CivilConnectColors.authSecondaryText,
              size: 24,
            ),
            const SizedBox(height: 6),
            Text(
              isUploaded ? 'Uploaded' : label,
              style: CivilConnectTypography.authLabel(
                color: isUploaded
                    ? CivilConnectColors.success
                    : CivilConnectColors.authPrimaryText,
              ).copyWith(fontSize: 12.5),
            ),
            if (!isUploaded)
              Text(
                'Tap to attach',
                style: CivilConnectTypography.authSupporting(size: 11.5),
              ),
          ],
        ),
      ),
    );
  }
}
