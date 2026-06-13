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

  const RelayFrame({
    required this.type,
    required this.from,
    this.payload,
    this.clipId,
    this.clipType = 'text',
    this.ts = 0,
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
    );
  } catch (_) {
    return null;
  }
}
