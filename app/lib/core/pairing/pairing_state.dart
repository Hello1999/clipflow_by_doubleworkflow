import 'package:flutter/foundation.dart';
import 'pairing_models.dart';

class PairingState extends ChangeNotifier {
  final List<PairRequest> _pendingRequests = [];
  final List<PairedDevice> _pairedDevices;

  PairingState({required List<PairedDevice> pairedDevices})
      : _pairedDevices = List.of(pairedDevices);

  List<PairRequest> get pendingRequests => List.unmodifiable(_pendingRequests);
  List<PairedDevice> get pairedDevices => List.unmodifiable(_pairedDevices);

  void addPendingRequest(PairRequest req) {
    if (_pendingRequests.any((r) => r.deviceId == req.deviceId)) return;
    _pendingRequests.add(req);
    notifyListeners();
  }

  void removePendingRequest(String deviceId) {
    final before = _pendingRequests.length;
    _pendingRequests.removeWhere((r) => r.deviceId == deviceId);
    if (_pendingRequests.length != before) notifyListeners();
  }

  void addPairedDevice(PairedDevice device) {
    _pairedDevices.removeWhere((d) => d.deviceId == device.deviceId);
    _pairedDevices.add(device);
    notifyListeners();
  }

  void removePairedDevice(String deviceId) {
    final before = _pairedDevices.length;
    _pairedDevices.removeWhere((d) => d.deviceId == deviceId);
    if (_pairedDevices.length != before) notifyListeners();
  }
}
