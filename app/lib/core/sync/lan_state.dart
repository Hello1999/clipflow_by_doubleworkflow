import 'package:flutter/widgets.dart';
import '../lan/lan_peer.dart';
import '../lan/lan_peer_registry.dart';
import '../relay/relay_client.dart';
import '../account/account_state.dart';
import '../settings/settings_service.dart';
import '../file/file_transfer_state.dart';
import '../clipboard/clip_history_state.dart';
import '../pairing/pairing_state.dart';
import '../pairing/pairing_service.dart';
import 'sync_orchestrator.dart';

export '../relay/relay_client.dart' show RelayStatus;

class LanState extends ChangeNotifier {
  final SyncOrchestrator orchestrator;
  final LanPeerRegistry registry;
  final AccountState accountState;
  final SettingsService settingsService;
  final PairingState pairingState;
  final PairingService pairingService;
  RelayClient? _relay;

  LanState({
    required this.orchestrator,
    required this.registry,
    required this.accountState,
    required this.settingsService,
    required this.pairingState,
    required this.pairingService,
    RelayClient? relay,
  }) {
    registry.addListener(notifyListeners);
    accountState.addListener(notifyListeners);
    pairingState.addListener(notifyListeners);
    _relay = relay;
    relay?.addListener(notifyListeners);
  }

  List<LanPeer> get peers => registry.peers;
  RelayStatus get relayStatus => _relay?.status ?? RelayStatus.disconnected;
  bool get isLoggedIn => accountState.loginState == LoginState.loggedIn;
  String get ownDeviceId => orchestrator.identity.id;
  Stream<String> get notices => orchestrator.notices;

  Future<void> start() => orchestrator.start();
  Future<void> stop() => orchestrator.stop();

  Future<void> swapRelay(RelayClient? newRelay) async {
    _relay?.removeListener(notifyListeners);
    _relay = newRelay;
    newRelay?.addListener(notifyListeners);
    await orchestrator.swapRelay(newRelay);
    notifyListeners();
  }

  late final FileTransferState _fileTransferState =
      FileTransferState(orchestrator.fileTransfer);
  FileTransferState get fileTransferState => _fileTransferState;

  late final ClipHistoryState _clipHistoryState =
      ClipHistoryState(orchestrator.clipboard);
  ClipHistoryState get clipHistoryState => _clipHistoryState;

  String get ownDeviceName => orchestrator.identity.name;
  String get ownPlatform => orchestrator.identity.platform;

  @override
  void dispose() {
    registry.removeListener(notifyListeners);
    accountState.removeListener(notifyListeners);
    pairingState.removeListener(notifyListeners);
    _relay?.removeListener(notifyListeners);
    _fileTransferState.dispose();
    _clipHistoryState.dispose();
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
