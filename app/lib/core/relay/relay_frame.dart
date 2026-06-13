import 'dart:convert';
import 'dart:typed_data';

const int kRelayVersion = 0x01;
const int kContentTypeText = 0x00;
const int kContentTypePing = 0x02;
const int kContentTypePong = 0x03;

bool _bytesEq(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class RelayFrame {
  final int contentType;
  final String senderId;
  final Uint8List payload;

  const RelayFrame({
    required this.contentType,
    required this.senderId,
    required this.payload,
  });

  @override
  bool operator ==(Object other) =>
      other is RelayFrame &&
      contentType == other.contentType &&
      senderId == other.senderId &&
      _bytesEq(payload, other.payload);

  @override
  int get hashCode => Object.hash(contentType, senderId, Object.hashAll(payload));
}

/// 编码发送帧: [0x01 version][contentType][2B targetIdLen BE][targetId UTF-8][payload]
Uint8List encodeFrame(String targetId, int contentType, List<int> payload) {
  final targetIdBytes = utf8.encode(targetId);
  final buf = BytesBuilder(copy: false);
  buf.addByte(kRelayVersion);
  buf.addByte(contentType);
  buf.addByte((targetIdBytes.length >> 8) & 0xFF);
  buf.addByte(targetIdBytes.length & 0xFF);
  buf.add(targetIdBytes);
  buf.add(payload);
  return buf.toBytes();
}

/// 解码接收帧: [contentType][2B senderIdLen BE][senderId UTF-8][payload]
RelayFrame? decodeFrame(List<int> data) {
  try {
    if (data.length < 3) return null;
    final contentType = data[0];
    final senderIdLen = (data[1] << 8) | data[2];
    if (data.length < 3 + senderIdLen) return null;
    final senderId = utf8.decode(data.sublist(3, 3 + senderIdLen));
    final payload = Uint8List.fromList(data.sublist(3 + senderIdLen));
    return RelayFrame(contentType: contentType, senderId: senderId, payload: payload);
  } catch (_) {
    return null;
  }
}
