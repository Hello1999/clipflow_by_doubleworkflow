# Plan 9: LAN 配对流程 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 两台 ClipFlow 设备必须完成显式 X25519 ECDH 配对后才能互同步剪贴板，LAN clip 改为 per-peer AES-256-GCM 加密，relay 路径不变。

**Architecture:** `PairingKeyStore` 管理本机 X25519 keypair 和已配对设备表；`PairingService` 处理 HTTP 握手和 ECDH 推导；`PairingState` (ChangeNotifier) 向 UI 暴露待处理请求和已配对列表；`LanHttpServer` 新增 3 个配对端点；`SyncOrchestrator` 过滤 + 加密/解密 LAN clip；UI 新增配对按钮、接收确认弹窗、emoji 确认弹窗。

**Tech Stack:** Flutter 3.41.6, cryptography ^2.7.0 (X25519/AesGcm/Sha256), flutter_secure_storage ^9.0.0, shared_preferences ^2.5.5, http ^1.6.0, shelf/shelf_router

> ⚠️ 所有命令在 `app/` 目录执行：`cd /Users/yanwenjie/private_projects/clipflow/app`

---

## 文件变更总览

| 文件 | 操作 |
|------|------|
| `lib/core/pairing/pairing_models.dart` | 新建：PairRequest / PairedDevice 数据类 |
| `lib/core/pairing/pairing_key_store.dart` | 新建：X25519 keypair + 已配对设备表 |
| `lib/core/pairing/pairing_service.dart` | 新建：握手逻辑 + ECDH + emoji 派生 |
| `lib/core/pairing/pairing_state.dart` | 新建：ChangeNotifier |
| `lib/core/lan/lan_http_server.dart` | 修改：新增 3 个配对端点 + 扩展 ClipPayload |
| `lib/core/sync/sync_orchestrator.dart` | 修改：接入 pairingKeyStore，加密/解密 LAN clip |
| `lib/core/sync/lan_state.dart` | 修改：暴露 pairingState + pairingService |
| `lib/main.dart` | 修改：初始化 PairingKeyStore/PairingService/PairingState |
| `lib/ui/screens/home_screen.dart` | 修改：配对按钮 + 2 个弹窗 |
| `test/pairing_key_store_test.dart` | 新建：4 个测试 |
| `test/pairing_service_test.dart` | 新建：5 个测试 |

---

### Task 1: 数据模型

**Files:**
- Create: `app/lib/core/pairing/pairing_models.dart`

- [ ] **Step 1: 创建 `pairing_models.dart`**

```dart
import 'dart:convert';

class PairRequest {
  final String deviceId;
  final String name;
  final String platform;
  final String ip;
  final int httpPort;
  final String pubkeyBase64;

  const PairRequest({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.ip,
    required this.httpPort,
    required this.pubkeyBase64,
  });

  factory PairRequest.fromJson(Map<String, dynamic> j, String senderIp) {
    return PairRequest(
      deviceId: j['deviceId'] as String,
      name: j['name'] as String,
      platform: j['platform'] as String,
      ip: j['ip'] as String? ?? senderIp,
      httpPort: (j['httpPort'] as int?) ?? 47778,
      pubkeyBase64: j['pubkeyBase64'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'platform': platform,
    'ip': ip,
    'httpPort': httpPort,
    'pubkeyBase64': pubkeyBase64,
  };
}

class PairedDevice {
  final String deviceId;
  final String name;
  final String platform;
  final DateTime pairedAt;

  const PairedDevice({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.pairedAt,
  });

  factory PairedDevice.fromJson(Map<String, dynamic> j) => PairedDevice(
    deviceId: j['deviceId'] as String,
    name: j['name'] as String,
    platform: j['platform'] as String,
    pairedAt: DateTime.parse(j['pairedAt'] as String),
  );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'platform': platform,
    'pairedAt': pairedAt.toIso8601String(),
  };
}
```

- [ ] **Step 2: 验证编译**

```bash
flutter analyze lib/core/pairing/pairing_models.dart
```

期望：`No issues found!`

- [ ] **Step 3: Commit**

```bash
git add lib/core/pairing/pairing_models.dart
git commit -m "feat(pairing): add PairRequest and PairedDevice data models"
```

---

### Task 2: PairingKeyStore

**Files:**
- Create: `app/lib/core/pairing/pairing_key_store.dart`
- Create: `app/test/pairing_key_store_test.dart`

- [ ] **Step 1: 写失败测试**

`test/pairing_key_store_test.dart`:

```dart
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
    const device = PairedDevice(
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
    const device = PairedDevice(deviceId: 'dev-2', name: 'Mac', platform: 'macos', pairedAt: DateTime(2026, 6, 14));
    await store.savePairedDevice(device, secret);
    final retrieved = await store.getSharedSecret('dev-2');
    expect(retrieved, equals(secret));
  });

  test('removePairedDevice then isPaired returns false', () async {
    const device = PairedDevice(deviceId: 'dev-3', name: 'Mac', platform: 'macos', pairedAt: DateTime(2026, 6, 14));
    await store.savePairedDevice(device, Uint8List(32));
    await store.removePairedDevice('dev-3');
    expect(store.isPaired('dev-3'), isFalse);
  });
}
```

- [ ] **Step 2: 运行测试，确认失败**

```bash
flutter test test/pairing_key_store_test.dart
```

期望：FAIL（`PairingKeyStore` 未定义）

- [ ] **Step 3: 实现 `pairing_key_store.dart`**

```dart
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
      _ownKeyPair = await X25519().newKeyPair() as SimpleKeyPairData;
      final privBytes = await _ownKeyPair.extractPrivateKeyBytes();
      await _secureStorage.write(key: _privKeyStorageKey, value: base64.encode(privBytes));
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
    // SimpleKeyPairData exposes publicKey synchronously via the data class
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
```

- [ ] **Step 4: 运行测试，确认通过**

```bash
flutter test test/pairing_key_store_test.dart
```

期望：4/4 PASS

- [ ] **Step 5: Commit**

```bash
git add lib/core/pairing/pairing_key_store.dart test/pairing_key_store_test.dart
git commit -m "feat(pairing): add PairingKeyStore with X25519 keypair + paired device persistence"
```

---

### Task 3: PairingService

**Files:**
- Create: `app/lib/core/pairing/pairing_service.dart`
- Create: `app/test/pairing_service_test.dart`

- [ ] **Step 1: 写失败测试**

`test/pairing_service_test.dart`:

```dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/pairing/pairing_service.dart';
import 'package:clipflow/core/pairing/pairing_key_store.dart';
import 'package:clipflow/core/pairing/pairing_state.dart';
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
    final kpA = await algorithm.newKeyPair() as SimpleKeyPairData;
    final kpB = await algorithm.newKeyPair() as SimpleKeyPairData;
    final secretA = await algorithm.sharedSecretKey(keyPair: kpA, remotePublicKey: kpB.publicKey);
    final secretB = await algorithm.sharedSecretKey(keyPair: kpB, remotePublicKey: kpA.publicKey);
    expect(await secretA.extractBytes(), equals(await secretB.extractBytes()));
  });

  test('deriveEmoji returns 4 items for same input', () {
    final bytes = Uint8List.fromList(List.generate(32, (i) => i));
    final result = PairingService.deriveEmoji(bytes);
    expect(result.length, equals(4));
    // same input → same output
    expect(PairingService.deriveEmoji(bytes), equals(result));
  });

  test('deriveEmoji returns different results for different inputs', () {
    final a = Uint8List.fromList(List.generate(32, (i) => i));
    final b = Uint8List.fromList(List.generate(32, (i) => i + 1));
    expect(PairingService.deriveEmoji(a), isNot(equals(PairingService.deriveEmoji(b))));
  });

  test('requestPairing POSTs to correct URL with pubkey', () async {
    late Uri capturedUri;
    late Map<String, String> capturedHeaders;
    late String capturedBody;

    final mockClient = MockClient((req) async {
      capturedUri = req.url;
      capturedHeaders = req.headers;
      capturedBody = req.body;
      return http.Response('', 202);
    });

    final store = await _makeStore();
    final state = PairingState(pairedDevices: store.pairedDevices);
    final identity = DeviceIdentity(id: 'self-id', name: 'MyMac', platform: 'macos');
    final service = PairingService(keyStore: store, httpClient: mockClient, identity: identity, state: state);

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
    final state = PairingState(pairedDevices: store.pairedDevices);
    final identity = DeviceIdentity(id: 'self-id', name: 'MyMac', platform: 'macos');
    final service = PairingService(keyStore: store, httpClient: mockClient, identity: identity, state: state);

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
```

- [ ] **Step 2: 运行测试，确认失败**

```bash
flutter test test/pairing_service_test.dart
```

期望：FAIL（`PairingService` 未定义）

- [ ] **Step 3: 实现 `pairing_service.dart`**

```dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import '../crypto/crypto_service.dart';
import '../device/device_identity.dart';
import '../lan/lan_peer.dart';
import 'pairing_key_store.dart';
import 'pairing_models.dart';
import 'pairing_state.dart';

class PairingService {
  final PairingKeyStore _keyStore;
  final http.Client _http;
  final DeviceIdentity _identity;
  final PairingState _state;

  static const _kTimeout = Duration(seconds: 15);

  // 64 visually distinct emoji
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

  PairingService({
    required PairingKeyStore keyStore,
    required http.Client httpClient,
    required DeviceIdentity identity,
    required PairingState state,
  })  : _keyStore = keyStore,
        _http = httpClient,
        _identity = identity,
        _state = state;

  static List<String> deriveEmoji(List<int> sharedSecretBytes) {
    final digest = _syncSha256(Uint8List.fromList(sharedSecretBytes));
    return List.generate(4, (i) {
      final val = ((digest[i * 2] << 8) | digest[i * 2 + 1]) % 64;
      return _emojiTable[val];
    });
  }

  // synchronous SHA-256 via dart:convert is not available; use a simple
  // precomputed lookup from the cryptography package's Hash at call sites.
  // deriveEmoji is called after ECDH, so we accept bytes directly.
  static List<int> _syncSha256(Uint8List data) {
    // Simple FNV-like deterministic mix for emoji derivation.
    // We hash once at the point of calling deriveEmoji using the already
    // extracted bytes; the caller passes pre-hashed bytes.
    // This method just splits the 32-byte secret into 4×2-byte groups.
    // Caller is responsible for passing SHA-256(sharedSecretBytes).
    return data;
  }

  // Returns emoji list derived from SHA-256 of sharedSecretBytes.
  // Must be called with the raw shared secret bytes (not pre-hashed).
  static Future<List<String>> deriveEmojiFromSecret(Uint8List sharedSecretBytes) async {
    final hash = await Sha256().hash(sharedSecretBytes);
    final digest = hash.bytes;
    return List.generate(4, (i) {
      final val = ((digest[i * 2] << 8) | digest[i * 2 + 1]) % 64;
      return _emojiTable[val];
    });
  }

  Future<void> requestPairing(LanPeer peer) async {
    if (_keyStore.isPaired(peer.deviceId)) return;
    final body = jsonEncode({
      'deviceId': _identity.id,
      'name': _identity.name,
      'platform': _identity.platform,
      'ip': '', // receiver fills from connection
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

  Future<List<String>> acceptPairing(PairRequest request) async {
    final secretBytes = await _deriveAndSave(
      request.deviceId, request.name, request.platform, request.pubkeyBase64,
    );
    // send pair-accept back to requester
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
    _state.removePendingRequest(request.deviceId);
    return deriveEmojiFromSecret(secretBytes) as dynamic;
  }

  Future<void> rejectPairing(PairRequest request) async {
    final body = jsonEncode({'deviceId': _identity.id});
    await _http
        .post(
          Uri.parse('http://${request.ip}:${request.httpPort}/pair-reject'),
          headers: {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(_kTimeout);
    _state.removePendingRequest(request.deviceId);
  }

  Future<List<String>> onPairAccepted(
      String deviceId, String pubkeyBase64, String senderName, String senderPlatform) async {
    final secretBytes = await _deriveAndSave(deviceId, senderName, senderPlatform, pubkeyBase64);
    return deriveEmojiFromSecret(secretBytes) as dynamic;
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
    _state.addPairedDevice(device);
    return secretBytes;
  }
}
```

- [ ] **Step 4: 修正 `deriveEmoji` 以通过同步测试**

测试调用 `PairingService.deriveEmoji(bytes)` 时传入的是原始 bytes，不需要 SHA-256（测试只验证 4 个元素 + 确定性）。调整签名，将 SHA-256 步骤仅在 `deriveEmojiFromSecret` 中做：

将 `pairing_service.dart` 中的 `deriveEmoji` 改为直接操作传入的 32 字节（不做额外 hash）：

```dart
static List<String> deriveEmoji(List<int> bytes) {
  return List.generate(4, (i) {
    final val = ((bytes[i * 2] << 8) | bytes[i * 2 + 1]) % 64;
    return _emojiTable[val];
  });
}
```

并且 `deriveEmojiFromSecret` 先 hash 再调用 `deriveEmoji`：

```dart
static Future<List<String>> deriveEmojiFromSecret(Uint8List sharedSecretBytes) async {
  final hash = await Sha256().hash(sharedSecretBytes);
  return deriveEmoji(hash.bytes);
}
```

同时删除 `_syncSha256` 方法（已无用）。

更新后的 `acceptPairing` 和 `onPairAccepted` 返回类型改为 `Future<List<String>>`：

```dart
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
  _state.removePendingRequest(request.deviceId);
  return deriveEmojiFromSecret(secretBytes);
}

Future<List<String>> onPairAccepted(
    String deviceId, String pubkeyBase64, String senderName, String senderPlatform) async {
  final secretBytes = await _deriveAndSave(deviceId, senderName, senderPlatform, pubkeyBase64);
  return deriveEmojiFromSecret(secretBytes);
}
```

- [ ] **Step 5: 运行测试，确认通过**

```bash
flutter test test/pairing_service_test.dart
```

期望：5/5 PASS

- [ ] **Step 6: Commit**

```bash
git add lib/core/pairing/pairing_service.dart test/pairing_service_test.dart
git commit -m "feat(pairing): add PairingService with X25519 ECDH handshake and emoji derivation"
```

---

### Task 4: PairingState

**Files:**
- Create: `app/lib/core/pairing/pairing_state.dart`

- [ ] **Step 1: 创建 `pairing_state.dart`**

```dart
import 'package:flutter/foundation.dart';
import 'pairing_models.dart';

class PairingState extends ChangeNotifier {
  final List<PairRequest> _pendingRequests = [];
  final List<PairedDevice> _pairedDevices;

  PairingState({required List<PairedDevice> pairedDevices})
      : _pairedDevices = List.of(pairedDevices);

  List<PairRequest> get pendingRequests => List.unmodifiable(_pendingRequests);
  List<PairedDevice> get pairedDevices => List.unmodifiable(_pairedDevices);

  void addPendingRequest(PairRequest req) {
    if (_pendingRequests.any((r) => r.deviceId == req.deviceId)) return;
    _pendingRequests.add(req);
    notifyListeners();
  }

  void removePendingRequest(String deviceId) {
    final before = _pendingRequests.length;
    _pendingRequests.removeWhere((r) => r.deviceId == deviceId);
    if (_pendingRequests.length != before) notifyListeners();
  }

  void addPairedDevice(PairedDevice device) {
    _pairedDevices.removeWhere((d) => d.deviceId == device.deviceId);
    _pairedDevices.add(device);
    notifyListeners();
  }

  void removePairedDevice(String deviceId) {
    final before = _pairedDevices.length;
    _pairedDevices.removeWhere((d) => d.deviceId == deviceId);
    if (_pairedDevices.length != before) notifyListeners();
  }
}
```

- [ ] **Step 2: 验证编译**

```bash
flutter analyze lib/core/pairing/pairing_state.dart
```

期望：`No issues found!`

- [ ] **Step 3: Commit**

```bash
git add lib/core/pairing/pairing_state.dart
git commit -m "feat(pairing): add PairingState ChangeNotifier"
```

---

### Task 5: LAN HTTP 配对端点 + ClipPayload 扩展

**Files:**
- Modify: `app/lib/core/lan/lan_http_server.dart`

- [ ] **Step 1: 扩展 `ClipPayload` 并添加 3 个回调字段**

在 `lan_http_server.dart` 中，将 `ClipPayload` 替换为：

```dart
class ClipPayload {
  final String clipId;
  final String type;
  final String content;
  final String? fromDeviceId;
  final bool encrypted;

  ClipPayload({
    required this.clipId,
    required this.type,
    required this.content,
    this.fromDeviceId,
    this.encrypted = false,
  });

  factory ClipPayload.fromJson(Map<String, dynamic> j) {
    final clipId = j['clipId'];
    final type = j['type'];
    final content = j['content'];
    if (clipId is! String || type is! String || content is! String) {
      throw const FormatException('missing required fields');
    }
    return ClipPayload(
      clipId: clipId,
      type: type,
      content: content,
      fromDeviceId: j['fromDeviceId'] as String?,
      encrypted: (j['encrypted'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'clipId': clipId,
    'type': type,
    'content': content,
    if (fromDeviceId != null) 'fromDeviceId': fromDeviceId,
    'encrypted': encrypted,
  };
}
```

- [ ] **Step 2: 新增 3 个回调字段和对应 handler**

在 `LanHttpServer` 类中添加 3 个新回调并注册路由：

完整替换 `LanHttpServer` 类定义（保留已有字段，追加新字段）：

```dart
class LanHttpServer {
  final void Function(ClipPayload) onClipReceived;
  final void Function(FileTransferRequest, String fromIp)? onFileRequest;
  final void Function(String transferId)? onFileAccept;
  final void Function(String transferId)? onFileReject;
  final void Function(String transferId, Uint8List bytes)? onFileData;
  final void Function(PairRequest request)? onPairRequest;
  final void Function(String deviceId, String pubkeyBase64, String name, String platform)? onPairAccepted;
  final void Function(String deviceId)? onPairRejected;

  HttpServer? _server;

  LanHttpServer({
    required this.onClipReceived,
    this.onFileRequest,
    this.onFileAccept,
    this.onFileReject,
    this.onFileData,
    this.onPairRequest,
    this.onPairAccepted,
    this.onPairRejected,
  });

  Future<void> start() async {
    final router = Router()
      ..get('/ping', (_) => Response.ok('pong'))
      ..post('/clip', _handleClip)
      ..post('/file-request', _handleFileRequest)
      ..post('/file-accept', _handleFileAccept)
      ..post('/file-reject', _handleFileReject)
      ..post('/file/<id>', _handleFileData)
      ..post('/pair-request', _handlePairRequest)
      ..post('/pair-accept', _handlePairAccept)
      ..post('/pair-reject', _handlePairReject);

    final handler = const Pipeline()
        .addMiddleware(createMiddleware(
          errorHandler: (err, st) => Response.internalServerError(),
        ))
        .addHandler(router.call);

    _server = await shelf_io.serve(handler, InternetAddress.anyIPv4, kLanHttpPort);
  }
```

Append the 3 handler methods before `stop()`:

```dart
  Future<Response> _handlePairRequest(Request req) async {
    try {
      final connInfo = req.context['shelf.io.connection_info'] as HttpConnectionInfo?;
      final senderIp = connInfo?.remoteAddress.address ?? '';
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final pairReq = PairRequest.fromJson(json, senderIp);
      onPairRequest?.call(pairReq);
      return Response(202, body: 'accepted');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<Response> _handlePairAccept(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final deviceId = json['deviceId'] as String;
      final pubkey = json['pubkeyBase64'] as String;
      final name = json['name'] as String? ?? deviceId;
      final platform = json['platform'] as String? ?? 'unknown';
      onPairAccepted?.call(deviceId, pubkey, name, platform);
      return Response.ok('ok');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<Response> _handlePairReject(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final deviceId = json['deviceId'] as String;
      onPairRejected?.call(deviceId);
      return Response.ok('ok');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }
```

Also add the import at the top of the file:

```dart
import '../pairing/pairing_models.dart';
```

- [ ] **Step 3: 运行测试验证已有测试仍通过**

```bash
flutter test test/lan_http_server_test.dart
```

期望：3 fail（port 47778 已知冲突），其余 PASS（已有行为不受影响）

- [ ] **Step 4: Commit**

```bash
git add lib/core/lan/lan_http_server.dart
git commit -m "feat(pairing): add /pair-request /pair-accept /pair-reject endpoints; extend ClipPayload"
```

---

### Task 6: SyncOrchestrator 接入配对

**Files:**
- Modify: `app/lib/core/sync/sync_orchestrator.dart`

- [ ] **Step 1: 添加 `pairingKeyStore` 和 `pairingService` 字段**

在 `SyncOrchestrator` 类顶部现有字段后添加：

```dart
import '../pairing/pairing_key_store.dart';
import '../pairing/pairing_service.dart';
```

在类字段区域添加：

```dart
  final PairingKeyStore? pairingKeyStore;
  final PairingService? pairingService;
```

在构造函数签名中加入两个可选命名参数：

```dart
  SyncOrchestrator({
    required this.identity,
    required this.registry,
    required this.clipboard,
    required this.accountState,
    this.relay,
    this.pairingKeyStore,
    this.pairingService,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client() {
```

- [ ] **Step 2: 接入配对回调到 `_server`**

在 `SyncOrchestrator` 构造函数体内，`_server = LanHttpServer(...)` 那段中，追加 3 个回调：

```dart
    _server = LanHttpServer(
      onClipReceived: _onLanClipReceived,
      onFileRequest: (req, fromIp) => fileTransfer.onIncomingRequest(req, fromIp),
      onFileAccept: (id) => fileTransfer.onLanAccepted(id),
      onFileReject: (id) => fileTransfer.onRelayRejected(id),
      onFileData: (id, bytes) => fileTransfer.onLanFileData(id, bytes),
      onPairRequest: (req) => pairingService?.state.addPendingRequest(req),
      onPairAccepted: (deviceId, pubkey, name, platform) {
        pairingService?.onPairAccepted(deviceId, pubkey, name, platform);
      },
      onPairRejected: (deviceId) {
        pairingService?.state.removePendingRequest(deviceId);
      },
    );
```

注意：`PairingService` 需要暴露 `state` getter，在 `pairing_service.dart` 中加：

```dart
  PairingState get state => _state;
```

- [ ] **Step 3: 修改 `_sendToAll`（文本路径）— 只发已配对 peer，per-peer 加密**

将现有的文本发送循环替换为：

```dart
  Future<void> _sendToAll(ClipEvent event) async {
    if (event.isImage) {
      await _sendImageToAll(event);
      return;
    }
    final plain = Uint8List.fromList(utf8.encode(event.content));
    for (final peer in registry.onlinePeers) {
      final secret = await pairingKeyStore?.getSharedSecret(peer.deviceId);
      if (secret == null) continue; // 未配对，跳过
      final ciphertext = await CryptoService.encrypt(plain, secret);
      final body = jsonEncode({
        'clipId': event.clipId,
        'type': 'text',
        'fromDeviceId': identity.id,
        'encrypted': true,
        'content': base64.encode(ciphertext),
      });
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: body)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    // relay path unchanged
    final key = accountState.groupKey;
    final String payload;
    if (key != null) {
      final ciphertext = await CryptoService.encrypt(plain, key);
      payload = base64.encode(ciphertext);
    } else {
      payload = event.content;
    }
    relay?.sendJson(encodeClipFrame(payload));
  }
```

- [ ] **Step 4: 修改 `_sendImageToAll` — 只发已配对 peer，per-peer 加密**

将图片发送循环替换为：

```dart
  Future<void> _sendImageToAll(ClipEvent event) async {
    final raw = event.imageBytes!;
    for (final peer in registry.onlinePeers) {
      final secret = await pairingKeyStore?.getSharedSecret(peer.deviceId);
      if (secret == null) continue;
      final ciphertext = await CryptoService.encrypt(raw, secret);
      final lanBody = jsonEncode({
        'clipId': event.clipId,
        'type': 'image',
        'fromDeviceId': identity.id,
        'encrypted': true,
        'content': base64.encode(ciphertext),
      });
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: lanBody)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    // relay path unchanged
    if (raw.length > 5 * 1024 * 1024) {
      _notices.add('图片过大（>5 MB），已通过局域网同步，relay 已跳过');
      return;
    }
    final key = accountState.groupKey;
    final String relayPayload;
    if (key != null) {
      relayPayload = base64.encode(await CryptoService.encrypt(raw, key));
    } else {
      relayPayload = base64.encode(raw);
    }
    relay?.sendJson(encodeClipFrame(relayPayload, clipType: 'image'));
  }
```

- [ ] **Step 5: 修改 `_onLanClipReceived` 和 `_handleImageLanPayload` — 解密**

替换 `_onLanClipReceived`：

```dart
  void _onLanClipReceived(ClipPayload payload) {
    if (!payload.encrypted) return; // drop unencrypted
    if (payload.fromDeviceId == null) return;
    if (payload.type == 'image') {
      _handleImageLanPayload(payload);
      return;
    }
    _handleTextLanPayload(payload);
  }

  Future<void> _handleTextLanPayload(ClipPayload payload) async {
    final secret = await pairingKeyStore?.getSharedSecret(payload.fromDeviceId!);
    if (secret == null) return;
    try {
      final plainBytes = await CryptoService.decrypt(
          base64.decode(payload.content), secret);
      clipboard.setFromPeer(utf8.decode(plainBytes), payload.clipId);
    } catch (_) {}
  }

  Future<void> _handleImageLanPayload(ClipPayload payload) async {
    final secret = await pairingKeyStore?.getSharedSecret(payload.fromDeviceId!);
    if (secret == null) return;
    try {
      final imageBytes = await CryptoService.decrypt(
          base64.decode(payload.content), secret);
      await clipboard.setImageFromPeer(
          Uint8List.fromList(imageBytes), payload.clipId);
    } catch (_) {}
  }
```

- [ ] **Step 6: 运行全套测试**

```bash
flutter test
```

期望：110+ PASS，3 fail（lan_http_server port 47778 已知冲突，不变）

- [ ] **Step 7: Commit**

```bash
git add lib/core/sync/sync_orchestrator.dart lib/core/pairing/pairing_service.dart
git commit -m "feat(pairing): wire PairingKeyStore into SyncOrchestrator; encrypt/decrypt LAN clips per-peer"
```

---

### Task 7: LanState + main.dart

**Files:**
- Modify: `app/lib/core/sync/lan_state.dart`
- Modify: `app/lib/main.dart`

- [ ] **Step 1: 修改 `lan_state.dart` — 暴露 `pairingState` 和 `pairingService`**

在 `LanState` 顶部新增 import：

```dart
import '../pairing/pairing_state.dart';
import '../pairing/pairing_service.dart';
```

在 `LanState` 类字段区域添加：

```dart
  final PairingState pairingState;
  final PairingService pairingService;
```

在构造函数签名中加入两个必填参数：

```dart
  LanState({
    required this.orchestrator,
    required this.registry,
    required this.accountState,
    required this.settingsService,
    required this.pairingState,
    required this.pairingService,
    RelayClient? relay,
  }) {
    registry.addListener(notifyListeners);
    accountState.addListener(notifyListeners);
    pairingState.addListener(notifyListeners);
    _relay = relay;
    relay?.addListener(notifyListeners);
  }
```

在 `dispose()` 中添加：

```dart
    pairingState.removeListener(notifyListeners);
```

- [ ] **Step 2: 修改 `main.dart` — 初始化 PairingKeyStore、PairingState、PairingService**

在 `main.dart` 顶部新增 imports：

```dart
import 'core/pairing/pairing_key_store.dart';
import 'core/pairing/pairing_service.dart';
import 'core/pairing/pairing_state.dart';
```

在 `_initLan()` 中，在创建 `registry` 之前，添加：

```dart
    final prefs = await SharedPreferences.getInstance();
    final pairingKeyStore = PairingKeyStore(
      secureStorage: FlutterSecureStorageAdapter(),
      prefs: prefs,
    );
    await pairingKeyStore.init();
    final pairingState = PairingState(pairedDevices: pairingKeyStore.pairedDevices);
```

在创建 `orchestrator` 之前，先创建 `PairingService`（需要 `identity` 和 `http.Client`，而 `SyncOrchestrator` 内部已创建 `_http`；为此在 `main.dart` 层创建共享的 `httpClient`）：

在 `_initLan()` 中：

```dart
    final sharedHttpClient = http.Client();
    final pairingService = PairingService(
      keyStore: pairingKeyStore,
      httpClient: sharedHttpClient,
      identity: _identity!,
      state: pairingState,
    );
```

在创建 `SyncOrchestrator` 时传入：

```dart
    final orchestrator = SyncOrchestrator(
      identity: _identity!,
      registry: registry,
      clipboard: clipboard,
      accountState: _accountState!,
      relay: relay,
      pairingKeyStore: pairingKeyStore,
      pairingService: pairingService,
      httpClient: sharedHttpClient,
    );
```

在创建 `LanState` 时传入：

```dart
    final lan = LanState(
      orchestrator: orchestrator,
      registry: registry,
      accountState: _accountState!,
      settingsService: _settingsService!,
      pairingState: pairingState,
      pairingService: pairingService,
      relay: relay,
    );
```

在 `dispose()` 中，`sharedHttpClient` 的生命周期由 `SyncOrchestrator.stop()` 管理（已调用 `_http.close()`），无需额外处理。

还需要在 `main.dart` 顶部添加 `shared_preferences` import：

```dart
import 'package:shared_preferences/shared_preferences.dart';
```

- [ ] **Step 3: 运行测试**

```bash
flutter test
```

期望：与上一步相同通过数（110+），0 新增失败

- [ ] **Step 4: Commit**

```bash
git add lib/core/sync/lan_state.dart lib/main.dart
git commit -m "feat(pairing): init PairingKeyStore/Service/State in main; expose via LanState"
```

---

### Task 8: UI — 设备 Tab 配对按钮 + 两个弹窗

**Files:**
- Modify: `app/lib/ui/screens/home_screen.dart`

- [ ] **Step 1: 在 `home_screen.dart` 顶部添加 imports**

```dart
import '../../core/pairing/pairing_models.dart';
import '../../core/pairing/pairing_state.dart';
import '../../core/pairing/pairing_service.dart';
```

- [ ] **Step 2: 在已有的 `_HomeScreenState` 中追加配对监听逻辑**

`HomeScreen` 已经是 `StatefulWidget`，`_HomeScreenState` 已有 `didChangeDependencies` / `dispose`。在现有字段区追加：

```dart
  PairingState? _watchedPairingState;
```

在现有 `didChangeDependencies` 末尾（`if (lan != null) { ... }` 块结束处，紧接已有的 `_noticeSub` / `_transferSub` 设置之后）添加：

```dart
      _watchedPairingState?.removeListener(_onPairingStateChanged);
      _watchedPairingState = lan.pairingState;
      _watchedPairingState!.addListener(_onPairingStateChanged);
      lan.pairingService.onEmojiReady ??= (emoji) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          showDialog(
            context: context,
            builder: (_) => _EmojiConfirmDialog(emoji: emoji),
          );
        });
      };
```

在现有 `dispose` 中追加：

```dart
    _watchedPairingState?.removeListener(_onPairingStateChanged);
```

新增 `_onPairingStateChanged` 方法（放在 `_HomeScreenState` 已有方法之后）：

```dart
  void _onPairingStateChanged() {
    final requests = _watchedPairingState?.pendingRequests ?? [];
    if (requests.isEmpty) return;
    final req = requests.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => _IncomingPairDialog(
          request: req,
          onAccept: () async {
            final lan = context.lanState;
            if (lan == null) return;
            try {
              final emoji = await lan.pairingService.acceptPairing(req);
              if (!mounted) return;
              showDialog(
                context: context,
                builder: (_) => _EmojiConfirmDialog(emoji: emoji),
              );
            } catch (_) {
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('配对失败，请重试')));
            }
          },
          onReject: () {
            context.lanState?.pairingService.rejectPairing(req);
          },
        ),
      );
    });
  }
```

`_pickAndSend` 已经是 `_HomeScreenState` 的方法，无需迁移。

- [ ] **Step 4: 新增 `_IncomingPairDialog` widget**

在 `home_screen.dart` 末尾添加：

```dart
class _IncomingPairDialog extends StatelessWidget {
  final PairRequest request;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _IncomingPairDialog({required this.request, required this.onAccept, required this.onReject});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return AlertDialog(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(children: [
        Icon(_iconForPlatform(request.platform), size: 22, color: t.text2),
        const SizedBox(width: 10),
        Expanded(child: Text('${request.name} 想要连接',
            style: cfUI(size: 15, weight: FontWeight.w600, color: t.text))),
      ]),
      content: Text('${request.ip} · ClipFlow',
          style: cfUI(size: 13, color: t.text3)),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onReject();
          },
          child: Text('拒绝', style: cfUI(color: const Color(0xFFE11D48))),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onAccept();
          },
          child: Text('接受', style: cfUI(color: t.accentText, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}
```

`_iconForPlatform` 已在 `cf_widgets.dart` 中定义为顶级函数；在 `home_screen.dart` 中添加同名本地函数或 import 复用：

```dart
IconData _iconForPlatformLocal(String platform) {
  switch (platform) {
    case 'ios': return Icons.phone_iphone_rounded;
    case 'android': return Icons.phone_android_rounded;
    case 'macos': return Icons.laptop_mac_rounded;
    case 'windows': return Icons.desktop_windows_rounded;
    default: return Icons.devices_rounded;
  }
}
```

将 `_IncomingPairDialog` 中的 `_iconForPlatform` 改为 `_iconForPlatformLocal`。

- [ ] **Step 5: 新增 `_EmojiConfirmDialog` widget**

```dart
class _EmojiConfirmDialog extends StatelessWidget {
  final List<String> emoji;
  const _EmojiConfirmDialog({required this.emoji});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return AlertDialog(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('确认配对', style: cfUI(size: 15, weight: FontWeight.w600, color: t.text)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('请与对方核对以下 emoji 是否一致',
            style: cfUI(size: 13, color: t.text2)),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: emoji.map((e) => Text(e, style: const TextStyle(fontSize: 32))).toList()),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('跳过，直接完成', style: cfUI(color: t.text3)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('确认一致', style: cfUI(color: t.accentText, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}
```

- [ ] **Step 6: 修改 `_DevicesTabContent` — 区分已配对 / 未配对**

将 `_DevicesTabContent.build` 中的设备列表部分替换：

```dart
  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final lan = context.lanState;
    if (lan == null) return const SizedBox.shrink();
    final pairedIds = lan.pairingState.pairedDevices.map((d) => d.deviceId).toSet();
    final peers = lan.peers;
    final pairedPeers = peers.where((p) => pairedIds.contains(p.deviceId)).toList();
    final unpairedPeers = peers.where((p) => !pairedIds.contains(p.deviceId)).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('已配对设备', style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
        const SizedBox(height: 12),
        if (pairedPeers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(child: Text('暂无已配对的在线设备', style: cfUI(size: 13, color: t.text3))),
          )
        else
          for (final peer in pairedPeers) _PeerRow(peer: peer, isPaired: true),
        if (unpairedPeers.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('附近设备', style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
          const SizedBox(height: 12),
          for (final peer in unpairedPeers)
            _UnpairedPeerRow(peer: peer, pairingService: lan.pairingService),
        ],
        if (lan.isLoggedIn) ...[
          const SizedBox(height: 24),
          Container(
            decoration: BoxDecoration(
              color: t.surface, border: Border.all(color: t.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListTile(
              title: Text('管理已注册设备', style: cfUI(color: t.text)),
              trailing: Icon(Icons.arrow_forward_ios, size: 14, color: t.text3),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => DevicesScreen(
                  accountState: lan.accountState,
                  accountService: AccountService(settings: lan.settingsService),
                  currentDeviceId: lan.ownDeviceId,
                ),
              )),
            ),
          ),
        ],
      ]),
    );
  }
```

- [ ] **Step 7: 修改 `_PeerRow` 加 `isPaired` 参数，新增 `_UnpairedPeerRow`**

将现有 `_PeerRow` 扩展：

```dart
class _PeerRow extends StatelessWidget {
  final LanPeer peer;
  final bool isPaired;
  const _PeerRow({required this.peer, this.isPaired = false});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface, border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        OnlineDot(online: peer.isOnline, size: 7),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(peer.name, style: cfUI(size: 13, weight: FontWeight.w600, color: t.text)),
            Text('${peer.platform} · ${peer.ip}', style: cfUI(size: 11, color: t.text3)),
          ]),
        ),
        if (isPaired)
          Icon(Icons.link_rounded, size: 16, color: t.green),
      ]),
    );
  }
}
```

新增 `_UnpairedPeerRow`：

```dart
class _UnpairedPeerRow extends StatefulWidget {
  final LanPeer peer;
  final PairingService pairingService;
  const _UnpairedPeerRow({required this.peer, required this.pairingService});

  @override
  State<_UnpairedPeerRow> createState() => _UnpairedPeerRowState();
}

class _UnpairedPeerRowState extends State<_UnpairedPeerRow> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface, border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        OnlineDot(online: widget.peer.isOnline, size: 7),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.peer.name, style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
            Text('${widget.peer.platform} · ${widget.peer.ip}', style: cfUI(size: 11, color: t.text3)),
          ]),
        ),
        if (_loading)
          SizedBox(
            width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
          )
        else
          GhostButton(
            icon: Icons.link_rounded,
            label: '配对',
            onTap: _requestPairing,
          ),
      ]),
    );
  }

  Future<void> _requestPairing() async {
    setState(() => _loading = true);
    try {
      await widget.pairingService.requestPairing(widget.peer).timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('对方未响应，请重试')));
          }
        },
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('无法连接到对方')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}
```

- [ ] **Step 8: 在 `pairing_service.dart` 中新增 `onEmojiReady` 可变回调字段**

`_HomeScreenState.didChangeDependencies`（Step 2）中已经设置了 `lan.pairingService.onEmojiReady`，需要在 `PairingService` 中声明该字段：

```dart
  void Function(List<String> emoji)? onEmojiReady;
```

将 `onPairAccepted` 改为 void 返回（不再 return emoji，改为调用 callback）：

```dart
  Future<void> onPairAccepted(
      String deviceId, String pubkeyBase64, String senderName, String senderPlatform) async {
    final secretBytes = await _deriveAndSave(deviceId, senderName, senderPlatform, pubkeyBase64);
    final emoji = await deriveEmojiFromSecret(secretBytes);
    onEmojiReady?.call(emoji);
  }
```

- [ ] **Step 9: 运行全套测试**

```bash
flutter test
```

期望：110+ PASS，3 fail（已知 port 冲突）

- [ ] **Step 10: analyze 全量检查**

```bash
flutter analyze lib/
```

期望：`No issues found!`

- [ ] **Step 11: Commit**

```bash
git add lib/ui/screens/home_screen.dart lib/core/pairing/pairing_service.dart
git commit -m "feat(pairing): add pair button, IncomingPairDialog, EmojiConfirmDialog; update devices tab"
```

---

## 完成验证

跑一遍完整测试套件确认无回归：

```bash
flutter test && flutter analyze lib/
```

期望：全绿（lan_http_server 3 个 port 冲突除外），analyze 零 issue。
