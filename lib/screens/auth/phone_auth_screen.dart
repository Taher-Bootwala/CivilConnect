// CivilConnect Account Creation, Sign In & OTP Verification Screen
// Preserves Google Account selection, DOB with auto-age, First/Last Name, Gender, Mobile, Password & MSG91 OTP

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../services/msg91_service.dart';
import '../../services/google_auth_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/civilconnect/civilconnect_animated_pressable.dart';
import '../../widgets/civilconnect/civilconnect_auth_header.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/civilconnect_google_button.dart';
import '../../widgets/civilconnect/civilconnect_patterns.dart';
import '../../widgets/civilconnect/civilconnect_role_selector.dart';
import '../../widgets/civilconnect/civilconnect_text_field.dart';
import 'professional_signup_screen.dart';

class PhoneAuthScreen extends ConsumerStatefulWidget {
  final void Function(String role, String name, String phone) onAuthenticated;
  final bool initialIsSignUp;
  final bool showBackButton;

  const PhoneAuthScreen({
    super.key,
    required this.onAuthenticated,
    this.initialIsSignUp = true,
    this.showBackButton = false,
  });

  @override
  ConsumerState<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends ConsumerState<PhoneAuthScreen>
    with SingleTickerProviderStateMixin {
  late bool _isSignUp; // true = Create Account, false = Sign In
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _dobController = TextEditingController();
  final _ageController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  DateTime? _selectedDob;
  String _selectedGender = 'Male';
  bool _isGoogleConnected = false;
  String? _googleAvatarUrl;
  bool _obscurePass = true;
  bool _obscureConfirm = true;

  bool _isOtpSent = false;
  bool _isLoading = false;
  bool _showVerificationSuccess = false;
  String _selectedRole = 'customer'; // 'customer' or 'professional'

  // Resend countdown & invalid OTP shake animation
  Timer? _resendTimer;
  int _resendSecondsLeft = 0;
  late final AnimationController _otpShakeController;

  @override
  void initState() {
    super.initState();
    _isSignUp = widget.initialIsSignUp;
    _otpShakeController = AnimationController(
      vsync: this,
      duration: CivilConnectDurations.invalidOtpShake,
    );
    _otpFocusNode.addListener(_onOtpFocusChanged);
  }

  void _onOtpFocusChanged() {
    if (mounted) setState(() {});
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendSecondsLeft = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _resendSecondsLeft = 0);
      } else {
        setState(() => _resendSecondsLeft--);
      }
    });
  }

  void _triggerOtpShake() {
    if (CivilConnectMotion.reduceMotion(context)) return;
    HapticFeedback.mediumImpact();
    _otpShakeController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _otpShakeController.dispose();
    _otpFocusNode.removeListener(_onOtpFocusChanged);
    _otpFocusNode.dispose();
    _phoneController.dispose();
    _otpController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _dobController.dispose();
    _ageController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // --- Google Account Selection & Autofill ---
  void _handleGoogleAccountSelection() async {
    final supabase = ref.read(supabaseClientProvider);
    final googleData = await GoogleAuthService.selectGoogleAccount(
      context,
      supabaseClient: supabase,
    );

    if (googleData != null) {
      setState(() {
        _isGoogleConnected = true;
        _emailController.text = googleData.email;
        _firstNameController.text = googleData.firstName;
        _lastNameController.text = googleData.lastName;
        _nameController.text = googleData.fullName;
        _googleAvatarUrl = googleData.photoUrl;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.success,
            content: Text('Google account linked: ${googleData.email} ✓'),
          ),
        );
      }
    }
  }

  // --- Date of Birth Picker & Live Age Calculation ---
  void _selectDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDob ?? DateTime(now.year - 22, now.month, now.day),
      firstDate: DateTime(1940),
      lastDate: now,
      helpText: 'SELECT DATE OF BIRTH',
    );

    if (picked != null) {
      setState(() {
        _selectedDob = picked;
        _dobController.text = DateFormat('dd/MM/yyyy').format(picked);
        final calculatedAge = GoogleAuthService.calculateAge(picked);
        _ageController.text = calculatedAge.toString();
      });
    }
  }

  // --- Complete Signup Action ---
  void _handleCompleteSignUp() async {
    if (_isLoading) return;
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final dob = _dobController.text.trim();
    final ageStr = _ageController.text.trim();
    final pass = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (firstName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your first name')),
      );
      return;
    }
    if (lastName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your last name')),
      );
      return;
    }
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid 10-digit mobile number'),
        ),
      );
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please link your Google account or provide a valid email'),
        ),
      );
      return;
    }
    if (dob.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select your Date of Birth (DOB)'),
        ),
      );
      return;
    }
    final age = int.tryParse(ageStr) ?? 0;
    if (age <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid age')),
      );
      return;
    }
    if (pass.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 6 characters')),
      );
      return;
    }
    if (pass != confirm) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text('Passwords do not match'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final fullName = '$firstName $lastName'.trim();
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_authenticated', true);
      await prefs.setString('user_role', _selectedRole);
      await prefs.setString('user_name', fullName);
      await prefs.setString('user_first_name', firstName);
      await prefs.setString('user_last_name', lastName);
      await prefs.setString('user_phone', formattedPhone);
      await prefs.setString('user_email', email);
      await prefs.setString('user_gender', _selectedGender);
      await prefs.setString('user_dob', dob);
      await prefs.setInt('user_age', age);

      final supabase = ref.read(supabaseClientProvider);
      final currentUser = supabase.auth.currentUser;
      if (currentUser != null) {
        await SupabaseService(supabase).saveCompleteProfile(
          userId: currentUser.id,
          role: _selectedRole,
          fullName: fullName,
          firstName: firstName,
          lastName: lastName,
          phone: formattedPhone,
          email: email,
          gender: _selectedGender,
          dob: dob,
          age: age,
          avatarUrl: _googleAvatarUrl,
        );
        if (pass.isNotEmpty) {
          await SupabaseService(supabase).updatePassword(pass);
        }
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _showVerificationSuccess = true;
      });
      await Future.delayed(
        CivilConnectMotion.effectiveDuration(
          context,
          CivilConnectDurations.successfulVerification,
        ),
      );
      if (mounted) {
        widget.onAuthenticated(_selectedRole, fullName, formattedPhone);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(e.toString().replaceAll('Exception: ', '')),
          ),
        );
      }
    }
  }

  void _handleSendOtp() async {
    if (_isLoading) return;
    final phone = _phoneController.text.trim();
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid 10-digit mobile number'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';

    try {
      await Msg91Service.sendOtp(formattedPhone);

      if (!mounted) return;
      setState(() {
        _isOtpSent = true;
        _isLoading = false;
        _otpController.clear();
      });
      _startResendCountdown();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('OTP sent to $formattedPhone!'),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(e.toString().replaceAll('Exception: ', '')),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  void _handleResendOtp() async {
    if (_isLoading || _resendSecondsLeft > 0) return;
    final phone = _phoneController.text.trim();
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';

    setState(() => _isLoading = true);
    try {
      try {
        await Msg91Service.retryOtp(formattedPhone);
      } catch (retryError) {
        if (retryError.toString().toLowerCase().contains('retryotp') ||
            retryError.toString().toLowerCase().contains('no otp request')) {
          await Msg91Service.sendOtp(formattedPhone);
        } else {
          rethrow;
        }
      }

      if (!mounted) return;
      setState(() => _isLoading = false);
      _startResendCountdown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('OTP sent successfully to $formattedPhone!'),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(e.toString().replaceAll('Exception: ', '')),
          ),
        );
      }
    }
  }

  void _handleVerifyOtp() async {
    if (_isLoading) return;
    final otp = _otpController.text.trim();
    if (otp.length != 6) {
      _triggerOtpShake();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter the 6-digit verification code'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final phone = _phoneController.text.trim();
    final fullName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
            .trim();
    final displayName = fullName.isNotEmpty
        ? fullName
        : (_selectedRole == 'customer' ? 'Customer' : 'Professional');
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';

    try {
      final isValid = await Msg91Service.verifyOtp(
        rawPhone: formattedPhone,
        otp: otp,
      );

      if (!isValid) {
        throw Exception('Invalid OTP. Please check the code sent to your phone.');
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_authenticated', true);
      await prefs.setString('user_role', _selectedRole);
      await prefs.setString('user_name', displayName);
      await prefs.setString('user_phone', formattedPhone);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _showVerificationSuccess = true;
      });
      await Future.delayed(
        CivilConnectMotion.effectiveDuration(
          context,
          CivilConnectDurations.successfulVerification,
        ),
      );
      if (mounted) {
        widget.onAuthenticated(_selectedRole, displayName, formattedPhone);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _triggerOtpShake();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(e.toString().replaceAll('Exception: ', '')),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  void _handleBack() {
    if (_isOtpSent) {
      _resendTimer?.cancel();
      setState(() => _isOtpSent = false);
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canGoBack =
        _isOtpSent || widget.showBackButton || Navigator.of(context).canPop();

    if (_showVerificationSuccess) {
      return Scaffold(
        backgroundColor: CivilConnectColors.pureWhite,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: CivilConnectSuccessCheckmark(
                label: _isSignUp
                    ? 'Welcome to CivilConnect!'
                    : 'Signed in successfully',
              ),
            ),
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: CivilConnectColors.pureWhite,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CivilConnectAuthHeader(
                  showBackButton: canGoBack,
                  onBack: canGoBack ? _handleBack : null,
                  isProfessionalTheme: _selectedRole == 'professional',
                  heading: _isOtpSent
                      ? 'Verify your\nnumber.'
                      : (_isSignUp
                          ? 'Let\'s get\nstarted.'
                          : 'Good to have\nyou back.'),
                  subtitle: _isOtpSent
                      ? 'Enter the 6-digit code sent to +91 ${_phoneController.text}'
                      : (_isSignUp
                          ? 'Join CivilConnect with your verified details.'
                          : 'Sign in to continue with CivilConnect.'),
                ),
                const SizedBox(height: 22),

                if (!_isOtpSent) ...[
                  // Role Selector (Customer & Professional kept inside Sign In & Create Account)
                  CivilConnectRoleSelector(
                    selectedRole: _selectedRole,
                    onRoleSelected: (role) =>
                        setState(() => _selectedRole = role),
                  ),
                  const SizedBox(height: 24),

                  AnimatedSwitcher(
                    duration: CivilConnectMotion.effectiveDuration(
                      context,
                      CivilConnectDurations.screenNavigation,
                    ),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    child: _buildActiveAuthForm(),
                  ),
                ] else ...[
                  _buildOtpVerificationSection(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveAuthForm() {
    if (_isSignUp && _selectedRole == 'professional') {
      return KeyedSubtree(
        key: const ValueKey('pro_signup_card'),
        child: _buildProfessionalOnboardingCard(),
      );
    }
    if (_isSignUp) {
      return KeyedSubtree(
        key: const ValueKey('customer_signup_form'),
        child: _buildCustomerSignUpForm(),
      );
    }
    return KeyedSubtree(
      key: ValueKey('sign_in_form_$_selectedRole'),
      child: _buildSignInForm(),
    );
  }

  Widget _buildProfessionalOnboardingCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CivilConnectColors.carbonBlack,
            borderRadius: BorderRadius.circular(CivilConnectRadius.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: CivilConnectColors.signatureYellow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'INDUSTRIAL PRO',
                      style: CivilConnectTypography.supporting(
                        color: CivilConnectColors.carbonBlack,
                        weight: FontWeight.w800,
                        size: 11,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.verified_user_rounded,
                    color: CivilConnectColors.signatureYellow,
                    size: 22,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Aadhaar & Google Verification',
                style: CivilConnectTypography.sectionHeading(
                  color: CivilConnectColors.pureWhite,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Professionals undergo 4-step verified onboarding:',
                style: CivilConnectTypography.body(
                  color: CivilConnectColors.pureWhite.withValues(alpha: 0.78),
                  size: 13.5,
                ),
              ),
              const SizedBox(height: 14),
              const _ProChecklistItem('Google account linking & identity'),
              const _ProChecklistItem('Editable Name, DOB, Age & Gender'),
              const _ProChecklistItem('Multi-skill selection & experience'),
              const _ProChecklistItem('UIDAI Aadhaar verification with OTP'),
              const SizedBox(height: 20),
              CivilConnectSecondaryButton(
                label: 'Start Professional Registration →',
                onPressed: () {
                  Navigator.push(
                    context,
                    AppTheme.smoothRoute(
                      ProfessionalSignupScreen(
                        onCompleted: (name, phone, skills) {
                          Navigator.pop(context);
                          widget.onAuthenticated('professional', name, phone);
                        },
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        _buildSwitchModeFooter(
          prompt: 'Already have an account?',
          actionLabel: 'Sign in',
          onTap: () => setState(() => _isSignUp = false),
        ),
      ],
    );
  }

  Widget _buildCustomerSignUpForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section: Google Connection
        _buildSectionLabel('01', 'Quick Fill with Google'),
        const SizedBox(height: 10),
        CivilConnectGoogleButton(
          isConnected: _isGoogleConnected,
          connectedEmail: _emailController.text,
          disconnectedLabel: 'Continue with Google',
          subtitle: 'Auto-fill name & email address',
          onPressed: _handleGoogleAccountSelection,
        ),
        const SizedBox(height: 24),

        // Section: Personal Information
        _buildSectionLabel('02', 'Tell us about yourself'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CivilConnectTextField(
                controller: _firstNameController,
                label: 'First Name',
                hintText: 'e.g. Amit',
                prefixIcon: Icons.person_outline_rounded,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CivilConnectTextField(
                controller: _lastNameController,
                label: 'Last Name',
                hintText: 'e.g. Shah',
                prefixIcon: Icons.person_outline_rounded,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Gender selection chips
        Text(
          'Gender',
          style: CivilConnectTypography.formLabel(
            color: CivilConnectColors.carbonBlack,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: ['Male', 'Female', 'Other'].map((g) {
            final isSelected = _selectedGender == g;
            return _AnimatedGenderChip(
              label: g,
              isSelected: isSelected,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedGender = g);
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // DOB & Live Age
        Row(
          children: [
            Expanded(
              flex: 3,
              child: CivilConnectTextField(
                controller: _dobController,
                label: 'Date of Birth (DOB)',
                hintText: 'DD/MM/YYYY',
                prefixIcon: Icons.calendar_month_rounded,
                readOnly: true,
                onTap: _selectDob,
                suffixWidget: IconButton(
                  icon: const Icon(
                    Icons.edit_calendar_rounded,
                    color: CivilConnectColors.carbonBlack,
                    size: 20,
                  ),
                  onPressed: _selectDob,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: CivilConnectTextField(
                controller: _ageController,
                label: 'Age (Years)',
                hintText: 'e.g. 25',
                prefixIcon: Icons.cake_outlined,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Section: Contact Information
        _buildSectionLabel('03', 'Stay connected'),
        const SizedBox(height: 12),
        CivilConnectTextField(
          controller: _phoneController,
          label: 'Mobile Number',
          hintText: '98765 43210',
          keyboardType: TextInputType.phone,
          maxLength: 10,
          textInputAction: TextInputAction.next,
          customPrefix: Padding(
            padding: const EdgeInsets.only(left: 14, right: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '+91',
                  style: CivilConnectTypography.body(
                    color: CivilConnectColors.carbonBlack,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 1,
                  height: 22,
                  color: CivilConnectColors.borderColor,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        CivilConnectTextField(
          controller: _emailController,
          label: 'Email Address',
          hintText: 'amit.shah@gmail.com',
          prefixIcon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          suffixWidget: _isGoogleConnected
              ? const Icon(
                  Icons.check_circle_rounded,
                  color: CivilConnectColors.success,
                  size: 20,
                )
              : null,
        ),
        const SizedBox(height: 24),

        // Section: Account Security
        _buildSectionLabel('04', 'Secure your account'),
        const SizedBox(height: 12),
        CivilConnectTextField(
          controller: _passwordController,
          label: 'Account Password',
          hintText: 'Minimum 6 characters',
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: _obscurePass,
          showVisibilityToggle: true,
          onToggleVisibility: () =>
              setState(() => _obscurePass = !_obscurePass),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        CivilConnectTextField(
          controller: _confirmPasswordController,
          label: 'Confirm Password',
          hintText: 'Re-enter password to confirm',
          prefixIcon: Icons.lock_reset_rounded,
          obscureText: _obscureConfirm,
          showVisibilityToggle: true,
          onToggleVisibility: () =>
              setState(() => _obscureConfirm = !_obscureConfirm),
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: 26),

        CivilConnectPrimaryButton(
          label: 'Create Account & Get Started',
          showArrow: true,
          isLoading: _isLoading,
          onPressed: _handleCompleteSignUp,
        ),
        const SizedBox(height: 20),
        _buildSwitchModeFooter(
          prompt: 'Already have an account?',
          actionLabel: 'Sign in',
          onTap: () => setState(() => _isSignUp = false),
        ),
      ],
    );
  }

  Widget _buildSignInForm() {
    final bool isPro = _selectedRole == 'professional';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isPro) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: CivilConnectColors.carbonBlack,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.engineering_rounded,
                  size: 18,
                  color: CivilConnectColors.signatureYellow,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Professional Console Sign In',
                    style: CivilConnectTypography.supporting(
                      color: CivilConnectColors.pureWhite,
                      weight: FontWeight.w700,
                      size: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        CivilConnectGoogleButton(
          disconnectedLabel: 'Sign in with Google',
          subtitle: 'Quick access with your Google account',
          isConnected: _isGoogleConnected,
          connectedEmail: _emailController.text,
          onPressed: _handleGoogleAccountSelection,
        ),
        const SizedBox(height: 22),

        Row(
          children: [
            const Expanded(
              child: Divider(color: CivilConnectColors.borderColor, thickness: 1),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'OR SIGN IN WITH PHONE',
                style: CivilConnectTypography.supporting(
                  color: CivilConnectColors.secondaryText,
                  weight: FontWeight.w700,
                  size: 11,
                ),
              ),
            ),
            const Expanded(
              child: Divider(color: CivilConnectColors.borderColor, thickness: 1),
            ),
          ],
        ),
        const SizedBox(height: 22),

        CivilConnectTextField(
          controller: _phoneController,
          label: 'Registered Mobile Number',
          hintText: '98765 43210',
          keyboardType: TextInputType.phone,
          maxLength: 10,
          textInputAction: TextInputAction.done,
          customPrefix: Padding(
            padding: const EdgeInsets.only(left: 14, right: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '+91',
                  style: CivilConnectTypography.body(
                    color: CivilConnectColors.carbonBlack,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 1,
                  height: 22,
                  color: CivilConnectColors.borderColor,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        if (isPro)
          CivilConnectPrimaryButton(
            label: 'Sign In with OTP',
            showArrow: true,
            isLoading: _isLoading,
            onPressed: _handleSendOtp,
          )
        else
          CivilConnectSecondaryButton(
            label: 'Sign In with OTP',
            isLoading: _isLoading,
            onPressed: _handleSendOtp,
          ),

        const SizedBox(height: 24),
        _buildSwitchModeFooter(
          prompt: 'New to CivilConnect?',
          actionLabel: 'Create an account.',
          onTap: () => setState(() => _isSignUp = true),
        ),
      ],
    );
  }

  Widget _buildOtpVerificationSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Destination phone badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: CivilConnectColors.warmWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: CivilConnectColors.borderColor,
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: CivilConnectColors.signatureYellow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: CivilConnectColors.carbonBlack,
                    width: 1.2,
                  ),
                ),
                child: const Icon(
                  Icons.sms_outlined,
                  size: 18,
                  color: CivilConnectColors.carbonBlack,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '6-Digit Code Sent To',
                      style: CivilConnectTypography.supporting(size: 11.5),
                    ),
                    Text(
                      '+91 ${_phoneController.text.trim()}',
                      style: CivilConnectTypography.cardTitle(
                        color: CivilConnectColors.carbonBlack,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  _resendTimer?.cancel();
                  setState(() => _isOtpSent = false);
                },
                child: Text(
                  'Edit',
                  style: CivilConnectTypography.button(
                    color: CivilConnectColors.carbonBlack,
                    size: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        Text(
          'Enter 6-Digit Verification Code',
          style: CivilConnectTypography.formLabel(),
        ),
        const SizedBox(height: 12),

        // 6-box visual OTP input synced with native TextField + horizontal shake on error
        AnimatedBuilder(
          animation: _otpShakeController,
          builder: (context, child) {
            final t = _otpShakeController.value;
            final double dx = _otpShakeController.isAnimating
                ? (1.0 - t) * 10.0 * ((t * 6).floor().isEven ? 1 : -1)
                : 0.0;
            return Transform.translate(
              offset: Offset(dx, 0),
              child: child,
            );
          },
          child: GestureDetector(
            onTap: () => _otpFocusNode.requestFocus(),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Visual 6 boxes
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _otpController,
                  builder: (context, value, _) {
                    final code = value.text;
                    final hasFocus = _otpFocusNode.hasFocus;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(6, (index) {
                        final char = index < code.length ? code[index] : '';
                        final isCurrentBox = hasFocus &&
                            (index == code.length ||
                                (code.length == 6 && index == 5));
                        final isFilled = char.isNotEmpty;

                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: index == 5 ? 0 : 8),
                            child: AnimatedContainer(
                              duration: CivilConnectMotion.effectiveDuration(
                                context,
                                CivilConnectDurations.inputFocus,
                              ),
                              height: 58,
                              decoration: BoxDecoration(
                                color: isFilled
                                    ? CivilConnectColors.signatureYellow
                                        .withValues(alpha: 0.25)
                                    : CivilConnectColors.warmWhite,
                                borderRadius: BorderRadius.circular(
                                  CivilConnectRadius.otpBox,
                                ),
                                border: Border.all(
                                  color: isCurrentBox || isFilled
                                      ? CivilConnectColors.carbonBlack
                                      : CivilConnectColors.borderColor,
                                  width: isCurrentBox ? 2.2 : 1.3,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                char,
                                style: CivilConnectTypography.sectionHeading(
                                  color: CivilConnectColors.carbonBlack,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),

                // Transparent native TextField for keyboard, paste & SMS autofill
                Opacity(
                  opacity: 0.0,
                  child: SizedBox(
                    height: 58,
                    child: TextField(
                      controller: _otpController,
                      focusNode: _otpFocusNode,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        counterText: '',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 26),

        CivilConnectPrimaryButton(
          label:
              _isSignUp ? 'Complete Registration & Continue' : 'Verify & Sign In',
          showArrow: true,
          isLoading: _isLoading,
          onPressed: _handleVerifyOtp,
        ),
        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed:
                  (_isLoading || _resendSecondsLeft > 0) ? null : _handleResendOtp,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: Text(
                _resendSecondsLeft > 0
                    ? 'Resend OTP in ${_resendSecondsLeft}s'
                    : 'Resend OTP',
              ),
              style: TextButton.styleFrom(
                foregroundColor: CivilConnectColors.carbonBlack,
                disabledForegroundColor: CivilConnectColors.secondaryText,
                textStyle: CivilConnectTypography.button(size: 13.5),
              ),
            ),
            const Text('•', style: TextStyle(color: CivilConnectColors.borderColor)),
            TextButton(
              onPressed: () {
                _resendTimer?.cancel();
                setState(() => _isOtpSent = false);
              },
              child: Text(
                'Edit Phone Number',
                style: CivilConnectTypography.supporting(
                  color: CivilConnectColors.secondaryText,
                  weight: FontWeight.w600,
                  size: 13,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionLabel(String numLabel, String title) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: CivilConnectColors.signatureYellow,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: CivilConnectColors.carbonBlack,
              width: 1.2,
            ),
          ),
          child: Text(
            numLabel,
            style: CivilConnectTypography.supporting(
              color: CivilConnectColors.carbonBlack,
              weight: FontWeight.w800,
              size: 11,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: CivilConnectTypography.sectionHeading(
              color: CivilConnectColors.carbonBlack,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSwitchModeFooter({
    required String prompt,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(
            prompt,
            style: CivilConnectTypography.body(
              color: CivilConnectColors.secondaryText,
              size: 14,
            ),
          ),
          CivilConnectAnimatedPressable(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(
                actionLabel,
                style: CivilConnectTypography.button(
                  color: CivilConnectColors.carbonBlack,
                  size: 14.5,
                ).copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: CivilConnectColors.signatureYellow,
                  decorationThickness: 2.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProChecklistItem extends StatelessWidget {
  final String text;
  const _ProChecklistItem(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.only(top: 2),
            decoration: const BoxDecoration(
              color: CivilConnectColors.signatureYellow,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 12,
              color: CivilConnectColors.carbonBlack,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: CivilConnectTypography.body(
                color: CivilConnectColors.pureWhite.withValues(alpha: 0.9),
                size: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedGenderChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _AnimatedGenderChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final duration = CivilConnectMotion.effectiveDuration(
      context,
      CivilConnectDurations.roleSelection,
    );

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Gender $label',
      child: CivilConnectAnimatedPressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: isSelected
                ? CivilConnectColors.signatureYellow
                : CivilConnectColors.pureWhite,
            borderRadius: BorderRadius.circular(CivilConnectRadius.chip),
            border: Border.all(
              color: isSelected
                  ? CivilConnectColors.carbonBlack
                  : CivilConnectColors.borderColor,
              width: isSelected ? 1.8 : 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSelected) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: CivilConnectColors.carbonBlack,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: CivilConnectTypography.formLabel(
                  color: CivilConnectColors.carbonBlack,
                ).copyWith(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
