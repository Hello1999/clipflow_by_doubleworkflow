# ClipFlow — Plan 7 设计：Keychain 密钥持久化 + 图片剪贴板同步

**日期：** 2026-06-14  
**范围：** groupKey 安全持久化（冷启动恢复加密）、图片剪贴板同步（macOS + Windows，relay ≤5MB）

---

## 决策摘要

| 问题 | 决策 |
|------|------|
| groupKey 持久化方案 | `flutter_secure_storage`（Keychain/DPAPI），存 base64 编码的 32 字节密钥 |
| 图片剪贴板读写 | `super_clipboard` 包，macOS/Windows 原生格式统一转 PNG 传输 |
| 图片平台范围 | macOS + Windows（桌面优先）；移动端收到 image 帧静默忽略 |
| relay 大小限制 | 超 5 MB 跳过 relay，仍走 LAN，HomeScreen 显示 SnackBar 提示 |
| LAN 图片加密 | 不加密（与 Plan 6 保持一致，LAN 路径全部明文） |
| relay 图片加密 | 与文字相同：有 groupKey 则 AES-GCM，无则明文 base64 |
| 图片去重 | 轻量指纹（length + 前 64 字节滚动 hash），不用 SHA-256 |
| toast 通知机制 | SyncOrchestrator 暴露 `Stream<String> notices`，HomeScreen 订阅显示 SnackBar |

---

## 新增依赖

```yaml
flutter_secure_storage: ^9.0.0   # Keychain / DPAPI / libsecret
super_clipboard: ^0.8.0           # 跨平台剪贴板图片读写
```

---

## 整体架构

### 修改文件

```
app/pubspec.yaml                              -- 新增两个依赖
app/lib/core/account/account_state.dart       -- secure storage 读写 groupKey
app/lib/core/clipboard/clipboard_service.dart -- ClipEvent 加 imageBytes；poll 检图片
app/lib/core/relay/relay_frame.dart           -- RelayFrame + encodeClipFrame 加 clipType
app/lib/core/sync/sync_orchestrator.dart      -- 图片发送/接收；notices stream
app/lib/core/sync/lan_state.dart              -- 暴露 notices
app/lib/ui/screens/home_screen.dart           -- 订阅 notices，显示 SnackBar
app/main.dart                                 -- 初始化 FlutterSecureStorage + 图片 callback
```

### 无新增文件

---

## Section A：Keychain 密钥持久化

### A.1 AccountState 变更

构造函数新增参数：

```dart
static Future<AccountState> load({
  required SettingsService settings,
  required AccountService service,
  required EscrowService escrow,
  required FlutterSecureStorage secureStorage,  // 新增
}) async {
  // ...（原有逻辑）
  // 恢复 token 后，从 secure storage 读取 groupKey
  if (token != null && expiresAt != null && expiresAt.isAfter(DateTime.now())) {
    state._token = token;
    state._loginState = LoginState.loggedIn;
    final stored = await secureStorage.read(key: 'cf_group_key');
    if (stored != null) {
      state.groupKey = base64.decode(stored);
    }
    // stored == null：冷启动无密钥，groupKey 保持 null（降级发明文，与 Plan 6 行为一致）
  }
  // ...
}
```

`_postAuthSetup()` 末尾新增：

```dart
await _secureStorage.write(
  key: 'cf_group_key',
  value: base64.encode(groupKey!),
);
```

`logout()` 新增：

```dart
await _secureStorage.delete(key: 'cf_group_key');
```

`AccountState` 实例字段新增：

```dart
final FlutterSecureStorage _secureStorage;
```

### A.2 main.dart 变更

```dart
const secureStorage = FlutterSecureStorage();
_accountState = await AccountState.load(
  settings: _settingsService!,
  service: AccountService(settings: _settingsService!),
  escrow: escrowService,
  secureStorage: secureStorage,  // 新增
);
```

### A.3 设计决策

> **冷启动有 Keychain → 自动恢复加密。** `load()` 读取 `cf_group_key`，成功则 `groupKey` 非 null，relay 立即以加密模式运行，无需用户重新登录。
>
> **Keychain 为空（首次安装 / 清空）→ 降级明文。** 行为与 Plan 6 相同，用户主动 login 即可恢复加密并写入 Keychain。

---

## Section B：图片剪贴板同步

### B.1 ClipEvent 模型扩展

```dart
class ClipEvent {
  final String clipId;
  final String? content;        // text 事件非 null
  final Uint8List? imageBytes;  // image 事件非 null
  bool get isImage => imageBytes != null;

  ClipEvent.text({required this.clipId, required String text})
      : content = text, imageBytes = null;

  ClipEvent.image({required this.clipId, required Uint8List bytes})
      : content = null, imageBytes = bytes;
}
```

现有代码使用 `event.content` 的地方，在 `isImage == false` 分支内加 `!` 即可编译通过。

### B.2 ClipboardService 扩展

新增类型别名与字段：

```dart
typedef ImageClipReader = Future<Uint8List?> Function();
typedef ImageClipWriter = Future<void> Function(Uint8List);

class ClipboardService {
  final ImageClipReader _readImage;
  final ImageClipWriter _writeImage;
  int? _lastImageFingerprint;

  ClipboardService({
    ClipReader? read,
    ClipWriter? write,
    ImageClipReader? readImage,
    ImageClipWriter? writeImage,
  }) : _read = read ?? _defaultRead,
       _write = write ?? _defaultWrite,
       _readImage = readImage ?? _defaultReadImage,
       _writeImage = writeImage ?? _defaultWriteImage;
}
```

**指纹计算（轻量，O(1) 空间）：**

```dart
int _imageFingerprint(Uint8List b) {
  int h = b.length;
  final n = b.length.clamp(0, 64);
  for (var i = 0; i < n; i++) h = h * 31 + b[i];
  return h;
}
```

**poll() 逻辑（图片优先）：**

```dart
Future<void> poll() async {
  // 1. 检查图片
  final imgBytes = await _readImage();
  if (imgBytes != null && imgBytes.isNotEmpty) {
    final fp = _imageFingerprint(imgBytes);
    if (fp != _lastImageFingerprint) {
      _lastImageFingerprint = fp;
      _controller.add(ClipEvent.image(clipId: _uuid.v4(), bytes: imgBytes));
      return; // 本次 poll 不再检查文字
    }
    return; // 同图，直接 return，不走文字检测
  }
  // 2. 检查文字（原有逻辑）
  final text = await _read();
  if (text == null || text.isEmpty) return;
  if (text == _lastContent) return;
  _lastContent = text;
  _controller.add(ClipEvent.text(clipId: _uuid.v4(), text: text));
}
```

> **注：** 图片存在时跳过文字检测，避免剪贴板同时含图片+文字时重复触发。macOS 截图后剪贴板只含图片，不会误当文字处理。

**新增 setImageFromPeer：**

```dart
Future<void> setImageFromPeer(Uint8List bytes, String clipId) async {
  _lastImageFingerprint = _imageFingerprint(bytes);
  await _writeImage(bytes);
}
```

**默认图片实现（使用 super_clipboard）：**

```dart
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
```

### B.3 RelayFrame + encodeClipFrame 扩展

```dart
class RelayFrame {
  final String type;
  final String from;
  final String? payload;
  final String? clipId;
  final String clipType;  // 新增，默认 'text'
  final int ts;

  const RelayFrame({
    required this.type,
    required this.from,
    this.payload,
    this.clipId,
    this.clipType = 'text',  // 向后兼容
    this.ts = 0,
  });
}

// decodeFrame 中：
clipType: (map['clipType'] as String?) ?? 'text',

// encodeClipFrame 新增参数：
String encodeClipFrame(String payload, {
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
```

### B.4 SyncOrchestrator 变更

**新增 notices stream：**

```dart
final _notices = StreamController<String>.broadcast();
Stream<String> get notices => _notices.stream;
```

`stop()` 中 `await _notices.close()`。

**`_sendToAll()` 图片分支：**

```dart
Future<void> _sendToAll(ClipEvent event) async {
  if (event.isImage) {
    final raw = event.imageBytes!;
    // LAN：明文 base64，无大小限制
    final lanContent = base64.encode(raw);
    final lanBody = jsonEncode({
      'clipId': event.clipId,
      'type': 'image',
      'content': lanContent,
    });
    for (final peer in registry.onlinePeers) {
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: lanBody)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    // Relay：加密（如有 key），超 5 MB 发 notice 并跳过
    final key = accountState.groupKey;
    final String relayPayload;
    if (key != null) {
      relayPayload =
          base64.encode(await CryptoService.encrypt(raw, key));
    } else {
      relayPayload = base64.encode(raw);
    }
    if (raw.length > 5 * 1024 * 1024) {
      _notices.add('图片过大（>5 MB），已通过局域网同步，relay 已跳过');
    } else {
      relay?.sendJson(encodeClipFrame(relayPayload, clipType: 'image'));
    }
    return;
  }
  // 文字分支（原有逻辑，event.content! 安全）
  // ...
}
```

**`_onRelayFrame()` 图片分支：**

```dart
if (frame.clipType == 'image') {
  try {
    final key = accountState.groupKey;
    final Uint8List bytes;
    if (key != null) {
      bytes = await CryptoService.decrypt(base64.decode(frame.payload!), key);
    } else {
      bytes = base64.decode(frame.payload!);
    }
    await clipboard.setImageFromPeer(bytes, frame.clipId ?? frame.from);
  } catch (_) {}
  return;
}
```

**`_onLanClipReceived()` 图片分支：**

```dart
Future<void> _onLanClipReceived(ClipPayload payload) async {
  if (payload.type == 'image') {
    try {
      final bytes = base64.decode(payload.content);
      await clipboard.setImageFromPeer(bytes, payload.clipId);
    } catch (_) {}
    return;
  }
  clipboard.setFromPeer(payload.content, payload.clipId);
}
```

### B.5 LanState 暴露 notices

```dart
Stream<String> get notices => orchestrator.notices;
```

### B.6 HomeScreen 订阅 notices

在 `_HomeScreenState.initState()` 或 `didChangeDependencies()` 中：

```dart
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
```

---

## 测试覆盖

| 文件 | 新增测试数 | 要点 |
|------|-----------|------|
| `account_state_test.dart` | 3 | 冷启动从 secure storage 恢复 groupKey；`_postAuthSetup` 写入；`logout` 删除 |
| `clipboard_service_test.dart` | 4 | 图片 poll 触发 emit；指纹去重（同图不重发）；`setImageFromPeer` 防回环更新指纹；文字检测不受影响 |
| `relay_frame_test.dart` | 2 | `encodeClipFrame` 含 `clipType: 'image'`；`decodeFrame` 旧帧向后兼容默认 'text' |
| `sync_orchestrator_test.dart` | 4 | 图片 LAN 发送（type='image' + base64 content）；relay ≤5MB 发送；relay >5MB 发 notice 不发 relay；接收 image 帧调 `setImageFromPeer` |

---

## 范围外（明确推迟）

- 移动端图片接收 UI（剪贴板历史列表）→ 后续计划
- LAN 路径加密 → 后续计划
- key rotation → 后续计划
- 文件传输 → Plan 8
