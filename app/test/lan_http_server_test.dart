import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:clipflow/core/lan/lan_http_server.dart';
import 'package:clipflow/core/lan/lan_peer.dart';

void main() {
  group('ClipPayload', () {
    test('fromJson parses valid payload', () {
      final p = ClipPayload.fromJson({
        'clipId': 'abc',
        'type': 'text',
        'content': 'hello',
      });
      expect(p.content, 'hello');
      expect(p.clipId, 'abc');
    });

    test('fromJson throws FormatException when clipId missing', () {
      expect(
        () => ClipPayload.fromJson({'type': 'text', 'content': 'hello'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('fromJson throws FormatException when content missing', () {
      expect(
        () => ClipPayload.fromJson({'clipId': 'abc', 'type': 'text'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('toJson roundtrip preserves all fields', () {
      final p = ClipPayload(clipId: 'id1', type: 'text', content: 'world');
      final p2 = ClipPayload.fromJson(p.toJson());
      expect(p2.content, 'world');
      expect(p2.clipId, 'id1');
    });
  });

  group('LanHttpServer', () {
    late LanHttpServer server;
    late List<ClipPayload> received;

    setUp(() {
      received = [];
      server = LanHttpServer(onClipReceived: (p) => received.add(p));
    });

    tearDown(() => server.stop());

    test('POST /clip returns 200 and invokes callback with parsed payload', () async {
      await server.start();
      final response = await http.post(
        Uri.parse('http://127.0.0.1:$kLanHttpPort/clip'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'clipId': 'test-id', 'type': 'text', 'content': 'sync me'}),
      );
      expect(response.statusCode, 200);
      expect(received, hasLength(1));
      expect(received.first.content, 'sync me');
    });

    test('GET /ping returns 200 pong', () async {
      await server.start();
      final response = await http.get(
        Uri.parse('http://127.0.0.1:$kLanHttpPort/ping'),
      );
      expect(response.statusCode, 200);
      expect(response.body, 'pong');
    });

    test('POST /clip with non-JSON body returns 400 and no callback', () async {
      await server.start();
      final response = await http.post(
        Uri.parse('http://127.0.0.1:$kLanHttpPort/clip'),
        headers: {'Content-Type': 'application/json'},
        body: 'not-json',
      );
      expect(response.statusCode, 400);
      expect(received, isEmpty);
    });
  });
}
