import 'package:flutter/widgets.dart';
import '../lan/lan_peer.dart';
import '../lan/lan_peer_registry.dart';
import 'sync_orchestrator.dart';

class LanState extends ChangeNotifier {
  final SyncOrchestrator orchestrator;
  final LanPeerRegistry registry;

  LanState({required this.orchestrator, required this.registry}) {
    registry.addListener(notifyListeners);
  }

  List<LanPeer> get peers => registry.peers;

  Future<void> start() => orchestrator.start();
  Future<void> stop() => orchestrator.stop();

  @override
  void dispose() {
    registry.removeListener(notifyListeners);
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
