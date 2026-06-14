import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import '../device/device_identity.dart';
import '../lan/lan_peer.dart';
import 'pairing_key_store.dart';
import 'pairing_models.dart';
import 'pairing_state.dart';

class PairingService {
  final PairingKeyStore _keyStore;
  final http.Client _http;
  final DeviceIdentity _identity;

  static const _kTimeout = Duration(seconds: 15);

  static const _emojiTable = [
    '🐶','🐱','🐭','🐹','🐰','🦊','🐻','🐼',
    '🐨','🐯','🦁','🐮','🐷','🐸','🐵','🐔',
    '🦅','🦆','🦉','🐺','🐗','🐴','🦄','🐝',
    '🐛','🦋','🐌','🐞','🦀','🦞','🐙','🦑',
    '🐢','🐍','🦎','🦈','🐬','🐳','🌊','🌋',
    '🏔','🌄','🌈','⚡','🌟','🔥','❄️','🌙',
    '☀️','🎯','🎃','🎄','🎉','🎸','🎺','🎷',
    '🚀','🛸','🌍','🔮','💎','🗝️','🧲','⚙️',
  ];

  /// 由 UI 层设置的回调，用于显示 emoji 确认界面。
  void Function(List<String> emoji)? onEmojiReady;

  PairingState? pairingState;

  PairingKeyStore get keyStore => _keyStore;

  PairingService({
    required PairingKeyStore keyStore,
    required http.Client httpClient,
    required DeviceIdentity identity,
  })  : _keyStore = keyStore,
        _http = httpClient,
        _identity = identity;

  /// 从 [bytes] 的前 8 字节派生 4 个 emoji。
  /// [bytes] 应为 SHA-256(sharedSecret) — 32 字节。
  static List<String> deriveEmoji(List<int> bytes) {
    return List.generate(4, (i) {
      final val = ((bytes[i * 2] << 8) | bytes[i * 2 + 1]) % 64;
      return _emojiTable[val];
    });
  }

  /// 先对原始共享密钥做 SHA-256，再调用 deriveEmoji。
  static Future<List<String>> deriveEmojiFromSecret(Uint8List sharedSecretBytes) async {
    final hash = await Sha256().hash(sharedSecretBytes);
    return deriveEmoji(hash.bytes);
  }

  /// A 侧：向 peer 发送 /pair-request。
  Future<void> requestPairing(LanPeer peer) async {
    if (_keyStore.isPaired(peer.deviceId)) return;
    final body = jsonEncode({
      'deviceId': _identity.id,
      'name': _identity.name,
      'platform': _identity.platform,
      'ip': '',
      'httpPort': kLanHttpPort,
      'pubkeyBase64': _keyStore.ownPublicKeyBase64,
    });
    await _http
        .post(
          Uri.parse('http://${peer.ip}:${peer.httpPort}/pair-request'),
          headers: {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(_kTimeout);
  }

  /// B 侧：接受配对请求，ECDH 派生共享密钥，保存设备，回传 pair-accept。
  Future<List<String>> acceptPairing(PairRequest request) async {
    final secretBytes = await _deriveAndSave(
      request.deviceId, request.name, request.platform, request.pubkeyBase64,
    );
    final body = jsonEncode({
      'deviceId': _identity.id,
      'name': _identity.name,
      'platform': _identity.platform,
      'pubkeyBase64': _keyStore.ownPublicKeyBase64,
    });
    await _http
        .post(
          Uri.parse('http://${request.ip}:${request.httpPort}/pair-accept'),
          headers: {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(_kTimeout);
    return deriveEmojiFromSecret(secretBytes);
  }

  /// B 侧：拒绝配对请求。
  Future<void> rejectPairing(PairRequest request) async {
    final body = jsonEncode({'deviceId': _identity.id});
    await _http
        .post(
          Uri.parse('http://${request.ip}:${request.httpPort}/pair-reject'),
          headers: {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(_kTimeout);
  }

  /// A 侧：收到 pair-accept 时调用；ECDH 派生密钥并触发 onEmojiReady。
  Future<void> onPairAccepted(
      String deviceId, String pubkeyBase64, String senderName, String senderPlatform) async {
    final secretBytes = await _deriveAndSave(deviceId, senderName, senderPlatform, pubkeyBase64);
    final emoji = await deriveEmojiFromSecret(secretBytes);
    onEmojiReady?.call(emoji);
  }

  Future<Uint8List> _deriveAndSave(
      String deviceId, String name, String platform, String remotePubkeyBase64) async {
    final algorithm = X25519();
    final remotePublicKey =
        SimplePublicKey(base64.decode(remotePubkeyBase64), type: KeyPairType.x25519);
    final sharedSecret = await algorithm.sharedSecretKey(
      keyPair: _keyStore.ownKeyPair,
      remotePublicKey: remotePublicKey,
    );
    final secretBytes = Uint8List.fromList(await sharedSecret.extractBytes());
    final device = PairedDevice(
      deviceId: deviceId,
      name: name,
      platform: platform,
      pairedAt: DateTime.now(),
    );
    await _keyStore.savePairedDevice(device, secretBytes);
    pairingState?.addPairedDevice(device);
    return secretBytes;
  }
}
