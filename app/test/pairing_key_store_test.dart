import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/pairing/pairing_key_store.dart';
import 'package:clipflow/core/pairing/pairing_models.dart';
import 'package:clipflow/core/account/account_state.dart';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async => _data[key] = value;
  @override Future<void> delete({required String key}) async => _data.remove(key);
}

void main() {
  late PairingKeyStore store;
  late _FakeSecureStorage secureStorage;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    secureStorage = _FakeSecureStorage();
    store = PairingKeyStore(secureStorage: secureStorage, prefs: prefs);
    await store.init();
  });

  test('init() generates keypair; re-init() returns same public key', () async {
    final pub1 = store.ownPublicKeyBase64;
    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    // same secure storage already has the private key
    final store2 = PairingKeyStore(secureStorage: secureStorage, prefs: prefs2);
    await store2.init();
    expect(store2.ownPublicKeyBase64, equals(pub1));
  });

  test('savePairedDevice then isPaired returns true', () async {
    final device = PairedDevice(
      deviceId: 'dev-1',
      name: 'iPhone',
      platform: 'ios',
      pairedAt: DateTime(2026, 6, 14),
    );
    await store.savePairedDevice(device, Uint8List(32));
    expect(store.isPaired('dev-1'), isTrue);
  });

  test('getSharedSecret returns stored bytes', () async {
    final secret = Uint8List.fromList(List.generate(32, (i) => i));
    final device = PairedDevice(deviceId: 'dev-2', name: 'Mac', platform: 'macos', pairedAt: DateTime(2026, 6, 14));
    await store.savePairedDevice(device, secret);
    final retrieved = await store.getSharedSecret('dev-2');
    expect(retrieved, equals(secret));
  });

  test('removePairedDevice then isPaired returns false', () async {
    final device = PairedDevice(deviceId: 'dev-3', name: 'Mac', platform: 'macos', pairedAt: DateTime(2026, 6, 14));
    await store.savePairedDevice(device, Uint8List(32));
    await store.removePairedDevice('dev-3');
    expect(store.isPaired('dev-3'), isFalse);
  });
}
