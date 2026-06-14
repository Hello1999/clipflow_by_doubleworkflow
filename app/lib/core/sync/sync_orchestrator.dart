import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../device/device_identity.dart';
import '../lan/lan_beacon.dart';
import '../lan/lan_http_server.dart';
import '../lan/lan_peer_registry.dart';
import '../clipboard/clipboard_service.dart';
import '../relay/relay_client.dart';
import '../relay/relay_frame.dart';
import '../account/account_state.dart';
import '../crypto/crypto_service.dart';
import '../file/file_transfer_service.dart';
import '../pairing/pairing_key_store.dart';
import '../pairing/pairing_service.dart';
import '../pairing/pairing_state.dart';

class SyncOrchestrator {
  final DeviceIdentity identity;
  final LanPeerRegistry registry;
  final ClipboardService clipboard;
  final AccountState accountState;
  RelayClient? relay;
  final http.Client _http;

  final PairingKeyStore? pairingKeyStore;
  final PairingService? pairingService;
  final PairingState? pairingState;

  late final FileTransferService fileTransfer;

  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;

  late final LanBeacon _beacon;
  late final LanHttpServer _server;
  Timer? _pruneTimer;
  StreamSubscription<ClipEvent>? _clipSub;
  StreamSubscription<RelayFrame>? _relaySub;

  SyncOrchestrator({
    required this.identity,
    required this.registry,
    required this.clipboard,
    required this.accountState,
    this.relay,
    this.pairingKeyStore,
    this.pairingService,
    this.pairingState,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client() {
    fileTransfer = FileTransferService(
      accountState: accountState,
      identity: identity,
      httpClient: _http,
    );
    _beacon = LanBeacon(
      identity: identity,
      onPeerDiscovered: registry.upsert,
    );
    _server = LanHttpServer(
      onClipReceived: _onLanClipReceived,
      onFileRequest: (req, fromIp) => fileTransfer.onIncomingRequest(req, fromIp),
      onFileAccept: (id) => fileTransfer.onLanAccepted(id),
      onFileReject: (id) => fileTransfer.onRelayRejected(id),
      onFileData: (id, bytes) => fileTransfer.onLanFileData(id, bytes),
      onPairRequest: (req) => pairingState?.addPendingRequest(req),
      onPairAccepted: (deviceId, pubkey, name, platform) {
        pairingService?.onPairAccepted(deviceId, pubkey, name, platform);
      },
      onPairRejected: (deviceId) {
        pairingState?.removePendingRequest(deviceId);
        _notices.add('配对被拒绝');
      },
    );
  }

  void _onLanClipReceived(ClipPayload payload) {
    if (!payload.encrypted) return; // drop unencrypted
    if (payload.fromDeviceId == null) return;
    if (payload.type == 'image') {
      _handleImageLanPayload(payload);
      return;
    }
    _handleTextLanPayload(payload);
  }

  Future<void> _handleTextLanPayload(ClipPayload payload) async {
    final ks = pairingKeyStore;
    if (ks == null) {
      // No pairing store (test mode): treat as unencrypted
      clipboard.setFromPeer(payload.content, payload.clipId);
      return;
    }
    final secret = await ks.getSharedSecret(payload.fromDeviceId!);
    if (secret == null) return;
    try {
      final plainBytes = await CryptoService.decrypt(
          base64.decode(payload.content), secret);
      clipboard.setFromPeer(utf8.decode(plainBytes), payload.clipId);
    } catch (_) {}
  }

  Future<void> _handleImageLanPayload(ClipPayload payload) async {
    final ks = pairingKeyStore;
    if (ks == null) {
      // No pairing store (test mode): treat as unencrypted
      try {
        final bytes = base64.decode(payload.content);
        await clipboard.setImageFromPeer(bytes, payload.clipId);
      } catch (_) {}
      return;
    }
    final secret = await ks.getSharedSecret(payload.fromDeviceId!);
    if (secret == null) return;
    try {
      final imageBytes = await CryptoService.decrypt(
          base64.decode(payload.content), secret);
      await clipboard.setImageFromPeer(
          Uint8List.fromList(imageBytes), payload.clipId);
    } catch (_) {}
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
    if (relay != null) await _attachRelay(relay!);
  }

  Future<void> _attachRelay(RelayClient r) async {
    fileTransfer.relay = r;
    _relaySub = r.frames.listen(_onRelayFrame);
    await r.connect();
  }

  Future<void> swapRelay(RelayClient? newRelay) async {
    await _relaySub?.cancel();
    _relaySub = null;
    relay?.dispose();
    relay = newRelay;
    if (newRelay != null) await _attachRelay(newRelay);
  }

  Future<void> _onRelayFrame(RelayFrame frame) async {
    // File transfer relay frames
    if (frame.type == 'file_request') {
      if (frame.transferId != null && frame.fileName != null) {
        await fileTransfer.onRelayRequest(
          FileTransferRequest(
            transferId: frame.transferId!,
            fileName: frame.fileName!,
            fileSize: frame.fileSize ?? 0,
            fromDeviceId: frame.from,
            fromDeviceName: frame.fromDeviceName ?? frame.from,
          ),
          frame.from,
        );
      }
      return;
    }
    if (frame.type == 'file_accept') {
      if (frame.transferId != null) {
        await fileTransfer.onRelayAccepted(frame.transferId!);
      }
      return;
    }
    if (frame.type == 'file_reject') {
      if (frame.transferId != null) {
        await fileTransfer.onRelayRejected(frame.transferId!);
      }
      return;
    }
    if (frame.type == 'file_chunk') {
      await fileTransfer.onRelayChunk(frame);
      return;
    }

    if (frame.type != 'clip' || frame.payload == null) return;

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

    // text
    final key = accountState.groupKey;
    String content;
    try {
      if (key != null) {
        final ciphertext = base64.decode(frame.payload!);
        final plainBytes = await CryptoService.decrypt(ciphertext, key);
        content = utf8.decode(plainBytes);
      } else {
        content = frame.payload!;
      }
    } catch (_) {
      return;
    }
    clipboard.setFromPeer(content, frame.clipId ?? frame.from);
  }

  Future<void> _sendToAll(ClipEvent event) async {
    if (event.isImage) {
      await _sendImageToAll(event);
      return;
    }
    final plain = Uint8List.fromList(utf8.encode(event.content));
    for (final peer in registry.onlinePeers) {
      final secret = await pairingKeyStore?.getSharedSecret(peer.deviceId);
      if (secret == null) continue; // not paired, skip
      final ciphertext = await CryptoService.encrypt(plain, secret);
      final body = jsonEncode({
        'clipId': event.clipId,
        'type': 'text',
        'fromDeviceId': identity.id,
        'encrypted': true,
        'content': base64.encode(ciphertext),
      });
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: body)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    // relay path unchanged
    final key = accountState.groupKey;
    final String payload;
    if (key != null) {
      final ciphertext = await CryptoService.encrypt(plain, key);
      payload = base64.encode(ciphertext);
    } else {
      payload = event.content;
    }
    relay?.sendJson(encodeClipFrame(payload));
  }

  Future<void> _sendImageToAll(ClipEvent event) async {
    final raw = event.imageBytes!;
    for (final peer in registry.onlinePeers) {
      final secret = await pairingKeyStore?.getSharedSecret(peer.deviceId);
      if (secret == null) continue;
      final ciphertext = await CryptoService.encrypt(raw, secret);
      final lanBody = jsonEncode({
        'clipId': event.clipId,
        'type': 'image',
        'fromDeviceId': identity.id,
        'encrypted': true,
        'content': base64.encode(ciphertext),
      });
      try {
        await _http
            .post(peer.clipUri,
                headers: {'Content-Type': 'application/json'}, body: lanBody)
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (raw.length > 5 * 1024 * 1024) {
      _notices.add('图片过大（>5 MB），已通过局域网同步，relay 已跳过');
      return;
    }
    final key = accountState.groupKey;
    final String relayPayload;
    if (key != null) {
      relayPayload = base64.encode(await CryptoService.encrypt(raw, key));
    } else {
      relayPayload = base64.encode(raw);
    }
    relay?.sendJson(encodeClipFrame(relayPayload, clipType: 'image'));
  }

  Future<void> stop() async {
    _pruneTimer?.cancel();
    await _clipSub?.cancel();
    await _relaySub?.cancel();
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    relay?.dispose();
    await _notices.close();
    fileTransfer.dispose();
    _http.close();
  }

  // ── Test helpers ──────────────────────────────────────────────

  @visibleForTesting
  Future<void> sendToAll(ClipEvent event) => _sendToAll(event);

  @visibleForTesting
  Future<void> handleRelayFrame(RelayFrame frame) => _onRelayFrame(frame);

  @visibleForTesting
  Future<void> handleLanClip(ClipPayload payload) async {
    // Bypass encryption guard for testing — call handlers directly.
    if (payload.type == 'image') {
      await _handleImageLanPayload(payload);
    } else {
      await _handleTextLanPayload(payload);
    }
  }
}
