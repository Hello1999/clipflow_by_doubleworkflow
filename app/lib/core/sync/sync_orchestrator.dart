import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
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

class SyncOrchestrator {
  final DeviceIdentity identity;
  final LanPeerRegistry registry;
  final ClipboardService clipboard;
  final AccountState accountState;
  RelayClient? relay;
  final http.Client _http;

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
    clipboard.start();
    _pruneTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => registry.prune(),
    );
    _clipSub = clipboard.onClip.listen(_sendToAll);
    if (relay != null) await _attachRelay(relay!);
  }

  Future<void> _attachRelay(RelayClient r) async {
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
    if (frame.type == 'clip' && frame.payload != null) {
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
        return; // 解密失败（key 不匹配或帧损坏），静默丢弃
      }
      clipboard.setFromPeer(content, frame.clipId ?? frame.from);
    }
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
      } catch (_) {}
    }
    final key = accountState.groupKey;
    final String payload;
    if (key != null) {
      final ciphertext = await CryptoService.encrypt(
          Uint8List.fromList(utf8.encode(event.content)), key);
      payload = base64.encode(ciphertext);
    } else {
      payload = event.content;
    }
    relay?.sendJson(encodeClipFrame(payload));
  }

  Future<void> stop() async {
    _pruneTimer?.cancel();
    await _clipSub?.cancel();
    await _relaySub?.cancel();
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    relay?.dispose();
    _http.close();
  }
}
