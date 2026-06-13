# ClipFlow — Plan 4 设计：匿名 WebSocket Relay 客户端

**日期：** 2026-06-13  
**范围：** Flutter 客户端接入后端 Relay，实现跨网络剪贴板同步（LAN 优先，cloud 兜底）

---

## 决策摘要

| 问题 | 决策 |
|------|------|
| 账号体系 | 匿名优先（无 JWT），账号/登录 UI 推迟 |
| LAN + Cloud 协同 | LAN 优先，relay 仅补发不在 LAN 的设备 |
| 后端地址 | 编译期常量 `ws://localhost:8080` |
| 架构 | RelayClient 薄传输层 + 独立 RelayPeerRegistry |

---

## 文件结构

### 新增

```
app/lib/core/relay/
├── relay_frame.dart          -- 帧编解码（二进制 ↔ RelayFrame）
├── relay_client.dart         -- WebSocket 客户端：连接、重连、收发流
└── relay_peer_registry.dart  -- ChangeNotifier，presence TTL 维护

app/test/
├── relay_frame_test.dart         -- 编解码单元测试（6 tests）
├── relay_client_test.dart        -- 状态机测试，mock WebSocket（5 tests）
└── relay_peer_registry_test.dart -- presence TTL 测试（4 tests）
```

### 修改

```
app/pubspec.yaml                          -- 添加 web_socket_channel: ^3.0.3
app/lib/core/sync/sync_orchestrator.dart  -- LAN优先路由 + relay 收发集成
app/lib/core/sync/lan_state.dart          -- 暴露 RelayStatus + relayPeers
app/lib/main.dart                         -- 初始化 RelayClient
app/lib/ui/widgets/cf_widgets.dart        -- 连接状态徽章动态化
```

---

## 线协议

来源：后端 `RelayWebSocketHandler`（Plan 2 已实现）。

### 发送帧（client → server）

```
[0x01 version 1B][contentType 1B][targetIdLen 2B BE][targetId UTF-8][payload UTF-8]
```

### 接收帧（server → client）

```
[contentType 1B][senderIdLen 2B BE][senderId UTF-8][payload]
```

### contentType 枚举

| 值 | 含义 |
|----|------|
| `0x00` | 文本（剪贴板内容） |
| `0x02` | presence ping |
| `0x03` | presence pong |

---

## RelayFrame

```dart
class RelayFrame {
  final int contentType;
  final String senderId;    // 仅接收帧有
  final List<int> payload;
}

// 编码（发送）
List<int> encodeFrame(String targetId, int contentType, List<int> payload);

// 解码（接收）
RelayFrame? decodeFrame(List<int> data);
```

---

## RelayClient

### 状态机

```
Disconnected → Connecting → Connected
                               ↑         ↓
                               └─(backoff: 1s→2s→4s→max 30s)─┘
```

### 接口

```dart
enum RelayStatus { disconnected, connecting, connected }

class RelayClient {
  final String ownDeviceId;
  RelayStatus get status;
  Stream<RelayFrame> get frames;  // broadcast(sync: true)

  Future<void> connect();
  void send(String targetId, int contentType, List<int> payload);
  void dispose();
}
```

### 连接参数

- URL：`ws://localhost:8080/ws/relay?deviceId={ownDeviceId}`
- 无 Authorization header（匿名）
- 重连 backoff：1s, 2s, 4s, 8s, 16s, 30s（上限 30s）
- 断线后自动重连，`dispose()` 时停止

---

## RelayPeerRegistry

```dart
class RelayPeer {
  final String deviceId;
  final DateTime lastSeen;
  bool get isOnline => DateTime.now().difference(lastSeen).inSeconds < 90;
}

class RelayPeerRegistry extends ChangeNotifier {
  List<RelayPeer> get onlinePeers;
  void upsert(String deviceId);  // 收到 pong 时调用
  void prune();                  // 90s TTL，每 30s 清一次
}
```

Presence 发现流程：
1. RelayClient 连上后，对本 session LAN 注册表中见过的所有 deviceId 发 presence ping（contentType=0x02，payload 为空）
2. 收到 pong（contentType=0x03）→ `relayRegistry.upsert(senderId)`
3. 每 30s 重发 ping（维持 presence），每 30s prune 一次

---

## SyncOrchestrator 路由更新

### LAN 优先逻辑

```dart
Future<void> _sendToAll(ClipEvent event) async {
  final lanIds = registry.onlinePeers.map((p) => p.deviceId).toSet();

  // LAN 路径：所有 LAN 在线设备
  for (final peer in registry.onlinePeers) {
    _http.post(peer.clipUri, ...);
  }

  // Relay 路径：仅发给不在 LAN 上的 relay 在线设备
  for (final peer in relayRegistry.onlinePeers) {
    if (lanIds.contains(peer.deviceId)) continue;
    _relay.send(peer.deviceId, 0x00, utf8.encode(event.content));
  }
}
```

### 接收处理

```dart
_relay.frames.listen((frame) {
  switch (frame.contentType) {
    case 0x00: // 文本
      clipboard.setFromPeer(utf8.decode(frame.payload), frame.senderId);
    case 0x02: // ping → 回 pong
      _relay.send(frame.senderId, 0x03, []);
    case 0x03: // pong → 标记在线
      relayRegistry.upsert(frame.senderId);
  }
});
```

---

## LanState 扩展

```dart
enum RelayStatus { disconnected, connecting, connected }

class LanState extends ChangeNotifier {
  // 已有
  List<LanPeer> get peers;

  // 新增
  RelayStatus get relayStatus;
  List<RelayPeer> get relayPeers;
}
```

---

## UI：连接状态徽章

浮动工具栏（桌面）连接状态动态显示：

| LAN 对等设备 | Relay 状态 | 显示 |
|---|---|---|
| ≥1 在线 | connected | 绿点 · `LAN + Cloud` |
| ≥1 在线 | 其他 | 绿点 · `LAN` |
| 0 在线 | connected | 蓝点 · `Cloud` |
| 0 在线 | 其他 | 灰点 · `离线` |

改动范围：仅修改工具栏中「在线 · LAN」那一行，读 `context.lanState` 的两个新属性。

---

## 测试覆盖

| 文件 | 测试数 | 要点 |
|------|--------|------|
| `relay_frame_test.dart` | 6 | 文本帧编码、pong 编码、解码、长 deviceId、空 payload、损坏数据返回 null |
| `relay_client_test.dart` | 5 | 初始状态、连接后状态、收帧分发、发帧编码正确、dispose 停止重连 |
| `relay_peer_registry_test.dart` | 4 | upsert 新增、重复去重、prune 清除过期、prune 不通知未变更 |

---

## 范围外（明确推迟）

- JWT 登录/注册 UI → Plan 5
- 多账号设备配对（服务端配对表）→ Plan 5  
- AES-GCM 端对端加密 → Plan 6
- 图片/文件 relay → Plan 7
- 生产环境 relay 地址配置 → Plan 5
