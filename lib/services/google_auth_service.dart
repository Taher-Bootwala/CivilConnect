// CivilConnect Google Authentication & Account Integration Service
// Uses device-logged Google accounts (Android AccountManager) & live Supabase OAuth when enabled.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants.dart';
import '../core/theme.dart';
import '../widgets/civilconnect/civilconnect_buttons.dart';
import '../widgets/civilconnect/civilconnect_text_field.dart';

class GoogleUserData {
  final String email;
  final String fullName;
  final String firstName;
  final String lastName;
  final String? photoUrl;
  final String? id;

  const GoogleUserData({
    required this.email,
    required this.fullName,
    required this.firstName,
    required this.lastName,
    this.photoUrl,
    this.id,
  });
}

class LinkedGoogleAccount {
  final String email;
  final String role;
  final String name;
  final String phone;

  const LinkedGoogleAccount({
    required this.email,
    required this.role,
    required this.name,
    required this.phone,
  });
}

class GoogleAuthService {
  static const MethodChannel _channel =
      MethodChannel('com.civilconnect/google_accounts');
  static const String _localRegistryKey = 'registered_accounts_by_email';

  static bool? _supabaseGoogleEnabledCache;

  /// Calculates exact age in years given a date of birth
  static int calculateAge(DateTime dob) {
    final today = DateTime.now();
    int age = today.year - dob.year;
    if (today.month < dob.month ||
        (today.month == dob.month && today.day < dob.day)) {
      age--;
    }
    return age < 0 ? 0 : age;
  }

  /// Extracts first and last name from a full name string
  static Map<String, String> splitFullName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) {
      return {'firstName': '', 'lastName': ''};
    }
    if (parts.length == 1) {
      return {'firstName': parts[0], 'lastName': ''};
    }
    return {
      'firstName': parts.first,
      'lastName': parts.sublist(1).join(' '),
    };
  }

  /// Derives a readable name from a Google email address when display name isn't provided by OS picker
  static GoogleUserData _buildUserDataFromEmail(String email, {String? name}) {
    final cleanEmail = email.trim();
    String resolvedName = (name ?? '').trim();
    if (resolvedName.isEmpty) {
      final localPart = cleanEmail.split('@').first;
      final tokens = localPart
          .split(RegExp(r'[._-]+'))
          .where((t) => t.isNotEmpty && !RegExp(r'^\d+$').hasMatch(t))
          .map((t) => '${t[0].toUpperCase()}${t.substring(1)}')
          .toList();
      resolvedName = tokens.join(' ');
    }
    final split = splitFullName(resolvedName);
    return GoogleUserData(
      email: cleanEmail,
      fullName: resolvedName,
      firstName: split['firstName'] ?? '',
      lastName: split['lastName'] ?? '',
    );
  }

  /// Checks whether Google OAuth is enabled in Supabase project settings before opening browser
  static Future<bool> isSupabaseGoogleOAuthEnabled() => _isSupabaseGoogleOAuthEnabled();

  static Future<bool> _isSupabaseGoogleOAuthEnabled() async {
    if (_supabaseGoogleEnabledCache == true) {
      return true;
    }
    try {
      final uri = Uri.parse('${AppConstants.supabaseUrl}/auth/v1/settings');
      final response = await http
          .get(
            uri,
            headers: {'apikey': AppConstants.supabaseAnonKey},
          )
          .timeout(const Duration(seconds: 2));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final external = data['external'] as Map<String, dynamic>?;
        final enabled = external?['google'] == true;
        if (enabled) {
          _supabaseGoogleEnabledCache = true;
        }
        return enabled;
      }
    } catch (_) {
      // Offline or unreachable; fall back cleanly to device Google account picker
    }
    return false;
  }

  /// Fetches Google accounts currently logged into the Android device (never returns fake accounts)
  static Future<List<String>> _getDeviceGoogleAccounts() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return [];
    }
    try {
      final list = await _channel
          .invokeMethod<List<dynamic>>('getLoggedInGoogleAccounts');
      return list
              ?.map((e) => e.toString().trim())
              .where((e) => e.contains('@'))
              .toList() ??
          [];
    } catch (e) {
      debugPrint('Device Google accounts lookup notice: $e');
      return [];
    }
  }

  /// Launches the native Android OS picker showing ONLY Google accounts logged on the phone
  static Future<String?> _pickDeviceGoogleAccount() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final chosen = await _channel.invokeMethod<String>('pickGoogleAccount');
      if (chosen != null && chosen.trim().contains('@')) {
        return chosen.trim();
      }
    } catch (e) {
      debugPrint('Native Google account picker notice: $e');
    }
    return null;
  }

  /// Triggers Google Account selection using:
  /// 1. Live Supabase OAuth (only when enabled in Supabase project settings)
  /// 2. Real Google accounts logged into the user's phone via Android AccountManager
  static Future<GoogleUserData?> selectGoogleAccount(
    BuildContext context, {
    SupabaseClient? supabaseClient,
  }) async {
    // 1. Only launch Supabase browser OAuth if Google provider is actually enabled in Supabase
    if (supabaseClient != null && await _isSupabaseGoogleOAuthEnabled()) {
      try {
        final initiated = await supabaseClient.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: 'io.supabase.civilhand://login-callback',
        );

        if (initiated && supabaseClient.auth.currentUser != null) {
          final user = supabaseClient.auth.currentUser!;
          final meta = user.userMetadata ?? {};
          final fullName = (meta['full_name'] ?? meta['name'] ?? '').toString();
          final split = splitFullName(fullName);

          return GoogleUserData(
            email: user.email ?? (meta['email'] ?? '').toString(),
            fullName: fullName,
            firstName:
                (meta['given_name'] ?? split['firstName'] ?? '').toString(),
            lastName:
                (meta['family_name'] ?? split['lastName'] ?? '').toString(),
            photoUrl: (meta['avatar_url'] ?? meta['picture'])?.toString(),
            id: user.id,
          );
        }
      } catch (e) {
        debugPrint('Supabase OAuth notice: $e');
      }
    }

    // 2. Check real Google accounts logged onto the user's Android phone
    final deviceAccounts = await _getDeviceGoogleAccounts();

    if (!context.mounted) return null;

    // On Android, if no account is visible yet (Android 8+ privacy until user picks one),
    // open the native Android OS account picker showing only logged-in Google accounts.
    if (deviceAccounts.isEmpty &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      final pickedEmail = await _pickDeviceGoogleAccount();
      if (pickedEmail != null) {
        return _buildUserDataFromEmail(pickedEmail);
      }
      if (!context.mounted) return null;
      // Refresh in case user added/granted an account before dismissing
      final refreshed = await _getDeviceGoogleAccounts();
      if (!context.mounted) return null;
      return await showModalBottomSheet<GoogleUserData>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _DeviceGoogleAccountSheet(
          deviceAccounts: refreshed,
          onPickFromDevice: _pickDeviceGoogleAccount,
        ),
      );
    }

    // 3. Show CivilConnect Google Account Picker populated ONLY with logged-in device accounts
    return await showModalBottomSheet<GoogleUserData>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _DeviceGoogleAccountSheet(
        deviceAccounts: deviceAccounts,
        onPickFromDevice: _pickDeviceGoogleAccount,
      ),
    );
  }

  /// Persists a locally-indexed mapping from Google email to account details
  /// so Google Sign-In works even when signing out or offline.
  static Future<void> saveLinkedAccountLocally({
    required String email,
    required String role,
    required String name,
    required String phone,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localRegistryKey);
      final Map<String, dynamic> registry = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      registry[cleanEmail] = {
        'email': cleanEmail,
        'role': role,
        'name': name,
        'phone': phone,
      };
      await prefs.setString(_localRegistryKey, jsonEncode(registry));
    } catch (e) {
      debugPrint('Local account index save notice: $e');
    }
  }

  /// Removes a stale local cached email entry when Supabase reports no account exists.
  static Future<void> removeLocalLinkedAccount(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localRegistryKey);
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> registry =
            Map<String, dynamic>.from(jsonDecode(raw) as Map);
        if (registry.remove(cleanEmail) != null) {
          await prefs.setString(_localRegistryKey, jsonEncode(registry));
        }
      }
      if (prefs.getString('user_email')?.trim().toLowerCase() == cleanEmail) {
        await prefs.remove('user_email');
      }
    } catch (_) {}
  }

  /// Checks whether the selected Google email is already linked to an existing
  /// CivilConnect account (authoritatively via Supabase when available, or local index in tests).
  static Future<LinkedGoogleAccount?> findLinkedAccount({
    required String email,
    SupabaseClient? supabaseClient,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return null;

    // 1. When Supabase is active, trust ONLY Supabase backend state (never stale SharedPreferences)
    if (supabaseClient != null) {
      try {
        final rpcRes = await supabaseClient
            .rpc('lookup_login_email', params: {'p_email': cleanEmail})
            .timeout(const Duration(seconds: 4));
        if (rpcRes is Map && rpcRes['exists'] == true) {
          final role = (rpcRes['role'] ?? 'customer').toString();
          return LinkedGoogleAccount(
            email: cleanEmail,
            role: role == 'worker' ? 'professional' : role,
            name: '',
            phone: '',
          );
        }
        if (rpcRes is Map && rpcRes['exists'] == false) {
          return null;
        }
      } catch (_) {
        // Fallback when lookup_login_email migration hasn't been applied yet
      }

      try {
        final row = await supabaseClient
            .from('profiles')
            .select('role, full_name, phone, email')
            .ilike('email', cleanEmail)
            .maybeSingle()
            .timeout(const Duration(seconds: 4));

        if (row != null) {
          final role = (row['role'] ?? 'customer').toString();
          return LinkedGoogleAccount(
            email: (row['email'] ?? cleanEmail).toString(),
            role: role == 'worker' ? 'professional' : role,
            name: (row['full_name'] ?? '').toString(),
            phone: (row['phone'] ?? '').toString(),
          );
        }
      } catch (e) {
        debugPrint('Supabase linked account lookup notice: $e');
      }
      return null;
    }

    // 2. Check local registered accounts index in SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localRegistryKey);
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> registry =
            Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final entry = registry[cleanEmail];
        if (entry is Map) {
          return LinkedGoogleAccount(
            email: (entry['email'] ?? cleanEmail).toString(),
            role: (entry['role'] ?? 'customer').toString(),
            name: (entry['name'] ?? '').toString(),
            phone: (entry['phone'] ?? '').toString(),
          );
        }
      }

      // Also check active session email if present
      final savedEmail = prefs.getString('user_email')?.trim().toLowerCase();
      if (savedEmail == cleanEmail) {
        return LinkedGoogleAccount(
          email: cleanEmail,
          role: prefs.getString('user_role') ?? 'customer',
          name: prefs.getString('user_name') ?? '',
          phone: prefs.getString('user_phone') ?? '',
        );
      }
    } catch (e) {
      debugPrint('Local linked account lookup notice: $e');
    }

    return null;
  }
}

class _DeviceGoogleAccountSheet extends StatefulWidget {
  final List<String> deviceAccounts;
  final Future<String?> Function() onPickFromDevice;

  const _DeviceGoogleAccountSheet({
    required this.deviceAccounts,
    required this.onPickFromDevice,
  });

  @override
  State<_DeviceGoogleAccountSheet> createState() =>
      _DeviceGoogleAccountSheetState();
}

class _DeviceGoogleAccountSheetState extends State<_DeviceGoogleAccountSheet> {
  final _customEmailController = TextEditingController();
  final _customNameController = TextEditingController();
  late List<String> _accounts;
  bool _showCustomInput = false;

  @override
  void initState() {
    super.initState();
    _accounts = List<String>.from(widget.deviceAccounts);
    // If no device accounts are present (e.g. Desktop/Web or none logged in on phone),
    // show manual/device option without any fake preset suggestions.
    if (_accounts.isEmpty &&
        (kIsWeb || defaultTargetPlatform != TargetPlatform.android)) {
      _showCustomInput = true;
    }
  }

  @override
  void dispose() {
    _customEmailController.dispose();
    _customNameController.dispose();
    super.dispose();
  }

  void _selectDeviceEmail(String email) {
    Navigator.pop(context, GoogleAuthService._buildUserDataFromEmail(email));
  }

  Future<void> _launchNativePicker() async {
    final picked = await widget.onPickFromDevice();
    if (!mounted) return;
    if (picked != null) {
      Navigator.pop(context, GoogleAuthService._buildUserDataFromEmail(picked));
    }
  }

  void _submitCustom() {
    final email = _customEmailController.text.trim();
    final name = _customNameController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid Google email address'),
        ),
      );
      return;
    }
    Navigator.pop(
      context,
      GoogleAuthService._buildUserDataFromEmail(email, name: name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    return Container(
      decoration: const BoxDecoration(
        color: CivilConnectColors.pureWhite,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(CivilConnectRadius.bottomSheetTop),
        ),
        border: Border(
          top: BorderSide(color: CivilConnectColors.carbonBlack, width: 2),
        ),
      ),
      padding: EdgeInsets.only(
        top: 16,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: CivilConnectColors.borderColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: CivilConnectColors.warmWhite,
                  borderRadius:
                      BorderRadius.circular(CivilConnectRadius.smallIcon),
                  border: Border.all(color: CivilConnectColors.borderColor),
                ),
                child: SvgPicture.asset(
                  'assets/illustrations/google_g_logo.svg',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose a Google Account',
                      style: CivilConnectTypography.sectionHeading(),
                    ),
                    Text(
                      'to continue with CivilConnect',
                      style: CivilConnectTypography.supporting(size: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: CivilConnectColors.borderColor),
          const SizedBox(height: 12),

          if (!_showCustomInput) ...[
            if (_accounts.isNotEmpty) ...[
              ..._accounts.map((email) {
                final data = GoogleAuthService._buildUserDataFromEmail(email);
                final initial =
                    email.isNotEmpty ? email[0].toUpperCase() : 'G';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: CivilConnectColors.warmWhite,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: CivilConnectColors.borderColor),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: CivilConnectColors.signatureYellow,
                      child: Text(
                        initial,
                        style: CivilConnectTypography.cardTitle(
                          color: CivilConnectColors.carbonBlack,
                        ),
                      ),
                    ),
                    title: Text(
                      data.fullName.isNotEmpty ? data.fullName : email,
                      style: CivilConnectTypography.cardTitle(),
                    ),
                    subtitle: Text(
                      email,
                      style: CivilConnectTypography.supporting(size: 12.5),
                    ),
                    trailing: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: CivilConnectColors.carbonBlack,
                    ),
                    onTap: () => _selectDeviceEmail(email),
                  ),
                );
              }),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CivilConnectColors.warmWhite,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: CivilConnectColors.borderColor),
                ),
                child: Text(
                  'No Google account was selected from your phone. Choose an account logged into your device or enter your Google email below.',
                  style: CivilConnectTypography.supporting(size: 13),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (isAndroid) ...[
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CivilConnectColors.signatureYellow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: CivilConnectColors.carbonBlack),
                  ),
                  child: const Icon(
                    Icons.phonelink_setup_rounded,
                    color: CivilConnectColors.carbonBlack,
                    size: 20,
                  ),
                ),
                title: Text(
                  'Choose Google account on this phone',
                  style: CivilConnectTypography.formLabel(),
                ),
                onTap: _launchNativePicker,
              ),
            ],
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: CivilConnectColors.lightNeutral,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.person_add_alt_1_rounded,
                  color: CivilConnectColors.carbonBlack,
                  size: 20,
                ),
              ),
              title: Text(
                'Use another Google account',
                style: CivilConnectTypography.formLabel(),
              ),
              onTap: () => setState(() => _showCustomInput = true),
            ),
          ] else ...[
            Text(
              'Enter Your Google Account',
              style: CivilConnectTypography.cardTitle(),
            ),
            const SizedBox(height: 12),
            CivilConnectTextField(
              controller: _customNameController,
              label: 'Full Name',
              hintText: 'e.g. Taher Bootwala',
              prefixIcon: Icons.badge_outlined,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            CivilConnectTextField(
              controller: _customEmailController,
              label: 'Google Email',
              hintText: 'e.g. yourname@gmail.com',
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (_accounts.isNotEmpty || isAndroid) ...[
                  Expanded(
                    flex: 2,
                    child: CivilConnectSecondaryButton(
                      label: 'Back',
                      backgroundColor: CivilConnectColors.warmWhite,
                      foregroundColor: CivilConnectColors.carbonBlack,
                      borderColor: CivilConnectColors.carbonBlack,
                      onPressed: () => setState(() => _showCustomInput = false),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 3,
                  child: CivilConnectPrimaryButton(
                    label: 'Continue',
                    showArrow: true,
                    onPressed: _submitCustom,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
