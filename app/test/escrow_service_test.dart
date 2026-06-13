import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/crypto/crypto_service.dart';
import 'package:clipflow/core/crypto/escrow_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('EscrowService', () {
    test('fetchGroupKey returns null on 404', () async {
      final svc = EscrowService(
        settings: SettingsService(),
        httpClient: MockClient((_) async => http.Response('', 404)),
      );
      expect(await svc.fetchGroupKey('tok', 'password'), isNull);
    });

    test('fetchGroupKey decrypts and returns group key on 200', () async {
      const password = 'test-password';
      final groupKey = Uint8List.fromList(List.generate(32, (i) => i));
      final salt = Uint8List.fromList(List.generate(16, (i) => i + 1));
      final kek = await CryptoService.deriveKey(password, salt);
      final ciphertext = await CryptoService.encrypt(groupKey, kek);
      final body = jsonEncode({
        'ciphertext': base64.encode(ciphertext),
        'salt': base64.encode(salt),
      });

      final svc = EscrowService(
        settings: SettingsService(),
        httpClient: MockClient((_) async => http.Response(body, 200,
            headers: {'content-type': 'application/json'})),
      );
      final result = await svc.fetchGroupKey('tok', password);
      expect(result, equals(groupKey));
    });

    test('pushGroupKey sends PUT with payload that round-trips back to groupKey', () async {
      late http.Request captured;
      final svc = EscrowService(
        settings: SettingsService(),
        httpClient: MockClient((req) async {
          captured = req;
          return http.Response('{}', 200);
        }),
      );
      final groupKey = Uint8List.fromList(List.generate(32, (i) => i));
      await svc.pushGroupKey('my-token', groupKey, 'my-password');

      expect(captured.method, 'PUT');
      expect(captured.url.path, '/api/v1/escrow/group-key');
      expect(captured.headers['Authorization'], 'Bearer my-token');
      final sent = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(sent.containsKey('ciphertext'), isTrue);
      expect(sent.containsKey('salt'), isTrue);
      // Verify round-trip: decrypt what was sent → original groupKey
      final salt = base64.decode(sent['salt'] as String);
      final ct = base64.decode(sent['ciphertext'] as String);
      final kek = await CryptoService.deriveKey('my-password', salt);
      final decrypted = await CryptoService.decrypt(ct, kek);
      expect(decrypted, equals(groupKey));
    });
  });
}
