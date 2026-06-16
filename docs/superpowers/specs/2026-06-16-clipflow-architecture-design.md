# ClipFlow 架构设计 Spec

**日期：** 2026-06-16  
**范围：** 整体架构、功能边界、数据流、安全模型（不含 UI）

---

## 一、产品定位

跨平台粘贴板同步 + 文件传输工具。

- **平台：** macOS、iOS、Windows、Android、Linux
- **核心功能：** 粘贴板同步与文件传输，并列一等功能
- **连接模式：** LAN 优先，自动回落服务器中转（Relay）
- **账号：** 邮箱/密码注册，支持匿名模式（匿名仅限 LAN）

---

## 二、整体架构

```
┌─────────────────────────────────────────────────────┐
│                   Flutter 客户端                      │
│  macOS / iOS / Windows / Android / Linux             │
│                                                       │
│  ┌──────────┐  ┌──────────┐  ┌──────────────────┐   │
│  │ Clipboard│  │  File    │  │  Device/Pairing  │   │
│  │  Sync    │  │ Transfer │  │    Manager       │   │
│  └────┬─────┘  └────┬─────┘  └────────┬─────────┘   │
│       │              │                 │              │
│  ┌────▼──────────────▼─────────────────▼──────────┐  │
│  │              Transport Layer                    │  │
│  │   LAN Direct (TCP)  |  Relay (TCP over server) │  │
│  └────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────┘
                         │
                  Internet / LAN
                         │
┌─────────────────────────────────────────────────────┐
│               Spring Boot 后端（单体）                 │
│                                                       │
│  Auth  │  Device Registry  │  Relay  │  Push Gateway │
└─────────────────────────────────────────────────────┘
```

- **Transport Layer** 统一抽象 LAN 直连和 Relay 两条路径，上层功能不感知底层走哪条路
- **LAN 直连：** 已配对设备在同一局域网 → 直接 TCP 连接，不经服务器
- **Relay：** 不在同一 LAN 或直连失败 → 数据流经后端 Relay 模块转发（端到端加密，服务器只转发密文）

---

## 三、后端模块（Spring Boot 单体）

### Auth
- 邮箱/密码注册、登录，JWT（access token 15 分钟 + refresh token 长效）
- 匿名设备：生成临时 device token，无账号绑定
- 登录后将设备归属到账号

### Device Registry
- 设备注册（deviceId、平台、名称、推送 token）
- 配对管理：配对请求 → Emoji 确认 → 配对关系持久化 + 公钥交换
- 查询账号下所有设备及在线状态

### Relay
- 仅限登录用户
- 长连接（WebSocket）：设备上线后持久连接
- 粘贴板同步：小数据包直接走 WebSocket 帧
- 文件传输：分块流式转发，服务器不落盘

### Push Gateway
- 统一封装 APNs（iOS/macOS）和 FCM（Android）
- 推送场景：文件接收请求、配对请求
- 桌面端（Windows/Linux/macOS）由客户端本地触发系统通知

### 数据库
- **PostgreSQL：** 账号、设备、配对关系、transfer 元数据
- **Redis：** 设备在线状态、Relay 会话路由

---

## 四、客户端架构

### 状态管理（Riverpod）

```
AccountProvider      — 登录状态、用户信息、JWT
DeviceProvider       — 已配对设备列表、在线状态
PairingProvider      — 配对流程状态机
TransportProvider    — LAN 直连 / Relay 连接状态
ClipboardProvider    — 粘贴板历史、同步状态
TransferProvider     — 文件传输任务列表、进度
```

### Transport Layer 抽象

```dart
abstract class Transport {
  Stream<ClipPacket> get incomingClips;
  Stream<FileChunk>  get incomingChunks;
  Future<void> sendClip(ClipPacket packet, DeviceId target);
  Future<void> sendChunk(FileChunk chunk, DeviceId target);
}

class LanTransport      implements Transport { ... } // TCP socket
class RelayTransport    implements Transport { ... } // WebSocket to server
class CompositeTransport implements Transport {      // LAN 优先，回落 Relay
  LanTransport   _lan;
  RelayTransport _relay;
}
```

上层功能只依赖 `CompositeTransport`，路由逻辑封装在内部。

### LAN 发现

- mDNS（`_clipflow._tcp`）全平台运行
- UDP 广播作为补充（iOS 受限网络下补位）
- 发现设备 → 检查是否已配对 → 已配对则建立 TCP 直连

### 粘贴板监听（按平台）

| 平台 | 方式 |
|------|------|
| macOS | `NSPasteboard` 轮询（后台进程）|
| Windows | `WM_CLIPBOARDUPDATE` 消息钩子 |
| Linux | X11/Wayland 剪贴板监听 |
| iOS | 受限，前台检测 + 推送提醒用户手动触发 |
| Android | 前台可监听，后台受限（Android 10+）→ 通知提醒 |

### 本地存储

- SQLite（`drift`）：粘贴板历史、transfer 记录元数据
- Secure Storage：JWT refresh token、设备私钥

### 文件传输

- 分块大小：1MB
- 每块独立 ACK 确认，失败重传单块
- 断点续传：本地记录已传块 checksum，重连后跳过已确认块
- 进度通过 `TransferProvider` 实时更新 UI

---

## 五、核心数据流

### 粘贴板同步

```
用户复制内容
     │
     ▼
ClipboardMonitor 检测到变化
     │
     ▼
去重检查（避免同步回来的内容再次触发）
     │
     ▼
CompositeTransport.sendClip(packet, targets)
     │
     ├── 目标设备在 LAN → LanTransport（TCP 直发）
     └── 目标设备不在 LAN → RelayTransport（WebSocket → 服务器转发）

接收端：
Transport 收到 ClipPacket
     │
     ▼
写入本地粘贴板 + 存入本地 SQLite 历史
     │
     ▼
UI 更新（ClipboardProvider notify）
```

### 文件传输

```
发送方选择文件 → 选择目标设备
     │
     ▼
发送"传输请求"（通过 Relay WebSocket 或 LAN TCP）
     │
     ▼
目标设备弹出确认（前台 Dialog / 系统推送）
     │
     ▼
用户接受 → 双方建立传输通道（LAN TCP / Relay WebSocket）
     │
     ▼
发送方分块读取文件 → 逐块发送 → 接收方写盘
     │
     ▼
每块 ACK 确认，完成后校验整体 SHA-256
     │
     ▼
TransferProvider 更新状态 → UI 显示完成
```

### 配对流程

```
设备 A 发起配对请求 → 服务器转发给设备 B
     │
     ▼
双方客户端生成相同 Emoji 串（基于共享 key 派生）
     │
     ▼
用户在两台设备上确认 Emoji 一致
     │
     ▼
服务器存储配对关系，双方交换公钥
     │
     ▼
后续 LAN 通信用配对公钥加密（AES-256-GCM，ECDH 协商密钥）
```

---

## 六、安全模型

### 加密策略

| 通道 | 加密方式 |
|------|----------|
| LAN 直连 | ECDH 密钥协商 + AES-256-GCM 端到端加密 |
| Relay | TLS（WSS）传输层 + 端到端加密，服务器只转发密文 |
| 本地存储 | SQLite 明文存储，敏感内容可选加密（用户设置项） |

### 认证

- JWT access token（15 分钟）+ refresh token（长效，存 Secure Storage）
- 匿名设备：临时 device token，存本地，不跨设备同步
- 设备间通信携带配对凭证，服务器校验配对关系才转发

### 隐私边界

- 服务器**不存储**粘贴板内容，只转发
- 服务器**不存储**文件内容，流式转发后丢弃
- 服务器存储：账号信息、设备信息、配对关系、transfer 元数据（文件名/大小/时间）

---

## 七、功能边界

### In Scope（第一版）

**粘贴板**
- 文本、链接、图片、代码片段同步
- 本地历史记录（可配置保留条数/天数）
- 搜索历史、置顶、删除

**文件传输**
- 任意格式、无大小限制
- 分块传输 + 断点续传
- 传输进度、速度显示
- 接收请求确认（Dialog / 推送通知）

**设备管理**
- LAN 发现（mDNS + UDP 广播）
- 配对流程（Emoji 确认）
- 账号下设备列表、在线状态
- 删除设备、解除配对

**账号**
- 邮箱/密码注册登录
- 匿名模式（仅 LAN，无 Relay）
- 登录后 transfer 元数据跨设备可见

**连接**
- LAN 优先，自动回落 Relay
- 连接状态展示（直连 / 中转 / 离线）

**通知**
- 文件接收请求推送（APNs / FCM）
- 配对请求推送
- 桌面端系统通知

### Out of Scope

- 粘贴板内容云端存储
- 群组 / 聊天功能
- 文件管理器 / 云盘
- WebRTC 打洞
- Web 客户端
- 内容审查
