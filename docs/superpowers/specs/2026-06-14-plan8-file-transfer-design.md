# ClipFlow — Plan 8 设计：文件传输

**日期：** 2026-06-14  
**范围：** AirDrop 式点对点文件传输，LAN 直连优先，relay 分块兜底，接收存入系统 Downloads

---

## 决策摘要

| 问题 | 决策 |
|------|------|
| 发起方式 | AirDrop 式：发送方选文件 → 在线设备列表 → 接收方确认 |
| 传输路径 | LAN HTTP 优先；LAN 不通时 relay 兜底（大小文件均支持） |
| relay 大文件 | 256KB 分块，每块一个 `file_chunk` 帧，AES-GCM 加密（有 groupKey） |
| 保存路径 | 系统 Downloads 文件夹（`path_provider`） |
| 接收确认 | App 前台：AlertDialog；后台：系统通知（`local_notifier`） |
| 拒绝/超时 | 用户可拒绝；60s 无响应视为超时，发送方 notice 提示 |

---

## 新增依赖

```yaml
file_picker: ^8.0.0        # 系统文件选择器
path_provider: ^2.1.0      # 获取 Downloads 目录
local_notifier: ^0.1.5     # macOS/Windows 系统通知（后台提示）
```

---

## 整体架构

### 新增/修改文件

```
lib/core/file/file_transfer_service.dart   # 核心传输逻辑（新建）
lib/core/file/file_transfer_state.dart     # ChangeNotifier，UI 进度（新建）
lib/core/lan/lan_http_server.dart          # 新增 /file-request、/file-accept、/file-reject、/file/:id
lib/core/sync/sync_orchestrator.dart       # 接入文件 relay 收发
lib/core/relay/relay_frame.dart            # 新增 file_* 帧类型（encodeFileFrame）
lib/ui/screens/home_screen.dart            # 触发发送 + 接收弹窗
lib/main.dart                              # 初始化 FileTransferService + FileTransferState
```

---

## Section A：数据模型

### FileTransfer

```dart
enum TransferStatus { pending, accepted, transferring, done, failed, rejected }

class FileTransfer {
  final String transferId;
  final String fileName;
  final int fileSize;
  final String peerId;
  final bool isOutgoing;
  TransferStatus status;
  int bytesTransferred;

  double get progress =>
      fileSize > 0 ? bytesTransferred / fileSize : 0.0;
}
```

### FileTransferRequest（LAN 和 relay 共用）

```dart
class FileTransferRequest {
  final String transferId;
  final String fileName;
  final int fileSize;
  final String fromDeviceId;
  final String fromDeviceName;
}
```

---

## Section B：FileTransferService

### 接口

```dart
typedef FileWriter = Future<void> Function(String path, Uint8List bytes);
typedef FilePickerFn = Future<File?> Function();

class FileTransferService {
  FileTransferService({
    required LanPeerRegistry registry,
    required AccountState accountState,
    required DeviceIdentity identity,
    http.Client? httpClient,
    FileWriter? fileWriter,
    FilePickerFn? filePicker,
    RelayClient? relay,
  });

  // 发送方：选文件 + 目标 peer
  Future<void> sendFile(File file, LanPeer target);

  // 接收方：LAN 收到请求
  Future<void> onIncomingRequest(FileTransferRequest req, String fromIp);

  // 接收方：relay 收到请求
  Future<void> onRelayRequest(FileTransferRequest req, String fromDeviceId);

  // 用户确认
  Future<void> accept(String transferId);
  Future<void> reject(String transferId);

  // 进度流（UI 订阅）
  Stream<FileTransfer> get transfers;
}
```

### LAN 发送流程

1. `sendFile()` → `POST /file-request` 到目标
2. 超时 60s 无 `/file-accept` → 降级 relay 或失败
3. 收到 `/file-accept` → `POST /file/:id`（`multipart/octet-stream` streaming）
4. 更新 `bytesTransferred` → `transfers.add(...)`

### relay 兜底流程

1. LAN `POST /file-request` 失败 → 发 `file_request` relay 帧
2. 接收方通过 relay 回 `file_accept` 帧
3. 发送方将文件切 256KB 块，顺序发 `file_chunk` 帧
   - `chunkIndex`（0-based）、`totalChunks`、`data`（base64，加密后）
4. 接收方按 `chunkIndex` 缓存，收齐 `totalChunks` 后重组写文件

### relay 帧格式

| `type` | 用途 | 额外字段 |
|--------|------|---------|
| `file_request` | 发起传输请求 | `transferId`, `fileName`, `fileSize`, `fromDeviceName` |
| `file_accept` | 接收方同意 | `transferId` |
| `file_reject` | 接收方拒绝 | `transferId` |
| `file_chunk` | 文件数据块 | `transferId`, `chunkIndex`, `totalChunks`, `data`(base64) |

所有帧通过 `encodeFileFrame(type, {...extraFields})` 编码，`decodeFrame` 统一解析（复用现有）。

### 加密

- relay `file_chunk` 的 `data` 字段：有 `groupKey` 则 AES-GCM 加密原始块，base64 编码；无 key 则直接 base64
- LAN 路径：明文传输（与现有 LAN 策略一致）

---

## Section C：LAN HTTP 新增端点

在 `LanHttpServer` 中新增端点和回调：

```dart
class LanHttpServer {
  // 现有
  final void Function(ClipPayload) onClipReceived;
  // 新增
  final void Function(FileTransferRequest, String fromIp)? onFileRequest;
  final void Function(String transferId)? onFileAccept;
  final void Function(String transferId)? onFileReject;
  final void Function(String transferId, Uint8List bytes)? onFileData;
}
```

新端点：

```
POST /file-request   body: {transferId, fileName, fileSize, fromDeviceId, fromDeviceName}
POST /file-accept    body: {transferId}
POST /file-reject    body: {transferId}
POST /file/:id       body: raw bytes（octet-stream）
```

所有新端点返回 200 OK 或 400 bad request，与现有 `/clip` 风格一致。

---

## Section D：UI 交互

### 发送

- `HomeScreen` 中「发送文件」`GhostButton.onTap`（现已占位）：
  1. 调 `file_picker` 选文件
  2. 弹 `AlertDialog` 展示在线设备列表（`LanState.peers.where(isOnline)`）
  3. 用户选目标 → 调 `FileTransferService.sendFile()`
  4. `TransferPanel` 显示发送进度

### 接收（前台）

- `FileTransferState.pendingIncoming` 不为 null → `HomeScreen` 弹 `AlertDialog`：
  > **"Test Mac 想发送文件"**  
  > `report.pdf`（2.3 MB）  
  > [接受] [拒绝]

### 接收（后台）

- `local_notifier` 发系统通知：「ClipFlow：收到文件 report.pdf，点击打开 App 确认」
- 用户点通知 → App 前台化 → 弹 Dialog

### 进度显示

- `TransferPanel`（`home_screen.dart` 中已有占位 widget）展示活跃传输：
  - 文件名 + 设备名
  - 线性进度条（`FileTransfer.progress`）
  - 完成后显示「已存至 Downloads」

---

## Section E：测试覆盖

| 文件 | 新增测试 | 要点 |
|------|---------|------|
| `test/file_transfer_service_test.dart` | 7 | 见下 |
| `test/relay_frame_test.dart` | 2 | `file_request`/`file_chunk` 编解码 |

**FileTransferService 测试：**

1. `sendFile()` LAN 路径 → `POST /file-request` 包含正确字段
2. LAN request 失败 → 自动降级，发出 `file_request` relay 帧
3. `onIncomingRequest()` → `transfers` stream 发出 `status == pending`
4. `accept()` → LAN 回 `POST /file-accept`
5. `reject()` → `status == rejected`
6. relay `file_chunk` 顺序 4 块 → 重组内容正确
7. relay `file_chunk` 乱序到达 → 按 `chunkIndex` 正确排序

**可测试性保证：**
- `http.Client` 可注入 `MockClient`
- `FileWriter` typedef 注入，避免真实写磁盘
- `FilePickerFn` typedef 注入，避免弹系统 UI
- `relay` 可注入 null（测试 LAN 路径）或 mock

---

## 范围外（明确推迟）

- 传输历史持久化（重启后仍可见）
- 多文件批量发送
- 断点续传
- LAN 路径加密
- 移动端（iOS/Android）发送文件
- 文件夹传输
