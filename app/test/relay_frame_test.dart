import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_frame.dart';

void main() {
  group('encodeFrame', () {
    test('produces correct bytes for text frame', () {
      final bytes = encodeFrame('dev-1', kContentTypeText, utf8.encode('hello'));
      final devBytes = utf8.encode('dev-1');
      expect(bytes[0], 0x01);
      expect(bytes[1], kContentTypeText);
      expect(bytes[2], 0x00);
      expect(bytes[3], devBytes.length);
      expect(bytes.sublist(4, 4 + devBytes.length), devBytes);
      expect(bytes.sublist(4 + devBytes.length), utf8.encode('hello'));
    });

    test('produces correct bytes for pong frame with empty payload', () {
      final bytes = encodeFrame('d', kContentTypePong, []);
      expect(bytes[0], 0x01);
      expect(bytes[1], kContentTypePong);
      expect(bytes.length, 5); // 1+1+2+1 = 5 ('d' is 1 byte)
    });
  });

  group('decodeFrame', () {
    test('parses valid received frame', () {
      final senderBytes = utf8.encode('sender-1');
      final payload = utf8.encode('world');
      final data = [
        kContentTypeText,
        0x00, senderBytes.length,
        ...senderBytes,
        ...payload,
      ];
      final frame = decodeFrame(data);
      expect(frame, isNotNull);
      expect(frame!.contentType, kContentTypeText);
      expect(frame.senderId, 'sender-1');
      expect(utf8.decode(frame.payload), 'world');
    });

    test('handles empty payload', () {
      final senderBytes = utf8.encode('s');
      final data = [kContentTypePong, 0x00, senderBytes.length, ...senderBytes];
      final frame = decodeFrame(data);
      expect(frame, isNotNull);
      expect(frame!.payload, isEmpty);
    });

    test('returns null for data shorter than 3 bytes', () {
      expect(decodeFrame([0x00, 0x00]), isNull);
    });

    test('returns null for truncated senderId', () {
      // claims senderIdLen=10 but only has 2 bytes after header
      final data = [kContentTypeText, 0x00, 10, 0x41, 0x42];
      expect(decodeFrame(data), isNull);
    });
  });

  group('encodeFrame + decodeFrame roundtrip', () {
    test('decoded senderId survives encode/decode for long id', () {
      final longId = 'a' * 300; // 300 bytes, tests 2-byte length field
      final encoded = encodeFrame(longId, kContentTypeText, [1, 2, 3]);
      // encoded frame is a send frame (version prefix), not a receive frame —
      // so we manually build a receive frame for decodeFrame:
      final senderBytes = utf8.encode(longId);
      final receiveFrame = [
        kContentTypeText,
        (senderBytes.length >> 8) & 0xFF,
        senderBytes.length & 0xFF,
        ...senderBytes,
        1, 2, 3,
      ];
      final frame = decodeFrame(receiveFrame);
      expect(frame!.senderId, longId);
      expect(frame.payload, [1, 2, 3]);
      // verify encoded send frame starts with version
      expect(encoded[0], kRelayVersion);
    });
  });
}
