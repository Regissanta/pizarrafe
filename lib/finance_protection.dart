import 'dart:convert';

import 'package:cryptography/cryptography.dart';

class FinanceProtection {
  static const _version = 1;
  static const _iterations = 200000;

  static final _cipher = AesGcm.with256bits();
  static final _keyDerivation = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: 256,
  );

  static Future<Map<String, String>> encrypt(
    String plaintext, {
    required String password,
  }) async {
    final salt = _cipher.newNonce();
    final nonce = _cipher.newNonce();
    final key = await _keyDerivation.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final box = await _cipher.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: nonce,
    );
    return {
      'version': '$_version',
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'cipherText': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  static Future<String> decrypt(
    Map<String, dynamic> envelope, {
    required String password,
  }) async {
    if (envelope['version'] != '$_version' ||
        envelope['salt'] is! String ||
        envelope['nonce'] is! String ||
        envelope['cipherText'] is! String ||
        envelope['mac'] is! String) {
      throw const FormatException('El respaldo financiero no es válido.');
    }

    final salt = base64Decode(envelope['salt'] as String);
    final nonce = base64Decode(envelope['nonce'] as String);
    final key = await _keyDerivation.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    try {
      final cleartext = await _cipher.decrypt(
        SecretBox(
          base64Decode(envelope['cipherText'] as String),
          nonce: nonce,
          mac: Mac(base64Decode(envelope['mac'] as String)),
        ),
        secretKey: key,
      );
      return utf8.decode(cleartext);
    } on SecretBoxAuthenticationError {
      throw const FormatException(
        'La contraseña es incorrecta o el respaldo fue modificado.',
      );
    }
  }
}
