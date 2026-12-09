// CivilConnect Account Creation, Sign In & OTP Verification Screen
// Preserves Google Account selection, DOB with auto-age, First/Last Name, Gender, Mobile, Password & MSG91 OTP

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../services/location_service.dart';
import '../../services/msg91_service.dart';
import '../../services/google_auth_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/civilconnect/civilconnect_animated_pressable.dart';
import '../../widgets/civilconnect/civilconnect_auth_header.dart';
import '../../widgets/civilconnect/civilconnect_buttons.dart';
import '../../widgets/civilconnect/civilconnect_google_button.dart';
import '../../widgets/civilconnect/civilconnect_patterns.dart';
import '../../widgets/civilconnect/civilconnect_progress_indicator.dart';
import '../../widgets/civilconnect/civilconnect_role_selector.dart';
import '../../widgets/civilconnect/civilconnect_text_field.dart';
import 'professional_signup_screen.dart';

class PhoneAuthScreen extends ConsumerStatefulWidget {
  final void Function(String role, String name, String phone) onAuthenticated;
  final bool initialIsSignUp;
  final bool showBackButton;
  @visibleForTesting
  final Future<void> Function(String phone)? testOtpSender;
  @visibleForTesting
  final Future<bool> Function({
    required String rawPhone,
    required String otp,
    required String role,
    String? email,
    String? fullName,
  })? testOtpVerifier;

  const PhoneAuthScreen({
    super.key,
    required this.onAuthenticated,
    this.initialIsSignUp = true,
    this.showBackButton = false,
    this.testOtpSender,
    this.testOtpVerifier,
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
  final _locationController = TextEditingController();
  final _pincodeController = TextEditingController();
  final _signUpPhoneOtpController = TextEditingController();

  DateTime? _selectedDob;
  String _selectedGender = 'Male';
  String? _selectedState;
  String? _selectedCity;
  double? _selectedLatitude;
  double? _selectedLongitude;

  static const Map<String, List<String>> _stateCitiesMap = {
    'Gujarat': [
      'Ahmedabad',
      'Dahod',
      'Surat',
      'Vadodara',
      'Rajkot',
      'Gandhinagar',
      'Bhavnagar',
      'Jamnagar',
      'Junagadh',
      'Anand',
      'Nadiad',
      'Navsari',
      'Bharuch',
      'Vapi',
      'Mehsana',
      'Morbi',
      'Godhra',
      'Palanpur',
      'Bhuj',
      'Porbandar',
    ],
    'Maharashtra': [
      'Mumbai',
      'Pune',
      'Nagpur',
      'Nashik',
      'Thane',
      'Aurangabad',
      'Solapur',
      'Kolhapur',
    ],
    'Rajasthan': [
      'Jaipur',
      'Udaipur',
      'Jodhpur',
      'Kota',
      'Ajmer',
      'Bikaner',
    ],
    'Delhi': [
      'New Delhi',
      'Central Delhi',
      'South Delhi',
      'North Delhi',
      'West Delhi',
      'East Delhi',
    ],
    'Karnataka': [
      'Bengaluru',
      'Mysuru',
      'Mangaluru',
      'Hubballi',
      'Belagavi',
    ],
    'Tamil Nadu': [
      'Chennai',
      'Coimbatore',
      'Madurai',
      'Tiruchirappalli',
      'Salem',
    ],
    'Telangana': [
      'Hyderabad',
      'Warangal',
      'Nizamabad',
      'Karimnagar',
    ],
    'Madhya Pradesh': [
      'Indore',
      'Bhopal',
      'Jabalpur',
      'Gwalior',
      'Ujjain',
    ],
    'Uttar Pradesh': [
      'Lucknow',
      'Kanpur',
      'Varanasi',
      'Agra',
      'Prayagraj',
      'Noida',
      'Ghaziabad',
    ],
    'West Bengal': [
      'Kolkata',
      'Howrah',
      'Siliguri',
      'Durgapur',
    ],
    'Punjab': [
      'Chandigarh',
      'Ludhiana',
      'Amritsar',
      'Jalandhar',
    ],
    'Haryana': [
      'Gurugram',
      'Faridabad',
      'Panipat',
      'Ambala',
    ],
    'Kerala': [
      'Kochi',
      'Thiruvananthapuram',
      'Kozhikode',
      'Thrissur',
    ],
    'Andhra Pradesh': ['Visakhapatnam', 'Vijayawada', 'Guntur', 'Tirupati'],
    'Bihar': ['Patna', 'Gaya', 'Muzaffarpur', 'Bhagalpur'],
    'Odisha': ['Bhubaneswar', 'Cuttack', 'Rourkela', 'Puri'],
    'Goa': ['Panaji', 'Margao', 'Vasco da Gama', 'Mapusa'],
  };

  List<String> get _availableStates {
    final list = List<String>.from(_stateCitiesMap.keys);
    if (_selectedState != null &&
        _selectedState!.isNotEmpty &&
        !list.contains(_selectedState)) {
      list.insert(0, _selectedState!);
    }
    return list;
  }

  List<String> get _availableCities {
    final cities = List<String>.from(_stateCitiesMap[_selectedState] ?? const []);
    if (_selectedCity != null &&
        _selectedCity!.isNotEmpty &&
        !cities.contains(_selectedCity)) {
      cities.insert(0, _selectedCity!);
    }
    return cities;
  }

  String? _matchKnownState(String? rawState) {
    final candidate = (rawState ?? '').trim();
    if (candidate.isEmpty) return null;
    for (final s in _stateCitiesMap.keys) {
      if (s.toLowerCase() == candidate.toLowerCase()) return s;
    }
    if (candidate.toLowerCase().contains('delhi')) return 'Delhi';
    return candidate;
  }

  String? _matchKnownCity(String? state, String? rawCity) {
    final candidate = (rawCity ?? '').trim();
    if (candidate.isEmpty) return null;
    final list = _stateCitiesMap[state] ?? const <String>[];
    for (final c in list) {
      if (c.toLowerCase() == candidate.toLowerCase()) return c;
    }
    return candidate;
  }
  bool _isFetchingLocation = false;
  bool _isGoogleConnected = false;
  String? _googleAvatarUrl;
  String? _googleVerifiedEmail;
  bool _obscurePass = true;
  bool _obscureConfirm = true;

  // Progressive Customer Create Account steps:
  // 1: Google quick fill, First/Last Name, Gender, DOB & Age
  // 2: Phone number, Email address & verifications (+ Back button)
  // 3: Account password & Confirm password (+ Back button & Create Account)
  int _signUpStep = 1;
  bool _isSignUpPhoneOtpSent = false;
  bool _isSignUpPhoneVerified = false;
  bool _isVerifyingSignUpPhone = false;

  bool _isOtpSent = false;
  bool _isLoading = false;
  bool _showVerificationSuccess = false;
  String _selectedRole = 'customer'; // 'customer' or 'professional'
  GoogleUserData? _signInNotFoundGoogleData;
  LinkedGoogleAccount? _signUpDuplicateAccount;
  bool _isCheckingEmail = false;
  String _successBannerMessage = 'Welcome to CivilConnect!';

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
    _locationController.dispose();
    _pincodeController.dispose();
    _signUpPhoneOtpController.dispose();
    super.dispose();
  }

  // --- Google Account Selection & Autofill / Sign In & Duplicate Verification ---
  void _handleGoogleAccountSelection() async {
    if (_isLoading || _isCheckingEmail) return;
    SupabaseClient? supabase;
    try {
      supabase = ref.read(supabaseClientProvider);
    } catch (_) {}

    if (!_isSignUp &&
        supabase != null &&
        await GoogleAuthService.isSupabaseGoogleOAuthEnabled()) {
      try {
        final nextSession = supabase.auth.onAuthStateChange
            .firstWhere((event) =>
                event.event == AuthChangeEvent.signedIn && event.session != null)
            .timeout(const Duration(minutes: 3));
        await Future.wait([
          nextSession,
          supabase.auth.signInWithOAuth(
            OAuthProvider.google,
            redirectTo: 'io.supabase.civilhand://login-callback',
          ),
        ]);
        if (mounted) widget.onAuthenticated(_selectedRole, '', '');
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Google sign-in did not complete.')),
          );
        }
      }
      return;
    }
    final googleData = await GoogleAuthService.selectGoogleAccount(
      context,
      supabaseClient: supabase,
    );

    if (googleData == null || !mounted) return;

    // On Sign In page: verify if this Google account is already linked to an existing account
    if (!_isSignUp) {
      setState(() {
        _isLoading = true;
        _signInNotFoundGoogleData = null;
      });

      final linked = await GoogleAuthService.findLinkedAccount(
        email: googleData.email,
        supabaseClient: supabase,
      );

      if (!mounted) return;

      if (supabase == null) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(
              'Backend not configured. Run app with --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_ANON_KEY=....',
            ),
            duration: Duration(seconds: 5),
          ),
        );
        return;
      }

      if (linked != null) {
        final activeEmail =
            supabase.auth.currentUser?.email?.trim().toLowerCase();
        if (activeEmail != null &&
            activeEmail == googleData.email.trim().toLowerCase()) {
          await GoogleAuthService.saveLinkedAccountLocally(
            email: googleData.email,
            role: linked.role,
            name: linked.name.isNotEmpty ? linked.name : googleData.fullName,
            phone: linked.phone,
          );
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _isGoogleConnected = true;
            _successBannerMessage =
                'Signed in as ${linked.name.isNotEmpty ? linked.name : googleData.email}';
            _showVerificationSuccess = true;
          });
          await Future.delayed(
            CivilConnectMotion.effectiveDuration(
              context,
              CivilConnectDurations.successfulVerification,
            ),
          );
          if (mounted) {
            widget.onAuthenticated(
              linked.role == 'worker' ? 'professional' : linked.role,
              linked.name.isNotEmpty ? linked.name : googleData.fullName,
              linked.phone,
            );
          }
          return;
        }

        // Google OAuth is disabled in Supabase (external.google = false) and no active
        // session exists: never prompt for Email OTP or password on Google Sign-In.
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(
              'Google OAuth is disabled in Supabase. Enable Google under Supabase Auth -> Providers -> Google for direct Google Sign-In.',
            ),
            duration: Duration(seconds: 5),
          ),
        );
        return;
      }

      // Not linked to any account yet -> show clear message to create a new account or try password/OTP
      setState(() {
        _isLoading = false;
        _isGoogleConnected = false;
        _signInNotFoundGoogleData = googleData;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(
              'No account found for this Google email. Create a new account or sign in with password/OTP.',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
      return;
    }

    // On Create Account page: check that email does NOT already exist before linking
    setState(() {
      _isCheckingEmail = true;
      _signUpDuplicateAccount = null;
    });

    final existing = await GoogleAuthService.findLinkedAccount(
      email: googleData.email,
      supabaseClient: supabase,
    );

    if (!mounted) return;

    if (existing != null) {
      setState(() {
        _isCheckingEmail = false;
        _isGoogleConnected = false;
        _googleVerifiedEmail = null;
        _signUpDuplicateAccount = existing;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text(
            'An account with ${existing.email} already exists. Please sign in instead.',
          ),
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    // New email -> link & auto-fill
    setState(() {
      _isCheckingEmail = false;
      _signUpDuplicateAccount = null;
      _isGoogleConnected = true;
      _googleVerifiedEmail = googleData.email;
      _emailController.text = googleData.email;
      if (_firstNameController.text.trim().isEmpty || _signUpStep == 1) {
        _firstNameController.text = googleData.firstName;
      }
      if (_lastNameController.text.trim().isEmpty || _signUpStep == 1) {
        _lastNameController.text = googleData.lastName;
      }
      _nameController.text = googleData.fullName;
      _googleAvatarUrl = googleData.photoUrl;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: CivilConnectColors.success,
        content: Text('Google account linked: ${googleData.email} ✓'),
      ),
    );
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

  // --- Progressive Customer Registration Step Navigation & Verifications ---
  void _proceedToSignUpStep2() {
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final dob = _dobController.text.trim();
    final age = int.tryParse(_ageController.text.trim()) ?? 0;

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
    if (dob.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select your Date of Birth (DOB)'),
        ),
      );
      return;
    }
    if (age <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid age')),
      );
      return;
    }
    setState(() => _signUpStep = 2);
  }

  void _proceedToSignUpStep3() async {
    if (_isCheckingEmail) return;
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();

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
    if (!_isSignUpPhoneVerified) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text(
            'Please verify your mobile number with OTP before continuing.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _isCheckingEmail = true;
      _signUpDuplicateAccount = null;
    });

    SupabaseClient? supabase;
    try {
      supabase = ref.read(supabaseClientProvider);
    } catch (_) {}

    final existing = await GoogleAuthService.findLinkedAccount(
      email: email,
      supabaseClient: supabase,
    );

    if (!mounted) return;
    if (existing != null) {
      setState(() {
        _isCheckingEmail = false;
        _signUpDuplicateAccount = existing;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text(
            'An account with ${existing.email} already exists. Please sign in instead.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _isCheckingEmail = false;
      _signUpStep = 3;
    });
  }

  void _proceedToSignUpStep4() {
    final pass = _passwordController.text;
    final confirm = _confirmPasswordController.text;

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
    setState(() => _signUpStep = 4);
  }

  Future<void> _useCurrentGpsLocation({bool allowApproximate = false}) async {
    if (_isFetchingLocation) return;
    setState(() => _isFetchingLocation = true);

    try {
      final result = await LocationService.requestPreciseCurrentPosition(
        allowApproximate: allowApproximate,
      );
      if (!mounted) return;

      if (!result.isSuccess || result.position == null) {
        setState(() => _isFetchingLocation = false);
        switch (result.status) {
          case LocationFetchStatus.permissionDenied:
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: CivilConnectColors.error,
                content: const Text(
                  'Location permission is required to detect your precise address.',
                ),
                action: SnackBarAction(
                  label: 'Allow',
                  textColor: CivilConnectColors.signatureYellow,
                  onPressed: () => _useCurrentGpsLocation(),
                ),
              ),
            );
            return;
          case LocationFetchStatus.permissionDeniedForever:
            await _showLocationPromptDialog(
              title: 'Enable Location Permission',
              message:
                  'Location permission was denied. Please allow Precise Location for CivilConnect in App Settings.',
              primaryLabel: 'Open App Settings',
              onPrimary: () async {
                await LocationService.openAppSettings();
              },
            );
            return;
          case LocationFetchStatus.serviceDisabled:
            await _showLocationPromptDialog(
              title: 'Turn On Device GPS',
              message:
                  'Device Location (GPS) is currently turned off. Turn on GPS so CivilConnect can use your precise location.',
              primaryLabel: 'Enable GPS',
              onPrimary: () async {
                await LocationService.openLocationSettings();
              },
            );
            return;
          case LocationFetchStatus.approximateOnly:
            final useApprox = await _showApproximateLocationDialog();
            if (useApprox == true && mounted) {
              await _useCurrentGpsLocation(allowApproximate: true);
            }
            return;
          case LocationFetchStatus.unavailable:
          case LocationFetchStatus.success:
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: CivilConnectColors.error,
                content: Text(
                  'Could not fetch GPS fix yet. Make sure GPS signal is active or type your area manually.',
                ),
              ),
            );
            return;
        }
      }

      final pos = result.position!;
      _selectedLatitude = pos.latitude;
      _selectedLongitude = pos.longitude;
      String resolvedLocation =
          '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';

      String? detectedState;
      String? detectedCity;
      String? detectedPincode;

      // Attempt lightweight reverse-geocoding for precise readable street/area/city/state/pincode
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${pos.latitude}&lon=${pos.longitude}',
        );
        final res = await http
            .get(uri, headers: {'User-Agent': 'CivilConnectApp/1.0'})
            .timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final addr = data['address'] as Map<String, dynamic>?;
          if (addr != null) {
            final street = [addr['house_number'], addr['road']]
                .where((p) => p != null && p.toString().trim().isNotEmpty)
                .map((p) => p.toString().trim())
                .join(' ');
            final area = addr['suburb'] ??
                addr['neighbourhood'] ??
                addr['city_district'] ??
                addr['town'] ??
                addr['village'];
            final city =
                addr['city'] ?? addr['town'] ?? addr['state_district'] ?? addr['county'];
            detectedState = _matchKnownState(addr['state']?.toString());
            detectedCity = _matchKnownCity(detectedState, city?.toString());
            final rawPostcode = (addr['postcode'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
            if (rawPostcode.length == 6) {
              detectedPincode = rawPostcode;
            }
            final parts = [
              if (street.isNotEmpty) street,
              area,
              city,
            ]
                .where((p) => p != null && p.toString().trim().isNotEmpty)
                .map((p) => p.toString().trim())
                .toList();
            if (parts.isNotEmpty) {
              resolvedLocation = parts.join(', ');
            } else {
              final display = (data['display_name'] ?? '').toString().trim();
              if (display.isNotEmpty) resolvedLocation = display;
            }
          }
        }
      } catch (_) {
        // Offline fallback keeps 6-decimal precise coordinate string cleanly
      }

      if (!mounted) return;
      setState(() {
        _locationController.text = resolvedLocation;
        if (detectedState != null && detectedState.isNotEmpty) {
          _selectedState = detectedState;
        }
        if (detectedCity != null && detectedCity.isNotEmpty) {
          _selectedCity = detectedCity;
        }
        if (detectedPincode != null && detectedPincode.isNotEmpty) {
          _pincodeController.text = detectedPincode;
        }
        _isFetchingLocation = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('Precise location detected: $resolvedLocation ✓'),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _isFetchingLocation = false);
      }
    }
  }

  Future<void> _showLocationPromptDialog({
    required String title,
    required String message,
    required String primaryLabel,
    required Future<void> Function() onPrimary,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CivilConnectRadius.card),
        ),
        title: Text(title, style: CivilConnectTypography.cardTitle()),
        content: Text(message, style: CivilConnectTypography.body()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CivilConnectColors.carbonBlack,
              foregroundColor: CivilConnectColors.signatureYellow,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await onPrimary();
            },
            child: Text(primaryLabel),
          ),
        ],
      ),
    );
  }

  Future<bool?> _showApproximateLocationDialog() {
    if (!mounted) return Future.value(false);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CivilConnectRadius.card),
        ),
        title: Text(
          'Precise Location Recommended',
          style: CivilConnectTypography.cardTitle(),
        ),
        content: Text(
          'Only Approximate location is currently enabled. Switch to Precise Location in App Settings for accurate doorstep matching, or continue with Approximate location.',
          style: CivilConnectTypography.body(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Use Approximate'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CivilConnectColors.carbonBlack,
              foregroundColor: CivilConnectColors.signatureYellow,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop(false);
              await LocationService.openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _sendSignUpPhoneOtp() async {
    if (_isVerifyingSignUpPhone) return;
    final phone = _phoneController.text.trim();
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid 10-digit mobile number'),
        ),
      );
      return;
    }

    setState(() => _isVerifyingSignUpPhone = true);
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';
    try {
      final sender = widget.testOtpSender;
      Map<String, dynamic> sendResult = const {};
      if (sender != null) {
        await sender(formattedPhone);
      } else {
        sendResult = await Msg91Service.sendOtp(
          formattedPhone,
          allowDevFallback: true,
        );
      }
      if (!mounted) return;
      setState(() {
        _isSignUpPhoneOtpSent = true;
        _isVerifyingSignUpPhone = false;
        _signUpPhoneOtpController.clear();
      });
      final isDevMode = sendResult['dev_mode'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text(
            isDevMode
                ? 'Dev OTP generated for $formattedPhone. Enter 123456 to verify.'
                : 'OTP sent to $formattedPhone!',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isVerifyingSignUpPhone = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(e.toString().replaceAll('Exception: ', '')),
          ),
        );
      }
    }
  }

  void _verifySignUpPhoneOtp() async {
    if (_isVerifyingSignUpPhone) return;
    final otp = _signUpPhoneOtpController.text.trim();
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the 6-digit Mobile OTP')),
      );
      return;
    }

    setState(() {
      _isVerifyingSignUpPhone = true;
      _isSignUpPhoneVerified = false;
    });
    final phone = _phoneController.text.trim();
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';
    final fullName =
        '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
            .trim();

    try {
      final verifier = widget.testOtpVerifier;
      final isValid = verifier != null
          ? await verifier(
              rawPhone: formattedPhone,
              otp: otp,
              role: _selectedRole,
              email: _emailController.text.trim(),
              fullName: fullName,
            )
          : await Msg91Service.verifyOtp(
              rawPhone: formattedPhone,
              role: _selectedRole,
              otp: otp,
              email: _emailController.text.trim(),
              fullName: fullName,
              allowDevFallback: true,
            );
      if (!isValid) {
        throw Exception('Invalid OTP. Please check the code sent to your phone.');
      }
      if (!mounted) return;
      setState(() {
        _isSignUpPhoneVerified = true;
        _isVerifyingSignUpPhone = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.success,
          content: Text('Mobile number verified successfully! ✓'),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isVerifyingSignUpPhone = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(e.toString().replaceAll('Exception: ', '')),
          ),
        );
      }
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
    final location = _locationController.text.trim();
    final stateName = (_selectedState ?? '').trim();
    final cityName = (_selectedCity ?? '').trim();
    final pincode = _pincodeController.text.trim();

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
    if (!_isSignUpPhoneVerified) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: CivilConnectColors.error,
          content: Text(
            'Please verify your mobile number with OTP before continuing.',
          ),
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
    if (location.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose or enter your location')),
      );
      return;
    }
    if (stateName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your State')),
      );
      return;
    }
    if (cityName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your City')),
      );
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(pincode)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid 6-digit Pincode')),
      );
      return;
    }

    setState(() => _isLoading = true);
    final fullName = '$firstName $lastName'.trim();
    final formattedPhone = phone.startsWith('+91') ? phone : '+91$phone';
    final fullAddress = '$location, $cityName, $stateName - $pincode';

    try {
      if (!_isSignUpPhoneVerified) {
        throw Exception(
          'Verify your mobile number before completing registration.',
        );
      }
      final supabase = ref.read(supabaseClientProvider);
      var currentUser = supabase.auth.currentUser;
      final existingPhone = currentUser?.phone;
      if (currentUser != null &&
          existingPhone != null &&
          existingPhone.isNotEmpty &&
          existingPhone.replaceAll('+', '') !=
              formattedPhone.replaceAll('+', '')) {
        throw Exception(
          'Verify your mobile number before completing registration.',
        );
      }

      var createdViaEmailSignUp = false;
      if (currentUser == null && widget.testOtpVerifier == null) {
        final dbRole = _selectedRole == 'professional' ? 'worker' : 'customer';
        final signUpResponse = await supabase.auth.signUp(
          email: email,
          password: pass,
          data: {
            'role': dbRole,
            'full_name': fullName,
            'phone': formattedPhone,
            'city': cityName,
            'state': stateName,
            'pincode': pincode,
          },
        );
        currentUser = signUpResponse.user;
        createdViaEmailSignUp = true;
        if (currentUser != null && signUpResponse.session == null) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _isSignUp = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: CivilConnectColors.success,
              content: Text(
                'Account created! Please confirm your email before signing in.',
              ),
            ),
          );
          return;
        }
      }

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
      await prefs.setString('user_location', fullAddress);
      await prefs.setString('user_state', stateName);
      await prefs.setString('user_city', cityName);
      await prefs.setString('user_pincode', pincode);
      if (_selectedLatitude != null && _selectedLongitude != null) {
        await prefs.setDouble('user_latitude', _selectedLatitude!);
        await prefs.setDouble('user_longitude', _selectedLongitude!);
      }

      await GoogleAuthService.saveLinkedAccountLocally(
        email: email,
        role: _selectedRole,
        name: fullName,
        phone: formattedPhone,
      );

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
        if (_selectedRole == 'customer') {
          await SupabaseService(supabase).updateCustomerAccount(
            address: fullAddress,
            lat: _selectedLatitude,
            lng: _selectedLongitude,
          );
        }
        if (!createdViaEmailSignUp && pass.isNotEmpty) {
          await SupabaseService(supabase).updatePassword(pass, email: email);
        }
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _successBannerMessage = _isSignUp
            ? 'Welcome to CivilConnect!'
            : 'Signed in successfully';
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
        final rawError = e.toString().replaceAll('Exception: ', '');
        final displayError = rawError.contains('Database error saving new user')
            ? 'Database trigger needs update: please run 202612090001_fix_signup_and_profiles_rls.sql in Supabase SQL Editor and retry.'
            : rawError;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(displayError),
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
      final sender = widget.testOtpSender;
      if (sender != null) {
        await sender(formattedPhone);
      } else {
        await Msg91Service.sendOtp(formattedPhone);
      }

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
        final rawError = e.toString().replaceAll('Exception: ', '');
        final displayError = rawError.contains('Database error saving new user')
            ? 'Database trigger needs update: please run 202612090001_fix_signup_and_profiles_rls.sql in Supabase SQL Editor and retry.'
            : rawError;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: CivilConnectColors.error,
            content: Text(displayError),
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
        role: _selectedRole,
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
        _successBannerMessage = _isSignUp
            ? 'Welcome to CivilConnect!'
            : 'Signed in successfully';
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
    if (_isSignUp && _selectedRole == 'customer' && _signUpStep > 1) {
      setState(() => _signUpStep--);
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  String _headerHeading() {
    if (_isOtpSent) return 'Verify your\nnumber.';
    if (!_isSignUp) return 'Good to have\nyou back.';
    if (_selectedRole == 'professional') return 'Let\'s get\nstarted.';
    switch (_signUpStep) {
      case 1:
        return 'Let\'s get\nstarted.';
      case 2:
        return 'Stay\nconnected.';
      case 3:
        return 'Secure your\naccount.';
      default:
        return 'Choose your\nlocation.';
    }
  }

  String _headerSubtitle() {
    if (_isOtpSent) {
      return 'Enter the 6-digit code sent to +91 ${_phoneController.text}';
    }
    if (!_isSignUp) return 'Sign in to continue with CivilConnect.';
    if (_selectedRole == 'professional') {
      return 'Join CivilConnect as a verified professional.';
    }
    switch (_signUpStep) {
      case 1:
        return 'Tell us about yourself or quick-fill with Google.';
      case 2:
        return 'Add and verify your mobile number and email address.';
      case 3:
        return 'Set a strong password to protect your account.';
      default:
        return 'You\'re almost there — pick your service location.';
    }
  }

  String _signUpStepTitle() {
    switch (_signUpStep) {
      case 1:
        return 'Personal & Google';
      case 2:
        return 'Contact & Verification';
      case 3:
        return 'Account Security';
      default:
        return 'Choose Location';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isMultiStepBack =
        _isSignUp && _selectedRole == 'customer' && _signUpStep > 1;
    final bool canGoBack = _isOtpSent ||
        isMultiStepBack ||
        widget.showBackButton ||
        Navigator.of(context).canPop();

    if (_showVerificationSuccess) {
      return Scaffold(
        backgroundColor: CivilConnectColors.pureWhite,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: CivilConnectSuccessCheckmark(
                label: _successBannerMessage,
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
                  heading: _headerHeading(),
                  subtitle: _headerSubtitle(),
                ),
                const SizedBox(height: 20),

                if (!_isOtpSent) ...[
                  if (_isSignUp && _selectedRole == 'customer') ...[
                    CivilConnectStepProgressBar(
                      currentStep: _signUpStep,
                      totalSteps: 4,
                      stepTitle: _signUpStepTitle(),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Show Account Type Selector on Sign In, Professional card, and Step 1 of Customer Sign Up
                  if (!_isSignUp ||
                      _selectedRole == 'professional' ||
                      _signUpStep == 1) ...[
                    CivilConnectRoleSelector(
                      selectedRole: _selectedRole,
                      onRoleSelected: (role) => setState(() {
                        _selectedRole = role;
                        _signUpStep = 1;
                      }),
                    ),
                    const SizedBox(height: 24),
                  ],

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
        key: ValueKey('customer_signup_step_$_signUpStep'),
        child: _buildCustomerSignUpStep(),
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

  Widget _buildCustomerSignUpStep() {
    switch (_signUpStep) {
      case 1:
        return _buildCustomerStep1Personal();
      case 2:
        return _buildCustomerStep2ContactVerification();
      case 3:
        return _buildCustomerStep3Password();
      default:
        return _buildCustomerStep4Location();
    }
  }

  // --- STEP 1: Google Quick Fill, First Name, Last Name, Gender, DOB & Age ---
  Widget _buildCustomerStep1Personal() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CivilConnectGoogleButton(
          isConnected: _isGoogleConnected,
          connectedEmail: _emailController.text,
          disconnectedLabel: 'Quick Fill with Google',
          subtitle: 'Auto-fill name & email address',
          onPressed: _handleGoogleAccountSelection,
        ),
        if (_signUpDuplicateAccount != null) ...[
          const SizedBox(height: 12),
          _buildDuplicateAccountAlert(),
        ],
        const SizedBox(height: 20),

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

        // DOB & Live Age (preserved cleanly)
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
                textInputAction: TextInputAction.done,
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),

        CivilConnectPrimaryButton(
          label: 'Next: Phone & Email',
          showArrow: true,
          onPressed: _proceedToSignUpStep2,
        ),
        const SizedBox(height: 20),
        _buildSwitchModeFooter(
          prompt: 'Already have an account?',
          actionLabel: 'Sign in',
          onTap: () => setState(() {
            _isSignUp = false;
            _signUpStep = 1;
          }),
        ),
      ],
    );
  }

  // --- STEP 2: Phone Number & Email Address + Verifications + Back Button ---
  Widget _buildCustomerStep2ContactVerification() {
    final bool isEmailGoogleVerified = _isGoogleConnected &&
        _googleVerifiedEmail != null &&
        _emailController.text.trim().toLowerCase() ==
            _googleVerifiedEmail!.toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Mobile Number + OTP Verification
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Mobile Number', style: CivilConnectTypography.formLabel()),
            if (_isSignUpPhoneVerified)
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: CivilConnectColors.success,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Verified',
                    style: CivilConnectTypography.supporting(
                      color: CivilConnectColors.success,
                      weight: FontWeight.w700,
                      size: 12,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CivilConnectTextField(
                controller: _phoneController,
                label: '',
                hintText: '98765 43210',
                keyboardType: TextInputType.phone,
                maxLength: 10,
                onChanged: (_) {
                  if (_isSignUpPhoneVerified || _isSignUpPhoneOtpSent) {
                    setState(() {
                      _isSignUpPhoneVerified = false;
                      _isSignUpPhoneOtpSent = false;
                    });
                  }
                },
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
            ),
            if (!_isSignUpPhoneVerified) ...[
              const SizedBox(width: 10),
              CivilConnectAnimatedPressable(
                enabled: !_isVerifyingSignUpPhone,
                onTap: _sendSignUpPhoneOtp,
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.carbonBlack,
                    borderRadius:
                        BorderRadius.circular(CivilConnectRadius.inputField),
                  ),
                  alignment: Alignment.center,
                  child: _isVerifyingSignUpPhone && !_isSignUpPhoneOtpSent
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CivilConnectColors.signatureYellow,
                          ),
                        )
                      : Text(
                          _isSignUpPhoneOtpSent ? 'Resend' : 'Generate OTP',
                          style: CivilConnectTypography.button(
                            color: CivilConnectColors.signatureYellow,
                            size: 13,
                          ),
                        ),
                ),
              ),
            ],
          ],
        ),

        if (_isSignUpPhoneOtpSent && !_isSignUpPhoneVerified) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: CivilConnectTextField(
                  controller: _signUpPhoneOtpController,
                  label: '',
                  hintText: '6-digit Phone OTP',
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  inputStyle: CivilConnectTypography.sectionHeading(),
                ),
              ),
              const SizedBox(width: 10),
              CivilConnectAnimatedPressable(
                enabled: !_isVerifyingSignUpPhone,
                onTap: _verifySignUpPhoneOtp,
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.success,
                    borderRadius:
                        BorderRadius.circular(CivilConnectRadius.inputField),
                    border: Border.all(
                      color: CivilConnectColors.carbonBlack,
                      width: 1.4,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _isVerifyingSignUpPhone
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CivilConnectColors.pureWhite,
                          ),
                        )
                      : Text(
                          'Confirm',
                          style: CivilConnectTypography.button(
                            color: CivilConnectColors.pureWhite,
                            size: 13.5,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),

        // Email Address + Google Verification Status
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Email Address', style: CivilConnectTypography.formLabel()),
            if (isEmailGoogleVerified)
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: CivilConnectColors.success,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Google Verified',
                    style: CivilConnectTypography.supporting(
                      color: CivilConnectColors.success,
                      weight: FontWeight.w700,
                      size: 12,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 6),
        CivilConnectTextField(
          controller: _emailController,
          label: '',
          hintText: 'amit.shah@gmail.com',
          prefixIcon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          suffixWidget: isEmailGoogleVerified
              ? const Icon(
                  Icons.check_circle_rounded,
                  color: CivilConnectColors.success,
                  size: 20,
                )
              : null,
        ),
        if (!isEmailGoogleVerified) ...[
          const SizedBox(height: 12),
          CivilConnectGoogleButton(
            isConnected: false,
            disconnectedLabel: 'Verify Email with Google',
            subtitle: 'Link your Google account to verify email',
            onPressed: _handleGoogleAccountSelection,
          ),
        ],
        if (_signUpDuplicateAccount != null) ...[
          const SizedBox(height: 12),
          _buildDuplicateAccountAlert(),
        ],
        const SizedBox(height: 28),

        // Back & Next Buttons
        Row(
          children: [
            Expanded(
              flex: 2,
              child: CivilConnectSecondaryButton(
                label: 'Back',
                backgroundColor: CivilConnectColors.warmWhite,
                foregroundColor: CivilConnectColors.carbonBlack,
                borderColor: CivilConnectColors.carbonBlack,
                onPressed: () => setState(() => _signUpStep = 1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: CivilConnectPrimaryButton(
                label: 'Next: Password',
                showArrow: true,
                isLoading: _isCheckingEmail,
                onPressed: _proceedToSignUpStep3,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- STEP 3: Account Password, Confirm Password, Back Button & Create Account ---
  Widget _buildCustomerStep3Password() {
    final fullName =
        '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
            .trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Compact review pill of Steps 1 & 2
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CivilConnectColors.warmWhite,
            borderRadius: BorderRadius.circular(CivilConnectRadius.card),
            border: Border.all(
              color: CivilConnectColors.borderColor,
              width: 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
                    alignment: Alignment.center,
                    child: Text(
                      fullName.isNotEmpty ? fullName[0].toUpperCase() : 'C',
                      style: CivilConnectTypography.cardTitle(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: CivilConnectTypography.cardTitle(),
                        ),
                        Text(
                          '+91 ${_phoneController.text.trim()} • ${_emailController.text.trim()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CivilConnectTypography.supporting(size: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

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
        const SizedBox(height: 28),

        Row(
          children: [
            Expanded(
              flex: 2,
              child: CivilConnectSecondaryButton(
                label: 'Back',
                backgroundColor: CivilConnectColors.warmWhite,
                foregroundColor: CivilConnectColors.carbonBlack,
                borderColor: CivilConnectColors.carbonBlack,
                onPressed: () => setState(() => _signUpStep = 2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: CivilConnectPrimaryButton(
                label: 'Next: Choose Location',
                showArrow: true,
                onPressed: _proceedToSignUpStep4,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLocationDropdown({
    required Key fieldKey,
    required String label,
    required String hint,
    required IconData icon,
    required String? value,
    required List<String> items,
    required ValueChanged<String?>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: CivilConnectTypography.formLabel()),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: (value != null && items.contains(value)) ? value : null,
          isExpanded: true,
          hint: Text(
            hint,
            style: CivilConnectTypography.body(
              color: CivilConnectColors.secondaryText,
              size: 14,
            ),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: CivilConnectColors.carbonBlack,
          ),
          style: CivilConnectTypography.body(
            color: CivilConnectColors.carbonBlack,
            weight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: onChanged == null
                ? CivilConnectColors.warmWhite
                : CivilConnectColors.pureWhite,
            prefixIcon: Icon(icon, color: CivilConnectColors.carbonBlack, size: 20),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CivilConnectRadius.inputField),
              borderSide: const BorderSide(
                color: CivilConnectColors.borderColor,
                width: 1.2,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CivilConnectRadius.inputField),
              borderSide: const BorderSide(
                color: CivilConnectColors.borderColor,
                width: 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CivilConnectRadius.inputField),
              borderSide: const BorderSide(
                color: CivilConnectColors.carbonBlack,
                width: 1.8,
              ),
            ),
          ),
          items: items
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(item, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }

  // --- STEP 4: Choose Location + State, City, Pincode + Back Button & Create Account ---
  Widget _buildCustomerStep4Location() {
    const popularAreas = [
      {'area': 'Navrangpura, Ahmedabad', 'state': 'Gujarat', 'city': 'Ahmedabad', 'pincode': '380009'},
      {'area': 'Satellite, Ahmedabad', 'state': 'Gujarat', 'city': 'Ahmedabad', 'pincode': '380015'},
      {'area': 'Bopal, Ahmedabad', 'state': 'Gujarat', 'city': 'Ahmedabad', 'pincode': '380058'},
      {'area': 'SG Highway, Ahmedabad', 'state': 'Gujarat', 'city': 'Ahmedabad', 'pincode': '380054'},
      {'area': 'Maninagar, Ahmedabad', 'state': 'Gujarat', 'city': 'Ahmedabad', 'pincode': '380008'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CivilConnectTextField(
          controller: _locationController,
          label: 'Choose Location',
          hintText: 'Enter area, street or locality',
          prefixIcon: Icons.location_on_outlined,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),

        CivilConnectSecondaryButton(
          label: 'Use Current GPS Location',
          leadingIcon: Icons.my_location_rounded,
          isLoading: _isFetchingLocation,
          backgroundColor: CivilConnectColors.warmWhite,
          foregroundColor: CivilConnectColors.carbonBlack,
          borderColor: CivilConnectColors.carbonBlack,
          onPressed: _useCurrentGpsLocation,
        ),
        const SizedBox(height: 14),

        _buildLocationDropdown(
          fieldKey: ValueKey('state_${_selectedState ?? ''}'),
          label: 'State',
          hint: 'Select State',
          icon: Icons.map_outlined,
          value: _selectedState,
          items: _availableStates,
          onChanged: (val) {
            setState(() {
              _selectedState = val;
              final nextCities = _stateCitiesMap[val] ?? const <String>[];
              if (!nextCities.contains(_selectedCity)) {
                _selectedCity = null;
              }
            });
          },
        ),
        const SizedBox(height: 12),

        _buildLocationDropdown(
          fieldKey: ValueKey('city_${_selectedState ?? ''}_${_selectedCity ?? ''}'),
          label: 'City',
          hint: _selectedState == null ? 'Select State first' : 'Select City',
          icon: Icons.location_city_outlined,
          value: _selectedCity,
          items: _availableCities,
          onChanged: _selectedState == null
              ? null
              : (val) => setState(() => _selectedCity = val),
        ),
        const SizedBox(height: 12),

        CivilConnectTextField(
          controller: _pincodeController,
          label: 'Pincode',
          hintText: '6-digit Pincode (e.g. 389151)',
          prefixIcon: Icons.pin_drop_outlined,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),

        Text(
          'Quick Select Area',
          style: CivilConnectTypography.formLabel(),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: popularAreas.map((entry) {
            final area = entry['area']!;
            final isSelected =
                _locationController.text.trim().toLowerCase() ==
                    area.toLowerCase();
            return CivilConnectAnimatedPressable(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _locationController.text = area;
                  _selectedState = entry['state'];
                  _selectedCity = entry['city'];
                  _pincodeController.text = entry['pincode']!;
                  _selectedLatitude = null;
                  _selectedLongitude = null;
                });
              },
              child: AnimatedContainer(
                duration: CivilConnectMotion.effectiveDuration(
                  context,
                  CivilConnectDurations.roleSelection,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? CivilConnectColors.signatureYellow
                      : CivilConnectColors.pureWhite,
                  borderRadius:
                      BorderRadius.circular(CivilConnectRadius.chip),
                  border: Border.all(
                    color: isSelected
                        ? CivilConnectColors.carbonBlack
                        : CivilConnectColors.borderColor,
                    width: isSelected ? 1.6 : 1.1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.place_outlined,
                      size: 15,
                      color: CivilConnectColors.carbonBlack,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      area,
                      style: CivilConnectTypography.supporting(
                        color: CivilConnectColors.carbonBlack,
                        weight:
                            isSelected ? FontWeight.w700 : FontWeight.w600,
                        size: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),

        Row(
          children: [
            SizedBox(
              width: 96,
              child: CivilConnectSecondaryButton(
                label: 'Back',
                backgroundColor: CivilConnectColors.warmWhite,
                foregroundColor: CivilConnectColors.carbonBlack,
                borderColor: CivilConnectColors.carbonBlack,
                onPressed: () => setState(() => _signUpStep = 3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CivilConnectPrimaryButton(
                label: 'Create Account & Get Started',
                showArrow: true,
                isLoading: _isLoading,
                onPressed: _handleCompleteSignUp,
              ),
            ),
          ],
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

        TextButton(
          onPressed: () async {
            final identifierCtrl = TextEditingController(
              text: _emailController.text.isNotEmpty
                  ? _emailController.text
                  : _phoneController.text,
            );
            final passCtrl = TextEditingController();
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: const Text('Password Sign In'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: identifierCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Email or 10-digit Mobile Number',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password'),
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
                    child: const Text('Sign in'),
                  ),
                ],
              ),
            );
            if (ok != true || !mounted) return;
            final id = identifierCtrl.text.trim();
            final pwd = passCtrl.text;
            if (id.isEmpty || pwd.isEmpty) return;
            try {
              final client = ref.read(supabaseClientProvider);
              if (id.contains('@')) {
                await client.auth.signInWithPassword(email: id, password: pwd);
              } else {
                await client.auth.signInWithPassword(
                  phone: id.startsWith('+') ? id : '+91$id',
                  password: pwd,
                );
              }
              if (mounted) widget.onAuthenticated(_selectedRole, '', id);
            } catch (_) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    backgroundColor: CivilConnectColors.error,
                    content: Text('Invalid credentials. Please check and try again.'),
                  ),
                );
              }
            }
          },
          child: const Text('Use email or phone password'),
        ),
        CivilConnectGoogleButton(
          disconnectedLabel: 'Sign in with Google',
          subtitle: 'Quick access with your Google account',
          isConnected: false,
          onPressed: _handleGoogleAccountSelection,
        ),
        if (_signInNotFoundGoogleData != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CivilConnectColors.errorSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: CivilConnectColors.error,
                width: 1.4,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: CivilConnectColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No account found',
                            style: CivilConnectTypography.cardTitle(
                              color: CivilConnectColors.error,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'No account is linked with ${_signInNotFoundGoogleData!.email}. Please try to login with OTP or create a new account.',
                            style: CivilConnectTypography.supporting(
                              color: CivilConnectColors.carbonBlack,
                              size: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() => _signInNotFoundGoogleData = null);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: CivilConnectColors.carbonBlack,
                          side: const BorderSide(
                            color: CivilConnectColors.carbonBlack,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: Text(
                          'Login with OTP',
                          style: CivilConnectTypography.supporting(
                            color: CivilConnectColors.carbonBlack,
                            weight: FontWeight.w700,
                            size: 12.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          final g = _signInNotFoundGoogleData!;
                          setState(() {
                            _isSignUp = true;
                            _signUpStep = 1;
                            _isGoogleConnected = true;
                            _googleVerifiedEmail = g.email;
                            _emailController.text = g.email;
                            _firstNameController.text = g.firstName;
                            _lastNameController.text = g.lastName;
                            _nameController.text = g.fullName;
                            _googleAvatarUrl = g.photoUrl;
                            _signInNotFoundGoogleData = null;
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CivilConnectColors.carbonBlack,
                          foregroundColor: CivilConnectColors.signatureYellow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: Text(
                          'Create New Account',
                          style: CivilConnectTypography.supporting(
                            color: CivilConnectColors.signatureYellow,
                            weight: FontWeight.w700,
                            size: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
          onTap: () => setState(() {
            _isSignUp = true;
            _signUpStep = 1;
            _signInNotFoundGoogleData = null;
          }),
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

  Widget _buildDuplicateAccountAlert() {
    final existing = _signUpDuplicateAccount!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CivilConnectColors.errorSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CivilConnectColors.error, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: CivilConnectColors.error,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Account already exists',
                      style: CivilConnectTypography.cardTitle(
                        color: CivilConnectColors.error,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${existing.email} is already registered as a ${existing.role} account. Please sign in instead or use another Google account.',
                      style: CivilConnectTypography.supporting(
                        color: CivilConnectColors.carbonBlack,
                        size: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                setState(() {
                  _isSignUp = false;
                  _signUpStep = 1;
                  _signUpDuplicateAccount = null;
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: CivilConnectColors.carbonBlack,
                foregroundColor: CivilConnectColors.signatureYellow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
              child: Text(
                'Go to Sign In',
                style: CivilConnectTypography.supporting(
                  color: CivilConnectColors.signatureYellow,
                  weight: FontWeight.w700,
                  size: 12.5,
                ),
              ),
            ),
          ),
        ],
      ),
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
