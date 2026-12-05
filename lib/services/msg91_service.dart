import 'package:supabase_flutter/supabase_flutter.dart';

class Msg91Service {
  static SupabaseClient get client => Supabase.instance.client;
  static Future<Map<String, dynamic>> sendOtp(String phone) async {
    final response = await client.functions.invoke(
      'msg91-otp',
      body: {'action': 'send_otp', 'phone': phone},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  static Future<Map<String, dynamic>> retryOtp(String phone) => sendOtp(phone);
  static Future<bool> verifyOtp({
    required String rawPhone,
    required String otp,
    String role = 'customer',
  }) async {
    final response = await client.functions.invoke(
      'msg91-otp',
      body: {
        'action': 'verify_otp',
        'phone': rawPhone,
        'otp': otp,
        'role': role,
      },
    );
    final result = await client.auth.verifyOTP(
      tokenHash: response.data['token_hash'] as String,
      type: OtpType.magiclink,
    );
    return result.session != null;
  }
}
