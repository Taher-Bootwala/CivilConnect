// CivilConnect Security & Input Validation Utilities

class SecurityValidators {
  // Verhoeff multiplication, permutation, and inverse tables for 12-digit Aadhaar checksum verification
  static const List<List<int>> _d = [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
    [1, 2, 3, 4, 0, 6, 7, 8, 9, 5],
    [2, 3, 4, 0, 1, 7, 8, 9, 5, 6],
    [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
    [4, 0, 1, 2, 3, 9, 5, 6, 7, 8],
    [5, 9, 8, 7, 6, 0, 4, 3, 2, 1],
    [6, 5, 9, 8, 7, 1, 0, 4, 3, 2],
    [7, 6, 5, 9, 8, 2, 1, 0, 4, 3],
    [8, 7, 6, 5, 9, 3, 2, 1, 0, 4],
    [9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
  ];

  static const List<List<int>> _p = [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
    [1, 5, 7, 6, 2, 8, 3, 0, 9, 4],
    [5, 8, 0, 3, 7, 9, 6, 1, 4, 2],
    [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
    [9, 4, 5, 3, 1, 2, 6, 8, 7, 0],
    [4, 2, 8, 6, 5, 7, 3, 9, 0, 1],
    [2, 7, 9, 3, 8, 0, 6, 4, 1, 5],
    [7, 0, 4, 6, 9, 1, 3, 2, 5, 8],
  ];

  static String digitsOnly(String input) => input.replaceAll(RegExp(r'\D'), '');

  /// Validates a 12-digit Indian Aadhaar number using format rules and Verhoeff checksum.
  static bool isValidAadhaar(String input) {
    final clean = digitsOnly(input);
    if (!RegExp(r'^[2-9]\d{11}$').hasMatch(clean)) {
      return false;
    }
    int c = 0;
    final reversed = clean.split('').reversed.map(int.parse).toList();
    for (int i = 0; i < reversed.length; i++) {
      c = _d[c][_p[i % 8][reversed[i]]];
    }
    return c == 0;
  }

  /// Masks an Aadhaar number strictly as XXXX-XXXX-1234 without storing full digits.
  static String maskAadhaar(String input) {
    final clean = digitsOnly(input);
    if (clean.length != 12) {
      throw ArgumentError('Valid 12-digit Aadhaar is required for masking');
    }
    return 'XXXX-XXXX-${clean.substring(8)}';
  }

  static bool isValidPan(String input) =>
      RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(input.trim().toUpperCase());

  static bool isValidIfsc(String input) =>
      RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(input.trim().toUpperCase());

  static bool isValidAccountPassword(String password) =>
      password.length >= 8 &&
      RegExp(r'[A-Za-z]').hasMatch(password) &&
      RegExp(r'\d').hasMatch(password);

  static bool isValidAdminPassword(String password) =>
      password.length >= 12 &&
      RegExp(r'[A-Z]').hasMatch(password) &&
      RegExp(r'[a-z]').hasMatch(password) &&
      RegExp(r'\d').hasMatch(password) &&
      RegExp(r'[^A-Za-z0-9]').hasMatch(password);
}
