import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../relay/relay_frame.dart';
import '../lan/lan_peer.dart';
import '../lan/lan_peer_registry.dart';
import '../account/account_state.dart';
import '../device/device_identity.dart';
import '../crypto/crypto_service.dart';
import '../relay/relay_client.dart';

export '../account/account_state.dart' show SecureStorage;

enum TransferStatus { pending, accepted, transferring, done, failed, rejected }

class FileTransfer {
  final String transferId;
  final String fileName;
  final int fileSize;
  final String peerId;
  final String peerName;
  final bool isOutgoing;
  TransferStatus status;
  int bytesTransferred;

  FileTransfer({
    required this.transferId,
    required this.fileName,
    required this.fileSize,
    required this.peerId,
    required this.peerName,
    required this.isOutgoing,
    this.status = TransferStatus.pending,
    this.bytesTransferred = 0,
  });

  double get progress => fileSize > 0 ? bytesTransferred / fileSize : 0.0;
}

class FileTransferRequest {
  final String transferId;
  final String fileName;
  final int fileSize;
  final String fromDeviceId;
  final String fromDeviceName;

  FileTransferRequest({
    required this.transferId,
    required this.fileName,
    required this.fileSize,
    required this.fromDeviceId,
    required this.fromDeviceName,
  });

  factory FileTransferRequest.fromJson(Map<String, dynamic> j) =>
      FileTransferRequest(
        transferId: j['transferId'] as String,
        fileName: j['fileName'] as String,
        fileSize: j['fileSize'] as int,
        fromDeviceId: j['fromDeviceId'] as String,
        fromDeviceName: j['fromDeviceName'] as String,
      );

  Map<String, dynamic> toJson() => {
        'transferId': transferId,
        'fileName': fileName,
        'fileSize': fileSize,
        'fromDeviceId': fromDeviceId,
        'fromDeviceName': fromDeviceName,
      };
}

typedef FileWriter = Future<void> Function(String path, Uint8List bytes);

const _chunkSize = 256 * 1024; // 256 KB
const _uuid = Uuid();

class FileTransferService {
  final AccountState accountState;
  final DeviceIdentity identity;
  final http.Client _http;
  final FileWriter _fileWriter;
  final bool _hasCustomWriter;
  final void Function(String json)? _testRelaySend;

  RelayClient? relay;

  final _transfers = <String, FileTransfer>{};
  final _pendingBytes = <String, Uint8List>{};
  final _pendingLanTarget = <String, LanPeer?>{};
  final _pendingLanSenderIp = <String, String>{};
  final _chunks = <String, Map<int, Uint8List>>{};

  final _controller = StreamController<FileTransfer>.broadcast();
  Stream<FileTransfer> get transfers => _controller.stream;

  FileTransferService({
    required this.accountState,
    required this.identity,
    http.Client? httpClient,
    FileWriter? fileWriter,
    RelayClient? relay,
    @visibleForTesting void Function(String json)? testRelaySend,
  })  : _http = httpClient ?? http.Client(),
        _fileWriter = fileWriter ?? _defaultWriter,
        _hasCustomWriter = fileWriter != null,
        _testRelaySend = testRelaySend,
        relay = relay;

  static Future<void> _defaultWriter(String path, Uint8List bytes) =>
      File(path).writeAsBytes(bytes);

  void _sendRelay(String json) {
    relay?.sendJson(json);
    _testRelaySend?.call(json);
  }

  // ── Send ─────────────────────────────────────────────────────

  Future<void> sendFile(File file, LanPeer target) async {
    final bytes = await file.readAsBytes();
    final fileName = file.uri.pathSegments.last;
    final transferId = _uuid.v4();

    final transfer = FileTransfer(
      transferId: transferId,
      fileName: fileName,
      fileSize: bytes.length,
      peerId: target.deviceId,
      peerName: target.name,
      isOutgoing: true,
    );
    _transfers[transferId] = transfer;
    _pendingBytes[transferId] = bytes;
    _controller.add(transfer);

    bool lanOk = false;
    try {
      final uri = Uri.parse('http://${target.ip}:${target.httpPort}/file-request');
      final resp = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'transferId': transferId,
              'fileName': fileName,
              'fileSize': bytes.length,
              'fromDeviceId': identity.id,
              'fromDeviceName': identity.name,
            }),
          )
          .timeout(const Duration(seconds: 5));
      lanOk = resp.statusCode == 200;
    } catch (_) {}

    if (lanOk) {
      _pendingLanTarget[transferId] = target;
    } else {
      _pendingLanTarget[transferId] = null;
      _sendRelay(encodeFileRequestFrame(
        transferId: transferId,
        fileName: fileName,
        fileSize: bytes.length,
        fromDeviceName: identity.name,
        to: [target.deviceId],
      ));
    }
  }

  // ── Incoming ─────────────────────────────────────────────────

  Future<void> onIncomingRequest(FileTransferRequest req, String fromIp) async {
    final transfer = FileTransfer(
      transferId: req.transferId,
      fileName: req.fileName,
      fileSize: req.fileSize,
      peerId: req.fromDeviceId,
      peerName: req.fromDeviceName,
      isOutgoing: false,
    );
    _transfers[req.transferId] = transfer;
    _pendingLanSenderIp[req.transferId] = fromIp;
    _controller.add(transfer);
  }

  Future<void> onRelayRequest(FileTransferRequest req, String fromDeviceId) async {
    final transfer = FileTransfer(
      transferId: req.transferId,
      fileName: req.fileName,
      fileSize: req.fileSize,
      peerId: fromDeviceId,
      peerName: req.fromDeviceName,
      isOutgoing: false,
    );
    _transfers[req.transferId] = transfer;
    _controller.add(transfer);
  }

  // ── Accept / Reject ──────────────────────────────────────────

  Future<void> accept(String transferId) async {
    final transfer = _transfers[transferId];
    if (transfer == null) return;
    _update(transferId, TransferStatus.accepted);

    final senderIp = _pendingLanSenderIp[transferId];
    if (senderIp != null) {
      try {
        await _http
            .post(
              Uri.parse('http://$senderIp:$kLanHttpPort/file-accept'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'transferId': transferId}),
            )
            .timeout(const Duration(seconds: 5));
        return;
      } catch (_) {}
    }
    _sendRelay(
        encodeFileAcceptFrame(transferId: transferId, to: [transfer.peerId]));
  }

  Future<void> reject(String transferId) async {
    final transfer = _transfers[transferId];
    if (transfer == null) return;
    _update(transferId, TransferStatus.rejected);

    final senderIp = _pendingLanSenderIp[transferId];
    if (senderIp != null) {
      try {
        await _http
            .post(
              Uri.parse('http://$senderIp:$kLanHttpPort/file-reject'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'transferId': transferId}),
            )
            .timeout(const Duration(seconds: 3));
        return;
      } catch (_) {}
    }
    _sendRelay(
        encodeFileRejectFrame(transferId: transferId, to: [transfer.peerId]));
  }

  // ── Sender: accept/reject notifications ──────────────────────

  Future<void> onLanAccepted(String transferId) async {
    final bytes = _pendingBytes[transferId];
    final target = _pendingLanTarget[transferId];
    if (bytes == null) return;
    _update(transferId, TransferStatus.transferring);
    if (target != null) {
      try {
        await _http
            .post(
              Uri.parse('http://${target.ip}:${target.httpPort}/file/$transferId'),
              headers: {'Content-Type': 'application/octet-stream'},
              body: bytes,
            )
            .timeout(const Duration(seconds: 120));
        _update(transferId, TransferStatus.done, bytes: bytes.length);
      } catch (_) {
        _update(transferId, TransferStatus.failed);
      }
    } else {
      await _sendChunks(transferId, bytes);
    }
  }

  Future<void> onRelayAccepted(String transferId) async {
    final bytes = _pendingBytes[transferId];
    if (bytes == null) return;
    _update(transferId, TransferStatus.transferring);
    await _sendChunks(transferId, bytes);
  }

  Future<void> onRelayRejected(String transferId) async {
    _update(transferId, TransferStatus.rejected);
  }

  // ── Receiver: file data ───────────────────────────────────────

  Future<void> onLanFileData(String transferId, Uint8List bytes) async {
    final transfer = _transfers[transferId];
    if (transfer == null) return;
    _update(transferId, TransferStatus.transferring, bytes: bytes.length);
    await _writeFile(transfer.fileName, bytes);
    _update(transferId, TransferStatus.done, bytes: bytes.length);
  }

  Future<void> onRelayChunk(RelayFrame frame) async {
    final transferId = frame.transferId;
    final chunkIndex = frame.chunkIndex;
    final totalChunks = frame.totalChunks;
    final dataB64 = frame.data;
    if (transferId == null ||
        chunkIndex == null ||
        totalChunks == null ||
        dataB64 == null) return;

    final key = accountState.groupKey;
    final raw = base64.decode(dataB64);
    final Uint8List chunkBytes;
    if (key != null) {
      try {
        chunkBytes = await CryptoService.decrypt(raw, key);
      } catch (_) {
        return;
      }
    } else {
      chunkBytes = raw;
    }

    _chunks[transferId] ??= {};
    _chunks[transferId]![chunkIndex] = chunkBytes;

    final received =
        _chunks[transferId]!.values.fold(0, (s, b) => s + b.length);
    _update(transferId, TransferStatus.transferring, bytes: received);

    if (_chunks[transferId]!.length == totalChunks) {
      final sorted =
          List.generate(totalChunks, (i) => _chunks[transferId]![i]!);
      final fullBytes =
          Uint8List.fromList(sorted.expand((b) => b).toList());
      final transfer = _transfers[transferId];
      if (transfer != null) {
        await _writeFile(transfer.fileName, fullBytes);
        _update(transferId, TransferStatus.done, bytes: fullBytes.length);
      }
      _chunks.remove(transferId);
    }
  }

  // ── Helpers ───────────────────────────────────────────────────

  Future<void> _sendChunks(String transferId, Uint8List bytes) async {
    final key = accountState.groupKey;
    final transfer = _transfers[transferId];
    if (transfer == null) return;
    final total = (bytes.length / _chunkSize).ceil().clamp(1, 1 << 31);
    var sent = 0;
    for (var i = 0; i < total; i++) {
      final start = i * _chunkSize;
      final end = (start + _chunkSize).clamp(0, bytes.length);
      final chunk = bytes.sublist(start, end);
      final Uint8List chunkData;
      if (key != null) {
        chunkData = await CryptoService.encrypt(chunk, key);
      } else {
        chunkData = chunk;
      }
      _sendRelay(encodeFileChunkFrame(
        transferId: transferId,
        chunkIndex: i,
        totalChunks: total,
        data: base64.encode(chunkData),
        to: [transfer.peerId],
      ));
      sent += chunk.length;
      _update(transferId, TransferStatus.transferring, bytes: sent);
    }
    _update(transferId, TransferStatus.done, bytes: bytes.length);
  }

  Future<void> _writeFile(String fileName, Uint8List bytes) async {
    final safeName = p.basename(fileName);
    final String filePath;
    if (_hasCustomWriter) {
      filePath = '${Directory.systemTemp.path}/$safeName';
    } else {
      final dir = await getDownloadsDirectory();
      filePath = '${dir?.path ?? Directory.systemTemp.path}/$safeName';
    }
    await _fileWriter(filePath, bytes);
  }

  void _update(String transferId, TransferStatus status, {int? bytes}) {
    final t = _transfers[transferId];
    if (t == null) return;
    t.status = status;
    if (bytes != null) t.bytesTransferred = bytes;
    _controller.add(t);
    if (status == TransferStatus.done ||
        status == TransferStatus.failed ||
        status == TransferStatus.rejected) {
      _pendingBytes.remove(transferId);
      _pendingLanTarget.remove(transferId);
      _pendingLanSenderIp.remove(transferId);
      _chunks.remove(transferId);
    }
  }

  // ── Test helpers ──────────────────────────────────────────────

  @visibleForTesting
  void setPendingForTest({
    required String transferId,
    required Uint8List bytes,
    required LanPeer? lanTarget,
    required FileTransfer transfer,
  }) {
    _transfers[transferId] = transfer;
    _pendingBytes[transferId] = bytes;
    _pendingLanTarget[transferId] = lanTarget;
  }

  void dispose() {
    _controller.close();
    _http.close();
  }
}
