import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

class CryptoService {
  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 100000,
    bits: 256,
  );
  static final _aesGcm = AesGcm.with256bits();

  static Future<Uint8List> deriveKey(String password, Uint8List salt) async {
    final sk = await _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return Uint8List.fromList(await sk.extractBytes());
  }

  // Output layout: [12B nonce | cipherText | 16B GCM tag]
  static Future<Uint8List> encrypt(Uint8List plaintext, Uint8List key) async {
    final sk = SecretKey(key);
    final box = await _aesGcm.encrypt(plaintext, secretKey: sk);
    return Uint8List.fromList([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  static Future<Uint8List> decrypt(Uint8List ciphertext, Uint8List key) async {
    final nonce = ciphertext.sublist(0, 12);
    final mac = Mac(ciphertext.sublist(ciphertext.length - 16));
    final ct = ciphertext.sublist(12, ciphertext.length - 16);
    final sk = SecretKey(key);
    final box = SecretBox(ct, nonce: nonce, mac: mac);
    return Uint8List.fromList(await _aesGcm.decrypt(box, secretKey: sk));
  }

  static Uint8List randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(List.generate(length, (_) => rng.nextInt(256)));
  }
}
