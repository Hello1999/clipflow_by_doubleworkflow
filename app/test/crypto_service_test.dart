import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/crypto/crypto_service.dart';

void main() {
  group('CryptoService', () {
    test('encrypt + decrypt round-trip returns original plaintext', () async {
      final key = CryptoService.randomBytes(32);
      final plaintext = Uint8List.fromList([1, 2, 3, 4, 5]);
      final ciphertext = await CryptoService.encrypt(plaintext, key);
      final result = await CryptoService.decrypt(ciphertext, key);
      expect(result, equals(plaintext));
    });

    test('decrypt with wrong key throws', () async {
      final key1 = CryptoService.randomBytes(32);
      final key2 = CryptoService.randomBytes(32);
      final ciphertext =
          await CryptoService.encrypt(Uint8List.fromList([10, 20, 30]), key1);
      expect(() => CryptoService.decrypt(ciphertext, key2), throwsA(anything));
    });

    test('encrypt produces different nonce each call', () async {
      final key = CryptoService.randomBytes(32);
      final plain = Uint8List.fromList([1, 2, 3]);
      final c1 = await CryptoService.encrypt(plain, key);
      final c2 = await CryptoService.encrypt(plain, key);
      expect(c1.sublist(0, 12), isNot(equals(c2.sublist(0, 12))));
    });

    test('randomBytes returns requested length', () {
      expect(CryptoService.randomBytes(16).length, 16);
      expect(CryptoService.randomBytes(32).length, 32);
    });

    test('deriveKey returns 32-byte key', () async {
      final salt = CryptoService.randomBytes(16);
      final key = await CryptoService.deriveKey('password123', salt);
      expect(key.length, 32);
    });

    test('deriveKey is deterministic for same password+salt', () async {
      final salt = Uint8List.fromList(List.generate(16, (i) => i));
      final k1 = await CryptoService.deriveKey('secret', salt);
      final k2 = await CryptoService.deriveKey('secret', salt);
      expect(k1, equals(k2));
    });
  });
}
