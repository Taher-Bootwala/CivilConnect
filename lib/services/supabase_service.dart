// CivilHand Supabase Service
// Handles Auth, Realtime streaming, RPC calls, and Edge Functions dispatch

import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/service_model.dart';

class SupabaseService {
  final SupabaseClient client;

  SupabaseService(this.client);

  // 1. Auth & Profiles
  User? get currentUser => client.auth.currentUser;
  bool get isAuthenticated => currentUser != null;

  Future<void> signInWithPhone(String phone) async {
    await client.auth.signInWithOtp(phone: phone);
  }

  Future<AuthResponse> verifyPhoneOtp(String phone, String token) async {
    return await client.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.sms,
    );
  }

  // MSG91 WhatsApp OTP Integration
  Future<Map<String, dynamic>> sendMsg91WhatsAppOtp({required String phone}) async {
    final res = await client.functions.invoke('msg91-otp', body: {
      'action': 'send_otp',
      'phone': phone,
    });
    return (res.data as Map<String, dynamic>?) ?? {};
  }

  Future<Map<String, dynamic>> verifyMsg91WhatsAppOtp({
    required String phone,
    required String otp,
    String? fullName,
    String role = 'customer',
  }) async {
    final res = await client.functions.invoke('msg91-otp', body: {
      'action': 'verify_otp',
      'phone': phone,
      'otp': otp,
      'full_name': fullName,
      'role': role,
    });
    return (res.data as Map<String, dynamic>?) ?? {};
  }

  Future<void> signOut() async {
    await client.auth.signOut();
  }

  // Google OAuth Sign-In & Account Linking
  Future<bool> signInWithGoogle({String? redirectTo}) async {
    return await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectTo ?? 'io.supabase.civilhand://login-callback',
    );
  }

  // Update Auth Password (and optionally bind verified email)
  Future<UserResponse> updatePassword(String newPassword, {String? email}) async {
    return await client.auth.updateUser(
      UserAttributes(
        password: newPassword,
        email: email != null && email.contains('@') ? email.trim() : null,
      ),
    );
  }

  // Upsert Complete User Profile with First/Last Name, DOB, Age, Gender, Mobile
  Future<void> saveCompleteProfile({
    required String userId,
    required String role,
    required String fullName,
    String? firstName,
    String? lastName,
    required String phone,
    String? email,
    String? gender,
    String? dob,
    int? age,
    String? avatarUrl,
  }) async {
    final cleanRole = role == 'professional' ? 'worker' : role;
    final cleanEmail = email != null && email.trim().contains('@')
        ? email.trim().toLowerCase()
        : null;
    final fName = firstName ??
        (fullName.split(' ').isNotEmpty ? fullName.split(' ').first : '');
    final lName = lastName ??
        (fullName.split(' ').length > 1
            ? fullName.split(' ').sublist(1).join(' ')
            : '');

    final existing = await client
        .from('profiles')
        .select('id')
        .eq('id', userId)
        .maybeSingle();

    if (existing == null) {
      // Fallback insert if DB auth trigger has not been applied yet
      try {
        await client.from('profiles').insert({
          'id': userId,
          'role': cleanRole,
          'full_name': fullName,
          'phone': phone,
          if (cleanEmail != null) 'email': cleanEmail,
          if (avatarUrl != null) 'avatar_url': avatarUrl,
        });
      } catch (_) {
        // Handle pre-rename enum ('professional') if migration 202612060001 not yet applied
        await client.from('profiles').insert({
          'id': userId,
          'role': cleanRole == 'worker' ? 'professional' : cleanRole,
          'full_name': fullName,
          'phone': phone,
          if (cleanEmail != null) 'email': cleanEmail,
          if (avatarUrl != null) 'avatar_url': avatarUrl,
        });
      }
    }

    try {
      await client
          .from('profiles')
          .update({
            'full_name': fullName,
            'first_name': fName,
            'last_name': lName,
            'gender': gender,
            'dob': dob,
            'age': age,
            if (avatarUrl != null) 'avatar_url': avatarUrl,
          })
          .eq('id', userId);
    } catch (_) {
      // Graceful fallback when 20261103 columns (first_name/gender/dob/age) are not migrated yet
      await client
          .from('profiles')
          .update({
            'full_name': fullName,
            if (avatarUrl != null) 'avatar_url': avatarUrl,
          })
          .eq('id', userId);
    }

    if (cleanRole == 'customer') {
      try {
        await client.from('customer_profiles').upsert({'id': userId});
      } catch (_) {}
    } else if (cleanRole == 'worker') {
      try {
        await client.from('labor_profiles').upsert({'id': userId});
      } catch (_) {}
    }
  }

  // 2. Services & Categories
  Future<List<ServiceCategory>> getCategories() async {
    final res = await client
        .from('service_categories')
        .select()
        .eq('is_active', true)
        .order('display_order');
    return (res as List).map((e) => ServiceCategory.fromJson(e)).toList();
  }

  Future<List<ServiceItem>> getServices(String categoryId) async {
    final res = await client
        .from('services')
        .select()
        .eq('category_id', categoryId)
        .eq('is_active', true);
    return (res as List).map((e) => ServiceItem.fromJson(e)).toList();
  }

  // 3. Proximity Search for Pros
  Future<List<Map<String, dynamic>>> findNearbyPros({
    required double latitude,
    required double longitude,
    required String serviceId,
  }) async {
    final res = await client.rpc('find_nearby_eligible_pros', params: {
      'p_latitude': latitude,
      'p_longitude': longitude,
      'p_service_id': serviceId,
      'p_max_distance_meters': 20000,
      'p_limit': 15,
    });
    return List<Map<String, dynamic>>.from(res as List);
  }

  // 4. Booking Operations via Edge Functions
  Future<Map<String, dynamic>> dispatchBooking({
    required String serviceId,
    required double latitude,
    required double longitude,
    required String addressSnapshot,
    String? addressLandmark,
    required String problemDescription,
    List<String> problemPhotos = const [],
    String? selectedLaborId,
    String dispatchMode = 'auto',
  }) async {
    final response = await client.functions.invoke('dispatch-booking', body: {
      'service_id': serviceId,
      'latitude': latitude,
      'longitude': longitude,
      'address_snapshot': addressSnapshot,
      'address_landmark': addressLandmark,
      'problem_description': problemDescription,
      'problem_photos': problemPhotos,
      'dispatch_mode': dispatchMode,
      'selected_labor_id': selectedLaborId,
    });
    return response.data as Map<String, dynamic>;
  }

  Future<void> respondBooking({
    required String bookingId,
    required String action, // 'accept' or 'reject'
  }) async {
    await client.functions.invoke('respond-booking', body: {
      'booking_id': bookingId,
      'action': action,
    });
  }

  Future<void> verifyJobStatus({
    required String bookingId,
    required String action, // 'on_the_way', 'arrive', 'start_work', 'complete_work'
    String? otp,
  }) async {
    await client.functions.invoke('verify-job', body: {
      'booking_id': bookingId,
      'action': action,
      'otp': otp,
    });
  }

  Future<void> submitQuote({
    required String bookingId,
    required int laborChargePaise,
    int materialChargePaise = 0,
    int visitingChargePaise = 0,
    String? explanationNote,
    List<String> beforePhotos = const [],
    List<String> afterPhotos = const [],
  }) async {
    await client.functions.invoke('quote-lifecycle', body: {
      'action': 'submit_quote',
      'booking_id': bookingId,
      'labor_charge_paise': laborChargePaise,
      'material_charge_paise': materialChargePaise,
      'visiting_charge_paise': visitingChargePaise,
      'explanation_note': explanationNote,
      'before_photos': beforePhotos,
      'after_photos': afterPhotos,
    });
  }

  Future<void> approveQuote({required String bookingId, required String quoteId}) async {
    await client.functions.invoke('quote-lifecycle', body: {
      'action': 'approve_quote',
      'booking_id': bookingId,
      'quote_id': quoteId,
    });
  }

  Future<void> disputeQuote({
    required String bookingId,
    required String quoteId,
    required String reason,
    int? counterAmountPaise,
  }) async {
    await client.functions.invoke('quote-lifecycle', body: {
      'action': 'dispute_quote',
      'booking_id': bookingId,
      'quote_id': quoteId,
      'reason': reason,
      'counter_amount_paise': counterAmountPaise,
    });
  }

  Future<void> confirmCashPayment({required String bookingId}) async {
    await client.functions.invoke('payment-handler', body: {
      'action': 'confirm_cash_payment',
      'booking_id': bookingId,
    });
  }

  // 5. Realtime Booking Stream
  Stream<List<Map<String, dynamic>>> streamCustomerBookings(String customerId) {
    return client
        .from('bookings')
        .stream(primaryKey: ['id'])
        .eq('customer_id', customerId)
        .order('created_at', ascending: false);
  }

  Stream<List<Map<String, dynamic>>> streamWorkerBookings(String laborId) {
    return client
        .from('bookings')
        .stream(primaryKey: ['id'])
        .eq('labor_id', laborId)
        .order('created_at', ascending: false);
  }

  // 6. In-App Messaging (Masked Identity)
  Stream<List<Map<String, dynamic>>> streamChatMessages(String bookingId) {
    return client
        .from('chat_messages')
        .stream(primaryKey: ['id'])
        .eq('booking_id', bookingId)
        .order('created_at', ascending: true);
  }

  Future<void> sendChatMessage({
    required String bookingId,
    required String senderId,
    required String messageText,
    String? mediaUrl,
  }) async {
    await client.from('chat_messages').insert({
      'booking_id': bookingId,
      'sender_id': senderId,
      'message_text': messageText,
      'media_url': mediaUrl,
    });
  }

  // 7. Ratings & Bayesian Review Loop
  Future<void> submitRating({
    required String bookingId,
    required String customerId,
    required String laborId,
    required int ratingScore,
    List<String> tags = const [],
    String? reviewText,
  }) async {
    await client.from('ratings').insert({
      'booking_id': bookingId,
      'customer_id': customerId,
      'labor_id': laborId,
      'rating_score': ratingScore,
      'tags': tags,
      'review_text': reviewText,
    });
  }

  // 8. Professional KYC Submission
  Future<void> submitKyc({
    required String laborId,
    required String idType,
    required String idNumberMasked,
    required String idFrontUrl,
    String? idBackUrl,
  }) async {
    await client.from('labor_kyc').insert({
      'labor_id': laborId,
      'id_type': idType,
      'id_number_masked': idNumberMasked,
      'id_document_front_url': idFrontUrl,
      'id_document_back_url': idBackUrl,
      'status': 'submitted',
    });

    await client.from('labor_profiles').update({
      'kyc_status': 'submitted',
    }).eq('id', laborId);
  }

  // 9. Payouts & Balance Inquiries
  Future<Map<String, dynamic>> getWithdrawableBalance() async {
    final res = await client.functions.invoke('payout-handler', body: {
      'action': 'get_balance',
    });
    return res.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> requestPayout(int amountPaise) async {
    final res = await client.functions.invoke('payout-handler', body: {
      'action': 'request_payout',
      'amount_paise': amountPaise,
    });
    return res.data as Map<String, dynamic>;
  }

  // 10. In-App Notifications
  Stream<List<Map<String, dynamic>>> streamNotifications(String userId) {
    return client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false);
  }

    Future<void> markNotificationAsRead(String notificationId) async {
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', notificationId);
  }

  // 11. Role-Safe Onboarding, Profile, Support & Payment Helpers
  Future<void> updateCustomerAccount({
    String? address,
    double? lat,
    double? lng,
    String? emergencyContact,
  }) async {
    try {
      await client.rpc('update_customer_account', params: {
        'p_address': address,
        'p_lat': lat,
        'p_lng': lng,
        'p_emergency_contact': emergencyContact,
      });
    } catch (_) {
      final uid = currentUser?.id;
      if (uid != null) {
        await client.from('customer_profiles').upsert({
          'id': uid,
          if (address != null && address.trim().isNotEmpty) 'default_address': address.trim(),
          if (lat != null) 'default_latitude': lat,
          if (lng != null) 'default_longitude': lng,
          if (emergencyContact != null && emergencyContact.trim().isNotEmpty)
            'emergency_contact': emergencyContact.trim(),
        });
      }
    }
  }

  Future<void> submitProfessionalProfile({
    required String bio,
    required int experienceYears,
    int travelRadiusKm = 15,
    List<String> serviceIds = const [],
    double? lat,
    double? lng,
    String? upiId,
    bool submitForReview = true,
  }) async {
    await client.rpc('submit_professional_profile', params: {
      'p_bio': bio,
      'p_experience_years': experienceYears,
      'p_travel_radius_km': travelRadiusKm,
      'p_service_ids': serviceIds,
      'p_lat': lat,
      'p_lng': lng,
      'p_upi_id': upiId,
      'p_submit_for_review': submitForReview,
    });
  }

  Future<void> cancelBooking({
    required String bookingId,
    required String reason,
  }) async {
    await client.rpc('cancel_booking', params: {
      'p_booking_id': bookingId,
      'p_reason': reason,
    });
  }

  Future<void> setWorkerAvailability({
    required bool online,
    double? lat,
    double? lng,
  }) async {
    await client.rpc('set_availability', params: {
      'online': online,
      'location_point':
          lat != null && lng != null ? 'POINT($lng $lat)' : null,
    });
  }

  Future<Map<String, dynamic>> createOnlinePaymentLink({
    required String bookingId,
  }) async {
    final res = await client.functions.invoke('payment-handler', body: {
      'action': 'create_online_payment_link',
      'booking_id': bookingId,
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> settlePlatformDues() async {
    final res = await client.functions.invoke('payment-handler', body: {
      'action': 'settle_dues',
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<List<Map<String, dynamic>>> getActiveBanners(String targetRole) async {
    final res = await client
        .from('banners')
        .select()
        .eq('is_active', true)
        .inFilter('target_role', [targetRole, 'all'])
        .order('display_order');
    return List<Map<String, dynamic>>.from(res as List);
  }

  Future<List<Map<String, dynamic>>> getBookingQuotes(String bookingId) async {
    final res = await client
        .from('booking_quotes')
        .select()
        .eq('booking_id', bookingId)
        .order('version', ascending: false);
    return List<Map<String, dynamic>>.from(res as List);
  }

  Future<List<Map<String, dynamic>>> getSupportTickets(String userId) async {
    final res = await client
        .from('support_tickets')
        .select()
        .eq('raised_by', userId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List);
  }

  Future<void> createSupportTicket({
    required String raisedBy,
    required String category,
    required String subject,
    required String description,
    String? bookingId,
  }) async {
    await client.from('support_tickets').insert({
      'ticket_number': 'CC-${DateTime.now().microsecondsSinceEpoch}',
      'raised_by': raisedBy,
      'booking_id': bookingId,
      'category': category,
      'subject': subject,
      'description': description,
    });
  }

  Future<List<Map<String, dynamic>>> getSupportMessages(String ticketId) async {
    final res = await client
        .from('support_messages')
        .select()
        .eq('ticket_id', ticketId)
        .order('created_at', ascending: true);
    return List<Map<String, dynamic>>.from(res as List);
  }

  Future<void> sendSupportMessage({
    required String ticketId,
    required String senderId,
    required String senderRole,
    required String messageText,
  }) async {
    await client.from('support_messages').insert({
      'ticket_id': ticketId,
      'sender_id': senderId,
      'sender_role': senderRole,
      'message_text': messageText,
      'is_internal': false,
    });
  }

  Future<Map<String, dynamic>?> getMaintenanceMode() async {
    try {
      final res = await client
          .from('app_config')
          .select('value')
          .eq('key', 'maintenance_mode')
          .maybeSingle();
      if (res != null && res['value'] is Map) {
        return Map<String, dynamic>.from(res['value'] as Map);
      }
    } catch (_) {}
    return null;
  }
}

