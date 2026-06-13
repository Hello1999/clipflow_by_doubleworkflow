import 'package:flutter/foundation.dart';
import 'lan_peer.dart';

class LanPeerRegistry extends ChangeNotifier {
  final Map<String, LanPeer> _peers = {};

  List<LanPeer> get peers => _peers.values.toList();
  List<LanPeer> get onlinePeers => peers.where((p) => p.isOnline).toList();

  void upsert(LanPeer peer) {
    _peers[peer.deviceId] = peer;
    notifyListeners();
  }

  void prune() {
    final before = _peers.length;
    _peers.removeWhere((_, p) => !p.isOnline);
    if (_peers.length != before) notifyListeners();
  }
}
