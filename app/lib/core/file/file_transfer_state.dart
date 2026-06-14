import 'dart:async';
import 'package:flutter/foundation.dart';
import 'file_transfer_service.dart';

class FileTransferState extends ChangeNotifier {
  final FileTransferService _service;
  final List<FileTransfer> _transfers = [];
  StreamSubscription<FileTransfer>? _sub;

  FileTransferState(this._service) {
    _sub = _service.transfers.listen((t) {
      final idx = _transfers.indexWhere((x) => x.transferId == t.transferId);
      if (idx >= 0) {
        _transfers[idx] = t;
      } else {
        _transfers.add(t);
      }
      notifyListeners();
    });
  }

  List<FileTransfer> get activeTransfers => List.unmodifiable(_transfers);

  FileTransfer? get pendingIncoming => _transfers
      .where((t) => !t.isOutgoing && t.status == TransferStatus.pending)
      .firstOrNull;

  FileTransferService get service => _service;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
