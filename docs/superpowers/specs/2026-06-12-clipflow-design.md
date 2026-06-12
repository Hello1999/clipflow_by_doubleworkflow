# ClipFlow — 产品设计规格

**日期：** 2026-06-12  
**状态：** 已确认  
**技术栈：** Flutter（客户端）· Spring Boot 3 / Java 21（后端）· PostgreSQL

---

## 1. 产品概述

ClipFlow 是一款跨平台剪贴板同步与文件传输工具，面向单一用户的多台设备。主要在局域网内运行，云端中继作为备用通道。

**核心原则：**
- LAN 模式永远免费，无需账号（匿名配对即用）
- 云端 relay 需要账号；只有带宽消耗型的中继功能才需要 Pro
- 端对端加密：服务器只转发密文，永远看不到明文内容
- LAN 优先：同网段内始终优先走 LAN 通道

---

## 2. 使用场景

单人多设备（例如 MacBook + iPhone + Windows 工作机）。用户在一台设备上复制文字或图片，其他在线设备自动收到（桌面端）或通过点击通知接收（移动端 / iOS）。

文件传输为手动触发：用户选择文件后发送到指定设备。

---

## 3. 账号模型

| 功能 | 无账号（仅 LAN） | 免费账号 | Pro 账号 |
|---|---|---|---|
| LAN 剪贴板同步 | ✓ | ✓ | ✓ |
| LAN 文件传输 | ✓（无限制） | ✓（无限制） | ✓（无限制） |
| 云端 relay（文本/图片） | ✗ | ✓（≤5 MB/条） | ✓（≤500 MB/条） |
| 云端 relay（文件） | ✗ | ✗ | ✓（≤500 MB） |
| 云端最多设备数 | — | 3 台 | 10 台 |
| 离线消息保留时长 | — | 24 小时 | 7 天 |
| 剪贴板历史云同步 | ✗ | ✗ | ✓（最近 1000 条） |

注册方式：邮箱 + 密码（BCrypt + JWT）。第三方登录后续可选接入。

---

## 4. 平台支持

所有平台同等对待；iOS 和 Android 因操作系统限制，能力有所降级。

| 平台 | 剪贴板 | 后台运行 | LAN 发现 | 能力等级 |
|---|---|---|---|---|
| macOS | 完整（NSPasteboard） | Menu Bar 常驻 | UDP 广播 + mDNS | 最高 |
| Windows | 完整（Win32） | 系统托盘常驻 | UDP 广播 | 最高 |
| Linux | X11 完整 / Wayland 受限 | systemd user service | UDP 广播 | 较高（Wayland 降级） |
| Android | 仅前台可用（Android 10+） | 前台服务 | UDP 广播 | 中等 |
| iOS | 前台 + 用户手势（iOS 16+） | 无（仅 APNs 唤醒） | 仅 mDNS | 受限 |

**Linux Wayland：** 系统不允许后台应用读取剪贴板。Wayland 环境下剪贴板同步降级为手动触发模式。

**Android：** 需开启前台服务（系统显示常驻通知）以保持进程存活。部分厂商 ROM（MIUI、ColorOS）会激进杀后台，应用需引导用户将 ClipFlow 加入电池白名单。

**iOS：** iOS 16+ 读写剪贴板时系统会强制显示「X 从 ClipFlow 粘贴」横幅，无法消除。同步流程为：其他设备复制 → APNs 推送到 iOS → 用户点击通知 → App 进入前台 → 内容写入剪贴板（横幅出现）。

---

## 5. 双轨架构

ClipFlow 使用两条独立的传输轨道。客户端自动在 LAN 可用时优先选择 LAN，超时 3 秒后降级到云端，LAN 恢复后无感切回。

```
┌─────────────────────────────────────────┐
│              Flutter 客户端              │
│       SyncOrchestrator（轨道调度）        │
└──────────────┬──────────────────────────┘
               │
   ┌───────────┴───────────┐
   │                       │
   ▼                       ▼
LAN 轨道                云端轨道
UDP :47777 广播发现     WebSocket /ws/relay
mDNS _clipflow._tcp    JWT 鉴权
HTTP :47778 直传        Spring Boot 中继
匿名 · 离线可用          账号 · E2E · Pro 配额
```

---

## 6. LAN 轨道

### 6.1 设备发现

两个通道同时运行：

- **UDP 广播**（端口 47777，每 3 秒）：载荷 `{deviceId, name, platform, httpPort, pubKey}`，用于 macOS、Windows、Linux、Android。
- **mDNS** 服务类型 `_clipflow._tcp`，TXT 记录携带 `deviceId` 和 `pubKey`，用于 iOS（NWBrowser）以及所有平台的兜底发现。

### 6.2 配对流程

配对建立双方信任并完成 ECDH 密钥交换。配对只需进行一次，同网段再次出现时自动重连。

1. 设备 A 在「附近设备」列表中看到设备 B → 点击发起配对 → 发送请求（携带 A 的公钥和设备名）。
2. 设备 B 收到请求 → 弹出接受/拒绝弹窗：**「[设备 A 名称] 想要连接 — [IP] · ClipFlow」**。
3. B 点击接受 → 双方完成 X25519 ECDH 密钥交换。
4. 双方同时显示相同的 **4 个 Emoji 序列**（由共享密钥 hash 前 16 位派生）。用户视觉确认一致后完成配对（可选，建议开启，用于防中间人攻击）。
5. 备选方式：A 显示二维码（编码 A 的公钥），B 扫码直接完成配对，跳过 Emoji 确认步骤。
6. 配对记录 `{deviceId, sharedKeyFingerprint}` 持久化到本地，后续自动重连。

### 6.3 加密层

- **密钥协商：** X25519 ECDH（每对设备配对时一次性协商）
- **数据加密：** AES-256-GCM，每条消息独立 nonce
- **图片与文件分块：** 同一密钥，按 1 MB 分块加密
- **密钥存储：** `flutter_secure_storage`（系统 Keychain / Keystore）

### 6.4 剪贴板同步协议

每次剪贴板变化生成一条 `ClipMessage`：

```
{clipId: UUID, type: "text"|"image", payload: <AES-GCM 密文>, senderId: String, ts: int}
```

- **桌面端（macOS / Windows）：** 每约 500ms 轮询剪贴板 `changeCount`，变化时 POST `/clip` 到所有已配对且 LAN 可见的设备。携带 `clipId` 防止回环重推。
- **Linux X11：** 同桌面端。**Linux Wayland：** 用户手动触发（按钮或快捷键）。
- **Android：** 前台服务内每 1 秒轮询剪贴板，变化时推送，同时接收其他设备推送。
- **iOS（仅接收）：** 收到 APNs 静默推送 → 唤醒 App → 在前台写入剪贴板。

### 6.5 文件传输

仅手动触发（桌面端拖拽或文件选择器，移动端文件选择器）。

- 发送方：POST `/file`，分块上传（1 MB/块，每块独立 AES-GCM 加密）。
- 接收方：显示进度条，完成后写入 Downloads 目录。
- LAN 无大小限制。

---

## 7. 云端轨道

### 7.1 WebSocket 中继

所有已登录设备向 `wss://<host>/ws/relay` 建立持久 WebSocket 连接，通过 `Authorization: Bearer <JWT>` 鉴权。

服务端将每个连接绑定到 `(accountId, deviceId)`，同账号的所有在线设备自动组成一个 session。服务端只转发中继帧，不解密 payload。

中继帧格式：

```json
{
  "type": "clip|file_notify|presence",
  "from": "<deviceId>",
  "to": ["<deviceId>"],
  "payload": "<AES-GCM base64 密文>",
  "clipId": "<UUID>",
  "ts": 1718000000
}
```

`to: []` = 广播给同账号所有其他设备。

### 7.2 云端模式的 E2E 加密

云端模式复用 LAN 配对时建立的 ECDH 密钥。若两台设备从未通过 LAN 配对，则在首次云端通信时进行**在线密钥交换**：设备 A 通过中继上传临时公钥，B 完成 ECDH，此后所有消息均为 E2E 加密。

服务端能观察到的仅有：`accountId`、`deviceId`、密文 blob、消息大小、时间戳。内容完全不可见。

### 7.3 离线消息队列

目标设备离线时，中继将消息存入 PostgreSQL 队列，并设置 TTL（免费账号 24 小时 / Pro 7 天）。设备重新上线时按序投递。

针对 Pro 文件传输：大于 5 MB 的文件不直接存入消息队列，而是将一条小型 `file_notify` 帧（仅含元数据）正常入队；实际文件分块单独存储，接收方重新上线后主动拉取。小于等于 5 MB 的文件内联存入队列。免费账号不支持文件 relay（参见第 3 节）。

FCM（Android）和 APNs（iOS）用于唤醒离线设备。

### 7.4 LAN ↔ 云端自动切换

```
SyncOrchestrator 发送 ClipMessage：
  → 目标设备在 LAN 可见？
      → POST /clip（LAN HTTP）→ 成功 → 完成
      → 3 秒内无响应 → 降级到云端
  → 已登录账号 + WebSocket 连接活跃？
      → 通过 WebSocket 中继 → 完成
  → 否则 → 入本地离线队列（下次 WS 连接时投递）
```

当 LAN 设备重新出现（UDP / mDNS 检测到），调度器立即将后续消息切回 LAN 通道。

---

## 8. 数据模型

### 8.1 客户端（SQLite，通过 Drift）

**clip_items**

| 字段 | 类型 | 说明 |
|---|---|---|
| id | TEXT（UUID） | clipId，用于去重 |
| type | TEXT | `text` 或 `image` |
| payload | TEXT | 文字内容，或图片 base64 |
| source_device_id | TEXT | 来源设备 ID |
| created_at | INTEGER | Unix 毫秒时间戳 |
| is_synced | INTEGER | 0/1 |

**paired_devices**

| 字段 | 类型 | 说明 |
|---|---|---|
| id | TEXT | deviceId |
| name | TEXT | 设备名称 |
| platform | TEXT | macos/windows/linux/android/ios |
| shared_key_ref | TEXT | flutter_secure_storage 中的密钥标识符 |
| last_seen | INTEGER | Unix 毫秒时间戳 |
| trust_level | TEXT | `lan` 或 `cloud` |

**file_transfers**

| 字段 | 类型 | 说明 |
|---|---|---|
| id | TEXT（UUID） | |
| name | TEXT | 文件名 |
| size | INTEGER | 字节数 |
| mime_type | TEXT | |
| status | TEXT | pending/transferring/done/failed |
| progress | REAL | 0.0–1.0 |
| local_path | TEXT | 可为空，完成后填写 |

### 8.2 服务端（PostgreSQL）

- `accounts` — id（UUID）、email、password_hash、is_pro、pro_expires_at、created_at
- `devices` — id（UUID）、account_id、name、platform、public_key、last_seen_at
- `relay_messages` — id、from_device_id、to_device_id、payload_ciphertext（text）、expires_at
- `file_chunks` — transfer_id、chunk_index、data（text/base64）、expires_at
- `group_key_escrow` — account_id（PK）、ciphertext（text）、salt（text）— 零知识密钥备份

---

## 9. Flutter 客户端架构

```
UI 层          ClipHistoryPage · NearbyDevicesPage · FileTransferPage
               SettingsPage · PairingFlow
     ↕ Riverpod Providers
Service 层     ClipboardService   SyncOrchestrator   LanDiscoveryService
               RelayService       FileTransferService CryptoService
               PairingService     NotificationService
     ↕
Platform 层    ClipboardPlatform  TrayPlatform  BackgroundPlatform
（平台适配）    NetworkPlatform  — 统一接口，各平台分别实现
     ↕
Storage 层     Drift（SQLite）  flutter_secure_storage  SharedPreferences
```

**SyncOrchestrator** 是唯一同时了解两条轨道的组件，其他所有 Service 均不感知当前使用哪条轨道。

### 关键包选型

| 用途 | 包 |
|---|---|
| 状态管理 | flutter_riverpod |
| 本地数据库 | drift |
| 安全密钥存储 | flutter_secure_storage |
| WebSocket | web_socket_channel |
| mDNS | multicast_dns |
| 加密（X25519 + AES-GCM） | cryptography |
| HTTP 客户端 | dio |
| 推送通知 | firebase_messaging |
| 桌面托盘 | tray_manager |
| 桌面窗口 | window_manager |

---

## 10. 安全摘要

- **传输层：** 云端流量全程 TLS；LAN 流量在应用层加密（AES-256-GCM）
- **密钥交换：** 每对设备 X25519 ECDH；私钥从不以明文离开设备
- **配对防中间人：** 4 位 Emoji 视觉确认，由共享密钥 hash 派生
- **服务器零知识：** 中继消息为不透明密文 blob，服务器无法读取内容
- **密钥存储：** macOS/iOS Keychain / Android Keystore / Linux libsecret / Windows DPAPI（通过 flutter_secure_storage）
- **鉴权：** BCrypt 密码、短效 JWT（access token）+ refresh token 轮换

---

## 11. 开源与部署

- 后端完全开源（MIT 或 Apache 2.0），支持通过 Docker Compose 自建
- 官方托管实例：`clipflow.app` — 免费套餐 + Pro 订阅
- 自建者配置自己的 FCM / APNs 凭证；官方实例使用 ClipFlow 自己的凭证
- 配置：单一 `application.yml`，所有密钥通过环境变量覆盖

---

## 12. 本版本范围外

- 富文本 / HTML 剪贴板同步
- 多用户 / 团队共享
- 剪贴板历史搜索
- 浏览器扩展
- CLI 客户端
- Windows Store / App Store 上架（首发为直接下载安装包）
