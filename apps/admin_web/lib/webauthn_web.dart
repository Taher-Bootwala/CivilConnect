import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

bool isWebAuthnPasskeySupported() {
  final nav = globalContext['navigator'];
  final pk = globalContext['PublicKeyCredential'];
  if (nav == null || pk == null || !nav.isA<JSObject>()) return false;
  final creds = (nav as JSObject)['credentials'];
  return creds != null &&
      creds.isA<JSObject>() &&
      (creds as JSObject).has('create');
}

Uint8List _decodeBase64Url(String input) {
  return Uint8List.fromList(base64Url.decode(base64Url.normalize(input.trim())));
}

String _encodeBase64Url(ByteBuffer buffer) {
  return base64Url.encode(buffer.asUint8List()).replaceAll('=', '');
}

Map<String, dynamic> _toStringKeyedMap(Object? raw) {
  if (raw is! Map) return <String, dynamic>{};
  final result = <String, dynamic>{};
  for (final entry in raw.entries) {
    final key = entry.key?.toString();
    if (key == null) continue;
    result[key] = _normalizeDartifiedValue(entry.value);
  }
  return result;
}

Object? _normalizeDartifiedValue(Object? value) {
  if (value is Map) return _toStringKeyedMap(value);
  if (value is List) return value.map(_normalizeDartifiedValue).toList();
  return value;
}

Map<String, dynamic> _prepareFallbackCreationOptions(Map<String, dynamic> raw) {
  final copy = Map<String, dynamic>.from(raw);
  if (copy['challenge'] is String) {
    copy['challenge'] = _decodeBase64Url(copy['challenge'] as String);
  }
  if (copy['user'] is Map) {
    final user = Map<String, dynamic>.from(copy['user'] as Map);
    if (user['id'] is String) {
      user['id'] = _decodeBase64Url(user['id'] as String);
    }
    copy['user'] = user;
  }
  if (copy['excludeCredentials'] is List) {
    copy['excludeCredentials'] = (copy['excludeCredentials'] as List).map((item) {
      if (item is Map) {
        final cred = Map<String, dynamic>.from(item);
        if (cred['id'] is String) {
          cred['id'] = _decodeBase64Url(cred['id'] as String);
        }
        return cred;
      }
      return item;
    }).toList();
  }
  return copy;
}

Future<Map<String, dynamic>> createWebAuthnPasskeyCredential(
  Map<String, dynamic> creationOptionsJson,
) async {
  if (!isWebAuthnPasskeySupported()) {
    throw UnsupportedError(
      'WebAuthn passkeys are not available in this browser or context (requires HTTPS or localhost).',
    );
  }

  final pkCtor = globalContext['PublicKeyCredential']! as JSObject;
  final nav = globalContext['navigator']! as JSObject;
  final creds = nav['credentials']! as JSObject;

  late final JSObject publicKeyOptions;
  if (pkCtor.has('parseCreationOptionsFromJSON')) {
    publicKeyOptions = pkCtor.callMethod<JSObject>(
      'parseCreationOptionsFromJSON'.toJS,
      creationOptionsJson.jsify(),
    );
  } else {
    publicKeyOptions =
        _prepareFallbackCreationOptions(creationOptionsJson).jsify()! as JSObject;
  }

  final createArg = JSObject();
  createArg['publicKey'] = publicKeyOptions;

  final credential = await creds
      .callMethod<JSPromise<JSObject?>>('create'.toJS, createArg)
      .toDart;
  if (credential == null) {
    throw StateError('Passkey creation returned no credential.');
  }

  if (credential.has('toJSON')) {
    final jsonObj = credential.callMethod<JSObject>('toJSON'.toJS);
    return _toStringKeyedMap(jsonObj.dartify());
  }

  final responseObj = credential['response']! as JSObject;
  final clientData =
      (responseObj['clientDataJSON']! as JSArrayBuffer).toDart;
  final attestation =
      (responseObj['attestationObject']! as JSArrayBuffer).toDart;
  final rawIdBuf = (credential['rawId']! as JSArrayBuffer).toDart;

  List<String> transports = const [];
  if (responseObj.has('getTransports')) {
    final list = responseObj.callMethod<JSArray>('getTransports'.toJS).dartify();
    if (list is List) {
      transports = list.map((e) => e.toString()).toList();
    }
  }

  Map<String, dynamic> clientExt = const {};
  if (credential.has('getClientExtensionResults')) {
    final extObj =
        credential.callMethod<JSObject>('getClientExtensionResults'.toJS);
    clientExt = _toStringKeyedMap(extObj.dartify());
  }

  final attVal = credential['authenticatorAttachment'];
  return {
    'id': (credential['id']! as JSString).toDart,
    'rawId': _encodeBase64Url(rawIdBuf),
    'type': (credential['type']! as JSString).toDart,
    if (attVal != null) 'authenticatorAttachment': (attVal as JSString).toDart,
    'response': {
      'clientDataJSON': _encodeBase64Url(clientData),
      'attestationObject': _encodeBase64Url(attestation),
      if (transports.isNotEmpty) 'transports': transports,
    },
    'clientExtensionResults': clientExt,
  };
}
