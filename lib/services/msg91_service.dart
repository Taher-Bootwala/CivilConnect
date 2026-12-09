import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Msg91Service {
  static bool _devOtpActive = false;
  static String? _devOtpPhone;

  static SupabaseClient get client => Supabase.instance.client;

  static String _normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  static bool _isMissingOrUnconfiguredFunction(Object error) {
    if (error is FunctionException) {
      return error.status == 404 || error.status >= 500;
    }
    final text = error.toString().toUpperCase();
    return text.contains('NOT_FOUND') ||
        text.contains('404') ||
        text.contains('WAS NOT FOUND');
  }

  @visibleForTesting
  static void resetDevOtpState() {
    _devOtpActive = false;
    _devOtpPhone = null;
  }

  static Future<Map<String, dynamic>> sendOtp(
    String phone, {
    bool allowDevFallback = false,
  }) async {
    final normalized = _normalizePhone(phone);
    _devOtpActive = false;
    _devOtpPhone = null;
    try {
      final response = await client.functions.invoke(
        'msg91-otp',
        body: {'action': 'send_otp', 'phone': phone},
      );
      return Map<String, dynamic>.from(response.data as Map);
    } catch (e) {
      if (!kReleaseMode &&
          allowDevFallback &&
          _isMissingOrUnconfiguredFunction(e)) {
        _devOtpActive = true;
        _devOtpPhone = normalized;
        return {
          'success': true,
          'dev_mode': true,
          'message': 'Dev OTP generated: 123456',
        };
      }
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> retryOtp(
    String phone, {
    bool allowDevFallback = false,
  }) =>
      sendOtp(phone, allowDevFallback: allowDevFallback);

  static Future<bool> verifyOtp({
    required String rawPhone,
    required String otp,
    String role = 'customer',
    String? email,
    String? fullName,
    bool allowDevFallback = false,
  }) async {
    final normalized = _normalizePhone(rawPhone);
    if (!kReleaseMode &&
        allowDevFallback &&
        _devOtpActive &&
        _devOtpPhone == normalized) {
      if (otp.trim() == '123456') {
        _devOtpActive = false;
        _devOtpPhone = null;
        return true;
      }
      return false;
    }

    final response = await client.functions.invoke(
      'msg91-otp',
      body: {
        'action': 'verify_otp',
        'phone': rawPhone,
        'otp': otp,
        'role': role,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (fullName != null && fullName.trim().isNotEmpty)
          'full_name': fullName.trim(),
      },
    );
    final result = await client.auth.verifyOTP(
      tokenHash: response.data['token_hash'] as String,
      type: OtpType.magiclink,
    );
    return result.session != null;
  }
}
