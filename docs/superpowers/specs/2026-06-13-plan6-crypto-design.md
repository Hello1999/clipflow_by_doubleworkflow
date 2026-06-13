# ClipFlow — Plan 6 设计：AES-GCM 加密 + Token 过期 + 设备管理

**日期：** 2026-06-13  
**范围：** relay 路径 AES-GCM 端对端加密、token 过期被动检测、设备管理 UI

---

## 决策摘要

| 问题 | 决策 |
|------|------|
| 加密 passphrase | 账号密码（登录时自动派生，无需额外输入） |
| 加密范围 | 仅 relay 路径；LAN 直连保持明文 |
| group key 分发 | 服务端 escrow（已有 `/api/v1/escrow/group-key`） |
| token 过期处理 | 启动时检测 `expiresAt`，过期自动退出 → 红点引导重新登录 |
| 设备管理 UI | 独立 DevicesScreen，从 SettingsScreen 进入 |
| 架构 | 加密逻辑在 `CryptoService` + `EscrowService`，SyncOrchestrator 调用 |

---

## 整体架构

### 新增文件

```
app/lib/core/crypto/
├── crypto_service.dart    -- PBKDF2 派生 KEK + AES-GCM 加解密（纯函数）
└── escrow_service.dart    -- HTTP GET/PUT /api/v1/escrow/group-key

app/lib/ui/screens/
└── devices_screen.dart    -- 设备列表 + 删除
```

### 修改文件

```
app/lib/core/account/account_service.dart   -- 新增 listDevices() / deleteDevice()
app/lib/core/account/account_state.dart     -- 登录后拉取 escrow；load() 检查 expiresAt
app/lib/core/settings/settings_service.dart -- 新增 saveExpiresAt() / getExpiresAt()
app/lib/core/sync/sync_orchestrator.dart    -- 发送加密，接收解密
app/lib/ui/screens/settings_screen.dart    -- 加「管理设备」入口按钮
```

### 数据流

```
login(email, password)
  → POST /auth/login → {token, expiresAt}
  → settings.saveToken(token) + settings.saveExpiresAt(expiresAt)
  → GET /escrow/group-key
      命中 → PBKDF2(password, salt) → KEK → AES-GCM decrypt → groupKey（内存）
      404  → randomBytes(32) → groupKey → AES-GCM encrypt → PUT /escrow/group-key
  → AccountState.groupKey = groupKey
  → main.dart._onAccountChanged() 重建 RelayClient（已有逻辑）

发送 clip（relay 路径）：
  SyncOrchestrator._sendToAll()
  → encrypted = CryptoService.encrypt(utf8.encode(content), groupKey)
  → relay?.sendJson(encodeClipFrame(base64.encode(encrypted)))

收到 relay 帧：
  SyncOrchestrator._onRelayFrame()
  → raw = base64.decode(frame.payload!)
  → content = utf8.decode(CryptoService.decrypt(raw, groupKey))
  → clipboard.setFromPeer(content, clipId)

应用启动（AccountState.load()）：
  → 读取 cf_expires_at
  → 若已过期 → clearToken() + loginState = loggedOut（relay 不连接）
  → 若未过期 → 正常恢复 loggedIn + 拉取 escrow 恢复 groupKey
```

---

## Section 1：CryptoService

纯函数，无状态，所有方法为 static。

```dart
// 密钥派生：PBKDF2-HMAC-SHA256，100000 iterations，输出 256-bit KEK
static Future<Uint8List> deriveKey(String password, Uint8List salt);

// AES-256-GCM 加密：随机 12-byte nonce，输出 [12B nonce | ciphertext+16B tag]
static Uint8List encrypt(Uint8List plaintext, Uint8List key);

// AES-256-GCM 解密：从密文提取 nonce，验证 tag，失败抛出异常
static Uint8List decrypt(Uint8List ciphertext, Uint8List key);

// 生成密码学安全随机字节
static Uint8List randomBytes(int length);
```

**依赖包：** `cryptography: ^2.7.0`（已有 AES-GCM + PBKDF2 实现，纯 Dart）

---

## Section 2：EscrowService

```dart
class EscrowService {
  final SettingsService _settings;
  final http.Client _http;

  // 拉取 group key；返回 null 表示尚未设置（首次登录）
  Future<Uint8List?> fetchGroupKey(String token, String password) async {
    // GET /api/v1/escrow/group-key
    // 404 → return null
    // 200 → {ciphertext: base64, salt: base64}
    //        KEK = await CryptoService.deriveKey(password, base64decode(salt))
    //        return CryptoService.decrypt(base64decode(ciphertext), KEK)
  }

  // 上传 group key（首次登录或重置）
  Future<void> pushGroupKey(String token, Uint8List groupKey, String password) async {
    // salt = CryptoService.randomBytes(16)
    // KEK = await CryptoService.deriveKey(password, salt)
    // ciphertext = CryptoService.encrypt(groupKey, KEK)
    // PUT /api/v1/escrow/group-key {ciphertext: base64, salt: base64}
  }
}
```

---

## Section 3：AccountState 变化

### 新增字段

```dart
Uint8List? groupKey;          // 内存，logout 时置 null
String? _password;            // 内存临时保留，用于 escrow 派生，不持久化
final EscrowService _escrow;
```

### login() / register() 新增步骤

```dart
// 认证成功后：
await settings.saveExpiresAt(resp.expiresAt);
_password = password;  // 临时留存用于 escrow
final key = await _escrow.fetchGroupKey(resp.token, password);
if (key != null) {
  groupKey = key;
} else {
  groupKey = CryptoService.randomBytes(32);
  await _escrow.pushGroupKey(resp.token, groupKey!, password);
}
_password = null;  // 清除
```

### load() 新增 token 过期检测

```dart
static Future<AccountState> load({...}) async {
  final token = await settings.getToken();
  final expiresAt = await settings.getExpiresAt();
  if (token != null && expiresAt != null && expiresAt.isAfter(DateTime.now())) {
    state._token = token;
    state._loginState = LoginState.loggedIn;
    // 恢复 groupKey：需要 password，但冷启动没有 password
    // → groupKey 保持 null，relay 连接但发送时跳过加密
    // → 用户下次发送 clip 时 groupKey 为 null，relay 帧不加密（降级）
    // → 用户主动 logout + 重新 login 可恢复加密
  } else if (token != null) {
    // token 存在但已过期
    await settings.clearToken();
    await settings.clearExpiresAt();
  }
  return state;
}
```

> **设计决策：冷启动不恢复 groupKey。** PBKDF2 需要明文密码，密码不持久化（安全考虑）。冷启动恢复登录态后，groupKey = null，relay 发送时跳过加密（内容以明文发出）。用户若需完整加密，logout 再 login 即可恢复。这是 MVP 可接受的 trade-off，Plan 7 可引入密钥安全存储（Keychain）。

### logout() 新增

```dart
groupKey = null;
```

---

## Section 4：SyncOrchestrator 变化

构造函数新增 `AccountState accountState` 参数（只读 `groupKey`）。

```dart
// _sendToAll() relay 路径：
final key = accountState.groupKey;
final payload = key != null
    ? base64.encode(CryptoService.encrypt(utf8.encode(event.content), key))
    : event.content;
relay?.sendJson(encodeClipFrame(payload));

// _onRelayFrame()：
void _onRelayFrame(RelayFrame frame) {
  if (frame.type == 'clip' && frame.payload != null) {
    final key = accountState.groupKey;
    String content;
    try {
      content = key != null
          ? utf8.decode(CryptoService.decrypt(base64.decode(frame.payload!), key))
          : frame.payload!;
    } catch (_) {
      return; // 解密失败（key 不匹配或帧损坏）静默丢弃
    }
    clipboard.setFromPeer(content, frame.clipId ?? frame.from);
  }
}
```

---

## Section 5：SettingsService 新增

```dart
static const _keyExpiresAt = 'cf_expires_at';

Future<DateTime?> getExpiresAt() async {
  final s = prefs.getString(_keyExpiresAt);
  return s != null ? DateTime.parse(s) : null;
}

Future<void> saveExpiresAt(DateTime dt) async {
  await prefs.setString(_keyExpiresAt, dt.toIso8601String());
}

Future<void> clearExpiresAt() async {
  await prefs.remove(_keyExpiresAt);
}
```

---

## Section 6：AccountService 新增

```dart
// GET /api/v1/devices （需要 Bearer token）
Future<List<DeviceInfo>> listDevices(String token);

// DELETE /api/v1/devices/{deviceId}
Future<void> deleteDevice(String token, String deviceId);
```

```dart
class DeviceInfo {
  final String id;
  final String name;
  final String platform;
  final DateTime registeredAt;

  factory DeviceInfo.fromJson(Map<String, dynamic> map) { ... }
}
```

---

## Section 7：DevicesScreen

```dart
class DevicesScreen extends StatefulWidget {
  final AccountState accountState;
  final AccountService accountService;
  final String currentDeviceId;
}
```

- 进入时调用 `accountService.listDevices(token)` 加载列表
- 每行显示：设备图标（按 platform）、设备名、platform 标签
- 当前设备：显示「(本机)」标签，无删除按钮
- 其他设备：删除按钮，点击 → confirm dialog → `deleteDevice()` → 刷新列表
- 加载中显示 `CircularProgressIndicator`
- 错误显示 SnackBar

---

## Section 8：SettingsScreen 改动

在「退出登录」按钮上方新增：

```dart
ListTile(
  title: Text('管理设备', style: cfUI(color: t.text)),
  trailing: Icon(Icons.arrow_forward_ios, size: 14, color: t.text3),
  onTap: () => Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => DevicesScreen(
      accountState: widget.accountState,
      accountService: AccountService(settings: widget.settingsService),
      currentDeviceId: ...,  // 从 DeviceIdentity 获取，需通过参数传入
    ),
  )),
)
```

`SettingsScreen` 新增 `String currentDeviceId` 参数，调用方（home_screen.dart）传入 `lan.accountState` 对应的 identity.id。

> **注：** `currentDeviceId` 通过 `LanState` 暴露，或由 home_screen 从 InheritedLan 读取。LanState 新增 `String get ownDeviceId => orchestrator.identity.id`。

---

## 测试覆盖

| 文件 | 测试数 | 要点 |
|------|--------|------|
| `crypto_service_test.dart` | 5 | encrypt→decrypt round-trip、decrypt 错误 key 抛异常、nonce 每次不同、randomBytes 长度 |
| `escrow_service_test.dart` | 3 | fetchGroupKey 200、fetchGroupKey 404→null、pushGroupKey 成功 |
| `account_state_test.dart` | 新增 3 | login 后 groupKey 非空、load() 过期 token → loggedOut、logout 清空 groupKey |
| `account_service_test.dart` | 新增 2 | listDevices 200、deleteDevice 204 |
| `settings_service_test.dart` | 新增 2 | saveExpiresAt/getExpiresAt round-trip、clearExpiresAt |

---

## 范围外（明确推迟）

- groupKey 安全持久化（Keychain）→ Plan 7（冷启动可恢复加密）
- LAN 路径加密 → Plan 7
- 多 group key 轮换（key rotation）→ Plan 7
- 图片/文件 relay → Plan 7
