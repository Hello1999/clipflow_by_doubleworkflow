# Plan 6: AES-GCM 端对端加密 + Token 过期 + 设备管理 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** relay 路径 AES-GCM 端对端加密（group key 通过服务端 escrow 分发），启动时检测 token 过期自动退出登录，添加设备管理 UI。

**Architecture:** 新增 CryptoService（纯静态 PBKDF2 + AES-GCM）和 EscrowService（HTTP GET/PUT group key）。AccountState 登录后自动拉取/初始化 group key，存在内存中。SyncOrchestrator 新增 accountState 参数，发送/接收 relay 帧时调用 CryptoService 加密/解密。

**Tech Stack:** Flutter 3.41.6，`cryptography: ^2.7.0`（纯 Dart AES-GCM + PBKDF2），`http/testing.dart` MockClient

---

## 文件结构

### 新增
```
app/lib/core/crypto/crypto_service.dart     -- PBKDF2 派生 KEK + AES-256-GCM 加解密（纯静态方法）
app/lib/core/crypto/escrow_service.dart     -- HTTP GET/PUT /api/v1/escrow/group-key
app/lib/ui/screens/devices_screen.dart      -- 设备列表 + 删除
app/test/crypto_service_test.dart
app/test/escrow_service_test.dart
```

### 修改
```
app/pubspec.yaml                            -- 添加 cryptography: ^2.7.0
app/lib/core/settings/settings_service.dart -- 添加 saveExpiresAt/getExpiresAt/clearExpiresAt
app/lib/core/account/account_service.dart   -- 添加 DeviceInfo + listDevices + deleteDevice
app/lib/core/account/account_state.dart     -- 添加 groupKey + escrow 集成 + expiresAt 过期检测
app/lib/core/sync/sync_orchestrator.dart    -- 添加 accountState 参数 + 加密/解密
app/lib/core/sync/lan_state.dart            -- 添加 ownDeviceId getter
app/lib/main.dart                           -- 传入 EscrowService + accountState 到 SyncOrchestrator
app/lib/ui/screens/settings_screen.dart    -- 添加 currentDeviceId 参数 + 管理设备按钮
app/lib/ui/screens/home_screen.dart         -- 传入 currentDeviceId 到 SettingsScreen
app/test/account_state_test.dart            -- 更新（新增 escrow 参数 + 3 个新测试）
app/test/account_service_test.dart          -- 新增 listDevices/deleteDevice 测试
app/test/settings_service_test.dart         -- 新增 expiresAt 测试
```

---

### Task 1: 添加 cryptography 依赖

**Files:**
- Modify: `app/pubspec.yaml`

- [ ] **Step 1: 在 pubspec.yaml 添加依赖**

`app/pubspec.yaml` 的 dependencies 块，在 `http: ^1.6.0` 下方插入一行：

```yaml
dependencies:
  flutter:
    sdk: flutter
  window_manager: ^0.4.3
  tray_manager: ^0.2.3
  uuid: ^4.5.3
  shared_preferences: ^2.5.5
  http: ^1.6.0
  cryptography: ^2.7.0
  shelf: ^1.4.2
  shelf_router: ^1.1.4
  web_socket_channel: ^3.0.3
```

- [ ] **Step 2: 安装依赖**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter pub get
```

期望输出：`Got dependencies!`（无 error）

- [ ] **Step 3: Commit**

```bash
git add app/pubspec.yaml app/pubspec.lock
git commit -m "chore(app): add cryptography ^2.7.0 for AES-GCM + PBKDF2"
```

---

### Task 2: SettingsService — 新增 expiresAt 方法

**Files:**
- Modify: `app/lib/core/settings/settings_service.dart`
- Test: `app/test/settings_service_test.dart`

- [ ] **Step 1: 写失败测试**

在 `app/test/settings_service_test.dart` 的 `group('SettingsService', ...)` 块末尾（最后一个 `test(...)` 之后、`});` 之前）添加：

```dart
    test('saveExpiresAt / getExpiresAt round-trip', () async {
      final svc = SettingsService();
      final dt = DateTime.parse('2026-07-01T00:00:00.000Z');
      await svc.saveExpiresAt(dt);
      final got = await svc.getExpiresAt();
      expect(got, isNotNull);
      expect(got!.toUtc().toIso8601String(), dt.toUtc().toIso8601String());
    });

    test('clearExpiresAt removes persisted value', () async {
      final svc = SettingsService();
      await svc.saveExpiresAt(DateTime.now());
      await svc.clearExpiresAt();
      expect(await svc.getExpiresAt(), isNull);
    });
```

- [ ] **Step 2: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/settings_service_test.dart -v
```

期望：2 tests FAILED（method not found）

- [ ] **Step 3: 实现 expiresAt 方法**

在 `app/lib/core/settings/settings_service.dart` 的 `clearToken()` 方法后添加：

```dart
  static const _keyExpiresAt = 'cf_expires_at';

  Future<DateTime?> getExpiresAt() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_keyExpiresAt);
    return s != null ? DateTime.parse(s) : null;
  }

  Future<void> saveExpiresAt(DateTime dt) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyExpiresAt, dt.toIso8601String());
  }

  Future<void> clearExpiresAt() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyExpiresAt);
  }
```

- [ ] **Step 4: 运行全部 SettingsService 测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/settings_service_test.dart -v
```

期望：6 tests passed（原有 4 + 新增 2）

- [ ] **Step 5: Commit**

```bash
git add app/lib/core/settings/settings_service.dart app/test/settings_service_test.dart
git commit -m "feat(settings): add saveExpiresAt/getExpiresAt/clearExpiresAt"
```

---

### Task 3: CryptoService — PBKDF2 + AES-256-GCM

**Files:**
- Create: `app/lib/core/crypto/crypto_service.dart`
- Create: `app/test/crypto_service_test.dart`

密文布局：`[12字节 nonce | 加密内容 | 16字节 GCM tag]`

- [ ] **Step 1: 写失败测试**

创建 `app/test/crypto_service_test.dart`：

```dart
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
```

- [ ] **Step 2: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/crypto_service_test.dart -v
```

期望：FAILED（Target of URI doesn't exist）

- [ ] **Step 3: 创建 CryptoService**

创建 `app/lib/core/crypto/crypto_service.dart`：

```dart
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
      secretKey: SecretKey(password.codeUnits),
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
```

- [ ] **Step 4: 运行测试确认通过**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/crypto_service_test.dart -v
```

期望：6 tests passed

- [ ] **Step 5: Commit**

```bash
git add app/lib/core/crypto/crypto_service.dart app/test/crypto_service_test.dart
git commit -m "feat(crypto): add CryptoService with PBKDF2-HMAC-SHA256 + AES-256-GCM"
```

---

### Task 4: EscrowService — GET/PUT group key

**Files:**
- Create: `app/lib/core/crypto/escrow_service.dart`
- Create: `app/test/escrow_service_test.dart`

- [ ] **Step 1: 写失败测试**

创建 `app/test/escrow_service_test.dart`：

```dart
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
```

- [ ] **Step 2: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/escrow_service_test.dart -v
```

期望：FAILED（Target of URI doesn't exist）

- [ ] **Step 3: 创建 EscrowService**

创建 `app/lib/core/crypto/escrow_service.dart`：

```dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../settings/settings_service.dart';
import 'crypto_service.dart';

class EscrowService {
  final SettingsService _settings;
  final http.Client _http;

  EscrowService({required SettingsService settings, http.Client? httpClient})
      : _settings = settings,
        _http = httpClient ?? http.Client();

  Future<Uint8List?> fetchGroupKey(String token, String password) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.get(
      Uri.parse('$base/api/v1/escrow/group-key'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (resp.statusCode == 404) return null;
    if (resp.statusCode >= 400) {
      throw Exception('escrow fetch failed: ${resp.statusCode}');
    }
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    final salt = base64.decode(map['salt'] as String);
    final ciphertext = base64.decode(map['ciphertext'] as String);
    final kek = await CryptoService.deriveKey(password, salt);
    return CryptoService.decrypt(ciphertext, kek);
  }

  Future<void> pushGroupKey(
      String token, Uint8List groupKey, String password) async {
    final salt = CryptoService.randomBytes(16);
    final kek = await CryptoService.deriveKey(password, salt);
    final ciphertext = await CryptoService.encrypt(groupKey, kek);
    final base = await _settings.getServerUrl();
    final resp = await _http.put(
      Uri.parse('$base/api/v1/escrow/group-key'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'ciphertext': base64.encode(ciphertext),
        'salt': base64.encode(salt),
      }),
    );
    if (resp.statusCode >= 400) {
      throw Exception('escrow push failed: ${resp.statusCode}');
    }
  }
}
```

- [ ] **Step 4: 运行测试确认通过**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/escrow_service_test.dart -v
```

期望：3 tests passed

- [ ] **Step 5: Commit**

```bash
git add app/lib/core/crypto/escrow_service.dart app/test/escrow_service_test.dart
git commit -m "feat(crypto): add EscrowService for server-side group key escrow"
```

---

### Task 5: AccountService — DeviceInfo 模型 + listDevices + deleteDevice

**Files:**
- Modify: `app/lib/core/account/account_service.dart`
- Test: `app/test/account_service_test.dart`

- [ ] **Step 1: 写失败测试**

在 `app/test/account_service_test.dart` 的 `group('AccountService', ...)` 末尾（最后一个 `test(...)` 后、`});` 前）添加：

```dart
    test('listDevices returns list of DeviceInfo on 200', () async {
      final mockClient = MockClient((_) async => http.Response(
            '[{"id":"d-1","name":"My Mac","platform":"macos","registeredAt":"2026-01-01T00:00:00Z"}]',
            200,
            headers: {'content-type': 'application/json'},
          ));
      final svc =
          AccountService(settings: SettingsService(), httpClient: mockClient);
      final devices = await svc.listDevices('tok');
      expect(devices.length, 1);
      expect(devices.first.id, 'd-1');
      expect(devices.first.name, 'My Mac');
      expect(devices.first.platform, 'macos');
    });

    test('deleteDevice sends DELETE with Authorization header', () async {
      late http.Request captured;
      final mockClient = MockClient((req) async {
        captured = req;
        return http.Response('', 204);
      });
      final svc =
          AccountService(settings: SettingsService(), httpClient: mockClient);
      await svc.deleteDevice('tok', 'd-1');
      expect(captured.method, 'DELETE');
      expect(captured.url.path, '/api/v1/devices/d-1');
      expect(captured.headers['Authorization'], 'Bearer tok');
    });
```

- [ ] **Step 2: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/account_service_test.dart -v
```

期望：2 tests FAILED（method not found）

- [ ] **Step 3: 更新 account_service.dart**

完整替换 `app/lib/core/account/account_service.dart`：

```dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../settings/settings_service.dart';

class AuthResponse {
  final String token;
  final DateTime expiresAt;
  AuthResponse({required this.token, required this.expiresAt});
}

class DeviceInfo {
  final String id;
  final String name;
  final String platform;
  final DateTime registeredAt;

  DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.registeredAt,
  });

  factory DeviceInfo.fromJson(Map<String, dynamic> map) => DeviceInfo(
        id: map['id'] as String,
        name: map['name'] as String,
        platform: map['platform'] as String,
        registeredAt: DateTime.parse(map['registeredAt'] as String),
      );
}

class AccountService {
  final SettingsService _settings;
  final http.Client _http;

  AccountService({required SettingsService settings, http.Client? httpClient})
      : _settings = settings,
        _http = httpClient ?? http.Client();

  Future<AuthResponse> login(String email, String password) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.post(
      Uri.parse('$base/api/v1/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    _checkStatus(resp);
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    return AuthResponse(
      token: map['token'] as String,
      expiresAt: DateTime.parse(map['expiresAt'] as String),
    );
  }

  Future<AuthResponse> register(String email, String password) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.post(
      Uri.parse('$base/api/v1/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    _checkStatus(resp);
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    return AuthResponse(
      token: map['token'] as String,
      expiresAt: DateTime.parse(map['expiresAt'] as String),
    );
  }

  Future<void> registerDevice(
      String token, String deviceId, String name, String platform) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.post(
      Uri.parse('$base/api/v1/devices'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'name': name, 'platform': platform, 'publicKey': null}),
    );
    _checkStatus(resp);
  }

  Future<List<DeviceInfo>> listDevices(String token) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.get(
      Uri.parse('$base/api/v1/devices'),
      headers: {'Authorization': 'Bearer $token'},
    );
    _checkStatus(resp);
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((e) => DeviceInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteDevice(String token, String deviceId) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.delete(
      Uri.parse('$base/api/v1/devices/$deviceId'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (resp.statusCode != 204 && resp.statusCode >= 400) {
      _checkStatus(resp);
    }
  }

  void _checkStatus(http.Response resp) {
    if (resp.statusCode >= 400) {
      String msg = resp.body;
      try {
        final map = jsonDecode(resp.body) as Map<String, dynamic>;
        msg = (map['message'] ?? map['error'] ?? resp.body).toString();
      } catch (_) {}
      throw Exception(msg);
    }
  }
}
```

- [ ] **Step 4: 运行全部 AccountService 测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/account_service_test.dart -v
```

期望：6 tests passed（原有 4 + 新增 2）

- [ ] **Step 5: Commit**

```bash
git add app/lib/core/account/account_service.dart app/test/account_service_test.dart
git commit -m "feat(account): add DeviceInfo model + listDevices + deleteDevice"
```

---

### Task 6: AccountState — groupKey + escrow 集成 + expiresAt 过期检测

**Files:**
- Modify: `app/lib/core/account/account_state.dart`
- Modify: `app/lib/main.dart` (添加 EscrowService 初始化，同时避免编译错误)
- Test: `app/test/account_state_test.dart` (完整替换)

**注意：** `AccountState.load()` 新增必填参数 `escrow`，需同步更新 main.dart，否则编译失败。两个文件在本 task 中同步修改。

**注意：** `load()` 改为仅当 token 未过期时才恢复 loggedIn，原测试 `'load() restores loggedIn state from persisted token'` 需要同步更新（加入 `cf_expires_at`）。

- [ ] **Step 1: 写失败测试（完整替换测试文件）**

完整替换 `app/test/account_state_test.dart`：

```dart
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/crypto/escrow_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';

const _authJson =
    '{"token":"jwt-tok","expiresAt":"2026-07-01T00:00:00Z"}';

AccountService _mockSvc({int loginStatus = 200, int deviceStatus = 200}) {
  return AccountService(
    settings: SettingsService(),
    httpClient: MockClient((req) async {
      if (req.url.path.contains('/auth/')) {
        return http.Response(_authJson, loginStatus,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', deviceStatus,
          headers: {'content-type': 'application/json'});
    }),
  );
}

// EscrowService: GET→404（首次登录无 key），PUT→200（上传 key）
EscrowService _mockEscrow404() => EscrowService(
      settings: SettingsService(),
      httpClient: MockClient((req) async {
        if (req.method == 'GET') return http.Response('', 404);
        return http.Response('{}', 200);
      }),
    );

Future<AccountState> _makeState({
  AccountService? service,
  SettingsService? settings,
  EscrowService? escrow,
}) async {
  return AccountState.load(
    service: service ?? _mockSvc(),
    settings: settings ?? SettingsService(),
    escrow: escrow ?? _mockEscrow404(),
    deviceId: 'dev-1',
    deviceName: 'Test Mac',
    platform: 'macos',
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AccountState', () {
    test('initial state is loggedOut when no persisted token', () async {
      final state = await _makeState();
      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
    });

    test('load() restores loggedIn when token exists and not expired', () async {
      final future = DateTime.now().add(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'saved-tok',
        'cf_expires_at': future.toIso8601String(),
      });
      final state = await _makeState();
      expect(state.loginState, LoginState.loggedIn);
      expect(state.token, 'saved-tok');
    });

    test('load() clears token and sets loggedOut when token is expired', () async {
      final past = DateTime.now().subtract(const Duration(seconds: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'expired-tok',
        'cf_expires_at': past.toIso8601String(),
      });
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
      expect(await settings.getToken(), isNull);
      expect(await settings.getExpiresAt(), isNull);
    });

    test('login() success sets loggedIn and groupKey is 32 bytes', () async {
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      int notifyCount = 0;
      state.addListener(() => notifyCount++);

      await state.login('user@test.com', 'pass1234');

      expect(state.loginState, LoginState.loggedIn);
      expect(state.token, 'jwt-tok');
      expect(state.groupKey, isNotNull);
      expect(state.groupKey, isA<Uint8List>());
      expect(state.groupKey!.length, 32);
      expect(await settings.getToken(), 'jwt-tok');
      expect(await settings.getExpiresAt(), isNotNull);
      expect(notifyCount, greaterThanOrEqualTo(2));
    });

    test('login() failure sets error state', () async {
      final state = await _makeState(service: _mockSvc(loginStatus: 401));
      await state.login('x@x.com', 'wrong');
      expect(state.loginState, LoginState.error);
      expect(state.errorMessage, isNotNull);
      expect(state.token, isNull);
    });

    test('logout() clears token, expiresAt, and groupKey', () async {
      final future = DateTime.now().add(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'old-tok',
        'cf_expires_at': future.toIso8601String(),
      });
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      expect(state.loginState, LoginState.loggedIn);

      await state.logout();

      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
      expect(state.groupKey, isNull);
      expect(await settings.getToken(), isNull);
      expect(await settings.getExpiresAt(), isNull);
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/account_state_test.dart -v
```

期望：多个 FAILED（escrow 参数不存在、groupKey 不存在）

- [ ] **Step 3: 完整替换 account_state.dart**

```dart
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'account_service.dart';
import '../crypto/crypto_service.dart';
import '../crypto/escrow_service.dart';
import '../settings/settings_service.dart';

enum LoginState { loggedOut, loggingIn, loggedIn, error }

class AccountState extends ChangeNotifier {
  final AccountService _service;
  final SettingsService _settings;
  final EscrowService _escrow;
  final String _deviceId;
  final String _deviceName;
  final String _platform;

  LoginState _loginState = LoginState.loggedOut;
  String? _token;
  String? _errorMessage;
  Uint8List? groupKey;

  AccountState._({
    required AccountService service,
    required SettingsService settings,
    required EscrowService escrow,
    required String deviceId,
    required String deviceName,
    required String platform,
  })  : _service = service,
        _settings = settings,
        _escrow = escrow,
        _deviceId = deviceId,
        _deviceName = deviceName,
        _platform = platform;

  static Future<AccountState> load({
    required AccountService service,
    required SettingsService settings,
    required EscrowService escrow,
    required String deviceId,
    required String deviceName,
    required String platform,
  }) async {
    final state = AccountState._(
      service: service,
      settings: settings,
      escrow: escrow,
      deviceId: deviceId,
      deviceName: deviceName,
      platform: platform,
    );
    final token = await settings.getToken();
    final expiresAt = await settings.getExpiresAt();
    if (token != null &&
        expiresAt != null &&
        expiresAt.isAfter(DateTime.now())) {
      state._token = token;
      state._loginState = LoginState.loggedIn;
      // groupKey stays null on cold start — password unavailable to derive KEK.
      // Relay sends plaintext until user logs out and back in (MVP trade-off).
    } else if (token != null) {
      await settings.clearToken();
      await settings.clearExpiresAt();
    }
    return state;
  }

  LoginState get loginState => _loginState;
  String? get token => _token;
  String? get errorMessage => _errorMessage;

  Future<void> login(String email, String password) async {
    _loginState = LoginState.loggingIn;
    _errorMessage = null;
    notifyListeners();
    try {
      final resp = await _service.login(email, password);
      await _service.registerDevice(
          resp.token, _deviceId, _deviceName, _platform);
      _token = resp.token;
      await _settings.saveToken(resp.token);
      await _settings.saveExpiresAt(resp.expiresAt);
      final key = await _escrow.fetchGroupKey(resp.token, password);
      if (key != null) {
        groupKey = key;
      } else {
        groupKey = CryptoService.randomBytes(32);
        await _escrow.pushGroupKey(resp.token, groupKey!, password);
      }
      _loginState = LoginState.loggedIn;
      notifyListeners();
    } catch (e) {
      _loginState = LoginState.error;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> register(String email, String password) async {
    _loginState = LoginState.loggingIn;
    _errorMessage = null;
    notifyListeners();
    try {
      final resp = await _service.register(email, password);
      await _service.registerDevice(
          resp.token, _deviceId, _deviceName, _platform);
      _token = resp.token;
      await _settings.saveToken(resp.token);
      await _settings.saveExpiresAt(resp.expiresAt);
      final key = await _escrow.fetchGroupKey(resp.token, password);
      if (key != null) {
        groupKey = key;
      } else {
        groupKey = CryptoService.randomBytes(32);
        await _escrow.pushGroupKey(resp.token, groupKey!, password);
      }
      _loginState = LoginState.loggedIn;
      notifyListeners();
    } catch (e) {
      _loginState = LoginState.error;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> logout() async {
    _token = null;
    groupKey = null;
    _loginState = LoginState.loggedOut;
    _errorMessage = null;
    await _settings.clearToken();
    await _settings.clearExpiresAt();
    notifyListeners();
  }
}
```

- [ ] **Step 4: 同步更新 main.dart — 添加 EscrowService**

在 `app/lib/main.dart` 顶部 import 区域添加（在现有 import 块末尾）：

```dart
import 'package:http/http.dart' as http;
import 'core/crypto/escrow_service.dart';
```

将 `_initLan()` 方法完整替换为：

```dart
  Future<void> _initLan() async {
    _identity = await DeviceIdentity.load();
    _settingsService = SettingsService();
    final accountService = AccountService(settings: _settingsService!);
    final escrowService = EscrowService(
      settings: _settingsService!,
      httpClient: http.Client(),
    );
    _accountState = await AccountState.load(
      service: accountService,
      settings: _settingsService!,
      escrow: escrowService,
      deviceId: _identity!.id,
      deviceName: _identity!.name,
      platform: _identity!.platform,
    );

    final registry = LanPeerRegistry();
    final clipboard = ClipboardService();
    final relay = _buildRelay(await _settingsService!.getServerUrl());

    final orchestrator = SyncOrchestrator(
      identity: _identity!,
      registry: registry,
      clipboard: clipboard,
      relay: relay,
    );
    final lan = LanState(
      orchestrator: orchestrator,
      registry: registry,
      accountState: _accountState!,
      settingsService: _settingsService!,
      relay: relay,
    );

    _accountState!.addListener(_onAccountChanged);
    _settingsService!.addListener(_onAccountChanged);
    lan.addListener(() => setState(() {}));
    setState(() => _lanState = lan);
    await lan.start();
  }
```

- [ ] **Step 5: 运行全部 AccountState 测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/account_state_test.dart -v
```

期望：6 tests passed

- [ ] **Step 6: 运行全部测试确认无回归**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test -v 2>&1 | tail -15
```

期望：所有测试通过

- [ ] **Step 7: Commit**

```bash
git add app/lib/core/account/account_state.dart app/lib/main.dart app/test/account_state_test.dart
git commit -m "feat(account): add groupKey + escrow integration + expiresAt expiry check in load()"
```

---

### Task 7: SyncOrchestrator — accountState 参数 + AES-GCM 加解密

**Files:**
- Modify: `app/lib/core/sync/sync_orchestrator.dart`
- Modify: `app/lib/main.dart` (向 SyncOrchestrator 传入 accountState)

`_onRelayFrame` 改为 `async`（调用 `CryptoService.decrypt`）。stream listener 接受 `Future<void>` 回调，不影响其他逻辑。

- [ ] **Step 1: 完整替换 sync_orchestrator.dart**

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../device/device_identity.dart';
import '../lan/lan_beacon.dart';
import '../lan/lan_http_server.dart';
import '../lan/lan_peer_registry.dart';
import '../clipboard/clipboard_service.dart';
import '../relay/relay_client.dart';
import '../relay/relay_frame.dart';
import '../account/account_state.dart';
import '../crypto/crypto_service.dart';

class SyncOrchestrator {
  final DeviceIdentity identity;
  final LanPeerRegistry registry;
  final ClipboardService clipboard;
  final AccountState accountState;
  RelayClient? relay;
  final http.Client _http;

  late final LanBeacon _beacon;
  late final LanHttpServer _server;
  Timer? _pruneTimer;
  StreamSubscription<ClipEvent>? _clipSub;
  StreamSubscription<RelayFrame>? _relaySub;

  SyncOrchestrator({
    required this.identity,
    required this.registry,
    required this.clipboard,
    required this.accountState,
    this.relay,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client() {
    _beacon = LanBeacon(
      identity: identity,
      onPeerDiscovered: registry.upsert,
    );
    _server = LanHttpServer(onClipReceived: _onLanClipReceived);
  }

  void _onLanClipReceived(ClipPayload payload) {
    clipboard.setFromPeer(payload.content, payload.clipId);
  }

  Future<void> start() async {
    await _server.start();
    await _beacon.start();
    clipboard.start();
    _pruneTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => registry.prune(),
    );
    _clipSub = clipboard.onClip.listen(_sendToAll);
    if (relay != null) await _attachRelay(relay!);
  }

  Future<void> _attachRelay(RelayClient r) async {
    _relaySub = r.frames.listen(_onRelayFrame);
    await r.connect();
  }

  Future<void> swapRelay(RelayClient? newRelay) async {
    await _relaySub?.cancel();
    _relaySub = null;
    relay?.dispose();
    relay = newRelay;
    if (newRelay != null) await _attachRelay(newRelay);
  }

  Future<void> _onRelayFrame(RelayFrame frame) async {
    if (frame.type == 'clip' && frame.payload != null) {
      final key = accountState.groupKey;
      String content;
      try {
        if (key != null) {
          final ciphertext = base64.decode(frame.payload!);
          final plainBytes = await CryptoService.decrypt(ciphertext, key);
          content = utf8.decode(plainBytes);
        } else {
          content = frame.payload!;
        }
      } catch (_) {
        return; // 解密失败（key 不匹配或帧损坏），静默丢弃
      }
      clipboard.setFromPeer(content, frame.clipId ?? frame.from);
    }
  }

  Future<void> _sendToAll(ClipEvent event) async {
    final body = jsonEncode({
      'clipId': event.clipId,
      'type': 'text',
      'content': event.content,
    });
    for (final peer in registry.onlinePeers) {
      try {
        await _http
            .post(
              peer.clipUri,
              headers: {'Content-Type': 'application/json'},
              body: body,
            )
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    final key = accountState.groupKey;
    final String payload;
    if (key != null) {
      final ciphertext = await CryptoService.encrypt(
          Uint8List.fromList(utf8.encode(event.content)), key);
      payload = base64.encode(ciphertext);
    } else {
      payload = event.content;
    }
    relay?.sendJson(encodeClipFrame(payload));
  }

  Future<void> stop() async {
    _pruneTimer?.cancel();
    await _clipSub?.cancel();
    await _relaySub?.cancel();
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    relay?.dispose();
    _http.close();
  }
}
```

- [ ] **Step 2: 更新 main.dart — 向 SyncOrchestrator 传入 accountState**

在 `app/lib/main.dart` 的 `_initLan()` 中，将 SyncOrchestrator 构造调用改为：

```dart
    final orchestrator = SyncOrchestrator(
      identity: _identity!,
      registry: registry,
      clipboard: clipboard,
      accountState: _accountState!,
      relay: relay,
    );
```

- [ ] **Step 3: 运行 flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze --no-fatal-infos
```

期望：No issues found

- [ ] **Step 4: 运行全部测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test -v 2>&1 | tail -10
```

期望：全部通过

- [ ] **Step 5: Commit**

```bash
git add app/lib/core/sync/sync_orchestrator.dart app/lib/main.dart
git commit -m "feat(sync): AES-GCM encrypt/decrypt in SyncOrchestrator relay path"
```

---

### Task 8: LanState + DevicesScreen + SettingsScreen + home_screen

**Files:**
- Modify: `app/lib/core/sync/lan_state.dart`
- Create: `app/lib/ui/screens/devices_screen.dart`
- Modify: `app/lib/ui/screens/settings_screen.dart`
- Modify: `app/lib/ui/screens/home_screen.dart`

将剩余 UI 修改合并为一个 task，避免中间状态编译失败（SettingsScreen 新增必填参数 `currentDeviceId`，需 home_screen.dart 同步更新）。

- [ ] **Step 1: 添加 LanState.ownDeviceId getter**

在 `app/lib/core/sync/lan_state.dart` 的 `isLoggedIn` getter 后面添加：

```dart
  String get ownDeviceId => orchestrator.identity.id;
```

- [ ] **Step 2: 创建 DevicesScreen**

创建 `app/lib/ui/screens/devices_screen.dart`：

```dart
import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/account/account_service.dart';
import '../../core/account/account_state.dart';

class DevicesScreen extends StatefulWidget {
  final AccountState accountState;
  final AccountService accountService;
  final String currentDeviceId;

  const DevicesScreen({
    super.key,
    required this.accountState,
    required this.accountService,
    required this.currentDeviceId,
  });

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  List<DeviceInfo>? _devices;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = widget.accountState.token;
    if (token == null) return;
    try {
      final devices = await widget.accountService.listDevices(token);
      if (mounted) setState(() { _devices = devices; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _delete(DeviceInfo device) async {
    final token = widget.accountState.token;
    if (token == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除设备'),
        content: Text('确认移除「${device.name}」？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFE11D48)),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.accountService.deleteDevice(token, device.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('删除失败：$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.surface,
        elevation: 0,
        title: Text('设备管理',
            style: cfUI(size: 16, weight: FontWeight.w600, color: t.text)),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: t.text2),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _buildBody(t),
    );
  }

  Widget _buildBody(CfThemeData t) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
          child: Text(_error!, style: cfUI(color: const Color(0xFFE11D48))));
    }
    final devices = _devices ?? [];
    if (devices.isEmpty) {
      return Center(child: Text('暂无设备', style: cfUI(color: t.text3)));
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: devices.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: t.border),
      itemBuilder: (_, i) {
        final d = devices[i];
        final isCurrent = d.id == widget.currentDeviceId;
        return ListTile(
          leading: Icon(_platformIcon(d.platform), color: t.text2),
          title: Row(children: [
            Text(d.name, style: cfUI(color: t.text)),
            if (isCurrent) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: t.accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('本机',
                    style: cfUI(
                        size: 11, weight: FontWeight.w600, color: t.accent)),
              ),
            ],
          ]),
          subtitle: Text(d.platform, style: cfUI(size: 12, color: t.text3)),
          trailing: isCurrent
              ? null
              : IconButton(
                  icon: const Icon(Icons.delete_outline,
                      color: Color(0xFFE11D48)),
                  onPressed: () => _delete(d),
                ),
        );
      },
    );
  }

  IconData _platformIcon(String platform) => switch (platform) {
        'ios' => Icons.phone_iphone,
        'android' => Icons.phone_android,
        'macos' => Icons.laptop_mac,
        'windows' => Icons.desktop_windows,
        'linux' => Icons.computer,
        _ => Icons.devices,
      };
}
```

- [ ] **Step 3: 完整替换 settings_screen.dart**

```dart
import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/account/account_state.dart';
import '../../core/account/account_service.dart';
import '../../core/settings/settings_service.dart';
import 'devices_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AccountState accountState;
  final SettingsService settingsService;
  final String currentDeviceId;

  const SettingsScreen({
    super.key,
    required this.accountState,
    required this.settingsService,
    required this.currentDeviceId,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController();
    _loadUrl();
  }

  Future<void> _loadUrl() async {
    final url = await widget.settingsService.getServerUrl();
    if (mounted) _urlCtrl.text = url;
  }

  Future<void> _saveUrl() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) return;
    setState(() => _saving = true);
    await widget.settingsService.saveServerUrl(url);
    if (mounted) setState(() => _saving = false);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.surface,
        elevation: 0,
        title: Text('设置',
            style: cfUI(size: 16, weight: FontWeight.w600, color: t.text)),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: t.text2),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Server URL',
                style: cfUI(size: 13, weight: FontWeight.w600, color: t.text2)),
            const SizedBox(height: 8),
            TextField(
              controller: _urlCtrl,
              decoration: InputDecoration(
                hintText: 'http://localhost:8080',
                hintStyle: cfUI(color: t.text3),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              style: cfUI(color: t.text),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _saving ? null : _saveUrl,
              style: ElevatedButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(_saving ? '保存中...' : '保存',
                  style: cfUI(
                      size: 14, weight: FontWeight.w600, color: t.onAccent)),
            ),
            const SizedBox(height: 32),
            ListenableBuilder(
              listenable: widget.accountState,
              builder: (_, __) {
                if (widget.accountState.loginState != LoginState.loggedIn) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('管理设备', style: cfUI(color: t.text)),
                      trailing: Icon(Icons.arrow_forward_ios,
                          size: 14, color: t.text3),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DevicesScreen(
                            accountState: widget.accountState,
                            accountService:
                                AccountService(settings: widget.settingsService),
                            currentDeviceId: widget.currentDeviceId,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () async {
                        await widget.accountState.logout();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFE11D48),
                        side: const BorderSide(color: Color(0xFFE11D48)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text('退出登录',
                          style: cfUI(
                              size: 14,
                              weight: FontWeight.w600,
                              color: const Color(0xFFE11D48))),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: 更新 home_screen.dart — 传入 currentDeviceId**

在 `app/lib/ui/screens/home_screen.dart` 中，找到 SettingsScreen 构造调用（约第 104-108 行），将：

```dart
                    builder: (_) => SettingsScreen(
                              accountState: lan.accountState,
                              settingsService: lan.settingsService,
                            ),
```

改为：

```dart
                    builder: (_) => SettingsScreen(
                              accountState: lan.accountState,
                              settingsService: lan.settingsService,
                              currentDeviceId: lan.ownDeviceId,
                            ),
```

- [ ] **Step 5: 运行 flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze --no-fatal-infos
```

期望：No issues found

- [ ] **Step 6: 运行全部测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test -v 2>&1 | tail -15
```

期望：所有测试通过

- [ ] **Step 7: Commit**

```bash
git add app/lib/core/sync/lan_state.dart \
        app/lib/ui/screens/devices_screen.dart \
        app/lib/ui/screens/settings_screen.dart \
        app/lib/ui/screens/home_screen.dart
git commit -m "feat(ui): add DevicesScreen, ownDeviceId getter, 管理设备 entry in SettingsScreen"
```

---

### Task 9: 全面验证

**Files:** 无新改动

- [ ] **Step 1: flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze --no-fatal-infos
```

期望：No issues found

- [ ] **Step 2: 运行全部测试，显示摘要**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test 2>&1 | tail -20
```

期望：所有测试通过，含：
- 6 SettingsService 测试（含新 expiresAt ×2）
- 6 CryptoService 测试
- 3 EscrowService 测试
- 6 AccountService 测试（含新 listDevices/deleteDevice ×2）
- 6 AccountState 测试（含新 groupKey/expired/logout ×3，更新 load() ×1）
- 原有 relay、lan、clipboard 等全部测试

- [ ] **Step 3: 手动检查清单（可选，需要 macOS）**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter run -d macos
```

- [ ] 未登录：侧边栏 gear → SettingsScreen，无「管理设备」按钮，无「退出登录」按钮
- [ ] person icon 有红点；点击 → LoginScreen
- [ ] 登录成功：LoginScreen 关闭；person icon 变 accent 色无红点
- [ ] gear → SettingsScreen：出现「管理设备」列表项 + 「退出登录」按钮
- [ ] 点「管理设备」→ DevicesScreen：当前设备显示「本机」标签，无删除按钮
- [ ] 点「退出登录」→ 返回主屏；relay 断开；person icon 恢复红点
- [ ] 冷启动（Cmd+Q 后重新运行）：token 未过期 → 直接恢复 loggedIn，relay 连接，但 groupKey 为 null（relay 帧以明文发送，符合 MVP 设计）
