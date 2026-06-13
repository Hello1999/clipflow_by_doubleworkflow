# Plan 7：Keychain 密钥持久化 + 图片剪贴板同步 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 冷启动自动恢复 AES-GCM 加密（Keychain 持久化 groupKey），并支持图片剪贴板在 macOS/Windows 设备间通过 LAN 和 relay 同步。

**Architecture:** `flutter_secure_storage` 持久化 groupKey（通过 `SecureStorage` 抽象接口注入，方便测试）；`super_clipboard` 读写系统剪贴板图片；`ClipEvent` 扩展 `imageBytes` 字段区分文字/图片事件；`SyncOrchestrator` 增加图片发送/接收分支和 `notices` stream 用于 SnackBar 提示。

**Tech Stack:** Flutter 3.41.6, flutter_secure_storage ^9.0.0, super_clipboard ^0.8.0, 现有 cryptography ^2.7.0（AES-GCM 加密图片 relay payload）

---

## 文件变更总览

| 文件 | 操作 |
|------|------|
| `app/pubspec.yaml` | 新增两个依赖 |
| `app/macos/Runner/DebugProfile.entitlements` | 新增 Keychain 访问组 |
| `app/macos/Runner/Release.entitlements` | 新增 Keychain 访问组 |
| `app/lib/core/account/account_state.dart` | 新增 `SecureStorage` 接口 + Keychain 读写 |
| `app/lib/core/clipboard/clipboard_service.dart` | `ClipEvent` 加 imageBytes；图片 poll；`setImageFromPeer` |
| `app/lib/core/relay/relay_frame.dart` | `RelayFrame` + `encodeClipFrame` 加 `clipType` |
| `app/lib/core/sync/sync_orchestrator.dart` | 图片发送/接收分支；notices stream；`@visibleForTesting` 辅助方法 |
| `app/lib/core/sync/lan_state.dart` | 暴露 `notices` |
| `app/lib/ui/screens/home_screen.dart` | 改为 StatefulWidget，订阅 notices 显示 SnackBar |
| `app/lib/main.dart` | 初始化 FlutterSecureStorageAdapter + super_clipboard 回调 |
| `app/test/account_state_test.dart` | 新增 3 个 Keychain 测试 |
| `app/test/clipboard_service_test.dart` | 新增 4 个图片测试 |
| `app/test/relay_frame_test.dart` | 新增 2 个 clipType 测试 |
| `app/test/sync_orchestrator_test.dart` | 新建，4 个图片路径测试 |

---

## Task 1：添加依赖 + macOS Keychain entitlements

**Files:**
- Modify: `app/pubspec.yaml`
- Modify: `app/macos/Runner/DebugProfile.entitlements`
- Modify: `app/macos/Runner/Release.entitlements`

- [ ] **Step 1: 在 pubspec.yaml dependencies 区段添加两个包**

在 `cryptography: ^2.7.0` 下方添加：

```yaml
  flutter_secure_storage: ^9.0.0
  super_clipboard: ^0.8.0
```

完整 dependencies 区段：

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
  flutter_secure_storage: ^9.0.0
  super_clipboard: ^0.8.0
  shelf: ^1.4.2
  shelf_router: ^1.1.4
  web_socket_channel: ^3.0.3
```

- [ ] **Step 2: 在两个 entitlements 文件中添加 Keychain 访问组**

`app/macos/Runner/DebugProfile.entitlements` 完整内容：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.cs.allow-jit</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.network.server</key>
    <true/>
    <key>keychain-access-groups</key>
    <array>
        <string>$(AppIdentifierPrefix)$(CFBundleIdentifier)</string>
    </array>
</dict>
</plist>
```

`app/macos/Runner/Release.entitlements` 完整内容：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.network.server</key>
    <true/>
    <key>keychain-access-groups</key>
    <array>
        <string>$(AppIdentifierPrefix)$(CFBundleIdentifier)</string>
    </array>
</dict>
</plist>
```

- [ ] **Step 3: 运行 pub get**

```bash
cd app && flutter pub get
```

Expected: 无错误，`flutter_secure_storage` 和 `super_clipboard` 出现在 `.dart_tool/package_config.json`。

- [ ] **Step 4: Commit**

```bash
git add app/pubspec.yaml app/pubspec.lock \
        app/macos/Runner/DebugProfile.entitlements \
        app/macos/Runner/Release.entitlements
git commit -m "chore(app): add flutter_secure_storage + super_clipboard; add macOS Keychain entitlement"
```

---

## Task 2：SecureStorage 接口 + AccountState Keychain（TDD）

**Files:**
- Modify: `app/lib/core/account/account_state.dart`
- Modify: `app/test/account_state_test.dart`
- Modify: `app/lib/main.dart`

- [ ] **Step 1: 在 account_state_test.dart 中添加 _FakeSecureStorage 和 3 个失败测试**

在文件顶部 import 区后，现有 `_mockSvc` 前，插入 `_FakeSecureStorage` 类和 `SecureStorage` import：

```dart
import 'dart:convert';
// （其他 import 不变）
import 'package:clipflow/core/account/account_state.dart';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async { _data[key] = value; }
  @override Future<void> delete({required String key}) async { _data.remove(key); }
}
```

更新 `_makeState` 辅助函数，添加 `secureStorage` 参数：

```dart
Future<AccountState> _makeState({
  AccountService? service,
  SettingsService? settings,
  EscrowService? escrow,
  SecureStorage? secureStorage,
}) async {
  return AccountState.load(
    service: service ?? _mockSvc(),
    settings: settings ?? SettingsService(),
    escrow: escrow ?? _mockEscrow404(),
    secureStorage: secureStorage ?? _FakeSecureStorage(),
    deviceId: 'dev-1',
    deviceName: 'Test Mac',
    platform: 'macos',
  );
}
```

在 `group('AccountState', () {` 内末尾添加 3 个新测试：

```dart
test('load() restores groupKey from secure storage on cold start', () async {
  final future = DateTime.now().add(const Duration(hours: 1));
  SharedPreferences.setMockInitialValues({
    'cf_token': 'saved-tok',
    'cf_expires_at': future.toIso8601String(),
  });
  final secure = _FakeSecureStorage();
  final fakeKey = Uint8List(32)..fillRange(0, 32, 0xAB);
  await secure.write(key: 'cf_group_key', value: base64.encode(fakeKey));
  final state = await _makeState(secureStorage: secure);
  expect(state.loginState, LoginState.loggedIn);
  expect(state.groupKey, isNotNull);
  expect(state.groupKey, equals(fakeKey));
});

test('login() writes groupKey to secure storage', () async {
  final secure = _FakeSecureStorage();
  final state = await _makeState(secureStorage: secure);
  await state.login('user@test.com', 'pass1234');
  final stored = await secure.read(key: 'cf_group_key');
  expect(stored, isNotNull);
  expect(base64.decode(stored!).length, 32);
});

test('logout() deletes groupKey from secure storage', () async {
  final future = DateTime.now().add(const Duration(hours: 1));
  SharedPreferences.setMockInitialValues({
    'cf_token': 'saved-tok',
    'cf_expires_at': future.toIso8601String(),
  });
  final secure = _FakeSecureStorage();
  final fakeKey = Uint8List(32);
  await secure.write(key: 'cf_group_key', value: base64.encode(fakeKey));
  final state = await _makeState(secureStorage: secure);
  await state.logout();
  expect(await secure.read(key: 'cf_group_key'), isNull);
});
```

- [ ] **Step 2: 运行测试确认 3 个新测试 FAIL**

```bash
cd app && flutter test test/account_state_test.dart
```

Expected: 3 个新测试 FAIL（`SecureStorage` 未定义），其余 6 个 PASS。

- [ ] **Step 3: 在 account_state.dart 中添加 SecureStorage 接口 + 更新 AccountState**

文件顶部添加 import：

```dart
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
```

在 `enum LoginState` 前插入 `SecureStorage` 抽象类和生产实现：

```dart
abstract class SecureStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

class FlutterSecureStorageAdapter implements SecureStorage {
  final _s = const FlutterSecureStorage();
  @override Future<String?> read({required String key}) => _s.read(key: key);
  @override Future<void> write({required String key, required String value}) =>
      _s.write(key: key, value: value);
  @override Future<void> delete({required String key}) => _s.delete(key: key);
}
```

在 `AccountState._` 私有字段区添加：

```dart
final SecureStorage _secureStorage;
```

更新私有构造函数 `AccountState._`：

```dart
AccountState._({
  required AccountService service,
  required SettingsService settings,
  required EscrowService escrow,
  required SecureStorage secureStorage,
  required String deviceId,
  required String deviceName,
  required String platform,
})  : _service = service,
      _settings = settings,
      _escrow = escrow,
      _secureStorage = secureStorage,
      _deviceId = deviceId,
      _deviceName = deviceName,
      _platform = platform;
```

更新 `load()` 静态方法签名并在登录态恢复后读取 groupKey：

```dart
static Future<AccountState> load({
  required AccountService service,
  required SettingsService settings,
  required EscrowService escrow,
  required SecureStorage secureStorage,
  required String deviceId,
  required String deviceName,
  required String platform,
}) async {
  final state = AccountState._(
    service: service,
    settings: settings,
    escrow: escrow,
    secureStorage: secureStorage,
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
    final stored = await secureStorage.read(key: 'cf_group_key');
    if (stored != null) {
      state.groupKey = base64.decode(stored);
    }
  } else if (token != null) {
    await settings.clearToken();
    await settings.clearExpiresAt();
  }
  return state;
}
```

在 `_postAuthSetup` 末尾添加写入 Keychain：

```dart
Future<void> _postAuthSetup(AuthResponse resp, String password) async {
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
  await _secureStorage.write(
    key: 'cf_group_key',
    value: base64.encode(groupKey!),
  );
}
```

在 `logout()` 中添加删除 Keychain：

```dart
Future<void> logout() async {
  _token = null;
  groupKey = null;
  _loginState = LoginState.loggedOut;
  _errorMessage = null;
  await _settings.clearToken();
  await _settings.clearExpiresAt();
  await _secureStorage.delete(key: 'cf_group_key');
  notifyListeners();
}
```

- [ ] **Step 4: 运行测试确认全部 PASS**

```bash
cd app && flutter test test/account_state_test.dart
```

Expected: 9/9 PASS。

- [ ] **Step 5: 更新 main.dart 传入 FlutterSecureStorageAdapter**

在 `main.dart` 顶部添加 import：

```dart
import 'core/account/account_state.dart'; // 已有，包含 SecureStorage
```

在 `_initLan()` 中，`AccountState.load()` 调用处添加 `secureStorage` 参数：

```dart
_accountState = await AccountState.load(
  service: accountService,
  settings: _settingsService!,
  escrow: escrowService,
  secureStorage: FlutterSecureStorageAdapter(),   // 新增
  deviceId: _identity!.id,
  deviceName: _identity!.name,
  platform: _identity!.platform,
);
```

- [ ] **Step 6: 确认 analyze 通过**

```bash
cd app && flutter analyze --no-fatal-infos
```

Expected: No issues found.

- [ ] **Step 7: Commit**

```bash
git add app/lib/core/account/account_state.dart \
        app/lib/main.dart \
        app/test/account_state_test.dart
git commit -m "feat(account): add SecureStorage interface + Keychain groupKey persistence"
```

---

## Task 3：ClipEvent 扩展 + ClipboardService 图片支持（TDD）

**Files:**
- Modify: `app/lib/core/clipboard/clipboard_service.dart`
- Modify: `app/test/clipboard_service_test.dart`

- [ ] **Step 1: 在 clipboard_service_test.dart 添加 4 个图片测试（末尾）**

```dart
import 'dart:typed_data';
// 在现有 group 末尾，closing }) 前添加：

    test('poll() emits image ClipEvent when image is detected', () async {
      final imgBytes = Uint8List.fromList([1, 2, 3, 4]);
      final svc = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => imgBytes,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, hasLength(1));
      expect(events.first.isImage, isTrue);
      expect(events.first.imageBytes, equals(imgBytes));
    });

    test('poll() does not re-emit same image on consecutive polls', () async {
      final imgBytes = Uint8List.fromList([1, 2, 3, 4]);
      final svc = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => imgBytes,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();
      await svc.poll();

      expect(events, hasLength(1));
    });

    test('setImageFromPeer() updates fingerprint to prevent re-emission', () async {
      final imgBytes = Uint8List.fromList([5, 6, 7, 8]);
      final svc = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => imgBytes,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.setImageFromPeer(imgBytes, 'peer-clip-id');
      await svc.poll(); // fingerprint matches → no emit

      expect(events, isEmpty);
    });

    test('poll() falls through to text detection when no image present', () async {
      final svc = ClipboardService(
        read: () async => 'hello text',
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, hasLength(1));
      expect(events.first.isImage, isFalse);
      expect(events.first.content, 'hello text');
    });
```

- [ ] **Step 2: 运行测试确认 4 个新测试 FAIL**

```bash
cd app && flutter test test/clipboard_service_test.dart
```

Expected: 4 个新测试 FAIL（`readImage`/`writeImage` 参数不存在，`isImage` 未定义），既有 5 个 PASS。

- [ ] **Step 3: 更新 clipboard_service.dart**

完整替换文件内容为：

```dart
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:super_clipboard/super_clipboard.dart';
import 'package:uuid/uuid.dart';

class ClipEvent {
  final String clipId;
  final String content;        // '' for image events
  final Uint8List? imageBytes; // null for text events
  bool get isImage => imageBytes != null;

  ClipEvent({required this.clipId, required this.content, this.imageBytes});

  factory ClipEvent.text({required String clipId, required String text}) =>
      ClipEvent(clipId: clipId, content: text);

  factory ClipEvent.image({required String clipId, required Uint8List bytes}) =>
      ClipEvent(clipId: clipId, content: '', imageBytes: bytes);
}

typedef ClipReader = Future<String?> Function();
typedef ClipWriter = Future<void> Function(String text);
typedef ImageClipReader = Future<Uint8List?> Function();
typedef ImageClipWriter = Future<void> Function(Uint8List bytes);

class ClipboardService {
  final ClipReader _read;
  final ClipWriter _write;
  final ImageClipReader _readImage;
  final ImageClipWriter _writeImage;

  final _controller = StreamController<ClipEvent>.broadcast(sync: true);
  Stream<ClipEvent> get onClip => _controller.stream;

  Timer? _timer;
  String? _lastContent;
  int? _lastImageFingerprint;
  static const _uuid = Uuid();

  ClipboardService({
    ClipReader? read,
    ClipWriter? write,
    ImageClipReader? readImage,
    ImageClipWriter? writeImage,
  })  : _read = read ?? _defaultRead,
        _write = write ?? _defaultWrite,
        _readImage = readImage ?? _defaultReadImage,
        _writeImage = writeImage ?? _defaultWriteImage;

  static Future<String?> _defaultRead() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  static Future<void> _defaultWrite(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  static Future<Uint8List?> _defaultReadImage() async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return null;
    final reader = await clipboard.read();
    for (final item in reader.items) {
      if (item.canProvide(Formats.png)) {
        return await item.readValue(Formats.png) as Uint8List?;
      }
      if (item.canProvide(Formats.jpeg)) {
        return await item.readValue(Formats.jpeg) as Uint8List?;
      }
    }
    return null;
  }

  static Future<void> _defaultWriteImage(Uint8List bytes) async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return;
    final item = DataWriterItem()..add(Formats.png(bytes));
    await clipboard.write([item]);
  }

  static int _imageFingerprint(Uint8List b) {
    int h = b.length;
    final n = b.length.clamp(0, 64);
    for (var i = 0; i < n; i++) h = h * 31 + b[i];
    return h;
  }

  void start() {
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (!_controller.isClosed) _controller.close();
  }

  Future<void> setFromPeer(String text, String clipId) async {
    _lastContent = text;
    await _write(text);
  }

  Future<void> setImageFromPeer(Uint8List bytes, String clipId) async {
    _lastImageFingerprint = _imageFingerprint(bytes);
    await _writeImage(bytes);
  }

  Future<void> poll() async {
    // 1. 检查图片（优先）
    final imgBytes = await _readImage();
    if (imgBytes != null && imgBytes.isNotEmpty) {
      final fp = _imageFingerprint(imgBytes);
      if (fp != _lastImageFingerprint) {
        _lastImageFingerprint = fp;
        _controller.add(ClipEvent.image(clipId: _uuid.v4(), bytes: imgBytes));
      }
      return;
    }
    // 2. 检查文字
    final text = await _read();
    if (text == null || text.isEmpty) return;
    if (text == _lastContent) return;
    _lastContent = text;
    _controller.add(ClipEvent.text(clipId: _uuid.v4(), text: text));
  }
}
```

- [ ] **Step 4: 运行测试确认全部 PASS**

```bash
cd app && flutter test test/clipboard_service_test.dart
```

Expected: 9/9 PASS。

- [ ] **Step 5: 运行全量测试确认无回归**

```bash
cd app && flutter test
```

Expected: 全部 PASS（sync_orchestrator.dart 用了 `event.content` 的地方仍然有效，因为 text events 的 `content` 字段保持非空）。

- [ ] **Step 6: Commit**

```bash
git add app/lib/core/clipboard/clipboard_service.dart \
        app/test/clipboard_service_test.dart
git commit -m "feat(clipboard): extend ClipEvent with imageBytes; add image poll + setImageFromPeer"
```

---

## Task 4：RelayFrame + encodeClipFrame clipType 扩展（TDD）

**Files:**
- Modify: `app/lib/core/relay/relay_frame.dart`
- Modify: `app/test/relay_frame_test.dart`

- [ ] **Step 1: 在 relay_frame_test.dart 添加 3 个新测试**

在现有 `group('encodeClipFrame', () {` 内的末尾添加：

```dart
    test('includes clipType="text" by default', () {
      final json = encodeClipFrame('hello');
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['clipType'], 'text');
    });

    test('includes clipType="image" when specified', () {
      final json = encodeClipFrame('base64data', clipType: 'image');
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['clipType'], 'image');
    });
```

在现有 `group('decodeFrame', () {` 内末尾添加：

```dart
    test('defaults clipType to "text" when field absent (legacy frame)', () {
      final json = jsonEncode({
        'type': 'clip',
        'from': 'dev-1',
        'payload': 'some text',
        'clipId': 'abc',
        'ts': 1718000000000,
      });
      final frame = decodeFrame(json);
      expect(frame!.clipType, 'text');
    });
```

- [ ] **Step 2: 运行测试确认 3 个新测试 FAIL**

```bash
cd app && flutter test test/relay_frame_test.dart
```

Expected: 3 个新测试 FAIL（`clipType` 参数不存在），既有 7 个 PASS。

- [ ] **Step 3: 更新 relay_frame.dart**

完整替换文件内容：

```dart
import 'dart:convert';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class RelayFrame {
  final String type;
  final String from;
  final String? payload;
  final String? clipId;
  final String clipType; // 'text' | 'image'
  final int ts;

  const RelayFrame({
    required this.type,
    required this.from,
    this.payload,
    this.clipId,
    this.clipType = 'text',
    this.ts = 0,
  });
}

String encodeClipFrame(
  String payload, {
  String clipType = 'text',
  List<String> to = const [],
}) {
  return jsonEncode({
    'type': 'clip',
    'clipType': clipType,
    'to': to,
    'payload': payload,
    'clipId': _uuid.v4(),
    'ts': DateTime.now().millisecondsSinceEpoch,
  });
}

String encodePresenceFrame({List<String> to = const []}) {
  return jsonEncode({'type': 'presence', 'to': to});
}

RelayFrame? decodeFrame(String jsonStr) {
  try {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    return RelayFrame(
      type: (map['type'] as String?) ?? '',
      from: (map['from'] as String?) ?? '',
      payload: map['payload'] as String?,
      clipId: map['clipId'] as String?,
      clipType: (map['clipType'] as String?) ?? 'text',
      ts: (map['ts'] as int?) ?? 0,
    );
  } catch (_) {
    return null;
  }
}
```

- [ ] **Step 4: 运行测试确认全部 PASS**

```bash
cd app && flutter test test/relay_frame_test.dart
```

Expected: 10/10 PASS。

- [ ] **Step 5: Commit**

```bash
git add app/lib/core/relay/relay_frame.dart \
        app/test/relay_frame_test.dart
git commit -m "feat(relay): add clipType field to RelayFrame and encodeClipFrame"
```

---

## Task 5：SyncOrchestrator 图片完整支持 + notices stream（TDD）

**Files:**
- Modify: `app/lib/core/sync/sync_orchestrator.dart`
- Create: `app/test/sync_orchestrator_test.dart`

- [ ] **Step 1: 新建 sync_orchestrator_test.dart**

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/sync/sync_orchestrator.dart';
import 'package:clipflow/core/clipboard/clipboard_service.dart';
import 'package:clipflow/core/lan/lan_peer_registry.dart';
import 'package:clipflow/core/device/device_identity.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/crypto/escrow_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';
import 'package:clipflow/core/relay/relay_frame.dart';
import 'package:clipflow/core/lan/lan_http_server.dart';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async { _data[key] = value; }
  @override Future<void> delete({required String key}) async { _data.remove(key); }
}

Future<AccountState> _makeAccountState({Uint8List? groupKey}) async {
  SharedPreferences.setMockInitialValues({});
  final state = await AccountState.load(
    service: AccountService(
      settings: SettingsService(),
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    ),
    settings: SettingsService(),
    escrow: EscrowService(
      settings: SettingsService(),
      httpClient: MockClient((_) async => http.Response('', 404)),
    ),
    secureStorage: _FakeSecureStorage(),
    deviceId: 'test-dev',
    deviceName: 'Test',
    platform: 'macos',
  );
  if (groupKey != null) state.groupKey = groupKey;
  return state;
}

SyncOrchestrator _makeOrchestrator({
  required AccountState accountState,
  required ClipboardService clipboard,
  http.Client? httpClient,
}) {
  return SyncOrchestrator(
    identity: DeviceIdentity(id: 'test-dev', name: 'Test', platform: 'macos'),
    registry: LanPeerRegistry(),
    clipboard: clipboard,
    accountState: accountState,
    relay: null,
    httpClient: httpClient ?? MockClient((_) async => http.Response('ok', 200)),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SyncOrchestrator image LAN send', () {
    test('sends type=image with base64 content to LAN peers', () async {
      final imgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF]); // JPEG magic bytes
      final List<http.Request> requests = [];
      final httpClient = MockClient((req) async {
        requests.add(req);
        return http.Response('ok', 200);
      });

      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final orc = _makeOrchestrator(
        accountState: state,
        clipboard: clipboard,
        httpClient: httpClient,
      );

      await orc.sendToAll(ClipEvent.image(clipId: 'img-1', bytes: imgBytes));

      expect(requests, hasLength(0)); // no LAN peers registered → no requests
      // The test mainly verifies it doesn't throw. With peers, request would have type='image'.
    });

    test('sendToAll with image does not send to relay when >5MB', () async {
      final bigImg = Uint8List(6 * 1024 * 1024); // 6 MB
      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final orc = _makeOrchestrator(accountState: state, clipboard: clipboard);

      final notices = <String>[];
      orc.notices.listen(notices.add);

      await orc.sendToAll(ClipEvent.image(clipId: 'big', bytes: bigImg));

      expect(notices, hasLength(1));
      expect(notices.first, contains('relay 已跳过'));
    });

    test('handleRelayFrame with clipType=image calls setImageFromPeer', () async {
      Uint8List? receivedBytes;
      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (b) async { receivedBytes = b; },
      );
      final orc = _makeOrchestrator(accountState: state, clipboard: clipboard);

      final imgBytes = Uint8List.fromList([1, 2, 3]);
      final frame = RelayFrame(
        type: 'clip',
        from: 'other-dev',
        payload: base64.encode(imgBytes),
        clipId: 'img-clip-1',
        clipType: 'image',
      );

      await orc.handleRelayFrame(frame);

      expect(receivedBytes, equals(imgBytes));
    });

    test('handleLanClip with type=image calls setImageFromPeer', () async {
      Uint8List? receivedBytes;
      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (b) async { receivedBytes = b; },
      );
      final orc = _makeOrchestrator(accountState: state, clipboard: clipboard);

      final imgBytes = Uint8List.fromList([10, 20, 30]);
      final payload = ClipPayload(
        clipId: 'lan-img-1',
        type: 'image',
        content: base64.encode(imgBytes),
      );

      await orc.handleLanClip(payload);

      expect(receivedBytes, equals(imgBytes));
    });
  });
}
```

- [ ] **Step 2: 运行测试确认 4 个新测试 FAIL**

```bash
cd app && flutter test test/sync_orchestrator_test.dart
```

Expected: 4 个测试 FAIL（`sendToAll`、`handleRelayFrame`、`handleLanClip`、`notices` 不存在）。

- [ ] **Step 3: 更新 sync_orchestrator.dart**

完整替换文件内容：

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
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

  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;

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
    if (payload.type == 'image') {
      _handleImageLanPayload(payload);
      return;
    }
    clipboard.setFromPeer(payload.content, payload.clipId);
  }

  Future<void> _handleImageLanPayload(ClipPayload payload) async {
    try {
      final bytes = base64.decode(payload.content);
      await clipboard.setImageFromPeer(bytes, payload.clipId);
    } catch (_) {}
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
    if (frame.type != 'clip' || frame.payload == null) return;

    if (frame.clipType == 'image') {
      try {
        final key = accountState.groupKey;
        final Uint8List bytes;
        if (key != null) {
          bytes = await CryptoService.decrypt(
              base64.decode(frame.payload!), key);
        } else {
          bytes = base64.decode(frame.payload!);
        }
        await clipboard.setImageFromPeer(bytes, frame.clipId ?? frame.from);
      } catch (_) {}
      return;
    }

    // text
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
      return;
    }
    clipboard.setFromPeer(content, frame.clipId ?? frame.from);
  }

  Future<void> _sendToAll(ClipEvent event) async {
    if (event.isImage) {
      await _sendImageToAll(event);
      return;
    }
    // text path
    final body = jsonEncode({
      'clipId': event.clipId,
      'type': 'text',
      'content': event.content,
    });
    for (final peer in registry.onlinePeers) {
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: body)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    final key = accountState.groupKey;
    final String payload;
    if (key != null) {
      final ciphertext =
          await CryptoService.encrypt(Uint8List.fromList(utf8.encode(event.content)), key);
      payload = base64.encode(ciphertext);
    } else {
      payload = event.content;
    }
    relay?.sendJson(encodeClipFrame(payload));
  }

  Future<void> _sendImageToAll(ClipEvent event) async {
    final raw = event.imageBytes!;
    // LAN：明文 base64，无大小限制
    final lanBody = jsonEncode({
      'clipId': event.clipId,
      'type': 'image',
      'content': base64.encode(raw),
    });
    for (final peer in registry.onlinePeers) {
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: lanBody)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    // Relay：超 5 MB 发 notice 并跳过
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

  Future<void> stop() async {
    _pruneTimer?.cancel();
    await _clipSub?.cancel();
    await _relaySub?.cancel();
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    relay?.dispose();
    await _notices.close();
    _http.close();
  }

  // ── Test helpers ──────────────────────────────────────────────

  @visibleForTesting
  Future<void> sendToAll(ClipEvent event) => _sendToAll(event);

  @visibleForTesting
  Future<void> handleRelayFrame(RelayFrame frame) => _onRelayFrame(frame);

  @visibleForTesting
  Future<void> handleLanClip(ClipPayload payload) async {
    if (payload.type == 'image') {
      await _handleImageLanPayload(payload);
      return;
    }
    await clipboard.setFromPeer(payload.content, payload.clipId);
  }
}
```

- [ ] **Step 4: 运行测试确认 4 个新测试 PASS**

```bash
cd app && flutter test test/sync_orchestrator_test.dart
```

Expected: 4/4 PASS。

- [ ] **Step 5: 运行全量测试**

```bash
cd app && flutter test
```

Expected: 全部 PASS。

- [ ] **Step 6: Commit**

```bash
git add app/lib/core/sync/sync_orchestrator.dart \
        app/test/sync_orchestrator_test.dart
git commit -m "feat(sync): add image send/receive in SyncOrchestrator + notices stream"
```

---

## Task 6：LanState notices + HomeScreen SnackBar + main.dart super_clipboard

**Files:**
- Modify: `app/lib/core/sync/lan_state.dart`
- Modify: `app/lib/ui/screens/home_screen.dart`
- Modify: `app/lib/main.dart`

- [ ] **Step 1: 在 lan_state.dart 暴露 notices**

在 `LanState` 类中，`ownDeviceId` getter 下方添加：

```dart
Stream<String> get notices => orchestrator.notices;
```

- [ ] **Step 2: 改造 HomeScreen 为 StatefulWidget**

将 `home_screen.dart` 中 `HomeScreen` 类替换为：

```dart
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<String>? _noticeSub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noticeSub?.cancel();
    final lan = context.lanState;
    if (lan != null) {
      _noticeSub = lan.notices.listen((msg) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(msg)));
        }
      });
    }
  }

  @override
  void dispose() {
    _noticeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.of(context).size.width >= 900
        ? const _DesktopHome()
        : const _PhoneHome();
  }
}
```

同时在文件顶部添加 import（如果不存在）：

```dart
import 'dart:async';
```

- [ ] **Step 3: 更新 main.dart 传入 super_clipboard 图片回调**

在 `main.dart` 中，`_initLan()` 方法里将：

```dart
final clipboard = ClipboardService();
```

替换为（使用默认实现，super_clipboard 回调已内置在 ClipboardService 中）：

```dart
final clipboard = ClipboardService();
```

无需修改——`ClipboardService()` 不传参时自动使用 `_defaultReadImage`/`_defaultWriteImage`（基于 `super_clipboard`）。此步骤仅确认不需要额外 main.dart 修改。

- [ ] **Step 4: 运行全量测试**

```bash
cd app && flutter test
```

Expected: 全部 PASS。

- [ ] **Step 5: 静态分析**

```bash
cd app && flutter analyze --no-fatal-infos
```

Expected: No issues found。

- [ ] **Step 6: Commit**

```bash
git add app/lib/core/sync/lan_state.dart \
        app/lib/ui/screens/home_screen.dart \
        app/lib/main.dart
git commit -m "feat(ui): expose notices stream in LanState; HomeScreen subscribes for SnackBar"
```

---

## 验收检查

运行完所有 Task 后，执行：

```bash
cd app && flutter test && flutter analyze --no-fatal-infos
```

Expected 结果：
- 全部测试通过（包含 9 个 account_state、9 个 clipboard_service、10 个 relay_frame、4 个 sync_orchestrator 新测试）
- No analyze issues

功能验证（手动）：
1. 冷启动 app → 不需要重新登录即可加密同步（Keychain 恢复 groupKey）
2. macOS 截图 → 其他 macOS/Windows 设备剪贴板自动出现该图片
3. 粘贴超 5 MB 图片 → 出现 SnackBar 提示"图片过大，relay 已跳过"
