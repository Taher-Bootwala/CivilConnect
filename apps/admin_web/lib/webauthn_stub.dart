bool isWebAuthnPasskeySupported() => false;

Future<Map<String, dynamic>> createWebAuthnPasskeyCredential(
  Map<String, dynamic> creationOptionsJson,
) async {
  throw UnsupportedError(
    'Device passkeys (WebAuthn) are only available in a modern web browser.',
  );
}
