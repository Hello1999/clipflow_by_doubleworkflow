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
