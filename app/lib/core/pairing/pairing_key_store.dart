import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../account/account_state.dart';
import 'pairing_models.dart';

class PairingKeyStore {
  static const _privKeyStorageKey = 'cf_x25519_private_key';
  static const _pairedDevicesPrefsKey = 'cf_paired_devices';
  static String _peerSecretKey(String deviceId) => 'cf_peer_secret_$deviceId';

  final SecureStorage _secureStorage;
  final SharedPreferences _prefs;

  late SimpleKeyPairData _ownKeyPair;
  final _pairedDevices = <String, PairedDevice>{};

  PairingKeyStore({required SecureStorage secureStorage, required SharedPreferences prefs})
      : _secureStorage = secureStorage,
        _prefs = prefs;

  Future<void> init() async {
    final existing = await _secureStorage.read(key: _privKeyStorageKey);
    if (existing != null) {
      final privBytes = base64.decode(existing);
      _ownKeyPair = await X25519().newKeyPairFromSeed(privBytes) as SimpleKeyPairData;
    } else {
      final raw = await X25519().newKeyPair();
      final privBytes = await raw.extractPrivateKeyBytes();
      await _secureStorage.write(key: _privKeyStorageKey, value: base64.encode(privBytes));
      _ownKeyPair = await X25519().newKeyPairFromSeed(privBytes) as SimpleKeyPairData;
    }

    final raw = _prefs.getString(_pairedDevicesPrefsKey);
    if (raw != null) {
      final list = jsonDecode(raw) as List<dynamic>;
      for (final item in list) {
        final d = PairedDevice.fromJson(item as Map<String, dynamic>);
        _pairedDevices[d.deviceId] = d;
      }
    }
  }

  SimpleKeyPairData get ownKeyPair => _ownKeyPair;

  String get ownPublicKeyBase64 {
    final pub = _ownKeyPair.publicKey;
    return base64.encode(pub.bytes);
  }

  bool isPaired(String deviceId) => _pairedDevices.containsKey(deviceId);

  List<PairedDevice> get pairedDevices => List.unmodifiable(_pairedDevices.values);

  Future<void> savePairedDevice(PairedDevice device, Uint8List sharedSecretBytes) async {
    _pairedDevices[device.deviceId] = device;
    await _persistDevices();
    await _secureStorage.write(
      key: _peerSecretKey(device.deviceId),
      value: base64.encode(sharedSecretBytes),
    );
  }

  Future<Uint8List?> getSharedSecret(String deviceId) async {
    final stored = await _secureStorage.read(key: _peerSecretKey(deviceId));
    if (stored == null) return null;
    return base64.decode(stored);
  }

  Future<void> removePairedDevice(String deviceId) async {
    _pairedDevices.remove(deviceId);
    await _persistDevices();
    await _secureStorage.delete(key: _peerSecretKey(deviceId));
  }

  Future<void> _persistDevices() async {
    final list = _pairedDevices.values.map((d) => d.toJson()).toList();
    await _prefs.setString(_pairedDevicesPrefsKey, jsonEncode(list));
  }
}
