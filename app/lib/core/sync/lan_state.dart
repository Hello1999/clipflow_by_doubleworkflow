import 'package:flutter/widgets.dart';
import '../lan/lan_peer.dart';
import '../lan/lan_peer_registry.dart';
import '../relay/relay_client.dart';
import '../relay/relay_peer_registry.dart';
import 'sync_orchestrator.dart';

class LanState extends ChangeNotifier {
  final SyncOrchestrator orchestrator;
  final LanPeerRegistry registry;
  final RelayClient relay;
  final RelayPeerRegistry relayRegistry;

  LanState({
    required this.orchestrator,
    required this.registry,
    required this.relay,
    required this.relayRegistry,
  }) {
    registry.addListener(notifyListeners);
    relay.addListener(notifyListeners);
    relayRegistry.addListener(notifyListeners);
  }

  List<LanPeer> get peers => registry.peers;
  RelayStatus get relayStatus => relay.status;
  List<RelayPeer> get relayPeers => relayRegistry.onlinePeers;

  Future<void> start() => orchestrator.start();
  Future<void> stop() => orchestrator.stop();

  @override
  void dispose() {
    registry.removeListener(notifyListeners);
    relay.removeListener(notifyListeners);
    relayRegistry.removeListener(notifyListeners);
    super.dispose();
  }
}

class InheritedLan extends InheritedWidget {
  final LanState state;

  const InheritedLan({super.key, required this.state, required super.child});

  static LanState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<InheritedLan>()?.state;

  @override
  bool updateShouldNotify(InheritedLan old) => old.state != state;
}

extension LanStateContext on BuildContext {
  LanState? get lanState => InheritedLan.maybeOf(this);
}
