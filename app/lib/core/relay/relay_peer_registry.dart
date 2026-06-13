import 'package:flutter/foundation.dart';

const int kRelayPeerTtlSeconds = 90;

class RelayPeer {
  final String deviceId;
  final DateTime lastSeen;

  RelayPeer({required this.deviceId, required this.lastSeen});

  bool get isOnline =>
      DateTime.now().difference(lastSeen).inSeconds < kRelayPeerTtlSeconds;
}

class RelayPeerRegistry extends ChangeNotifier {
  final Map<String, RelayPeer> _peers = {};

  List<RelayPeer> get onlinePeers =>
      _peers.values.where((p) => p.isOnline).toList();

  /// [lastSeen] 参数仅供测试注入过期时间，生产代码省略即用 DateTime.now()。
  void upsert(String deviceId, {DateTime? lastSeen}) {
    _peers[deviceId] =
        RelayPeer(deviceId: deviceId, lastSeen: lastSeen ?? DateTime.now());
    notifyListeners();
  }

  void prune() {
    final before = _peers.length;
    _peers.removeWhere((_, p) => !p.isOnline);
    if (_peers.length != before) notifyListeners();
  }
}
