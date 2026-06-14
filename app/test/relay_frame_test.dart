import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_frame.dart';

void main() {
  group('encodeClipFrame', () {
    test('produces JSON with correct type and payload', () {
      final json = encodeClipFrame('hello world');
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['type'], 'clip');
      expect(map['payload'], 'hello world');
      expect(map['to'], isEmpty);
      expect(map['clipId'], isNotNull);
      expect((map['ts'] as int), greaterThan(0));
    });

    test('includes to field when specified', () {
      final json = encodeClipFrame('hi', to: ['dev-1', 'dev-2']);
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['to'], ['dev-1', 'dev-2']);
    });

    test('includes clipType="text" by default', () {
      final json = encodeClipFrame('hello');
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['clipType'], 'text');
    });

    test('includes clipType="image" when specified', () {
      final json = encodeClipFrame('base64data', clipType: 'image');
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['clipType'], 'image');
    });
  });

  group('encodePresenceFrame', () {
    test('produces JSON with type=presence and empty to', () {
      final json = encodePresenceFrame();
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['type'], 'presence');
      expect(map['to'], isEmpty);
    });
  });

  group('decodeFrame', () {
    test('parses valid clip frame', () {
      final json = jsonEncode({
        'type': 'clip',
        'from': 'device-abc',
        'payload': 'copied text',
        'clipId': 'clip-123',
        'ts': 1718000000000,
      });
      final frame = decodeFrame(json);
      expect(frame, isNotNull);
      expect(frame!.type, 'clip');
      expect(frame.from, 'device-abc');
      expect(frame.payload, 'copied text');
      expect(frame.clipId, 'clip-123');
    });

    test('returns null for invalid JSON', () {
      expect(decodeFrame('not json at all'), isNull);
    });

    test('returns null for non-object JSON', () {
      expect(decodeFrame('"just a string"'), isNull);
    });

    test('handles missing optional fields gracefully', () {
      final json = jsonEncode({'type': 'presence', 'from': 'dev-1'});
      final frame = decodeFrame(json);
      expect(frame, isNotNull);
      expect(frame!.payload, isNull);
      expect(frame.clipId, isNull);
    });

    test('defaults clipType to "text" when field absent (legacy frame)', () {
      final json = jsonEncode({
        'type': 'clip',
        'from': 'dev-1',
        'payload': 'some text',
        'clipId': 'abc',
        'ts': 1718000000000,
      });
      final frame = decodeFrame(json);
      expect(frame!.clipType, 'text');
    });
  });

  group('file transfer frames', () {
    test('encodeFileRequestFrame contains all required fields', () {
      final json = encodeFileRequestFrame(
        transferId: 'tid-1',
        fileName: 'photo.png',
        fileSize: 1024,
        fromDeviceName: 'My Mac',
      );
      final map = jsonDecode(json) as Map<String, dynamic>;
      expect(map['type'], 'file_request');
      expect(map['transferId'], 'tid-1');
      expect(map['fileName'], 'photo.png');
      expect(map['fileSize'], 1024);
      expect(map['fromDeviceName'], 'My Mac');
      expect((map['ts'] as int), greaterThan(0));
    });

    test('decodeFrame parses file_chunk fields', () {
      final json = jsonEncode({
        'type': 'file_chunk',
        'from': 'dev-1',
        'transferId': 'tid-2',
        'chunkIndex': 3,
        'totalChunks': 10,
        'data': 'base64data==',
      });
      final frame = decodeFrame(json)!;
      expect(frame.type, 'file_chunk');
      expect(frame.transferId, 'tid-2');
      expect(frame.chunkIndex, 3);
      expect(frame.totalChunks, 10);
      expect(frame.data, 'base64data==');
    });
  });
}
