import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/lan/lan_peer.dart';
import 'package:clipflow/core/lan/lan_peer_registry.dart';

LanPeer _peer({String id = 'dev-1', bool stale = false}) => LanPeer(
  deviceId: id,
  name: 'Test',
  platform: 'macos',
  ip: '192.168.1.10',
  httpPort: kLanHttpPort,
  lastSeen: stale
      ? DateTime.now().subtract(const Duration(seconds: 15))
      : DateTime.now(),
);

void main() {
  group('LanPeerRegistry', () {
    test('upsert adds a new peer', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer());
      expect(reg.peers, hasLength(1));
    });

    test('upsert with same deviceId deduplicates', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer());
      reg.upsert(_peer());
      expect(reg.peers, hasLength(1));
    });

    test('prune removes stale peers and keeps live ones', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer(id: 'live'));
      reg.upsert(_peer(id: 'stale', stale: true));
      reg.prune();
      expect(reg.peers, hasLength(1));
      expect(reg.peers.first.deviceId, 'live');
    });

    test('onlinePeers excludes stale peers without explicit prune', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer(id: 'live'));
      reg.upsert(_peer(id: 'stale', stale: true));
      expect(reg.onlinePeers, hasLength(1));
    });

    test('notifies listeners on upsert', () {
      final reg = LanPeerRegistry();
      int calls = 0;
      reg.addListener(() => calls++);
      reg.upsert(_peer());
      expect(calls, 1);
    });

    test('notifies listeners on prune when peers removed', () {
      final reg = LanPeerRegistry();
      reg.upsert(_peer(stale: true));
      int calls = 0;
      reg.addListener(() => calls++);
      reg.prune();
      expect(calls, 1);
    });
  });
}
