import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/pairing/pairing_service.dart';
import 'package:clipflow/core/pairing/pairing_key_store.dart';
import 'package:clipflow/core/pairing/pairing_models.dart';
import 'package:clipflow/core/device/device_identity.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/lan/lan_peer.dart';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async => _data[key] = value;
  @override Future<void> delete({required String key}) async => _data.remove(key);
}

Future<PairingKeyStore> _makeStore() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = PairingKeyStore(secureStorage: _FakeSecureStorage(), prefs: prefs);
  await store.init();
  return store;
}

void main() {
  test('ECDH: two key pairs derive the same shared secret', () async {
    final algorithm = X25519();
    final kpA = await algorithm.newKeyPair();
    final kpB = await algorithm.newKeyPair();
    final secretA = await algorithm.sharedSecretKey(keyPair: kpA, remotePublicKey: await kpB.extractPublicKey());
    final secretB = await algorithm.sharedSecretKey(keyPair: kpB, remotePublicKey: await kpA.extractPublicKey());
    expect(await secretA.extractBytes(), equals(await secretB.extractBytes()));
  });

  test('deriveEmoji returns 4 items for same input', () {
    final bytes = Uint8List.fromList(List.generate(32, (i) => i));
    final result = PairingService.deriveEmoji(bytes);
    expect(result.length, equals(4));
    expect(PairingService.deriveEmoji(bytes), equals(result));
  });

  test('deriveEmoji returns different results for different inputs', () {
    final a = Uint8List.fromList(List.generate(32, (i) => i));
    final b = Uint8List.fromList(List.generate(32, (i) => i + 1));
    expect(PairingService.deriveEmoji(a), isNot(equals(PairingService.deriveEmoji(b))));
  });

  test('requestPairing POSTs to correct URL with pubkey', () async {
    late Uri capturedUri;
    late String capturedBody;

    final mockClient = MockClient((req) async {
      capturedUri = req.url;
      capturedBody = req.body;
      return http.Response('', 202);
    });

    final store = await _makeStore();
    final identity = const DeviceIdentity(id: 'self-id', name: 'MyMac', platform: 'macos');
    final service = PairingService(keyStore: store, httpClient: mockClient, identity: identity);

    final peer = LanPeer(
      deviceId: 'peer-1',
      name: 'iPhone',
      platform: 'ios',
      ip: '192.168.1.5',
      httpPort: 47778,
      lastSeen: DateTime.now(),
    );
    await service.requestPairing(peer);

    expect(capturedUri.toString(), equals('http://192.168.1.5:47778/pair-request'));
    final body = jsonDecode(capturedBody) as Map<String, dynamic>;
    expect(body['deviceId'], equals('self-id'));
    expect(body['pubkeyBase64'], isNotEmpty);
    expect(body['pubkeyBase64'], equals(store.ownPublicKeyBase64));
  });

  test('rejectPairing POSTs to pair-reject with own deviceId', () async {
    late Uri capturedUri;
    late String capturedBody;

    final mockClient = MockClient((req) async {
      capturedUri = req.url;
      capturedBody = req.body;
      return http.Response('', 200);
    });

    final store = await _makeStore();
    final identity = const DeviceIdentity(id: 'self-id', name: 'MyMac', platform: 'macos');
    final service = PairingService(keyStore: store, httpClient: mockClient, identity: identity);

    final request = PairRequest(
      deviceId: 'peer-2',
      name: 'MacBook',
      platform: 'macos',
      ip: '192.168.1.10',
      httpPort: 47778,
      pubkeyBase64: 'abc',
    );
    await service.rejectPairing(request);

    expect(capturedUri.toString(), equals('http://192.168.1.10:47778/pair-reject'));
    final body = jsonDecode(capturedBody) as Map<String, dynamic>;
    expect(body['deviceId'], equals('self-id'));
  });
}
