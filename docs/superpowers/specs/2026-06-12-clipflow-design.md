# ClipFlow — Product Design Spec

**Date:** 2026-06-12  
**Status:** Approved  
**Stack:** Flutter (client) · Spring Boot 3 / Java 21 (backend) · PostgreSQL

---

## 1. Product Overview

ClipFlow is a cross-platform clipboard sync and file transfer tool for a single user across multiple devices. It operates primarily over LAN with a cloud relay as fallback.

**Core principles:**
- LAN mode is always free and works without an account (anonymous pairing)
- Cloud relay requires an account; only bandwidth-heavy relay features require Pro
- End-to-end encrypted: the server forwards ciphertext only, never sees plaintext
- LAN-first: when devices are on the same network, LAN transport is always preferred

---

## 2. Use Case

Single user, multiple devices (e.g. MacBook + iPhone + Windows PC). The user copies text or an image on one device and it appears on all other online devices automatically (desktop) or via a notification tap (mobile/iOS).

File transfers are manual: the user selects a file and sends it to a specific device.

---

## 3. Account Model

| Feature | No Account (LAN only) | Free Account | Pro Account |
|---|---|---|---|
| LAN clipboard sync | ✓ | ✓ | ✓ |
| LAN file transfer | ✓ (unlimited) | ✓ (unlimited) | ✓ (unlimited) |
| Cloud relay (text/image) | ✗ | ✓ (≤5 MB/msg) | ✓ (≤500 MB/msg) |
| Cloud relay (files) | ✗ | ✗ | ✓ (≤500 MB) |
| Max cloud devices | — | 3 | 10 |
| Offline message retention | — | 24h | 7 days |
| Clipboard history (cloud) | ✗ | ✗ | ✓ (last 1000) |

Registration: email + password (BCrypt + JWT). Third-party login optional later.

---

## 4. Platform Support

All platforms are supported with equal intent; iOS and Android have degraded capabilities due to OS restrictions.

| Platform | Clipboard | Background | LAN Discovery | Capability Tier |
|---|---|---|---|---|
| macOS | Full (NSPasteboard) | Menu bar daemon | UDP broadcast + mDNS | Full |
| Windows | Full (Win32) | System tray | UDP broadcast | Full |
| Linux | X11: full / Wayland: limited | systemd user service | UDP broadcast | High (Wayland: degraded) |
| Android | Foreground-only (Android 10+) | Foreground Service | UDP broadcast | Medium |
| iOS | Foreground + user gesture (iOS 16+) | None (APNs wake only) | mDNS only | Limited |

**Linux Wayland:** The OS does not allow background apps to read the clipboard. Clipboard sync is degraded to manual-trigger mode under Wayland.

**Android:** Foreground Service with persistent notification required to keep the process alive. Vendor ROMs (MIUI, ColorOS) may kill it; the app guides users to add ClipFlow to the battery whitelist.

**iOS:** iOS 16+ shows a system banner when any app reads or writes the clipboard — this cannot be suppressed. The sync flow is: other device copies → APNs push to iOS → user taps notification → app comes to foreground → content written to clipboard (banner appears).

---

## 5. Dual-Track Architecture

ClipFlow uses two independent transport tracks. The client automatically chooses LAN when available, falls back to cloud after 3s timeout, and switches back to LAN silently when it reappears.

```
┌─────────────────────────────────────────┐
│              Flutter Client             │
│         SyncOrchestrator (picks track)  │
└──────────────┬──────────────────────────┘
               │
   ┌───────────┴───────────┐
   │                       │
   ▼                       ▼
LAN Track              Cloud Track
UDP :47777 discovery   WebSocket /ws/relay
mDNS _clipflow._tcp    JWT auth
HTTP :47778 direct     Spring Boot relay
Anonymous · offline    Account · E2E · Pro quota
```

---

## 6. LAN Track

### 6.1 Device Discovery

Two channels run simultaneously:

- **UDP broadcast** (port 47777, every 3s): payload `{deviceId, name, platform, httpPort, pubKey}`. Used by macOS, Windows, Linux, Android.
- **mDNS** service type `_clipflow._tcp`, TXT record carries `deviceId` and `pubKey`. Used by iOS (NWBrowser) and as a fallback on all platforms.

### 6.2 Pairing Flow

Pairing establishes mutual trust and performs ECDH key exchange. It only happens once; subsequent connections on the same LAN are automatic.

1. Device A sees Device B in the nearby devices list → taps to initiate pairing → sends request carrying A's public key and device name.
2. Device B receives request → shows accept/reject dialog: **"[Device A name] wants to connect — [IP] · ClipFlow"**.
3. B accepts → both devices complete X25519 ECDH key exchange.
4. Both devices display the same **4-emoji sequence** derived from the first 16 bits of the shared secret hash. User visually confirms they match (optional but recommended as MITM protection).
5. Alternatively: A displays a QR code encoding its public key; B scans it to complete pairing, skipping the emoji step.
6. Pairing record `{deviceId, sharedKeyFingerprint}` is persisted locally. Future reconnections are automatic.

### 6.3 Encryption

- **Key agreement:** X25519 ECDH (one-time per pairing)
- **Data encryption:** AES-256-GCM, unique nonce per message
- **Images and file chunks:** same key, chunked encryption (1 MB chunks)
- **Key storage:** `flutter_secure_storage` (system Keychain/Keystore)

### 6.4 Clipboard Sync Protocol

Each clipboard change produces a `ClipMessage`:

```
{clipId: UUID, type: "text"|"image", payload: <AES-GCM ciphertext>, senderId: String, ts: int}
```

- **Desktop (macOS/Windows):** polls clipboard `changeCount` every ~500ms; on change, POST `/clip` to all paired LAN-visible devices. Carries `clipId` to prevent re-broadcast loops.
- **Linux X11:** same as desktop. **Linux Wayland:** user triggers manually (button or keyboard shortcut).
- **Android:** Foreground Service polls clipboard every 1s while in foreground service mode; sends and receives.
- **iOS (receive only from LAN):** receives APNs silent push → wakes app → writes clipboard in foreground.

### 6.5 File Transfer

Manual trigger only (drag-and-drop on desktop, file picker on mobile).

- Sender: POST `/file` with chunked upload (1 MB chunks, AES-GCM encrypted per chunk).
- Receiver: shows progress bar, writes to Downloads folder on completion.
- No size limit on LAN.

---

## 7. Cloud Track

### 7.1 WebSocket Relay

All cloud-connected devices establish a persistent WebSocket to `wss://<host>/ws/relay` authenticated via `Authorization: Bearer <JWT>`.

The server binds each connection to `(accountId, deviceId)` and groups all connections for the same account into a session. It forwards relay frames without inspecting the payload.

Relay frame format:

```json
{
  "type": "clip|file_notify|presence",
  "from": "<deviceId>",
  "to": ["<deviceId>"] ,
  "payload": "<AES-GCM base64 ciphertext>",
  "clipId": "<UUID>",
  "ts": 1718000000
}
```

`to: []` = broadcast to all other devices on the account.

### 7.2 E2E Encryption in Cloud Mode

Cloud mode reuses the ECDH keys established during LAN pairing. If two devices have never met on LAN, they perform an **online key exchange** on first cloud contact: Device A uploads a temporary public key via the relay; B completes ECDH; all subsequent messages are E2E encrypted.

The server observes: `accountId`, `deviceId`, ciphertext blob, message size, timestamp. Nothing else.

### 7.3 Offline Message Queue

When the target device is offline, the relay stores the message in a queue (PostgreSQL) with TTL (24h free / 7d Pro). On reconnect, queued messages are delivered in order.

For Pro file transfers: files larger than 5 MB are not stored in the relay message queue. Instead, a small `file_notify` frame (metadata only) is queued and delivered normally; the actual file chunks are stored separately and the receiving device fetches them on reconnect. Files ≤5 MB are stored inline in the queue. Free accounts cannot relay files at all (see §3).

FCM (Android) and APNs (iOS) are used to wake offline devices.

### 7.4 LAN ↔ Cloud Auto-Switching

```
SyncOrchestrator sends ClipMessage:
  → Is target device visible on LAN?
      → POST /clip (LAN HTTP) → success → done
      → no response within 3s → fall through to cloud
  → Is user logged in + WebSocket active?
      → relay via WebSocket → done
  → else → enqueue locally (deliver on next WS connect)
```

When a LAN device reappears (detected via UDP/mDNS), the orchestrator immediately routes future messages through LAN again.

---

## 8. Data Model

### 8.1 Client-Side (SQLite via Drift)

**clip_items**

| Field | Type | Notes |
|---|---|---|
| id | TEXT (UUID) | clipId, used for dedup |
| type | TEXT | `text` or `image` |
| payload | TEXT | plaintext text, or base64 image data |
| source_device_id | TEXT | which device produced it |
| created_at | INTEGER | Unix ms |
| is_synced | INTEGER | 0/1 |

**paired_devices**

| Field | Type | Notes |
|---|---|---|
| id | TEXT | deviceId |
| name | TEXT | |
| platform | TEXT | macos/windows/linux/android/ios |
| shared_key_ref | TEXT | key identifier in flutter_secure_storage |
| last_seen | INTEGER | Unix ms |
| trust_level | TEXT | `lan` or `cloud` |

**file_transfers**

| Field | Type | Notes |
|---|---|---|
| id | TEXT (UUID) | |
| name | TEXT | filename |
| size | INTEGER | bytes |
| mime_type | TEXT | |
| status | TEXT | pending/transferring/done/failed |
| progress | REAL | 0.0–1.0 |
| local_path | TEXT | nullable, set on completion |

### 8.2 Server-Side (PostgreSQL)

- `accounts` — id (UUID), email, password_hash, is_pro, pro_expires_at, created_at
- `devices` — id (UUID), account_id, name, platform, public_key, last_seen_at
- `relay_messages` — id, from_device_id, to_device_id, payload_ciphertext (text), expires_at
- `file_chunks` — transfer_id, chunk_index, data (text/base64), expires_at
- `group_key_escrow` — account_id (PK), ciphertext (text), salt (text) — zero-knowledge key backup

---

## 9. Flutter Client Architecture

```
UI Layer          ClipHistoryPage · NearbyDevicesPage · FileTransferPage
                  SettingsPage · PairingFlow
        ↕ Riverpod Providers
Service Layer     ClipboardService   SyncOrchestrator   LanDiscoveryService
                  RelayService       FileTransferService CryptoService
                  PairingService     NotificationService
        ↕
Platform Layer    ClipboardPlatform  TrayPlatform  BackgroundPlatform
(channel adapters) NetworkPlatform  — one interface, per-platform implementation
        ↕
Storage Layer     Drift (SQLite)  flutter_secure_storage  SharedPreferences
```

**SyncOrchestrator** is the only component that knows about both tracks. All other services are track-agnostic.

### Key Package Choices

| Concern | Package |
|---|---|
| State management | flutter_riverpod |
| Local database | drift |
| Secure key storage | flutter_secure_storage |
| WebSocket | web_socket_channel |
| mDNS | multicast_dns |
| Crypto (X25519 + AES-GCM) | cryptography |
| HTTP client | dio |
| Push notifications | firebase_messaging |
| Desktop tray | tray_manager |
| Desktop window | window_manager |

---

## 10. Security Summary

- **Transport:** TLS for all cloud traffic; LAN traffic encrypted at application layer (AES-256-GCM)
- **Key exchange:** X25519 ECDH per device pair; keys never leave the device unencrypted
- **Pairing MITM protection:** 4-emoji visual confirmation derived from shared secret hash
- **Server zero-knowledge:** relay messages are opaque blobs; server cannot read content
- **Key storage:** OS Keychain (macOS/iOS) / Keystore (Android) / libsecret (Linux) / DPAPI (Windows) via flutter_secure_storage
- **Auth:** BCrypt passwords, short-lived JWT (access) + refresh token rotation

---

## 11. Open Source & Deployment

- Backend: fully open source (MIT or Apache 2.0), self-hostable via Docker Compose
- Official managed instance: `clipflow.app` — free tier + Pro subscription
- Self-hosters configure their own FCM/APNs credentials; official instance uses ClipFlow's credentials
- Configuration: single `application.yml` with environment variable overrides for all secrets

---

## 12. Out of Scope (This Version)

- Rich text / HTML clipboard sync
- Multi-user / team sharing
- Clipboard history search
- Browser extension
- CLI client
- Windows Store / App Store distribution (first release is direct download)
