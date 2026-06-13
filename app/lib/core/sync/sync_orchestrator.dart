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
    relay.addListener(_onRelayStatusChanged);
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

  void _onRelayStatusChanged() {
    if (relay.status == RelayStatus.connected) {
      _sendPresencePings();
    }
  }

  Future<void> stop() async {
    _pruneTimer?.cancel();
    _presenceTimer?.cancel();
    await _clipSub?.cancel();
    await _relaySub?.cancel();
    relay.removeListener(_onRelayStatusChanged);
    clipboard.stop();
    _beacon.stop();
    await _server.stop();
    relay.dispose();
    _http.close();
  }
}
