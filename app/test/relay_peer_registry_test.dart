import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_peer_registry.dart';

void main() {
  group('RelayPeerRegistry', () {
    test('upsert adds new peer and notifies listeners', () {
      final reg = RelayPeerRegistry();
      int calls = 0;
      reg.addListener(() => calls++);
      reg.upsert('dev-1');
      expect(reg.onlinePeers, hasLength(1));
      expect(reg.onlinePeers.first.deviceId, 'dev-1');
      expect(calls, 1);
    });

    test('upsert with same deviceId deduplicates', () {
      final reg = RelayPeerRegistry();
      reg.upsert('dev-1');
      reg.upsert('dev-1');
      expect(reg.onlinePeers, hasLength(1));
    });

    test('prune removes stale peer and notifies', () {
      final reg = RelayPeerRegistry();
      reg.upsert(
        'stale',
        lastSeen: DateTime.now().subtract(const Duration(seconds: 100)),
      );
      int calls = 0;
      reg.addListener(() => calls++);
      reg.prune();
      expect(reg.onlinePeers, isEmpty);
      expect(calls, 1);
    });

    test('prune does not notify when nothing removed', () {
      final reg = RelayPeerRegistry();
      reg.upsert('fresh');
      int calls = 0;
      reg.addListener(() => calls++);
      reg.prune(); // fresh peer, TTL not expired
      expect(calls, 0);
    });
  });
}
