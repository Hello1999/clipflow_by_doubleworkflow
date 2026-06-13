# ClipFlow — Plan 5 设计：JWT 账号体系 + 协议修复

**日期：** 2026-06-13  
**范围：** 登录/注册 UI、JWT 持久化、relay 线协议修复（二进制 → JSON）、运行时 relay 地址配置

---

## 决策摘要

| 问题 | 决策 |
|------|------|
| 匿名模式 | 保留，可跳过登录，LAN 照常，relay 需要账号 |
| token 过期 | 降级匿名，不自动弹窗，用户主动重新登录 |
| relay 地址 | 运行时 UI 可配置（设置页），默认 `ws://localhost:8080` |
| 架构 | AccountState 独立 ChangeNotifier，token 变化时 main.dart 重建 RelayClient |

---

## 重要发现：Plan 4 线协议不兼容

后端 `RelayWebSocketHandler extends TextWebSocketHandler`，使用 JSON TextMessage，而 Plan 4 实现了自定义二进制帧。Plan 5 必须修复此不兼容。

---

## 文件结构

### 新增

```
app/lib/core/account/
├── account_service.dart    -- HTTP: login/register/registerDevice（纯函数，无状态）
└── account_state.dart      -- ChangeNotifier: token/loginState/错误信息

app/lib/core/settings/
└── settings_service.dart   -- SharedPreferences: relayUrl + token 持久化

app/lib/ui/screens/
├── login_screen.dart       -- 登录/注册 UI（可跳过）
└── settings_screen.dart    -- relay URL 配置 + 退出登录
```

### 修改

```
app/lib/core/relay/relay_frame.dart       -- 二进制 → JSON（encodeClipFrame/encodePresenceFrame/decodeFrame）
app/lib/core/relay/relay_client.dart      -- TextMessage JSON，连接带 JWT + deviceId，token 空则不连
app/lib/core/sync/sync_orchestrator.dart  -- JSON 协议适配，去掉 ping/pong 改用 presence 广播
app/lib/core/sync/lan_state.dart          -- 暴露 accountState，新增 updateRelay()
app/lib/main.dart                         -- 初始化 AccountState，监听 token 变化重建 RelayClient
app/lib/ui/screens/home_screen.dart       -- 侧边栏加齿轮/人像图标按钮
```

---

## 线协议（JSON）

### 后端 RelayFrame 结构

```json
{
  "type": "clip",            // clip | presence
  "from": "device-uuid",    // 服务端填充，客户端发送时忽略
  "to": ["device-uuid"],    // 空数组 = 广播给同账号所有设备
  "payload": "base64...",   // 剪贴板内容（明文 base64，AES-GCM 留 Plan 6）
  "clipId": "uuid",
  "ts": 1234567890
}
```

### Flutter 端工具函数

```dart
// relay_frame.dart

class RelayFrame {
  final String type;      // clip | presence
  final String from;      // 接收时服务端填充的 deviceId
  final String? payload;  // clip 类型时有值
  final String? clipId;
  final int ts;
}

// 编码（发送）
String encodeClipFrame(String payload, {List<String> to = const []});
String encodePresenceFrame({List<String> to = const []});

// 解码（接收）
RelayFrame? decodeFrame(String json);
```

### WebSocket 连接

- URL：`ws://HOST/ws/relay?deviceId={deviceId}`
- Header：`Authorization: Bearer {token}`
- token 为空时不发起连接（匿名降级）

---

## 后端 API

### 账号

| 方法 | 路径 | 请求体 | 响应 |
|------|------|--------|------|
| POST | `/api/v1/auth/register` | `{email, password}` | `{token, expiresAt}` |
| POST | `/api/v1/auth/login` | `{email, password}` | `{token, expiresAt}` |

### 设备注册（登录成功后自动调用）

| 方法 | 路径 | 请求体 | 鉴权 |
|------|------|--------|------|
| POST | `/api/v1/devices` | `{name, platform, publicKey: null}` | Bearer token |

`name`：`Platform.localHostname`（平台主机名），`platform`：`macos/windows/linux/ios/android`

---

## AccountState

```dart
enum LoginState { loggedOut, loggingIn, loggedIn, error }

class AccountState extends ChangeNotifier {
  LoginState get loginState;
  String? get token;
  String? get errorMessage;

  // 初始化时从 SettingsService 读取持久化 token，恢复登录状态
  static Future<AccountState> load(AccountService svc, SettingsService settings);

  Future<void> login(String email, String password);
  Future<void> register(String email, String password);
  Future<void> logout();  // 清除 token，通知 main.dart 降级 relay
}
```

登录成功流程：
1. `POST /api/v1/auth/login` → 获取 `{token, expiresAt}`
2. `SettingsService.saveToken(token)`
3. `POST /api/v1/devices` → 注册当前设备
4. `notifyListeners()`（触发 main.dart 重建 RelayClient）

---

## SettingsService

```dart
class SettingsService {
  Future<String?> getToken();
  Future<void> saveToken(String token);
  Future<void> clearToken();
  Future<String> getRelayUrl();              // 默认 ws://localhost:8080
  Future<void> saveRelayUrl(String url);
}
```

---

## AccountService

```dart
class AccountService {
  AccountService({String baseUrl = 'http://localhost:8080'});

  Future<AuthResponse> login(String email, String password);
  Future<AuthResponse> register(String email, String password);
  Future<void> registerDevice(String token, String deviceId, String name, String platform);
}

class AuthResponse {
  final String token;
  final DateTime expiresAt;
}
```

---

## main.dart 重建逻辑

```dart
// AccountState token 变化时重建 RelayClient
_accountState.addListener(_onAccountChanged);

void _onAccountChanged() {
  final token = _accountState.token;
  final relayUrl = await _settingsService.getRelayUrl();
  final newRelay = token != null
      ? RelayClient(ownDeviceId: _identity.id, token: token, wsBase: relayUrl)
      : null;
  _lanState?.updateRelay(newRelay);
}
```

`LanState.updateRelay(RelayClient? relay)`：停止旧 relay，换入新的，重新发 presence。

---

## SyncOrchestrator 适配

### 发送（clip）

```dart
// 广播给同账号所有设备，服务端自动路由
relay.send(encodeClipFrame(event.content));
```

### 接收

```dart
_relay.frames.listen((frame) {
  if (frame.type == 'clip' && frame.payload != null) {
    clipboard.setFromPeer(frame.payload!, frame.from);
  }
  // presence 由服务端广播，不需要客户端 ping/pong
});
```

**去掉 Plan 4 的 ping/pong 机制**：后端天然广播给同账号所有设备，不需要 presence 发现。`RelayPeerRegistry` 保留但 presence ping 定时器移除，改由服务端连接事件驱动。

---

## UI

### login_screen.dart

- Email + Password 输入框
- 「登录」/「注册」切换按钮
- 「跳过」链接（直接关闭）
- 错误提示文字
- 使用 CfTheme 设计风格

### settings_screen.dart

- Relay URL 输入框（预填当前值）
- 「保存」→ `SettingsService.saveRelayUrl()` + 触发 `_onAccountChanged()`
- 「退出登录」→ `AccountState.logout()` + relay 降级匿名

### home_screen.dart（最小改动）

侧边栏底部连接状态徽章下方增加两个图标按钮：
- 齿轮图标 → `Navigator.push(SettingsScreen)`
- 人像图标（未登录时带红点）→ `Navigator.push(LoginScreen)`

---

## 测试覆盖

| 文件 | 测试数 | 要点 |
|------|--------|------|
| `relay_frame_test.dart` | 4 | encodeClipFrame 字段正确、encodePresenceFrame、decodeFrame valid、decodeFrame invalid→null |
| `account_service_test.dart` | 3 | login 成功、register 成功、registerDevice 成功（mock HTTP） |
| `account_state_test.dart` | 4 | 初始状态 loggedOut、login 成功→loggedIn、login 失败→error、logout→loggedOut |
| `settings_service_test.dart` | 3 | saveToken/getToken、getRelayUrl 默认值、saveRelayUrl |

`relay_client_test.dart` 修改：更新测试为 JSON TextMessage 格式。

---

## 范围外（明确推迟）

- AES-GCM 端对端加密 → Plan 6
- 图片/文件 relay → Plan 7
- Token 自动刷新（refresh token）→ Plan 6
- 设备管理 UI（列出/删除设备）→ Plan 6
- Push 通知 → Plan 7
