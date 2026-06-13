# ClipFlow — Plan 3b: LAN 发现 + 剪贴板同步

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 同一局域网内两台 macOS 设备运行 ClipFlow 时，复制内容自动同步到对方剪贴板，UI 展示真实在线设备列表。

**Architecture:** DeviceIdentity 持久化设备 UUID；LanBeacon 以 UDP 广播（47777 端口，每 3 秒）宣告自身并发现对等设备；LanPeerRegistry 维护对等设备列表（含 10 秒 TTL）；LanHttpServer（shelf，47778 端口）接收 POST /clip；ClipboardService 每 500ms 轮询剪贴板检测变化；SyncOrchestrator 将以上串联，剪贴板变化时向所有在线 LAN 对等设备推送 /clip；LanState（ChangeNotifier + InheritedLan）将真实对等设备列表暴露给 DevicesPanel。

**Tech Stack:** Flutter 3.41.6、dart:io（UDP RawDatagramSocket）、shelf ^1.4.2、shelf_router ^1.1.4、http ^1.6.0、uuid ^4.5.3、shared_preferences ^2.5.5

> ⚠️ **范围说明：**
> - macOS 优先：UDP 广播 + Flutter Clipboard API（macOS 前台可用）
> - mDNS（iOS 必需）在 Plan 5 添加
> - 无端对端加密（AES-GCM + X25519 配对在安全加固计划中添加）
> - 纯文本内容（图片/文件在 Plan 4）
> - 命令均在 `app/` 目录下执行：`cd /Users/yanwenjie/private_projects/clipflow/app`
> - 两实例在同一台机器测试时端口 47778 冲突——手动集成测试需两台物理机

---

## 文件结构

```
app/lib/core/
├── device/
│   └── device_identity.dart        -- DeviceIdentity（UUID、主机名、平台）
├── lan/
│   ├── lan_peer.dart               -- LanPeer 数据类 + 协议端口常量
│   ├── lan_peer_registry.dart      -- ChangeNotifier，维护对等设备列表 + TTL 剔除
│   ├── lan_beacon.dart             -- UDP 广播发现 + parseDatagram 纯函数
│   └── lan_http_server.dart        -- shelf HTTP 服务器（POST /clip）+ ClipPayload
├── clipboard/
│   └── clipboard_service.dart      -- 剪贴板轮询 + ClipEvent 流（可注入 reader/writer）
└── sync/
    ├── sync_orchestrator.dart      -- 连接所有组件，管理生命周期
    └── lan_state.dart              -- LanState + InheritedLan + BuildContext 扩展

app/test/
├── device_identity_test.dart       (new — 4 tests)
├── lan_peer_registry_test.dart     (new — 6 tests)
├── lan_beacon_test.dart            (new — 5 tests)
├── lan_http_server_test.dart       (new — 7 tests)
└── clipboard_service_test.dart     (new — 5 tests)

app/lib/ (修改)
├── main.dart                       -- 异步初始化 LanState，包裹 InheritedLan
└── ui/
    ├── widgets/cf_widgets.dart     -- DevicesPanel 新增 liveDevices 可选参数
    └── screens/home_screen.dart   -- 从 context.lanState 读取真实设备列表
```

---

### Task 1: 添加依赖 + DeviceIdentity

**Files:**
- Modify: `app/pubspec.yaml`
- Create: `app/lib/core/device/device_identity.dart`
- Create: `app/test/device_identity_test.dart`

- [ ] **Step 1: 在 pubspec.yaml 的 dependencies 块中添加五个依赖**

完整替换 `dependencies:` 块为：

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
```

- [ ] **Step 2: 安装依赖**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter pub get
```

Expected: `Got dependencies!`

- [ ] **Step 3: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/device
```

- [ ] **Step 4: 创建 `app/lib/core/device/device_identity.dart`**

```dart
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class DeviceIdentity {
  final String id;
  final String name;
  final String platform;

  const DeviceIdentity({
    required this.id,
    required this.name,
    required this.platform,
  });

  static Future<DeviceIdentity> load() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('cf_device_id');
    if (id == null) {
      id = const Uuid().v4();
      await prefs.setString('cf_device_id', id);
    }
    return DeviceIdentity(
      id: id,
      name: Platform.localHostname,
      platform: Platform.operatingSystem,
    );
  }

  Map<String, dynamic> toJson() => {
    'deviceId': id,
    'name': name,
    'platform': platform,
    'httpPort': 47778,
  };
}
```

- [ ] **Step 5: 创建 `app/test/device_identity_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/device/device_identity.dart';

void main() {
  group('DeviceIdentity', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('generates a UUID v4 on first load', () async {
      final d = await DeviceIdentity.load();
      expect(d.id, hasLength(36));
      expect(d.id, matches(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ));
    });

    test('returns same id on repeated loads', () async {
      final d1 = await DeviceIdentity.load();
      final d2 = await DeviceIdentity.load();
      expect(d2.id, equals(d1.id));
    });

    test('name is non-empty', () async {
      final d = await DeviceIdentity.load();
      expect(d.name, isNotEmpty);
    });

    test('toJson includes all required fields with correct httpPort', () {
      const d = DeviceIdentity(id: 'test-uuid', name: 'MyMac', platform: 'macos');
      final j = d.toJson();
      expect(j['deviceId'], 'test-uuid');
      expect(j['name'], 'MyMac');
      expect(j['platform'], 'macos');
      expect(j['httpPort'], 47778);
    });
  });
}
```

- [ ] **Step 6: 运行测试确认通过**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/device_identity_test.dart
```

Expected: `4 tests passed`

- [ ] **Step 7: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/pubspec.yaml app/pubspec.lock app/lib/core/device/ app/test/device_identity_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add device identity with persistent uuid"
```

---

### Task 2: LanPeer + LanPeerRegistry

**Files:**
- Create: `app/lib/core/lan/lan_peer.dart`
- Create: `app/lib/core/lan/lan_peer_registry.dart`
- Create: `app/test/lan_peer_registry_test.dart`

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/lan
```

- [ ] **Step 2: 创建 `app/lib/core/lan/lan_peer.dart`**

```dart
const int kLanDiscoveryPort = 47777;
const int kLanHttpPort = 47778;

class LanPeer {
  final String deviceId;
  final String name;
  final String platform;
  final String ip;
  final int httpPort;
  final DateTime lastSeen;

  const LanPeer({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.ip,
    required this.httpPort,
    required this.lastSeen,
  });

  LanPeer refresh() => LanPeer(
    deviceId: deviceId,
    name: name,
    platform: platform,
    ip: ip,
    httpPort: httpPort,
    lastSeen: DateTime.now(),
  );

  bool get isOnline => DateTime.now().difference(lastSeen).inSeconds < 10;

  Uri get clipUri => Uri.parse('http://$ip:$httpPort/clip');
}
```

- [ ] **Step 3: 创建 `app/lib/core/lan/lan_peer_registry.dart`**

```dart
import 'package:flutter/foundation.dart';
import 'lan_peer.dart';

class LanPeerRegistry extends ChangeNotifier {
  final Map<String, LanPeer> _peers = {};

  List<LanPeer> get peers => _peers.values.toList();
  List<LanPeer> get onlinePeers => peers.where((p) => p.isOnline).toList();

  void upsert(LanPeer peer) {
    _peers[peer.deviceId] = peer;
    notifyListeners();
  }

  void prune() {
    final before = _peers.length;
    _peers.removeWhere((_, p) => !p.isOnline);
    if (_peers.length != before) notifyListeners();
  }
}
```

- [ ] **Step 4: 创建 `app/test/lan_peer_registry_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/lan/lan_peer.dart';
import 'package:clipflow/core/lan/lan_peer_registry.dart';

LanPeer _peer({String id = 'dev-1', bool stale = false}) => LanPeer(
  deviceId: id,
  name: 'Test',
  platform: 'macos',
  ip: '192.168.1.10',
  httpPort: kLanHttpPort,
  lastSeen: stale
      ? DateTime.now().subtract(const Duration(seconds: 15))
      : DateTime.now(),
);

void main() {
  group('LanPeerRegistry', () {
    test('upsert adds a new peer', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer());
      expect(reg.peers, hasLength(1));
    });

    test('upsert with same deviceId deduplicates', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer());
      reg.upsert(_peer());
      expect(reg.peers, hasLength(1));
    });

    test('prune removes stale peers and keeps live ones', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer(id: 'live'));
      reg.upsert(_peer(id: 'stale', stale: true));
      reg.prune();
      expect(reg.peers, hasLength(1));
      expect(reg.peers.first.deviceId, 'live');
    });

    test('onlinePeers excludes stale peers without explicit prune', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer(id: 'live'));
      reg.upsert(_peer(id: 'stale', stale: true));
      expect(reg.onlinePeers, hasLength(1));
    });

    test('notifies listeners on upsert', () {
      final reg = LanPeerRegistry();
      int calls = 0;
      reg.addListener(() => calls++);
      reg.upsert(_peer());
      expect(calls, 1);
    });

    test('notifies listeners on prune when peers removed', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer(stale: true));
      int calls = 0;
      reg.addListener(() => calls++);
      reg.prune();
      expect(calls, 1);
    });
  });
}
```

- [ ] **Step 5: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/lan_peer_registry_test.dart
```

Expected: `6 tests passed`

- [ ] **Step 6: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/lan/lan_peer.dart app/lib/core/lan/lan_peer_registry.dart app/test/lan_peer_registry_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add lan peer model and registry with ttl"
```

---

### Task 3: LanBeacon（UDP 广播）

**Files:**
- Create: `app/lib/core/lan/lan_beacon.dart`
- Create: `app/test/lan_beacon_test.dart`

- [ ] **Step 1: 创建 `app/lib/core/lan/lan_beacon.dart`**

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../device/device_identity.dart';
import 'lan_peer.dart';

class LanBeacon {
  final DeviceIdentity identity;
  final void Function(LanPeer) onPeerDiscovered;

  RawDatagramSocket? _socket;
  Timer? _broadcastTimer;

  LanBeacon({required this.identity, required this.onPeerDiscovered});

  Future<void> start() async {
    _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      kLanDiscoveryPort,
      reuseAddress: true,
      reusePort: true,
    );
    _socket!.broadcastEnabled = true;
    _socket!.listen(_onSocketEvent);

    _broadcastTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _broadcast(),
    );
    _broadcast();
  }

  void _onSocketEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final dg = _socket?.receive();
    if (dg == null) return;
    final peer = parseDatagram(dg.data, dg.address.address, identity.id);
    if (peer != null) onPeerDiscovered(peer);
  }

  void _broadcast() {
    final payload = utf8.encode(jsonEncode(identity.toJson()));
    _socket?.send(
      payload,
      InternetAddress('255.255.255.255'),
      kLanDiscoveryPort,
    );
  }

  void stop() {
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
    _socket?.close();
    _socket = null;
  }
}

/// 纯函数，可在单元测试中直接调用，无需真实网络。
LanPeer? parseDatagram(List<int> data, String senderIp, String ownDeviceId) {
  try {
    final json = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
    final deviceId = json['deviceId'] as String?;
    if (deviceId == null || deviceId == ownDeviceId) return null;
    return LanPeer(
      deviceId: deviceId,
      name: json['name'] as String? ?? 'Unknown',
      platform: json['platform'] as String? ?? 'unknown',
      ip: senderIp,
      httpPort: (json['httpPort'] as int?) ?? kLanHttpPort,
      lastSeen: DateTime.now(),
    );
  } catch (_) {
    return null;
  }
}
```

- [ ] **Step 2: 创建 `app/test/lan_beacon_test.dart`**

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/lan/lan_beacon.dart';
import 'package:clipflow/core/lan/lan_peer.dart';

void main() {
  group('parseDatagram', () {
    final validPayload = utf8.encode(jsonEncode({
      'deviceId': 'peer-1',
      'name': 'Peer Mac',
      'platform': 'macos',
      'httpPort': 47778,
    }));

    test('parses valid datagram into LanPeer', () {
      final peer = parseDatagram(validPayload, '192.168.1.5', 'self-id');
      expect(peer, isNotNull);
      expect(peer!.deviceId, 'peer-1');
      expect(peer.ip, '192.168.1.5');
      expect(peer.httpPort, 47778);
      expect(peer.name, 'Peer Mac');
    });

    test('returns null when deviceId matches own id (ignore self)', () {
      final peer = parseDatagram(validPayload, '192.168.1.5', 'peer-1');
      expect(peer, isNull);
    });

    test('returns null for malformed JSON', () {
      final peer = parseDatagram(utf8.encode('not json at all'), '192.168.1.5', 'self');
      expect(peer, isNull);
    });

    test('returns null when deviceId field is missing', () {
      final payload = utf8.encode(jsonEncode({'name': 'No ID'}));
      final peer = parseDatagram(payload, '192.168.1.5', 'self');
      expect(peer, isNull);
    });

    test('uses kLanHttpPort as fallback when httpPort missing in payload', () {
      final payload = utf8.encode(jsonEncode({
        'deviceId': 'p',
        'name': 'N',
        'platform': 'macos',
      }));
      final peer = parseDatagram(payload, '192.168.1.5', 'self');
      expect(peer!.httpPort, kLanHttpPort);
    });
  });
}
```

- [ ] **Step 3: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/lan_beacon_test.dart
```

Expected: `5 tests passed`

- [ ] **Step 4: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/lan/lan_beacon.dart app/test/lan_beacon_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add lan beacon with udp broadcast discovery"
```

---

### Task 4: LanHttpServer + ClipPayload

**Files:**
- Create: `app/lib/core/lan/lan_http_server.dart`
- Create: `app/test/lan_http_server_test.dart`

- [ ] **Step 1: 创建 `app/lib/core/lan/lan_http_server.dart`**

```dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'lan_peer.dart';

class ClipPayload {
  final String clipId;
  final String type;
  final String content;

  ClipPayload({required this.clipId, required this.type, required this.content});

  factory ClipPayload.fromJson(Map<String, dynamic> j) {
    final clipId = j['clipId'];
    final type = j['type'];
    final content = j['content'];
    if (clipId is! String || type is! String || content is! String) {
      throw const FormatException('missing required fields');
    }
    return ClipPayload(clipId: clipId, type: type, content: content);
  }

  Map<String, dynamic> toJson() => {
    'clipId': clipId,
    'type': type,
    'content': content,
  };
}

class LanHttpServer {
  final void Function(ClipPayload) onClipReceived;

  HttpServer? _server;

  LanHttpServer({required this.onClipReceived});

  Future<void> start() async {
    final router = Router()
      ..get('/ping', (_) => Response.ok('pong'))
      ..post('/clip', _handleClip);

    final handler = const Pipeline()
        .addMiddleware(createMiddleware(
          errorHandler: (err, st) => Response.internalServerError(),
        ))
        .addHandler(router.call);

    _server = await shelf_io.serve(handler, InternetAddress.anyIPv4, kLanHttpPort);
  }

  Future<Response> _handleClip(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      onClipReceived(ClipPayload.fromJson(json));
      return Response.ok('ok');
    } on FormatException {
      return Response(400, body: 'bad request');
    } catch (_) {
      return Response(400, body: 'bad request');
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
```

- [ ] **Step 2: 创建 `app/test/lan_http_server_test.dart`**

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:clipflow/core/lan/lan_http_server.dart';
import 'package:clipflow/core/lan/lan_peer.dart';

void main() {
  group('ClipPayload', () {
    test('fromJson parses valid payload', () {
      final p = ClipPayload.fromJson({
        'clipId': 'abc',
        'type': 'text',
        'content': 'hello',
      });
      expect(p.content, 'hello');
      expect(p.clipId, 'abc');
    });

    test('fromJson throws FormatException when clipId missing', () {
      expect(
        () => ClipPayload.fromJson({'type': 'text', 'content': 'hello'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('fromJson throws FormatException when content missing', () {
      expect(
        () => ClipPayload.fromJson({'clipId': 'abc', 'type': 'text'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('toJson roundtrip preserves all fields', () {
      final p = ClipPayload(clipId: 'id1', type: 'text', content: 'world');
      final p2 = ClipPayload.fromJson(p.toJson());
      expect(p2.content, 'world');
      expect(p2.clipId, 'id1');
    });
  });

  group('LanHttpServer', () {
    late LanHttpServer server;
    late List<ClipPayload> received;

    setUp(() {
      received = [];
      server = LanHttpServer(onClipReceived: (p) => received.add(p));
    });

    tearDown(() => server.stop());

    test('POST /clip returns 200 and invokes callback with parsed payload', () async {
      await server.start();
      final response = await http.post(
        Uri.parse('http://127.0.0.1:$kLanHttpPort/clip'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'clipId': 'test-id', 'type': 'text', 'content': 'sync me'}),
      );
      expect(response.statusCode, 200);
      expect(received, hasLength(1));
      expect(received.first.content, 'sync me');
    });

    test('GET /ping returns 200 pong', () async {
      await server.start();
      final response = await http.get(
        Uri.parse('http://127.0.0.1:$kLanHttpPort/ping'),
      );
      expect(response.statusCode, 200);
      expect(response.body, 'pong');
    });

    test('POST /clip with non-JSON body returns 400 and no callback', () async {
      await server.start();
      final response = await http.post(
        Uri.parse('http://127.0.0.1:$kLanHttpPort/clip'),
        headers: {'Content-Type': 'application/json'},
        body: 'not-json',
      );
      expect(response.statusCode, 400);
      expect(received, isEmpty);
    });
  });
}
```

- [ ] **Step 3: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/lan_http_server_test.dart
```

Expected: `7 tests passed`

- [ ] **Step 4: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/lan/lan_http_server.dart app/test/lan_http_server_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add lan http server with post /clip endpoint"
```

---

### Task 5: ClipboardService

**Files:**
- Create: `app/lib/core/clipboard/clipboard_service.dart`
- Create: `app/test/clipboard_service_test.dart`

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/clipboard
```

- [ ] **Step 2: 创建 `app/lib/core/clipboard/clipboard_service.dart`**

```dart
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

class ClipEvent {
  final String clipId;
  final String content;
  ClipEvent({required this.clipId, required this.content});
}

typedef ClipReader = Future<String?> Function();
typedef ClipWriter = Future<void> Function(String text);

class ClipboardService {
  final ClipReader _read;
  final ClipWriter _write;

  final _controller = StreamController<ClipEvent>.broadcast();
  Stream<ClipEvent> get onClip => _controller.stream;

  Timer? _timer;
  String? _lastContent;
  static const _uuid = Uuid();

  ClipboardService({ClipReader? read, ClipWriter? write})
      : _read = read ?? _defaultRead,
        _write = write ?? _defaultWrite;

  static Future<String?> _defaultRead() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  static Future<void> _defaultWrite(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  void start() {
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (!_controller.isClosed) _controller.close();
  }

  /// 将对等设备发来的内容写入剪贴板，更新 _lastContent 防止回环推送。
  Future<void> setFromPeer(String text, String clipId) async {
    _lastContent = text;
    await _write(text);
  }

  /// public 方便测试直接调用，不依赖 Timer。
  Future<void> poll() async {
    final text = await _read();
    if (text == null || text.isEmpty) return;
    if (text == _lastContent) return;
    _lastContent = text;
    _controller.add(ClipEvent(clipId: _uuid.v4(), content: text));
  }
}
```

- [ ] **Step 3: 创建 `app/test/clipboard_service_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/clipboard/clipboard_service.dart';

void main() {
  group('ClipboardService', () {
    test('emits ClipEvent on first non-empty poll', () async {
      final svc = ClipboardService(
        read: () async => 'hello',
        write: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, hasLength(1));
      expect(events.first.content, 'hello');
      expect(events.first.clipId, hasLength(36));
    });

    test('does not emit when content is unchanged on second poll', () async {
      final svc = ClipboardService(
        read: () async => 'same',
        write: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();
      await svc.poll();

      expect(events, hasLength(1));
    });

    test('emits again when content changes', () async {
      var content = 'first';
      final svc = ClipboardService(
        read: () async => content,
        write: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();
      content = 'second';
      await svc.poll();

      expect(events, hasLength(2));
      expect(events.last.content, 'second');
    });

    test('does not emit when content is empty string', () async {
      final svc = ClipboardService(
        read: () async => '',
        write: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, isEmpty);
    });

    test('setFromPeer prevents re-emission of peer content on next poll', () async {
      var content = 'initial';
      final svc = ClipboardService(
        read: () async => content,
        write: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll(); // emits 'initial'

      content = 'from peer';
      await svc.setFromPeer('from peer', 'peer-clip-id');
      await svc.poll(); // _lastContent == 'from peer', no re-emit

      expect(events, hasLength(1));
    });
  });
}
```

- [ ] **Step 4: 运行测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/clipboard_service_test.dart
```

Expected: `5 tests passed`

- [ ] **Step 5: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/clipboard/ app/test/clipboard_service_test.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add clipboard service with injectable reader/writer"
```

---

### Task 6: SyncOrchestrator

**Files:**
- Create: `app/lib/core/sync/sync_orchestrator.dart`

（SyncOrchestrator 是集成胶水层，组件已有独立测试。此 Task 无额外单元测试，由 Task 8 手动集成验证。）

- [ ] **Step 1: 创建目录**

```bash
mkdir -p /Users/yanwenjie/private_projects/clipflow/app/lib/core/sync
```

- [ ] **Step 2: 创建 `app/lib/core/sync/sync_orchestrator.dart`**

```dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../device/device_identity.dart';
import '../lan/lan_beacon.dart';
import '../lan/lan_http_server.dart';
import '../lan/lan_peer_registry.dart';
import '../clipboard/clipboard_service.dart';

class SyncOrchestrator {
  final DeviceIdentity identity;
  final LanPeerRegistry registry;
  final ClipboardService clipboard;
  final http.Client _http;

  late final LanBeacon _beacon;
  late final LanHttpServer _server;
  Timer? _pruneTimer;
  StreamSubscription<ClipEvent>? _clipSub;

  SyncOrchestrator({
    required this.identity,
    required this.registry,
    required this.clipboard,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client() {
    _beacon = LanBeacon(
      identity: identity,
      onPeerDiscovered: registry.upsert,
    );
    _server = LanHttpServer(onClipReceived: _onClipReceived);
  }

  void _onClipReceived(ClipPayload payload) {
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
      } catch (_) {
        // 对单个对等设备的失败不影响其他设备
      }
    }
  }

  Future<void> stop() async {
    _pruneTimer?.cancel();
    await _clipSub?.cancel();
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    _http.close();
  }
}
```

- [ ] **Step 3: 验证分析无错误**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze lib/core/sync/sync_orchestrator.dart
```

Expected: `No issues found!`

- [ ] **Step 4: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/sync/sync_orchestrator.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): add sync orchestrator wiring lan beacon, server, clipboard"
```

---

### Task 7: LanState + InheritedLan + UI 接入

**Files:**
- Create: `app/lib/core/sync/lan_state.dart`
- Modify: `app/lib/main.dart`
- Modify: `app/lib/ui/widgets/cf_widgets.dart` （DevicesPanel）
- Modify: `app/lib/ui/screens/home_screen.dart` （传入真实设备列表）

- [ ] **Step 1: 创建 `app/lib/core/sync/lan_state.dart`**

```dart
import 'package:flutter/widgets.dart';
import '../lan/lan_peer.dart';
import '../lan/lan_peer_registry.dart';
import 'sync_orchestrator.dart';

class LanState extends ChangeNotifier {
  final SyncOrchestrator orchestrator;
  final LanPeerRegistry registry;

  LanState({required this.orchestrator, required this.registry}) {
    registry.addListener(notifyListeners);
  }

  List<LanPeer> get peers => registry.peers;

  Future<void> start() => orchestrator.start();
  Future<void> stop() => orchestrator.stop();

  @override
  void dispose() {
    registry.removeListener(notifyListeners);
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

- [ ] **Step 2: 修改 `app/lib/main.dart` — 在 `_ClipFlowAppState` 中异步初始化 LanState**

在文件顶部添加 import：

```dart
import 'core/device/device_identity.dart';
import 'core/lan/lan_peer_registry.dart';
import 'core/clipboard/clipboard_service.dart';
import 'core/sync/sync_orchestrator.dart';
import 'core/sync/lan_state.dart';
```

在 `_ClipFlowAppState` 中添加字段和初始化：

```dart
class _ClipFlowAppState extends State<ClipFlowApp> {
  final _appState = AppState();
  LanState? _lanState;

  @override
  void initState() {
    super.initState();
    _appState.addListener(() => setState(() {}));
    _initLan();
  }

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

  @override
  void dispose() {
    _lanState?.stop();
    _lanState?.dispose();
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cf = _appState.theme;
    final app = MaterialApp(
      title: 'ClipFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme(
          brightness: cf.isDark ? Brightness.dark : Brightness.light,
          primary: cf.accent, onPrimary: cf.onAccent,
          secondary: cf.accent, onSecondary: cf.onAccent,
          surface: cf.surface, onSurface: cf.text,
          error: const Color(0xFFE11D48), onError: Colors.white,
        ),
        scaffoldBackgroundColor: cf.bg,
        snackBarTheme: SnackBarThemeData(
          backgroundColor: cf.text,
          contentTextStyle: cfUI(color: cf.bg),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rPill)),
          behavior: SnackBarBehavior.floating,
        ),
      ),
      builder: (context, child) => _AppShell(appState: _appState, child: child!),
      home: const Scaffold(body: HomeScreen()),
    );

    Widget tree = CfInheritedTheme(data: cf, child: app);
    if (_lanState != null) {
      tree = InheritedLan(state: _lanState!, child: tree);
    }
    return tree;
  }
}
```

- [ ] **Step 3: 修改 `app/lib/ui/widgets/cf_widgets.dart` — DevicesPanel 接受 liveDevices 参数**

找到 `class DevicesPanel extends StatelessWidget` 并替换整个类：

```dart
class DevicesPanel extends StatelessWidget {
  /// 若不为 null，展示真实发现的设备；否则展示 kDevices 示例数据。
  final List<DeviceInfo>? liveDevices;
  const DevicesPanel({super.key, this.liveDevices});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final devices = liveDevices ?? kDevices;
    final onlineCount = devices.where((d) => d.online).length;
    return Container(
      decoration: cardDecoration(t),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHeader(
          title: '设备',
          titleEn: 'Devices',
          count: '$onlineCount / ${devices.length}',
          linkLabel: '管理',
          onLink: () {},
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: Column(
            children: devices.map((d) => _DeviceRow(device: d)).toList(),
          ),
        ),
      ]),
    );
  }
}
```

- [ ] **Step 4: 修改 `app/lib/ui/screens/home_screen.dart` — 从 LanState 获取真实设备列表**

在文件顶部添加 import：

```dart
import '../../core/sync/lan_state.dart';
import '../../core/lan/lan_peer.dart';
import '../../core/models/ui_models.dart' show DeviceInfo, DeviceType;
```

在文件中添加两个辅助函数（放在类定义之前）：

```dart
DeviceType _platformToDeviceType(String platform) => switch (platform) {
  'macos' => DeviceType.laptop,
  'ios' => DeviceType.phone,
  'android' => DeviceType.phone,
  'windows' || 'linux' => DeviceType.desktop,
  _ => DeviceType.laptop,
};

DeviceInfo _peerToDeviceInfo(LanPeer peer) => DeviceInfo(
  name: peer.name,
  type: _platformToDeviceType(peer.platform),
  subtitle: '${peer.platform} · LAN 直连',
  online: peer.isOnline,
);
```

在 `_BentoGrid.build()` 中，将 `const DevicesPanel()` 替换为：

```dart
// 在 _BentoGrid 中：
Builder(builder: (context) {
  final liveDevices = context.lanState?.peers.map(_peerToDeviceInfo).toList();
  return DevicesPanel(liveDevices: liveDevices);
}),
```

类似地在 `_PhoneHome` 的手机布局中，将 `const DevicesPanel()` 替换为：

```dart
Builder(builder: (context) {
  final liveDevices = context.lanState?.peers.map(_peerToDeviceInfo).toList();
  return DevicesPanel(liveDevices: liveDevices);
}),
```

- [ ] **Step 5: 运行全量测试**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter test test/theme_test.dart test/widgets_test.dart test/device_identity_test.dart test/lan_peer_registry_test.dart test/lan_beacon_test.dart test/lan_http_server_test.dart test/clipboard_service_test.dart
```

Expected: 所有测试通过（约 47 个）

- [ ] **Step 6: flutter analyze**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter analyze lib/
```

Expected: No errors

- [ ] **Step 7: Commit**

```bash
git -C /Users/yanwenjie/private_projects/clipflow add app/lib/core/sync/lan_state.dart app/lib/main.dart app/lib/ui/widgets/cf_widgets.dart app/lib/ui/screens/home_screen.dart
git -C /Users/yanwenjie/private_projects/clipflow commit -m "feat(app): wire lan state to ui, show real discovered peers"
```

---

### Task 8: 全量测试 + macOS 运行 + 手动集成验证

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

- [ ] **Step 3: 构建运行 macOS**

```bash
cd /Users/yanwenjie/private_projects/clipflow/app && flutter run -d macos
```

- [ ] **Step 4: 单机自检清单**（单台 Mac 上验证基础功能）

```
- [ ] 应用正常启动，无崩溃
- [ ] DevicesPanel 初始为空（无对等设备）而非展示 kDevices 示例数据
- [ ] 复制文字后控制台无报错（ClipboardService 轮询正常）
- [ ] flutter analyze 无 error
```

- [ ] **Step 5: 双机集成验证**（两台 Mac 在同一 Wi-Fi 网络）

```
准备：
  Mac A：运行 flutter run -d macos
  Mac B：运行 flutter run -d macos（不同机器，无端口冲突）

验证步骤：
  1. 等待约 5 秒 → 两台设备的 DevicesPanel 都显示对方设备（在线绿点）
  2. 在 Mac A 复制文字 → Mac B 剪贴板内容变为该文字（Cmd+V 验证）
  3. 在 Mac B 复制文字 → Mac A 剪贴板内容同步
  4. 关闭 Mac B → Mac A 的 DevicesPanel 在 10 秒内设备变为离线（灰点）或消失
  5. 重启 Mac B → Mac A 的 DevicesPanel 重新显示 Mac B 在线
```

---

## 自查

**Spec 覆盖（对照 docs/DESIGN.md 和 clipflow-design.md 第 6 节）：**

| 需求 | 覆盖 Task |
|---|---|
| UDP 广播发现（47777 端口，每 3 秒） | Task 3 |
| 广播载荷 `{deviceId, name, platform, httpPort}` | Task 1 + 3 |
| 剪贴板变化检测（桌面 ~500ms 轮询） | Task 5 |
| POST /clip 发送到 LAN 对等设备 | Task 4 + 6 |
| 防回环（不重推从对等设备收到的内容） | Task 5 `setFromPeer` |
| LAN 对等设备在 DevicesPanel 显示 | Task 7 |
| 设备离线自动剔除（TTL） | Task 2 `prune` |

**范围外（明确推迟）：**
- mDNS（iOS 支持）→ Plan 5
- AES-GCM + X25519 加密配对 → 安全加固计划
- 图片/文件剪贴板 → Plan 4
- Android/iOS 剪贴板 → Plan 5
