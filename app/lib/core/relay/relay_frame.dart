import 'dart:convert';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class RelayFrame {
  final String type;
  final String from;
  final String? payload;
  final String? clipId;
  final String clipType; // 'text' | 'image'
  final int ts;
  // File transfer fields
  final String? transferId;
  final String? fileName;
  final int? fileSize;
  final String? fromDeviceName;
  final int? chunkIndex;
  final int? totalChunks;
  final String? data; // base64 chunk data

  const RelayFrame({
    required this.type,
    required this.from,
    this.payload,
    this.clipId,
    this.clipType = 'text',
    this.ts = 0,
    this.transferId,
    this.fileName,
    this.fileSize,
    this.fromDeviceName,
    this.chunkIndex,
    this.totalChunks,
    this.data,
  });
}

String encodeClipFrame(
  String payload, {
  String clipType = 'text',
  List<String> to = const [],
}) {
  return jsonEncode({
    'type': 'clip',
    'clipType': clipType,
    'to': to,
    'payload': payload,
    'clipId': _uuid.v4(),
    'ts': DateTime.now().millisecondsSinceEpoch,
  });
}

String encodePresenceFrame({List<String> to = const []}) {
  return jsonEncode({'type': 'presence', 'to': to});
}

String encodeFileRequestFrame({
  required String transferId,
  required String fileName,
  required int fileSize,
  required String fromDeviceName,
  List<String> to = const [],
}) {
  return jsonEncode({
    'type': 'file_request',
    'transferId': transferId,
    'fileName': fileName,
    'fileSize': fileSize,
    'fromDeviceName': fromDeviceName,
    'to': to,
    'ts': DateTime.now().millisecondsSinceEpoch,
  });
}

String encodeFileAcceptFrame({
  required String transferId,
  List<String> to = const [],
}) {
  return jsonEncode({'type': 'file_accept', 'transferId': transferId, 'to': to});
}

String encodeFileRejectFrame({
  required String transferId,
  List<String> to = const [],
}) {
  return jsonEncode({'type': 'file_reject', 'transferId': transferId, 'to': to});
}

String encodeFileChunkFrame({
  required String transferId,
  required int chunkIndex,
  required int totalChunks,
  required String data,
  List<String> to = const [],
}) {
  return jsonEncode({
    'type': 'file_chunk',
    'transferId': transferId,
    'chunkIndex': chunkIndex,
    'totalChunks': totalChunks,
    'data': data,
    'to': to,
    'ts': DateTime.now().millisecondsSinceEpoch,
  });
}

RelayFrame? decodeFrame(String jsonStr) {
  try {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    return RelayFrame(
      type: (map['type'] as String?) ?? '',
      from: (map['from'] as String?) ?? '',
      payload: map['payload'] as String?,
      clipId: map['clipId'] as String?,
      clipType: (map['clipType'] as String?) ?? 'text',
      ts: (map['ts'] as int?) ?? 0,
      transferId: map['transferId'] as String?,
      fileName: map['fileName'] as String?,
      fileSize: map['fileSize'] as int?,
      fromDeviceName: map['fromDeviceName'] as String?,
      chunkIndex: map['chunkIndex'] as int?,
      totalChunks: map['totalChunks'] as int?,
      data: map['data'] as String?,
    );
  } catch (_) {
    return null;
  }
}
