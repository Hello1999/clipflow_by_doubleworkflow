import 'dart:convert';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

class RelayFrame {
  final String type;     // clip | presence
  final String from;     // 服务端填充的 deviceId
  final String? payload; // clip 时有值（明文内容）
  final String? clipId;
  final int ts;

  const RelayFrame({
    required this.type,
    required this.from,
    this.payload,
    this.clipId,
    this.ts = 0,
  });
}

/// 编码剪贴板帧（发送给服务端）
/// [to] 为空时广播给同账号所有设备
String encodeClipFrame(String payload, {List<String> to = const []}) {
  return jsonEncode({
    'type': 'clip',
    'to': to,
    'payload': payload,
    'clipId': _uuid.v4(),
    'ts': DateTime.now().millisecondsSinceEpoch,
  });
}

/// 编码 presence 帧
String encodePresenceFrame({List<String> to = const []}) {
  return jsonEncode({'type': 'presence', 'to': to});
}

/// 解码服务端推送的帧
RelayFrame? decodeFrame(String jsonStr) {
  try {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    return RelayFrame(
      type: (map['type'] as String?) ?? '',
      from: (map['from'] as String?) ?? '',
      payload: map['payload'] as String?,
      clipId: map['clipId'] as String?,
      ts: (map['ts'] as int?) ?? 0,
    );
  } catch (_) {
    return null;
  }
}
