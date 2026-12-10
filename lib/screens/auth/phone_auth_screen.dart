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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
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
  Timer? _oauthCleanupTimer;
  StreamSubscription<AuthState>? _oauthSubscription;
  int _resendSecondsLeft = 0;
  late final AnimationController _otpShakeController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isSignUp = widget.initialIsSignUp;
    _otpShakeController = AnimationController(
      vsync: this,
      duration: CivilConnectDurations.invalidOtpShake,
    );
    _otpFocusNode.addListener(_onOtpFocusChanged);
    unawaited(GoogleAuthService.isSupabaseGoogleOAuthEnabled());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _oauthSubscription != null) {
      _oauthCleanupTimer?.cancel();
      _oauthCleanupTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!mounted || _oauthSubscription == null) return;
        _oauthSubscription?.cancel();
        _oauthSubscription = null;
        if (_isCheckingEmail) {
          setState(() => _isCheckingEmail = false);
        }
      });
    }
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
    WidgetsBinding.instance.removeObserver(this);
    _resendTimer?.cancel();
    _oauthCleanupTimer?.cancel();
    _oauthSubscription?.cancel();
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

    if (!_isSignUp && supabase != null) {
      setState(() {
        _isCheckingEmail = true;
        _signInNotFoundGoogleData = null;
      });
      final oauthEnabled = await GoogleAuthService.isSupabaseGoogleOAuthEnabled();
      if (!mounted) return;
      if (oauthEnabled) {
        _oauthCleanupTimer?.cancel();
        await _oauthSubscription?.cancel();
        _oauthSubscription = supabase.auth.onAuthStateChange.listen((event) {
          if (!mounted) return;
          if ((event.event == AuthChangeEvent.signedIn ||
                  event.event == AuthChangeEvent.tokenRefreshed) &&
              event.session != null) {
            _oauthCleanupTimer?.cancel();
            _oauthSubscription?.cancel();
            _oauthSubscription = null;
            setState(() => _isCheckingEmail = false);
            widget.onAuthenticated(_selectedRole, '', '');
          }
        });
        try {
          final launched = await supabase.auth.signInWithOAuth(
            OAuthProvider.google,
            redirectTo: 'io.supabase.civilhand://login-callback',
            authScreenLaunchMode: LaunchMode.externalApplication,
          );
          if (!launched && mounted) {
            await _oauthSubscription?.cancel();
            _oauthSubscription = null;
            setState(() => _isCheckingEmail = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Could not open Google sign-in in browser.'),
              ),
            );
          }
        } catch (_) {
          await _oauthSubscription?.cancel();
          _oauthSubscription = null;
          if (mounted) {
            setState(() => _isCheckingEmail = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Google sign-in did not complete.')),
            );
          }
        }
        return;
      }
      setState(() => _isCheckingEmail = false);
    }
    final googleData = await GoogleAuthService.selectGoogleAccount(
      context,
      supabaseClient: supabase,
      allowOAuth: false,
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
    if (_isOtpSent) return 'Verify your number';
    if (!_isSignUp) return 'Welcome back';
    if (_selectedRole == 'professional') return 'Create account';
    switch (_signUpStep) {
      case 1:
        return 'Personal details';
      case 2:
        return 'Verify your number';
      case 3:
        return 'Account security';
      default:
        return 'Choose location';
    }
  }

  String _headerSubtitle() {
    if (_isOtpSent) {
      return 'Enter the 6-digit code sent to +91 ${_phoneController.text.trim()}.';
    }
    if (!_isSignUp) return 'Sign in to continue to your account.';
    if (_selectedRole == 'professional') {
      return 'Join CivilConnect as a verified professional.';
    }
    switch (_signUpStep) {
      case 1:
        return 'Tell us about yourself or quick fill with Google.';
      case 2:
        return 'Add and verify your mobile number and email address.';
      case 3:
        return 'Create a password to protect your account.';
      default:
        return 'Select your service address and area details.';
    }
  }

  String _signUpStepTitle() {
    switch (_signUpStep) {
      case 1:
        return 'Personal details';
      case 2:
        return 'Contact & OTP';
      case 3:
        return 'Account security';
      default:
        return 'Location';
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
        backgroundColor: CivilConnectColors.authBackground,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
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
                const SizedBox(height: 24),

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
                      CivilConnectDurations.stepTransition,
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
            color: CivilConnectColors.authBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: CivilConnectColors.authBorder,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Professional onboarding',
                style: CivilConnectTypography.authSectionHeading(),
              ),
              const SizedBox(height: 6),
              Text(
                'Complete the 4-step verification process to start receiving bookings:',
                style: CivilConnectTypography.authSubtitle(),
              ),
              const SizedBox(height: 16),
              const _ProChecklistItem('Personal details and Google linking'),
              const _ProChecklistItem('Service categories and experience'),
              const _ProChecklistItem('Aadhaar verification with OTP'),
              const _ProChecklistItem('Account password setup'),
              const SizedBox(height: 20),
              CivilConnectPrimaryButton(
                label: 'Continue',
                backgroundColor: CivilConnectColors.signatureYellow,
                foregroundColor: CivilConnectColors.authPrimaryText,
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
        const SizedBox(height: 24),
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
          disconnectedLabel: 'Quick fill with Google',
          onPressed: _handleGoogleAccountSelection,
        ),
        if (_signUpDuplicateAccount != null) ...[
          const SizedBox(height: 12),
          _buildDuplicateAccountAlert(),
        ],
        const SizedBox(height: 20),

        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 310;
            final firstNameField = CivilConnectTextField(
              controller: _firstNameController,
              label: 'First name',
              hintText: 'Amit',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
            );
            final lastNameField = CivilConnectTextField(
              controller: _lastNameController,
              label: 'Last name',
              hintText: 'Shah',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
            );
            if (isNarrow) {
              return Column(
                children: [
                  firstNameField,
                  const SizedBox(height: 16),
                  lastNameField,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: firstNameField),
                const SizedBox(width: 12),
                Expanded(child: lastNameField),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        Text('Gender', style: CivilConnectTypography.authLabel()),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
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
                label: 'Date of birth',
                hintText: 'DD/MM/YYYY',
                readOnly: true,
                onTap: _selectDob,
                suffixWidget: IconButton(
                  icon: const Icon(
                    Icons.calendar_today_outlined,
                    color: CivilConnectColors.authSecondaryText,
                    size: 19,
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
                label: 'Age',
                hintText: '25',
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        CivilConnectPrimaryButton(
          label: 'Continue',
          backgroundColor: CivilConnectColors.signatureYellow,
          foregroundColor: CivilConnectColors.authPrimaryText,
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
            Text('Mobile number', style: CivilConnectTypography.authLabel()),
            if (_isSignUpPhoneVerified)
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: CivilConnectColors.success,
                    size: 15,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Verified',
                    style: CivilConnectTypography.authSupporting(
                      color: CivilConnectColors.success,
                      weight: FontWeight.w600,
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
                        style: CivilConnectTypography.authInput(
                          weight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 1,
                        height: 20,
                        color: CivilConnectColors.authBorder,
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
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.authNeutralSurface,
                    borderRadius:
                        BorderRadius.circular(CivilConnectRadius.authField),
                    border: Border.all(
                      color: CivilConnectColors.authBorder,
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _isVerifyingSignUpPhone && !_isSignUpPhoneOtpSent
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CivilConnectColors.authPrimaryText,
                          ),
                        )
                      : Text(
                          _isSignUpPhoneOtpSent ? 'Resend' : 'Generate OTP',
                          style: CivilConnectTypography.authButton(
                            color: CivilConnectColors.authPrimaryText,
                            size: 13.5,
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
                  hintText: '6-digit OTP',
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  inputStyle: CivilConnectTypography.authSectionHeading(),
                ),
              ),
              const SizedBox(width: 10),
              CivilConnectAnimatedPressable(
                enabled: !_isVerifyingSignUpPhone,
                onTap: _verifySignUpPhoneOtp,
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.signatureYellow,
                    borderRadius:
                        BorderRadius.circular(CivilConnectRadius.authField),
                  ),
                  alignment: Alignment.center,
                  child: _isVerifyingSignUpPhone
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CivilConnectColors.authPrimaryText,
                          ),
                        )
                      : Text(
                          'Confirm',
                          style: CivilConnectTypography.authButton(
                            color: CivilConnectColors.authPrimaryText,
                            size: 14,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),

        // Email Address + Google Verification Status
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Email address', style: CivilConnectTypography.authLabel()),
            if (isEmailGoogleVerified)
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: CivilConnectColors.success,
                    size: 15,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Google Verified',
                    style: CivilConnectTypography.authSupporting(
                      color: CivilConnectColors.success,
                      weight: FontWeight.w600,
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
          hintText: 'name@example.com',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          suffixWidget: isEmailGoogleVerified
              ? const Icon(
                  Icons.check_circle_rounded,
                  color: CivilConnectColors.success,
                  size: 19,
                )
              : null,
        ),
        if (!isEmailGoogleVerified) ...[
          const SizedBox(height: 12),
          CivilConnectGoogleButton(
            isConnected: false,
            disconnectedLabel: 'Verify email with Google',
            onPressed: _handleGoogleAccountSelection,
          ),
        ],
        if (_signUpDuplicateAccount != null) ...[
          const SizedBox(height: 12),
          _buildDuplicateAccountAlert(),
        ],
        const SizedBox(height: 24),

        // Back & Continue Buttons
        Row(
          children: [
            SizedBox(
              width: 96,
              child: CivilConnectSecondaryButton(
                label: 'Back',
                backgroundColor: CivilConnectColors.authBackground,
                foregroundColor: CivilConnectColors.authPrimaryText,
                borderColor: CivilConnectColors.authBorder,
                onPressed: () => setState(() => _signUpStep = 1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CivilConnectPrimaryButton(
                label: 'Continue',
                backgroundColor: CivilConnectColors.signatureYellow,
                foregroundColor: CivilConnectColors.authPrimaryText,
                isLoading: _isCheckingEmail,
                onPressed: _proceedToSignUpStep3,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- STEP 3: Account Password, Confirm Password, Back Button & Continue ---
  Widget _buildCustomerStep3Password() {
    final fullName =
        '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
            .trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CivilConnectColors.authNeutralSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: CivilConnectColors.authBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: CivilConnectColors.authSelectedBackground,
                child: Text(
                  fullName.isNotEmpty ? fullName[0].toUpperCase() : 'C',
                  style: CivilConnectTypography.authSectionHeading(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fullName,
                      style: CivilConnectTypography.authSectionHeading(),
                    ),
                    Text(
                      '+91 ${_phoneController.text.trim()} · ${_emailController.text.trim()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CivilConnectTypography.authSupporting(size: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        CivilConnectTextField(
          controller: _passwordController,
          label: 'Password',
          hintText: 'Minimum 6 characters',
          obscureText: _obscurePass,
          showVisibilityToggle: true,
          onToggleVisibility: () =>
              setState(() => _obscurePass = !_obscurePass),
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        CivilConnectTextField(
          controller: _confirmPasswordController,
          label: 'Confirm password',
          hintText: 'Re-enter password',
          obscureText: _obscureConfirm,
          showVisibilityToggle: true,
          onToggleVisibility: () =>
              setState(() => _obscureConfirm = !_obscureConfirm),
          textInputAction: TextInputAction.done,
        ),
        const SizedBox(height: 24),

        Row(
          children: [
            SizedBox(
              width: 96,
              child: CivilConnectSecondaryButton(
                label: 'Back',
                backgroundColor: CivilConnectColors.authBackground,
                foregroundColor: CivilConnectColors.authPrimaryText,
                borderColor: CivilConnectColors.authBorder,
                onPressed: () => setState(() => _signUpStep = 2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CivilConnectPrimaryButton(
                label: 'Continue',
                backgroundColor: CivilConnectColors.signatureYellow,
                foregroundColor: CivilConnectColors.authPrimaryText,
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
    required String? value,
    required List<String> items,
    required ValueChanged<String?>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: CivilConnectTypography.authLabel()),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: (value != null && items.contains(value)) ? value : null,
          isExpanded: true,
          hint: Text(
            hint,
            style: CivilConnectTypography.authInput(
              color: CivilConnectColors.authPlaceholder,
            ),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: CivilConnectColors.authSecondaryText,
          ),
          style: CivilConnectTypography.authInput(),
          decoration: InputDecoration(
            filled: true,
            fillColor: onChanged == null
                ? CivilConnectColors.authNeutralSurface
                : CivilConnectColors.authBackground,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CivilConnectRadius.authField),
              borderSide: const BorderSide(
                color: CivilConnectColors.authBorder,
                width: 1.0,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CivilConnectRadius.authField),
              borderSide: const BorderSide(
                color: CivilConnectColors.authBorder,
                width: 1.0,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(CivilConnectRadius.authField),
              borderSide: const BorderSide(
                color: CivilConnectColors.authPrimaryText,
                width: 1.5,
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
          label: 'Street or area',
          hintText: 'Enter area, street or locality',
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),

        CivilConnectSecondaryButton(
          label: 'Use current GPS location',
          leadingIcon: Icons.my_location_rounded,
          isLoading: _isFetchingLocation,
          backgroundColor: CivilConnectColors.authBackground,
          foregroundColor: CivilConnectColors.authPrimaryText,
          borderColor: CivilConnectColors.authBorder,
          onPressed: _useCurrentGpsLocation,
        ),
        const SizedBox(height: 16),

        _buildLocationDropdown(
          fieldKey: ValueKey('state_${_selectedState ?? ''}'),
          label: 'State',
          hint: 'Select state',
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
        const SizedBox(height: 16),

        _buildLocationDropdown(
          fieldKey: ValueKey('city_${_selectedState ?? ''}_${_selectedCity ?? ''}'),
          label: 'City',
          hint: _selectedState == null ? 'Select state first' : 'Select city',
          value: _selectedCity,
          items: _availableCities,
          onChanged: _selectedState == null
              ? null
              : (val) => setState(() => _selectedCity = val),
        ),
        const SizedBox(height: 16),

        CivilConnectTextField(
          controller: _pincodeController,
          label: 'Pincode',
          hintText: '380009',
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),

        Text(
          'Quick select area',
          style: CivilConnectTypography.authLabel(),
        ),
        const SizedBox(height: 8),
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
                      ? CivilConnectColors.authSelectedBackground
                      : CivilConnectColors.authBackground,
                  borderRadius:
                      BorderRadius.circular(CivilConnectRadius.authChip),
                  border: Border.all(
                    color: isSelected
                        ? CivilConnectColors.signatureYellow
                        : CivilConnectColors.authBorder,
                    width: 1,
                  ),
                ),
                child: Text(
                  area,
                  style: CivilConnectTypography.authSupporting(
                    color: CivilConnectColors.authPrimaryText,
                    weight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    size: 12.5,
                  ),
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
                backgroundColor: CivilConnectColors.authBackground,
                foregroundColor: CivilConnectColors.authPrimaryText,
                borderColor: CivilConnectColors.authBorder,
                onPressed: () => setState(() => _signUpStep = 3),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CivilConnectPrimaryButton(
                label: 'Create account',
                backgroundColor: CivilConnectColors.signatureYellow,
                foregroundColor: CivilConnectColors.authPrimaryText,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CivilConnectTextField(
          controller: _phoneController,
          label: 'Mobile number',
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
                  style: CivilConnectTypography.authInput(
                    weight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 1,
                  height: 20,
                  color: CivilConnectColors.authBorder,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        CivilConnectPrimaryButton(
          label: 'Continue with OTP',
          backgroundColor: CivilConnectColors.signatureYellow,
          foregroundColor: CivilConnectColors.authPrimaryText,
          isLoading: _isLoading,
          onPressed: _handleSendOtp,
        ),
        const SizedBox(height: 8),

        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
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
                  backgroundColor: CivilConnectColors.authBackground,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(CivilConnectRadius.authDialog),
                  ),
                  title: Text(
                    'Sign in with password',
                    style: CivilConnectTypography.authSectionHeading(),
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CivilConnectTextField(
                        controller: identifierCtrl,
                        label: 'Email or mobile',
                        hintText: 'name@example.com or 9876543210',
                      ),
                      const SizedBox(height: 12),
                      CivilConnectTextField(
                        controller: passCtrl,
                        label: 'Password',
                        hintText: 'Enter your password',
                        obscureText: true,
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(
                        'Cancel',
                        style: CivilConnectTypography.authButton(
                          color: CivilConnectColors.authSecondaryText,
                          size: 14,
                        ),
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CivilConnectColors.signatureYellow,
                        foregroundColor: CivilConnectColors.authPrimaryText,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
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
            style: TextButton.styleFrom(
              foregroundColor: CivilConnectColors.authSecondaryText,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Sign in with password',
              style: CivilConnectTypography.authSupporting(
                color: CivilConnectColors.authPrimaryText,
                weight: FontWeight.w500,
                size: 13,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),

        Row(
          children: [
            const Expanded(
              child: Divider(color: CivilConnectColors.authBorder, thickness: 1),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                'or',
                style: CivilConnectTypography.authSupporting(
                  color: CivilConnectColors.authSecondaryText,
                  size: 13,
                ),
              ),
            ),
            const Expanded(
              child: Divider(color: CivilConnectColors.authBorder, thickness: 1),
            ),
          ],
        ),
        const SizedBox(height: 18),

        CivilConnectGoogleButton(
          disconnectedLabel: 'Continue with Google',
          isConnected: false,
          isLoading: _isCheckingEmail,
          onPressed: _handleGoogleAccountSelection,
        ),
        if (_signInNotFoundGoogleData != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CivilConnectColors.errorSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: CivilConnectColors.error.withValues(alpha: 0.45),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No account found',
                  style: CivilConnectTypography.authSectionHeading(
                    color: CivilConnectColors.error,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'No account is linked with ${_signInNotFoundGoogleData!.email}. Try signing in with OTP or create a new account.',
                  style: CivilConnectTypography.authSupporting(
                    color: CivilConnectColors.authPrimaryText,
                    size: 12.5,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: CivilConnectSecondaryButton(
                        label: 'Use OTP',
                        height: 44,
                        backgroundColor: CivilConnectColors.authBackground,
                        foregroundColor: CivilConnectColors.authPrimaryText,
                        borderColor: CivilConnectColors.authBorder,
                        onPressed: () {
                          setState(() => _signInNotFoundGoogleData = null);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: CivilConnectPrimaryButton(
                        label: 'Create account',
                        height: 44,
                        backgroundColor: CivilConnectColors.signatureYellow,
                        foregroundColor: CivilConnectColors.authPrimaryText,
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
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 24),
        _buildSwitchModeFooter(
          prompt: 'Don\'t have an account?',
          actionLabel: 'Create account',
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
        // Masked destination phone summary
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: CivilConnectColors.authNeutralSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: CivilConnectColors.authBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verification code sent to',
                      style: CivilConnectTypography.authSupporting(size: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '+91 ${_phoneController.text.trim()}',
                      style: CivilConnectTypography.authSectionHeading(),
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
                  style: CivilConnectTypography.authButton(
                    color: CivilConnectColors.authPrimaryText,
                    size: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        Text(
          'Enter 6-digit code',
          style: CivilConnectTypography.authLabel(),
        ),
        const SizedBox(height: 10),

        // 6-box visual OTP input synced with native TextField + subtle horizontal shake on error
        AnimatedBuilder(
          animation: _otpShakeController,
          builder: (context, child) {
            final t = _otpShakeController.value;
            final double dx = _otpShakeController.isAnimating
                ? (1.0 - t) * 8.0 * ((t * 6).floor().isEven ? 1 : -1)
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
                              height: 54,
                              decoration: BoxDecoration(
                                color: isFilled
                                    ? CivilConnectColors.authSelectedBackground
                                    : CivilConnectColors.authBackground,
                                borderRadius: BorderRadius.circular(
                                  CivilConnectRadius.otpBox,
                                ),
                                border: Border.all(
                                  color: isCurrentBox
                                      ? CivilConnectColors.authPrimaryText
                                      : (isFilled
                                          ? CivilConnectColors.signatureYellow
                                          : CivilConnectColors.authBorder),
                                  width: isCurrentBox ? 1.5 : 1.0,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                char,
                                style: CivilConnectTypography.authSectionHeading().copyWith(
                                  fontSize: 18,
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
                    height: 54,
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
        const SizedBox(height: 24),

        CivilConnectPrimaryButton(
          label: 'Verify',
          backgroundColor: CivilConnectColors.signatureYellow,
          foregroundColor: CivilConnectColors.authPrimaryText,
          isLoading: _isLoading,
          onPressed: _handleVerifyOtp,
        ),
        const SizedBox(height: 16),

        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed:
                  (_isLoading || _resendSecondsLeft > 0) ? null : _handleResendOtp,
              style: TextButton.styleFrom(
                foregroundColor: CivilConnectColors.authPrimaryText,
                disabledForegroundColor: CivilConnectColors.authSecondaryText,
              ),
              child: Text(
                _resendSecondsLeft > 0
                    ? 'Resend code in ${_resendSecondsLeft}s'
                    : 'Resend code',
                style: CivilConnectTypography.authSupporting(
                  color: _resendSecondsLeft > 0
                      ? CivilConnectColors.authSecondaryText
                      : CivilConnectColors.authPrimaryText,
                  weight: FontWeight.w500,
                  size: 13,
                ),
              ),
            ),
            const Text('·', style: TextStyle(color: CivilConnectColors.authBorder)),
            TextButton(
              onPressed: () {
                _resendTimer?.cancel();
                setState(() => _isOtpSent = false);
              },
              child: Text(
                'Change number',
                style: CivilConnectTypography.authSupporting(
                  color: CivilConnectColors.authSecondaryText,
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
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CivilConnectColors.error.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Account already exists',
            style: CivilConnectTypography.authSectionHeading(
              color: CivilConnectColors.error,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${existing.email} is already registered as a ${existing.role} account. Sign in instead or choose another Google account.',
            style: CivilConnectTypography.authSupporting(
              color: CivilConnectColors.authPrimaryText,
              size: 12.5,
            ),
          ),
          const SizedBox(height: 12),
          CivilConnectPrimaryButton(
            label: 'Go to sign in',
            height: 44,
            backgroundColor: CivilConnectColors.signatureYellow,
            foregroundColor: CivilConnectColors.authPrimaryText,
            onPressed: () {
              setState(() {
                _isSignUp = false;
                _signUpStep = 1;
                _signUpDuplicateAccount = null;
              });
            },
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
            style: CivilConnectTypography.authSubtitle(),
          ),
          CivilConnectAnimatedPressable(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(
                actionLabel,
                style: CivilConnectTypography.authButton(
                  color: CivilConnectColors.authPrimaryText,
                  size: 14,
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
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.check_rounded,
              size: 16,
              color: CivilConnectColors.success,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: CivilConnectTypography.authSubtitle(
                color: CivilConnectColors.authPrimaryText,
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
            ),
          ),
        ),
      ),
    );
  }
}
