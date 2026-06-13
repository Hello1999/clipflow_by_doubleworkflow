# ClipFlow — Plan 4: 匿名 WebSocket Relay 客户端

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Flutter 客户端以匿名身份接入后端 Relay，实现跨网络剪贴板同步（LAN 优先，relay 仅补发不在 LAN 上的设备）。

**Architecture:** 新增 `RelayClient`（薄 WebSocket 传输层，ConnectFn 可注入用于测试）、`RelayPeerRegistry`（presence TTL 90s）；`SyncOrchestrator` 扩展 LAN 优先路由逻辑；`LanState` 暴露 relay 连接状态；侧边栏徽章动态展示 LAN / Cloud / 离线。

**Tech Stack:** Flutter 3.41.6、`web_socket_channel ^3.0.3`、`dart:typed_data`（帧编解码）

> 所有命令在 `app/` 目录下执行：`cd /Users/yanwenjie/private_projects/clipflow/app`

---

## 文件结构

```
app/lib/core/relay/
├── relay_frame.dart          新增 — 帧常量 + encodeFrame/decodeFrame 纯函数
├── relay_client.dart         新增 — RelayStatus + RelayConnection + RelayClient(ChangeNotifier)
└── relay_peer_registry.dart  新增 — RelayPeer + RelayPeerRegistry(ChangeNotifier)

app/test/
├── relay_frame_test.dart         新增 — 6 tests
├── relay_client_test.dart        新增 — 5 tests
└── relay_peer_registry_test.dart 新增 — 4 tests

app/pubspec.yaml                          修改 — 添加 web_socket_channel
app/lib/core/sync/sync_orchestrator.dart  修改 — 集成 RelayClient + LAN 优先路由
app/lib/core/sync/lan_state.dart          修改 — 暴露 relayStatus/relayPeers
app/lib/main.dart                         修改 — 初始化 RelayClient + RelayPeerRegistry
app/lib/ui/screens/home_screen.dart       修改 — 侧边栏徽章动态化
```

---

### Task 1: 添加依赖 + RelayFrame 编解码

**Files:**
- Modify: `app/pubspec.yaml`
- Create: `app/lib/core/relay/relay_frame.dart`
- Create: `app/test/relay_frame_test.dart`

- [ ] **Step 1: 在 pubspec.yaml 的 dependencies 块末尾添加 web_socket_channel**

```yaml
dependencies:
  flutter:
    sdk: flutter
  window_manager: ^0.4.3
  tray_manager: ^0.2.3
  uuid: ^4.5.3
  shared_preferences: ^2.5.5
  http: ^1.6.0
  shelf: ^1.4.2
  shelf_router: ^1.1.4
  web_socket_channel: ^3.0.3
```

- [ ] **Step 2: 安装依赖**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter pub get
```

Expected: `Got dependencies!`

- [ ] **Step 3: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/relay
```

- [ ] **Step 4: 创建 `app/lib/core/relay/relay_frame.dart`**

```dart
import 'dart:convert';
import 'dart:typed_data';

const int kRelayVersion = 0x01;
const int kContentTypeText = 0x00;
const int kContentTypePing = 0x02;
const int kContentTypePong = 0x03;

class RelayFrame {
  final int contentType;
  final String senderId;
  final List<int> payload;

  const RelayFrame({
    required this.contentType,
    required this.senderId,
    required this.payload,
  });
}

/// 编码发送帧: [0x01 version][contentType][2B targetIdLen BE][targetId UTF-8][payload]
List<int> encodeFrame(String targetId, int contentType, List<int> payload) {
  final targetIdBytes = utf8.encode(targetId);
  final buf = BytesBuilder(copy: false);
  buf.addByte(kRelayVersion);
  buf.addByte(contentType);
  buf.addByte((targetIdBytes.length >> 8) & 0xFF);
  buf.addByte(targetIdBytes.length & 0xFF);
  buf.add(targetIdBytes);
  buf.add(payload);
  return buf.toBytes();
}

/// 解码接收帧: [contentType][2B senderIdLen BE][senderId UTF-8][payload]
RelayFrame? decodeFrame(List<int> data) {
  try {
    if (data.length < 3) return null;
    final contentType = data[0];
    final senderIdLen = (data[1] << 8) | data[2];
    if (data.length < 3 + senderIdLen) return null;
    final senderId = utf8.decode(data.sublist(3, 3 + senderIdLen));
    final payload = data.sublist(3 + senderIdLen);
    return RelayFrame(contentType: contentType, senderId: senderId, payload: payload);
  } catch (_) {
    return null;
  }
}
```

- [ ] **Step 5: 创建 `app/test/relay_frame_test.dart`**

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_frame.dart';

void main() {
  group('encodeFrame', () {
    test('produces correct bytes for text frame', () {
      final bytes = encodeFrame('dev-1', kContentTypeText, utf8.encode('hello'));
      final devBytes = utf8.encode('dev-1');
      expect(bytes[0], 0x01);
      expect(bytes[1], kContentTypeText);
      expect(bytes[2], 0x00);
      expect(bytes[3], devBytes.length);
      expect(bytes.sublist(4, 4 + devBytes.length), devBytes);
      expect(bytes.sublist(4 + devBytes.length), utf8.encode('hello'));
    });

    test('produces correct bytes for pong frame with empty payload', () {
      final bytes = encodeFrame('d', kContentTypePong, []);
      expect(bytes[0], 0x01);
      expect(bytes[1], kContentTypePong);
      expect(bytes.length, 5); // 1+1+2+1 = 5 ('d' is 1 byte)
    });
  });

  group('decodeFrame', () {
    test('parses valid received frame', () {
      final senderBytes = utf8.encode('sender-1');
      final payload = utf8.encode('world');
      final data = [
        kContentTypeText,
        0x00, senderBytes.length,
        ...senderBytes,
        ...payload,
      ];
      final frame = decodeFrame(data);
      expect(frame, isNotNull);
      expect(frame!.contentType, kContentTypeText);
      expect(frame.senderId, 'sender-1');
      expect(utf8.decode(frame.payload), 'world');
    });

    test('handles empty payload', () {
      final senderBytes = utf8.encode('s');
      final data = [kContentTypePong, 0x00, senderBytes.length, ...senderBytes];
      final frame = decodeFrame(data);
      expect(frame, isNotNull);
      expect(frame!.payload, isEmpty);
    });

    test('returns null for data shorter than 3 bytes', () {
      expect(decodeFrame([0x00, 0x00]), isNull);
    });

    test('returns null for truncated senderId', () {
      // claims senderIdLen=10 but only has 2 bytes after header
      final data = [kContentTypeText, 0x00, 10, 0x41, 0x42];
      expect(decodeFrame(data), isNull);
    });
  });

  group('encodeFrame + decodeFrame roundtrip', () {
    test('decoded senderId survives encode/decode for long id', () {
      final longId = 'a' * 300; // 300 bytes, tests 2-byte length field
      final encoded = encodeFrame(longId, kContentTypeText, [1, 2, 3]);
      // encoded frame is a send frame (version prefix), not a receive frame —
      // so we manually build a receive frame for decodeFrame:
      final senderBytes = utf8.encode(longId);
      final receiveFrame = [
        kContentTypeText,
        (senderBytes.length >> 8) & 0xFF,
        senderBytes.length & 0xFF,
        ...senderBytes,
        1, 2, 3,
      ];
      final frame = decodeFrame(receiveFrame);
      expect(frame!.senderId, longId);
      expect(frame.payload, [1, 2, 3]);
      // verify encoded send frame starts with version
      expect(encoded[0], kRelayVersion);
    });
  });
}
```

- [ ] **Step 6: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/relay_frame_test.dart
```

Expected: `6 tests passed`

- [ ] **Step 7: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/pubspec.yaml app/pubspec.lock app/lib/core/relay/relay_frame.dart app/test/relay_frame_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add relay frame codec with encode/decode"
```

---

### Task 2: RelayClient

**Files:**
- Create: `app/lib/core/relay/relay_client.dart`
- Create: `app/test/relay_client_test.dart`

- [ ] **Step 1: 创建 `app/lib/core/relay/relay_client.dart`**

```dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'relay_frame.dart';

enum RelayStatus { disconnected, connecting, connected }

/// 对一条活跃 WebSocket 连接的薄包装，方便测试时注入假连接。
class RelayConnection {
  final Stream<dynamic> stream;
  final void Function(dynamic) add;
  final Future<void> Function() close;

  const RelayConnection({
    required this.stream,
    required this.add,
    required this.close,
  });
}

typedef ConnectFn = Future<RelayConnection> Function(Uri uri);

Future<RelayConnection> _defaultConnect(Uri uri) async {
  final ch = WebSocketChannel.connect(uri);
  await ch.ready;
  return RelayConnection(
    stream: ch.stream,
    add: ch.sink.add,
    close: () => ch.sink.close(),
  );
}

/// WebSocket relay 客户端。
/// 继承 ChangeNotifier 以便 LanState 监听 status 变化。
class RelayClient extends ChangeNotifier {
  final String ownDeviceId;
  final String _wsBase;
  final ConnectFn _connectFn;

  RelayStatus _status = RelayStatus.disconnected;
  RelayStatus get status => _status;

  final _controller = StreamController<RelayFrame>.broadcast(sync: true);
  Stream<RelayFrame> get frames => _controller.stream;

  RelayConnection? _conn;
  Timer? _reconnectTimer;
  int _backoffSeconds = 1;
  bool _disposed = false;

  RelayClient({
    required this.ownDeviceId,
    String? wsBase,
    ConnectFn? connectFn,
  })  : _wsBase = wsBase ?? 'ws://localhost:8080',
        _connectFn = connectFn ?? _defaultConnect;

  Future<void> connect() async {
    if (_disposed) return;
    _setStatus(RelayStatus.connecting);
    try {
      final uri = Uri.parse('$_wsBase/ws/relay?deviceId=$ownDeviceId');
      _conn = await _connectFn(uri);
      _setStatus(RelayStatus.connected);
      _backoffSeconds = 1;
      _conn!.stream.listen(
        _onData,
        onDone: _onDone,
        onError: (_) => _onDone(),
        cancelOnError: false,
      );
    } catch (_) {
      _setStatus(RelayStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void send(String targetId, int contentType, List<int> payload) {
    if (_status != RelayStatus.connected || _disposed) return;
    _conn?.add(encodeFrame(targetId, contentType, payload));
  }

  void _onData(dynamic data) {
    List<int> bytes;
    if (data is List<int>) {
      bytes = data;
    } else if (data is String) {
      bytes = utf8.encode(data);
    } else {
      return;
    }
    final frame = decodeFrame(bytes);
    if (frame != null && !_controller.isClosed) _controller.add(frame);
  }

  void _onDone() {
    _setStatus(RelayStatus.disconnected);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: _backoffSeconds), connect);
    _backoffSeconds = (_backoffSeconds * 2).clamp(1, 30);
  }

  void _setStatus(RelayStatus s) {
    _status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _conn?.close();
    if (!_controller.isClosed) _controller.close();
    super.dispose();
  }
}
```

- [ ] **Step 2: 创建 `app/test/relay_client_test.dart`**

```dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_client.dart';
import 'package:clipflow/core/relay/relay_frame.dart';

/// 构造一个假的 RelayConnection，stream/add/close 均可外部控制。
RelayConnection _fakeConn({
  StreamController<dynamic>? incoming,
  List<dynamic>? outgoing,
}) {
  final ctrl = incoming ?? StreamController<dynamic>();
  final sent = outgoing ?? [];
  return RelayConnection(
    stream: ctrl.stream,
    add: sent.add,
    close: () async {},
  );
}

void main() {
  group('RelayClient', () {
    test('initial status is disconnected', () {
      final client = RelayClient(ownDeviceId: 'test');
      expect(client.status, RelayStatus.disconnected);
      client.dispose();
    });

    test('connect() transitions to connected', () async {
      final incoming = StreamController<dynamic>();
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async => _fakeConn(incoming: incoming),
      );
      await client.connect();
      expect(client.status, RelayStatus.connected);
      client.dispose();
      await incoming.close();
    });

    test('incoming frame is dispatched to frames stream', () async {
      final incoming = StreamController<dynamic>();
      final frames = <RelayFrame>[];
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async => _fakeConn(incoming: incoming),
      );
      client.frames.listen(frames.add);
      await client.connect();

      // 构造接收帧: [contentType][2B senderIdLen][senderId][payload]
      final senderBytes = utf8.encode('peer-1');
      final payload = utf8.encode('hi');
      incoming.add([kContentTypeText, 0x00, senderBytes.length, ...senderBytes, ...payload]);

      expect(frames, hasLength(1));
      expect(frames.first.senderId, 'peer-1');
      expect(utf8.decode(frames.first.payload), 'hi');
      client.dispose();
      await incoming.close();
    });

    test('send() puts encoded bytes into connection', () async {
      final sent = <dynamic>[];
      final incoming = StreamController<dynamic>();
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async => _fakeConn(incoming: incoming, outgoing: sent),
      );
      await client.connect();
      client.send('target', kContentTypeText, utf8.encode('hello'));

      expect(sent, hasLength(1));
      final bytes = sent.first as List<int>;
      expect(bytes[0], kRelayVersion);
      expect(bytes[1], kContentTypeText);
      client.dispose();
      await incoming.close();
    });

    test('dispose() makes subsequent connect() a no-op', () async {
      var connectCount = 0;
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async {
          connectCount++;
          return _fakeConn();
        },
      );
      await client.connect();
      expect(connectCount, 1);
      client.dispose();
      await client.connect(); // must be ignored
      expect(connectCount, 1);
    });
  });
}
```

- [ ] **Step 3: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/relay_client_test.dart
```

Expected: `5 tests passed`

- [ ] **Step 4: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/relay/relay_client.dart app/test/relay_client_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add relay client with reconnect and injectable connect fn"
```

---

### Task 3: RelayPeerRegistry

**Files:**
- Create: `app/lib/core/relay/relay_peer_registry.dart`
- Create: `app/test/relay_peer_registry_test.dart`

- [ ] **Step 1: 创建 `app/lib/core/relay/relay_peer_registry.dart`**

```dart
import 'package:flutter/foundation.dart';

const int kRelayPeerTtlSeconds = 90;

class RelayPeer {
  final String deviceId;
  final DateTime lastSeen;

  RelayPeer({required this.deviceId, required this.lastSeen});

  bool get isOnline =>
      DateTime.now().difference(lastSeen).inSeconds < kRelayPeerTtlSeconds;
}

class RelayPeerRegistry extends ChangeNotifier {
  final Map<String, RelayPeer> _peers = {};

  List<RelayPeer> get onlinePeers =>
      _peers.values.where((p) => p.isOnline).toList();

  /// [lastSeen] 参数仅供测试注入过期时间，生产代码省略即用 DateTime.now()。
  void upsert(String deviceId, {DateTime? lastSeen}) {
    _peers[deviceId] =
        RelayPeer(deviceId: deviceId, lastSeen: lastSeen ?? DateTime.now());
    notifyListeners();
  }

  void prune() {
    final before = _peers.length;
    _peers.removeWhere((_, p) => !p.isOnline);
    if (_peers.length != before) notifyListeners();
  }
}
```

- [ ] **Step 2: 创建 `app/test/relay_peer_registry_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_peer_registry.dart';

void main() {
  group('RelayPeerRegistry', () {
    test('upsert adds new peer and notifies listeners', () {
      final reg = RelayPeerRegistry();
      int calls = 0;
      reg.addListener(() => calls++);
      reg.upsert('dev-1');
      expect(reg.onlinePeers, hasLength(1));
      expect(reg.onlinePeers.first.deviceId, 'dev-1');
      expect(calls, 1);
    });

    test('upsert with same deviceId deduplicates', () {
      final reg = RelayPeerRegistry();
      reg.upsert('dev-1');
      reg.upsert('dev-1');
      expect(reg.onlinePeers, hasLength(1));
    });

    test('prune removes stale peer and notifies', () {
      final reg = RelayPeerRegistry();
      reg.upsert(
        'stale',
        lastSeen: DateTime.now().subtract(const Duration(seconds: 100)),
      );
      int calls = 0;
      reg.addListener(() => calls++);
      reg.prune();
      expect(reg.onlinePeers, isEmpty);
      expect(calls, 1);
    });

    test('prune does not notify when nothing removed', () {
      final reg = RelayPeerRegistry();
      reg.upsert('fresh');
      int calls = 0;
      reg.addListener(() => calls++);
      reg.prune(); // fresh peer, TTL not expired
      expect(calls, 0);
    });
  });
}
```

- [ ] **Step 3: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/relay_peer_registry_test.dart
```

Expected: `4 tests passed`

- [ ] **Step 4: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/relay/relay_peer_registry.dart app/test/relay_peer_registry_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add relay peer registry with 90s ttl"
```

---

### Task 4: 更新 SyncOrchestrator（LAN 优先路由 + Relay 集成）

**Files:**
- Modify: `app/lib/core/sync/sync_orchestrator.dart`

- [ ] **Step 1: 完整替换 `app/lib/core/sync/sync_orchestrator.dart`**

```dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../device/device_identity.dart';
import '../lan/lan_beacon.dart';
import '../lan/lan_http_server.dart';
import '../lan/lan_peer_registry.dart';
import '../clipboard/clipboard_service.dart';
import '../relay/relay_client.dart';
import '../relay/relay_frame.dart';
import '../relay/relay_peer_registry.dart';

class SyncOrchestrator {
  final DeviceIdentity identity;
  final LanPeerRegistry registry;
  final ClipboardService clipboard;
  final RelayClient relay;
  final RelayPeerRegistry relayRegistry;
  final http.Client _http;

  late final LanBeacon _beacon;
  late final LanHttpServer _server;
  Timer? _pruneTimer;
  Timer? _presenceTimer;
  StreamSubscription<ClipEvent>? _clipSub;
  StreamSubscription<RelayFrame>? _relaySub;

  SyncOrchestrator({
    required this.identity,
    required this.registry,
    required this.clipboard,
    required this.relay,
    required this.relayRegistry,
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
    await relay.connect();
    clipboard.start();

    _pruneTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => registry.prune(),
    );
    _presenceTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _sendPresencePings();
      relayRegistry.prune();
    });

    _relaySub = relay.frames.listen(_onRelayFrame);
    _clipSub = clipboard.onClip.listen(_sendToAll);

    _sendPresencePings();
  }

  void _onRelayFrame(RelayFrame frame) {
    switch (frame.contentType) {
      case kContentTypeText:
        clipboard.setFromPeer(utf8.decode(frame.payload), frame.senderId);
      case kContentTypePing:
        relay.send(frame.senderId, kContentTypePong, []);
      case kContentTypePong:
        relayRegistry.upsert(frame.senderId);
    }
  }

  void _sendPresencePings() {
    final knownIds = {
      ...registry.peers.map((p) => p.deviceId),
      ...relayRegistry.onlinePeers.map((p) => p.deviceId),
    };
    for (final deviceId in knownIds) {
      relay.send(deviceId, kContentTypePing, []);
    }
  }

  Future<void> _sendToAll(ClipEvent event) async {
    final body = jsonEncode({
      'clipId': event.clipId,
      'type': 'text',
      'content': event.content,
    });
    final lanIds = registry.onlinePeers.map((p) => p.deviceId).toSet();

    // LAN 路径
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

    // Relay 路径：仅发给不在 LAN 上的 relay 在线设备
    final relayPayload = utf8.encode(event.content);
    for (final peer in relayRegistry.onlinePeers) {
      if (lanIds.contains(peer.deviceId)) continue;
      relay.send(peer.deviceId, kContentTypeText, relayPayload);
    }
  }

  Future<void> stop() async {
    _pruneTimer?.cancel();
    _presenceTimer?.cancel();
    await _clipSub?.cancel();
    await _relaySub?.cancel();
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    relay.dispose();
    _http.close();
  }
}
```

- [ ] **Step 2: 验证分析无 error**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze lib/core/sync/sync_orchestrator.dart
```

Expected: `No issues found!`

- [ ] **Step 3: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/sync/sync_orchestrator.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): update sync orchestrator with lan-priority relay routing"
```

---

### Task 5: LanState 扩展 + main.dart + 侧边栏徽章

**Files:**
- Modify: `app/lib/core/sync/lan_state.dart`
- Modify: `app/lib/main.dart`
- Modify: `app/lib/ui/screens/home_screen.dart`

- [ ] **Step 1: 完整替换 `app/lib/core/sync/lan_state.dart`**

```dart
import 'package:flutter/widgets.dart';
import '../lan/lan_peer.dart';
import '../lan/lan_peer_registry.dart';
import '../relay/relay_client.dart';
import '../relay/relay_peer_registry.dart';
import 'sync_orchestrator.dart';

class LanState extends ChangeNotifier {
  final SyncOrchestrator orchestrator;
  final LanPeerRegistry registry;
  final RelayClient relay;
  final RelayPeerRegistry relayRegistry;

  LanState({
    required this.orchestrator,
    required this.registry,
    required this.relay,
    required this.relayRegistry,
  }) {
    registry.addListener(notifyListeners);
    relay.addListener(notifyListeners);
    relayRegistry.addListener(notifyListeners);
  }

  List<LanPeer> get peers => registry.peers;
  RelayStatus get relayStatus => relay.status;
  List<RelayPeer> get relayPeers => relayRegistry.onlinePeers;

  Future<void> start() => orchestrator.start();
  Future<void> stop() => orchestrator.stop();

  @override
  void dispose() {
    registry.removeListener(notifyListeners);
    relay.removeListener(notifyListeners);
    relayRegistry.removeListener(notifyListeners);
    super.dispose();
  }
}

class InheritedLan extends InheritedWidget {
  final LanState state;

  const InheritedLan({super.key, required this.state, required super.child});

  static LanState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<InheritedLan>()?.state;

  @override
  bool updateShouldNotify(InheritedLan old) => old.state != state;
}

extension LanStateContext on BuildContext {
  LanState? get lanState => InheritedLan.maybeOf(this);
}
```

- [ ] **Step 2: 在 `app/lib/main.dart` 顶部 import 块中添加两行新 import**

找到：
```dart
import 'core/sync/lan_state.dart';
```

替换为：
```dart
import 'core/relay/relay_client.dart';
import 'core/relay/relay_peer_registry.dart';
import 'core/sync/lan_state.dart';
```

- [ ] **Step 3: 在 main.dart 中替换 `_initLan()` 方法**

找到：
```dart
  Future<void> _initLan() async {
    final identity = await DeviceIdentity.load();
    final registry = LanPeerRegistry();
    final clipboard = ClipboardService();
    final orchestrator = SyncOrchestrator(
      identity: identity,
      registry: registry,
      clipboard: clipboard,
    );
    final lan = LanState(orchestrator: orchestrator, registry: registry);
    lan.addListener(() => setState(() {}));
    setState(() => _lanState = lan);
    await lan.start();
  }
```

替换为：
```dart
  Future<void> _initLan() async {
    final identity = await DeviceIdentity.load();
    final registry = LanPeerRegistry();
    final relayRegistry = RelayPeerRegistry();
    final clipboard = ClipboardService();
    final relay = RelayClient(ownDeviceId: identity.id);
    final orchestrator = SyncOrchestrator(
      identity: identity,
      registry: registry,
      clipboard: clipboard,
      relay: relay,
      relayRegistry: relayRegistry,
    );
    final lan = LanState(
      orchestrator: orchestrator,
      registry: registry,
      relay: relay,
      relayRegistry: relayRegistry,
    );
    lan.addListener(() => setState(() {}));
    setState(() => _lanState = lan);
    await lan.start();
  }
```

- [ ] **Step 4: 在 main.dart 中更新 `dispose()` 方法（先 dispose 再 stop）**

找到：
```dart
  @override
  void dispose() {
    _lanState?.stop();
    _lanState?.dispose();
    _appState.dispose();
    super.dispose();
  }
```

替换为：
```dart
  @override
  void dispose() {
    _lanState?.dispose(); // 先移除 listener，再 stop 释放 relay
    _lanState?.stop();
    _appState.dispose();
    super.dispose();
  }
```

- [ ] **Step 5: 在 `app/lib/ui/screens/home_screen.dart` 顶部 import 块中添加 RelayClient import**

找到：
```dart
import '../../core/sync/lan_state.dart';
import '../../core/lan/lan_peer.dart';
```

替换为：
```dart
import '../../core/sync/lan_state.dart';
import '../../core/lan/lan_peer.dart';
import '../../core/relay/relay_client.dart';
```

- [ ] **Step 6: 在 home_screen.dart 的 `_DesktopHomeState.build()` 中替换静态连接状态徽章**

找到（在侧边栏 `Spacer()` 之后）：
```dart
          Column(children: [
            OnlineDot(online: true, size: 7), const SizedBox(height: 5),
            Text('在线', style: cfUI(size: 11, weight: FontWeight.w600, color: t.text2)),
            Text('LAN', style: cfUI(size: 10, color: t.text3)),
          ]),
```

替换为：
```dart
          Builder(builder: (ctx) {
            final lan = ctx.lanState;
            final hasLan = (lan?.peers ?? []).any((p) => p.isOnline);
            final hasCloud = lan?.relayStatus == RelayStatus.connected;
            final isOnline = hasLan || hasCloud;
            final label = hasLan && hasCloud
                ? 'LAN+Cloud'
                : hasLan
                    ? 'LAN'
                    : hasCloud
                        ? 'Cloud'
                        : '离线';
            return Column(children: [
              OnlineDot(online: isOnline, size: 7),
              const SizedBox(height: 5),
              Text(isOnline ? '在线' : '离线',
                  style: cfUI(size: 11, weight: FontWeight.w600, color: t.text2)),
              Text(label, style: cfUI(size: 10, color: t.text3)),
            ]);
          }),
```

- [ ] **Step 7: 运行全量测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test
```

Expected: 所有测试通过（约 62 个）

- [ ] **Step 8: flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze lib/
```

Expected: No errors（`info` 级警告可忽略）

- [ ] **Step 9: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/sync/lan_state.dart app/lib/main.dart app/lib/ui/screens/home_screen.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): wire relay client into lan state and ui badge"
```

---

### Task 6: 全量验证

- [ ] **Step 1: 全量测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test
```

Expected: 所有测试通过

- [ ] **Step 2: flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze
```

Expected: No errors

- [ ] **Step 3: 启动后端（另一个终端）**

```bash
cd /Users/yanwenjie/private_projects/clipflow/backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw spring-boot:run
```

Expected: `Tomcat started on port 8080`

- [ ] **Step 4: 构建并运行 macOS**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter run -d macos
```

- [ ] **Step 5: 单机自检清单**

```
- [ ] 应用正常启动，无崩溃
- [ ] 侧边栏徽章初始显示「Cloud」（relay 已连）或「离线」（后端未启动）
- [ ] 启动后端后徽章变为「Cloud」
- [ ] 复制文字无控制台报错
- [ ] flutter analyze 无 error
```

---

## 自查

**Spec 覆盖：**

| 需求 | Task |
|------|------|
| `web_socket_channel` 依赖 | Task 1 |
| `encodeFrame`/`decodeFrame` 纯函数 | Task 1 |
| `RelayClient` + ConnectFn 可注入 | Task 2 |
| backoff 重连（1→2→4→max 30s） | Task 2 |
| `RelayPeerRegistry` + 90s TTL | Task 3 |
| LAN 优先路由 | Task 4 |
| relay 收帧处理（text/ping/pong） | Task 4 |
| presence ping 每 30s | Task 4 |
| `LanState` 暴露 relayStatus/relayPeers | Task 5 |
| `main.dart` 初始化 relay | Task 5 |
| 侧边栏徽章动态化 | Task 5 |

**范围外（明确推迟）：**
- JWT 登录/注册 UI → Plan 5
- 账号设备配对 → Plan 5
- AES-GCM 加密 → Plan 6
- 图片/文件 relay → Plan 7
