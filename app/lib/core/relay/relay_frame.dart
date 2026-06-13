import 'dart:convert';
import 'dart:typed_data';

const int kRelayVersion = 0x01;
const int kContentTypeText = 0x00;
const int kContentTypePing = 0x02;
const int kContentTypePong = 0x03;

class RelayFrame {
  final int contentType;
  final String senderId;
  final List<int> payload;

  const RelayFrame({
    required this.contentType,
    required this.senderId,
    required this.payload,
  });
}

/// 编码发送帧: [0x01 version][contentType][2B targetIdLen BE][targetId UTF-8][payload]
List<int> encodeFrame(String targetId, int contentType, List<int> payload) {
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
    final payload = data.sublist(3 + senderIdLen);
    return RelayFrame(contentType: contentType, senderId: senderId, payload: payload);
  } catch (_) {
    return null;
  }
}
