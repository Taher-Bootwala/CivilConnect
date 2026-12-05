// CivilHand Core App Constants

class AppConstants {
  static const String appName = 'CivilConnect';
  static const String appTagline = 'Verified Home Services on Demand';

  // Config defaults (in paise)
  static const int defaultCashLimitPaise = 500000; // ₹5,000
  static const int cashWarningThresholdPaise = 400000; // ₹4,000 (80%)
  static const int minAdvanceBookingMinutes = 30;

  // Supabase Config
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  // Cloudinary Storage Config (25GB Free Storage for images & docs)
  static const String cloudinaryCloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: '',
  );
  static const String cloudinaryUploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: '',
  );

}
