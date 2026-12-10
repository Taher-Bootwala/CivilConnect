import 'dart:convert';

/// Extracts raw SVG markup from Supabase GoTrue TOTP `qrCode` payloads
/// (`data:image/svg+xml;utf-8,...`, `data:image/svg+xml;base64,...`, or raw `<svg...>`).
String extractTotpQrSvg(String qrCode) {
  final raw = qrCode.trim();
  if (raw.isEmpty) return '';

  const utf8Prefix = 'data:image/svg+xml;utf-8,';
  const b64Prefix = 'data:image/svg+xml;base64,';

  if (raw.startsWith(b64Prefix)) {
    try {
      final decoded = utf8.decode(base64Decode(raw.substring(b64Prefix.length).trim()));
      return decoded.contains('<svg') ? decoded : '';
    } catch (_) {
      return '';
    }
  }

  var payload = raw.startsWith(utf8Prefix) ? raw.substring(utf8Prefix.length) : raw;
  if (payload.startsWith('%3C') || payload.startsWith('%3c')) {
    try {
      payload = Uri.decodeComponent(payload);
    } catch (_) {
      // Keep original payload if partial decoding fails.
    }
  }
  return payload.contains('<svg') ? payload : '';
}
