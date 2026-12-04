// CivilHand MSG91 WhatsApp & SMS OTP Service
// Direct API integration supporting both WhatsApp OTP Widget and OTP API

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/constants.dart';

class Msg91Service {
  static const String _baseUrl = 'https://control.msg91.com/api/v5/otp';
  static const String _widgetBaseUrl = 'https://api.msg91.com/api/v5/widget';
  static String? _lastReqId;

  /// Normalizes phone number into 91XXXXXXXXXX format for MSG91
  static String formatMobileNumber(String rawPhone) {
    String digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('91') && digits.length > 10) {
      return digits;
    }
    if (digits.length == 10) {
      return '91$digits';
    }
    return digits;
  }

  /// Sends real OTP via MSG91 WhatsApp (Widget or OTP v5)
  static Future<Map<String, dynamic>> sendOtp(String rawPhone) async {
    final mobile = formatMobileNumber(rawPhone);
    final authKey = AppConstants.msg91AuthKey;

    if (authKey == 'YOUR_MSG91_AUTH_KEY' || authKey.isEmpty) {
      throw Exception(
        'MSG91 AuthKey is not set. Please paste your MSG91 AuthKey in lib/core/constants.dart',
      );
    }

    // 1. If Widget ID is configured (WhatsApp OTP Widget)
    if (AppConstants.msg91WidgetId.isNotEmpty) {
      final url = Uri.parse('$_widgetBaseUrl/sendOtp');
      http.Response response;
      try {
        response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'authkey': authKey,
          },
          body: jsonEncode({
            'widgetId': AppConstants.msg91WidgetId,
            'identifier': mobile,
          }),
        );
      } catch (e) {
        if (kIsWeb) {
          throw Exception(
            'Chrome CORS blocked request. Run with: flutter run -d chrome --web-browser-flag "--disable-web-security" or test on Android/Windows.',
          );
        }
        throw Exception('Network error sending WhatsApp OTP: $e');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['type'] == 'success') {
        _lastReqId = data['data']?['reqId']?.toString() ?? data['reqId']?.toString();
        return data;
      }
      throw Exception(data['message'] ?? 'Failed to send WhatsApp OTP via MSG91');
    }

    // 2. Default OTP v5 API
    final templateId = AppConstants.msg91OtpTemplateId;
    if (templateId == 'YOUR_MSG91_TEMPLATE_ID' || templateId.isEmpty) {
      throw Exception(
        'MSG91 Template ID is not set. Please paste your MSG91 Template ID in lib/core/constants.dart',
      );
    }

    final url = Uri.parse(
      '$_baseUrl?template_id=$templateId&mobile=$mobile&authkey=$authKey&otp_length=6',
    );

    http.Response response;
    try {
      response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'authkey': authKey,
        },
      );
    } catch (e) {
      if (kIsWeb) {
        throw Exception(
          'Chrome CORS blocked request. Run with: flutter run -d chrome --web-browser-flag "--disable-web-security" or test on Android/Windows.',
        );
      }
      throw Exception('Network error sending OTP: $e');
    }

    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['type'] == 'success') {
        return data;
      }
      final msg = data['message'] ?? 'Failed to send OTP via MSG91';
      if (msg.toString().toLowerCase().contains('ip') && msg.toString().toLowerCase().contains('whitelist')) {
        throw Exception('MSG91 Error: IP is not whitelisted. In MSG91 Dashboard -> Authkey, add your IP.');
      }
      throw Exception(msg);
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('MSG91 Error: ${response.body}');
    }
  }

  /// Strictly verifies the OTP code against MSG91 server.
  static Future<bool> verifyOtp({
    required String rawPhone,
    required String otp,
  }) async {
    final mobile = formatMobileNumber(rawPhone);
    final authKey = AppConstants.msg91AuthKey;

    if (authKey == 'YOUR_MSG91_AUTH_KEY' || authKey.isEmpty) {
      throw Exception('MSG91 AuthKey not configured in lib/core/constants.dart');
    }

    // 1. If Widget ID is configured (WhatsApp OTP Widget)
    if (AppConstants.msg91WidgetId.isNotEmpty) {
      final url = Uri.parse('$_widgetBaseUrl/verifyOtp');
      http.Response response;
      try {
        response = await http.post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'authkey': authKey,
          },
          body: jsonEncode({
            'widgetId': AppConstants.msg91WidgetId,
            'identifier': mobile,
            if (_lastReqId != null) 'reqId': _lastReqId,
            'otp': otp.trim(),
          }),
        );
      } catch (e) {
        if (kIsWeb) {
          throw Exception('Chrome CORS blocked request.');
        }
        throw Exception('Network error verifying OTP: $e');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['type'] == 'success') {
        return true;
      }
      throw Exception(data['message'] ?? 'Invalid OTP code. Please check your WhatsApp.');
    }

    // 2. Default OTP v5 API verification
    final url = Uri.parse(
      '$_baseUrl/verify?otp=${otp.trim()}&mobile=$mobile&authkey=$authKey',
    );

    http.Response response;
    try {
      response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'authkey': authKey,
        },
      );
    } catch (e) {
      if (kIsWeb) {
        throw Exception('Chrome CORS blocked request.');
      }
      throw Exception('Network error verifying OTP: $e');
    }

    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['type'] == 'success') {
        return true;
      }
      throw Exception(
        data['message'] ?? 'Invalid OTP code. Please enter the OTP sent to your WhatsApp/Mobile.',
      );
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Verification failed: ${response.body}');
    }
  }

  /// Retries sending OTP via WhatsApp/SMS
  static Future<Map<String, dynamic>> retryOtp(String rawPhone, {String channel = 'whatsapp'}) async {
    final mobile = formatMobileNumber(rawPhone);
    final authKey = AppConstants.msg91AuthKey;

    if (authKey == 'YOUR_MSG91_AUTH_KEY' || authKey.isEmpty) {
      throw Exception('MSG91 AuthKey not configured in lib/core/constants.dart');
    }

    // If using widget, re-trigger sendOtp
    if (AppConstants.msg91WidgetId.isNotEmpty) {
      return await sendOtp(rawPhone);
    }

    final url = Uri.parse(
      '$_baseUrl/retry?authkey=$authKey&mobile=$mobile&retrytype=$channel',
    );

    http.Response response;
    try {
      response = await http.post(
        url,
        headers: {'authkey': authKey},
      );
    } catch (e) {
      if (kIsWeb) {
        throw Exception('Chrome CORS blocked retry request.');
      }
      throw Exception('Network error retrying OTP: $e');
    }

    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['type'] == 'success') {
        return data;
      }
      throw Exception(data['message'] ?? 'Failed to resend OTP');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Resend failed: ${response.body}');
    }
  }
}
