# Plan 9: LAN 配对流程 Design Spec

**目标：** 两台 ClipFlow 设备在同一 LAN 必须完成显式配对才能互同步剪贴板。配对使用 X25519 ECDH 推导 per-peer 共享密钥，LAN 剪贴板消息改为 AES-256-GCM 加密，relay 路径不变（继续用 groupKey）。Emoji 确认步骤可跳过。

---

## 1. 架构

### 新增文件

| 文件 | 职责 |
|---|---|
| `app/lib/core/pairing/pairing_models.dart` | `PairRequest` / `PairedDevice` 数据类 |
| `app/lib/core/pairing/pairing_key_store.dart` | 本机 X25519 keypair（Keychain）+ 已配对设备表（shared_prefs） |
| `app/lib/core/pairing/pairing_service.dart` | 握手逻辑：发起/接受/拒绝、ECDH 推导、emoji 派生 |
| `app/lib/core/pairing/pairing_state.dart` | ChangeNotifier：`pendingRequests` + `pairedDevices` |
| `app/test/pairing_key_store_test.dart` | 单元测试：keypair 持久化、pairedDevices CRUD |
| `app/test/pairing_service_test.dart` | 单元测试：ECDH 推导、emoji 派生、握手逻辑 |

### 修改文件

| 文件 | 变更 |
|---|---|
| `app/lib/core/lan/lan_http_server.dart` | 新增 `POST /pair-request` / `/pair-accept` / `/pair-reject` |
| `app/lib/core/lan/lan_peer.dart` | `ClipPayload` 加 `fromDeviceId` + `encrypted` 字段 |
| `app/lib/core/sync/sync_orchestrator.dart` | `_sendToAll` 只发已配对 peer，per-peer AES 加密；接收侧验证并解密 |
| `app/lib/core/sync/lan_state.dart` | 暴露 `pairingState`；`LanState` 构造接收 `PairingKeyStore` |
| `app/lib/main.dart` | 初始化 `PairingKeyStore`，传入 `SyncOrchestrator` |
| `app/lib/ui/screens/home_screen.dart` | 设备 tab 加「配对」按钮；收到请求时弹 `IncomingPairDialog` |

---

## 2. 数据模型

### `pairing_models.dart`

```dart
class PairRequest {
  final String deviceId;
  final String name;
  final String platform;
  final String ip;
  final int httpPort;
  final String pubkeyBase64; // X25519 public key, base64
}

class PairedDevice {
  final String deviceId;
  final String name;
  final String platform;
  final DateTime pairedAt;
  // shared secret stored separately in Keychain keyed by deviceId
}
```

### 扩展后的 `ClipPayload`（`lan_http_server.dart`）

```dart
class ClipPayload {
  final String clipId;
  final String type;       // 'text' | 'image'
  final String content;    // 明文文本 / base64图片 / base64密文
  final String? fromDeviceId;
  final bool encrypted;    // true → content 是 base64(nonce‖ciphertext)
}
```

---

## 3. `PairingKeyStore`

### 职责

- **本机 keypair**：首次调用 `init()` 时，若 Keychain 无私钥则生成 X25519 keypair，将私钥 base64 存入 `flutter_secure_storage`（key: `"cf_x25519_private_key"`），公钥可从私钥重新推导。
- **已配对设备表**：JSON 列表存入 `shared_preferences`（key: `"cf_paired_devices"`），每条 `PairedDevice` 序列化后存储。
- **per-peer 共享密钥**：每个配对的共享密钥存入 Keychain（key: `"cf_peer_secret_<deviceId>"`，base64）。

### 公开接口

```dart
class PairingKeyStore {
  Future<void> init();
  SimpleKeyPair get ownKeyPair;           // X25519 keypair，已加载
  String get ownPublicKeyBase64;
  bool isPaired(String deviceId);
  List<PairedDevice> get pairedDevices;
  Future<void> savePairedDevice(PairedDevice device, SecretKey sharedSecret);
  Future<SecretKey?> getSharedSecret(String deviceId);
  Future<void> removePairedDevice(String deviceId);
}
```

---

## 4. `PairingService`

### 职责

ECDH 握手逻辑、emoji 派生、HTTP 调用。不持有状态，结果通过回调通知 `PairingState`。

### 公开接口

```dart
class PairingService {
  PairingService({required PairingKeyStore keyStore, required http.Client httpClient});

  // 主动发起配对请求
  Future<void> requestPairing(LanPeer peer);

  // 接受传入的配对请求（B 方调用）
  Future<void> acceptPairing(PairRequest request);

  // 拒绝传入的配对请求
  Future<void> rejectPairing(PairRequest request);

  // 处理对方发来的 pair-accept（A 方调用）
  Future<void> onPairAccepted(String deviceId, String pubkeyBase64,
      {required String senderName, required String senderPlatform});

  // 静态辅助：从共享密钥字节派生 4 个 emoji
  static List<String> deriveEmoji(List<int> sharedSecretBytes);
}
```

### Emoji 派生算法

```
SHA-256(sharedSecretBytes) → digest[0..7]
分为 4 组各 2 字节 → 每组 as uint16 % 64 → 取 EMOJI_TABLE[index]
```

`EMOJI_TABLE`：64 个视觉上易区分的 emoji，硬编码为常量列表。

### ECDH 推导

```dart
final algorithm = X25519();
final remotePublicKey = SimplePublicKey(base64.decode(pubkeyBase64), type: KeyPairType.x25519);
final sharedSecret = await algorithm.sharedSecretKey(
  keyPair: keyStore.ownKeyPair,
  remotePublicKey: remotePublicKey,
);
```

---

## 5. `PairingState`（ChangeNotifier）

```dart
class PairingState extends ChangeNotifier {
  final List<PairRequest> pendingRequests;  // 等待用户决定的传入请求
  final List<PairedDevice> pairedDevices;  // 所有已完成配对的设备

  // 内部：由 SyncOrchestrator 调用
  void addPendingRequest(PairRequest req);
  void removePendingRequest(String deviceId);
  void addPairedDevice(PairedDevice device);
  void removePairedDevice(String deviceId);
}
```

---

## 6. LAN HTTP 端点（新增到 `LanHttpServer`）

### `POST /pair-request`

Body（JSON）：
```json
{
  "deviceId": "uuid-A",
  "name": "MacBook Pro",
  "platform": "macos",
  "ip": "192.168.1.5",
  "httpPort": 47778,
  "pubkeyBase64": "base64..."
}
```
回调：`onPairRequest(PairRequest request)` → `PairingState.addPendingRequest`。
响应：`202 Accepted`（立即返回，用户决定异步通知）。

### `POST /pair-accept`

Body（JSON）：
```json
{
  "deviceId": "uuid-B",
  "name": "iPhone 15",
  "platform": "ios",
  "pubkeyBase64": "base64..."
}
```
回调：`onPairAccepted(deviceId, pubkeyBase64, name, platform)` → `PairingService.onPairAccepted`。
响应：`200 OK`。

### `POST /pair-reject`

Body（JSON）：`{"deviceId": "uuid-B"}`
回调：`onPairRejected(deviceId)` → `PairingState.removePendingRequest` + UI 提示。
响应：`200 OK`。

---

## 7. LAN 剪贴板加密变更

### 发送侧（`SyncOrchestrator._sendToAll`）

```
for peer in registry.onlinePeers:
  if not pairingKeyStore.isPaired(peer.deviceId): skip
  sharedSecret = pairingKeyStore.getSharedSecret(peer.deviceId)
  ciphertext = AES-256-GCM encrypt(plaintext, sharedSecret)
  send {clipId, type, fromDeviceId: own.id, encrypted: true, content: base64(ciphertext)}
```

### 接收侧（`SyncOrchestrator._onLanClipReceived`）

```
if payload.encrypted:
  if payload.fromDeviceId == null: drop
  sharedSecret = pairingKeyStore.getSharedSecret(payload.fromDeviceId)
  if sharedSecret == null: drop  // 未配对设备
  plaintext = AES-256-GCM decrypt(base64.decode(payload.content), sharedSecret)
else:
  drop  // 不再接受明文 LAN clip
```

`CryptoService.encrypt` / `decrypt` 已存在（Plan 6），直接复用。

---

## 8. UI

### 设备 Tab（`_DevicesTabContent`）

- **已配对**：绿色配对图标 + 在线/离线状态
- **已发现未配对**（仅显示在 registry 但不在 pairedDevices 里的）：灰色 + 设备名 + GhostButton「配对」
- 点击「配对」→ 调 `PairingService.requestPairing` → 按钮变 loading（15 秒超时后恢复）

### `IncomingPairDialog`

触发时机：`PairingState.pendingRequests` 非空时，在 `LanState` listener 里弹出（`showDialog`）。

```
┌─────────────────────────────────┐
│  [平台图标] [设备名] 想要连接     │
│  [IP] · ClipFlow                │
│                                 │
│         [拒绝]    [接受]         │
└─────────────────────────────────┘
```

- 「接受」→ `PairingService.acceptPairing(request)` → 关闭此弹窗 → 弹 `EmojiConfirmDialog`
- 「拒绝」→ `PairingService.rejectPairing(request)` → 关闭

### `EmojiConfirmDialog`

触发时机：A 收到 pair-accept 回调后、B 执行 acceptPairing 后，各自弹出。

```
┌─────────────────────────────────┐
│  确认配对                        │
│  请与对方核对以下 emoji 是否一致  │
│                                 │
│       🦊  🌊  🎯  🔥            │
│                                 │
│  [跳过，直接完成]   [确认一致]   │
└─────────────────────────────────┘
```

两个按钮均完成配对（`PairingState.addPairedDevice`），区别仅在是否核对过 emoji。

---

## 9. 错误处理

| 场景 | 处理 |
|---|---|
| 请求超时（B 15 秒未响应）| A 侧 loading 消失，SnackBar「对方未响应」 |
| B 拒绝 | A 侧 `onPairRejected` → SnackBar「[设备名] 已拒绝配对」 |
| HTTP 请求失败（B 离线）| catch → SnackBar「无法连接到对方」 |
| 收到已配对设备的重复请求 | 直接 202，不弹窗（`isPaired` 检查） |
| Keychain 读写失败 | 抛出异常，上层 `init()` 返回 error，UI 显示 SnackBar |

---

## 10. 测试范围

**`pairing_key_store_test.dart`（4 个测试）：**
1. `init()` 首次调用生成 keypair，重复调用返回同一 keypair
2. `savePairedDevice` 后 `isPaired` 返回 true
3. `getSharedSecret` 返回正确的存储密钥
4. `removePairedDevice` 后 `isPaired` 返回 false

**`pairing_service_test.dart`（5 个测试）：**
1. ECDH 推导：A/B 各持 keypair，双方推导出的 sharedSecret 字节相同
2. `deriveEmoji` 对同一输入返回稳定的 4 个 emoji
3. `deriveEmoji` 对不同输入返回不同 emoji
4. `requestPairing` 向正确 URL 发送带 pubkeyBase64 的 POST（mock http）
5. `rejectPairing` 向正确 URL 发送 POST（mock http）
