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
